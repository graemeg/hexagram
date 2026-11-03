{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The resolver, first slice (docs/plan.adoc, "Language engine"): the
  declaration an identifier refers to, for Go to Declaration.

  A plain name is looked up through the enclosing routines (parameters,
  locals, nested routines; Result), the class of a method's
  implementation and its ancestors, the unit's own declarations, and then
  the used units' interfaces, last unit first (the uses clause's
  last-wins rule).  A member A.B is looked up in the declared type of A (a
  variable, field, parameter or property), in A itself when it is a type,
  or in the unit A.  Self is the method's class.  A name that cannot be
  resolved this way is reported as not found, never guessed. }

unit hx.lang.resolve;

interface

type
  TDeclTarget = record
    Found: Boolean;
    Path: string;
    { The offset of the declared name. }
    Offset: Int;
  end;

  { The source of a used unit, by name. }
  TUnitSourceFunc = reference to function(const AUnitName: string; out APath, AText: string): Boolean;

function FindDeclaration(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;

implementation

uses
  SysUtils, Generics.Collections, hx.lang.syntax, hx.lang.tree, hx.lang.parser;

type
  TParsedFile = class
  public
    Path, Text: string;
    Root: TSyntaxNode;
  end;

  { A declaration found: where its name is, and the type it declares or is
    of (for member lookups). }
  TFound = record
    Ok: Boolean;
    F: TParsedFile;
    Offset: Int;
    { A type declaration (members are looked up in Node) ... }
    IsType: Boolean;
    Node: TSyntaxNode;
    { ... or a value whose declared type is TypeName. }
    TypeName: string;
    IsUnit: Boolean;
  end;

  TResolver = class
  private
    FUnits: TUnitSourceFunc;
    FFiles: TDictionary<string, TParsedFile>;
    FDepth: Int;
    function FileOfUnit(const AName: string): TParsedFile;
    function UsedUnits(F: TParsedFile; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
    function InSection(F: TParsedFile; ASection: TSyntaxNode; const AName: string; out R: TFound): Boolean;
    function InUnit(F: TParsedFile; const AName: string; AInterfaceOnly: Boolean; out R: TFound): Boolean;
    function InUsedUnits(F: TParsedFile; AOffset: Int; const AName: string; out R: TFound): Boolean;
    function TypeNamed(F: TParsedFile; AOffset: Int; const ATypeName: string; out R: TFound): Boolean;
    function Member(const AType: TFound; const AName: string; out R: TFound): Boolean;
    function Plain(F: TParsedFile; AAt: TSyntaxNode; const AName: string; out R: TFound): Boolean;
    function OfExpr(F: TParsedFile; AExpr: TSyntaxNode; out R: TFound): Boolean;
    function ValueType(const AValue: TFound; out R: TFound): Boolean;
  public
    constructor Create(AUnits: TUnitSourceFunc);
    function Load(const APath, AText: string): TParsedFile;
  end;

{ --- tree helpers ------------------------------------------------------- }

{ The first identifier token directly in N, or nil. }
function FirstIdent(N: TSyntaxNode): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    if C.IsToken() and (C.Kind() = skIdent) then
      Exit(C);
  Result := nil;
end;

{ The text of N without its trivia, as a type name: TList<Int>, ^T. }
function TypeText(N: TSyntaxNode): string;
var
  C: TSyntaxNode;
begin
  Result := '';
  if N = nil then
    Exit;
  if N.IsToken() then
  begin
    if not IsTrivia(N.Kind()) then
      Result := N.Text();
    Exit;
  end;
  for C in N.Children() do
    Result := Result + TypeText(C);
end;

{ The base name of a type text: TList for TList<Int>, TFoo for ^TFoo; ''
  for anything that is not a named type. }
function BaseTypeName(const AType: string): string;
var
  I: Int;
begin
  Result := AType;
  while (Result <> '') and (Result[0] = Ord('^')) do
    Result := Copy(Result, 1, Length(Result) - 1);
  I := Pos('<', Result);
  if I >= 0 then
    Result := Copy(Result, 0, I);
  for I := 0 to Length(Result) - 1 do
    if not (((Result[I] >= 65) and (Result[I] <= 90)) or ((Result[I] >= 97) and (Result[I] <= 122)) or
      ((Result[I] >= 48) and (Result[I] <= 57)) or (Result[I] = 95) or (Result[I] = 46)) then
      Exit('');
end;

{ The name tokens of a field, var or const declaration (A, B: T). }
function DeclaredNames(N: TSyntaxNode): TList<TSyntaxNode>;
var
  C: TSyntaxNode;
begin
  Result := TList<TSyntaxNode>.Create();
  for C in N.Children() do
    if C.IsToken() then
    begin
      if C.Kind() = skIdent then
        Result.Add(C)
      else if (C.Kind() = skColon) or (C.Kind() = skEq) then
        Exit;
    end;
end;

{ A routine header's own name token (the last part of TFoo.Bar) and the
  qualifier (TFoo, or ''). }
function HeaderName(AHeader: TSyntaxNode; out AQualifier: string): TSyntaxNode;
var
  C: TSyntaxNode;
  Seen: Boolean;
begin
  Result := nil;
  AQualifier := '';
  Seen := False;
  for C in AHeader.Children() do
  begin
    if not C.IsToken() then
    begin
      if Seen then
        Exit;
      Continue;
    end;
    if IsTrivia(C.Kind()) then
      Continue;
    if not Seen then
    begin
      Seen := (C.Kind() in [skKwProcedure, skKwFunction, skKwConstructor, skKwDestructor]) or
        ((C.Kind() = skIdent) and SameText(C.Text(), 'operator'));
      Continue;
    end;
    if (C.Kind() = skIdent) or IsKeyword(C.Kind()) then
    begin
      if Result <> nil then
      begin
        if AQualifier <> '' then
          AQualifier := AQualifier + '.';
        AQualifier := AQualifier + Result.Text();
      end;
      Result := C;
    end
    else if C.Kind() <> skDot then
      Exit;
  end;
end;

{ The name in a unit or program header: demo.shapes. }
function HeaderUnitName(AHeader: TSyntaxNode): string;
var
  C: TSyntaxNode;
begin
  Result := '';
  for C in AHeader.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      if (C.Kind() = skKwUnit) or (C.Kind() = skKwProgram) then
        Continue
      else if (C.Kind() = skSemi) or (C.Kind() = skLParen) then
        Exit
      else
        Result := Result + C.Text();
end;

function LastDot(const S: string): Int;
var
  I: Int;
begin
  Result := -1;
  for I := 0 to Length(S) - 1 do
    if S[I] = Ord('.') then
      Result := I;
end;

{ Names in a parameter list: (const A, B: Int; var C: string). }
function ParamNamed(AParams: TSyntaxNode; const AName: string; out ATypeName: string): TSyntaxNode;
var
  C: TSyntaxNode;
  Pending: TList<TSyntaxNode>;
  I: Int;
  InType: Boolean;
  Ty: string;
begin
  Result := nil;
  ATypeName := '';
  if AParams = nil then
    Exit;
  Pending := TList<TSyntaxNode>.Create();
  InType := False;
  Ty := '';
  for C in AParams.Children() do
  begin
    if not C.IsToken() or IsTrivia(C.Kind()) then
      Continue;
    if (C.Kind() = skSemi) or (C.Kind() = skRParen) then
    begin
      for I := 0 to Pending.Count - 1 do
        if SameText(Pending[I].Text(), AName) then
        begin
          ATypeName := Ty;
          Exit(Pending[I]);
        end;
      Pending.Clear();
      InType := False;
      Ty := '';
    end
    else if C.Kind() = skColon then
      InType := True
    else if InType then
    begin
      if C.Kind() = skEq then
        InType := False
      else
        Ty := Ty + C.Text();
    end
    else if C.Kind() = skIdent then
      Pending.Add(C);
  end;
end;

{ --- the resolver ------------------------------------------------------- }

constructor TResolver.Create(AUnits: TUnitSourceFunc);
begin
  FUnits := AUnits;
  FFiles := TDictionary<string, TParsedFile>.Create();
end;

function TResolver.Load(const APath, AText: string): TParsedFile;
begin
  if FFiles.TryGetValue(LowerCase(APath), Result) then
    Exit;
  Result := TParsedFile.Create();
  Result.Path := APath;
  Result.Text := AText;
  Result.Root := TSyntaxNode.Create(Parse(AText), 0, nil);
  FFiles[LowerCase(APath)] := Result;
end;

function TResolver.FileOfUnit(const AName: string): TParsedFile;
var
  P, T: string;
begin
  Result := nil;
  if (FUnits <> nil) and FUnits(AName, P, T) then
    Result := Load(P, T);
end;

{ The units F uses (the interface's, and the implementation's when
  AIncludeImpl and AtOffset lies after it). }
function TResolver.UsedUnits(F: TParsedFile; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
var
  Sec, C: TSyntaxNode;
  Name: string;

  procedure FromClause(AClause: TSyntaxNode);
  var
    Tok: TSyntaxNode;
  begin
    Name := '';
    for Tok in AClause.Children() do
    begin
      if not Tok.IsToken() or IsTrivia(Tok.Kind()) then
        Continue;
      if (Tok.Kind() = skComma) or (Tok.Kind() = skSemi) then
      begin
        if Name <> '' then
          Result.Add(Name);
        Name := '';
      end
      else if (Tok.Kind() = skIdent) or IsKeyword(Tok.Kind()) and (Tok.Kind() <> skKwUses) then
        Name := Name + Tok.Text()
      else if (Tok.Kind() = skDot) and (Name <> '') then
        Name := Name + '.';
    end;
  end;

begin
  Result := TList<string>.Create();
  for Sec in F.Root.Children() do
  begin
    if Sec.Kind() = skUsesClause then
      FromClause(Sec)
    else if (Sec.Kind() = skInterfaceSection) or
      ((Sec.Kind() = skImplementationSection) and AIncludeImpl and (AtOffset >= Sec.Start())) then
      for C in Sec.Children() do
        if C.Kind() = skUsesClause then
          FromClause(C);
  end;
end;

{ A declaration named AName directly in a section (type, const, var,
  routine), or among the enum members of its types. }
function TResolver.InSection(F: TParsedFile; ASection: TSyntaxNode; const AName: string; out R: TFound): Boolean;
var
  C, D, N, H, TR: TSyntaxNode;
  Q: string;
  Names: TList<TSyntaxNode>;
begin
  R.Ok := False;
  for C in ASection.Children() do
  begin
    case C.Kind() of
      skTypeSection:
        for D in C.Children() do
          if D.Kind() = skTypeDecl then
          begin
            N := FirstIdent(D);
            if (N <> nil) and SameText(N.Text(), AName) then
            begin
              R.Ok := True;
              R.F := F;
              R.Offset := N.Start();
              R.IsType := True;
              R.Node := D;
              Exit(True);
            end;
            { An enum's members: TColour = (cRed, cGreen). }
            TR := D.Child(skTypeRef);
            if (TR <> nil) and (Pos('(', TypeText(TR)) = 0) then
              for N in TR.Children() do
                if N.IsToken() and (N.Kind() = skIdent) and SameText(N.Text(), AName) then
                begin
                  R.Ok := True;
                  R.F := F;
                  R.Offset := N.Start();
                  R.TypeName := FirstIdent(D).Text();
                  Exit(True);
                end;
          end;
      skConstSection, skVarSection:
        for D in C.Children() do
          if (D.Kind() = skConstDecl) or (D.Kind() = skVarDecl) then
          begin
            Names := DeclaredNames(D);
            for N in Names do
              if SameText(N.Text(), AName) then
              begin
                R.Ok := True;
                R.F := F;
                R.Offset := N.Start();
                R.TypeName := BaseTypeName(TypeText(D.Child(skTypeRef)));
                Exit(True);
              end;
          end;
      skRoutineDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and (Q = '') and SameText(N.Text(), AName) then
            begin
              R.Ok := True;
              R.F := F;
              R.Offset := N.Start();
              R.TypeName := BaseTypeName(TypeText(H.Child(skTypeRef)));
              Exit(True);
            end;
          end;
        end;
    end;
  end;
  Result := False;
end;

{ A declaration of the unit F: its interface, then (unless
  AInterfaceOnly) its implementation; a program's top level. }
function TResolver.InUnit(F: TParsedFile; const AName: string; AInterfaceOnly: Boolean; out R: TFound): Boolean;
var
  Sec, H: TSyntaxNode;
begin
  R.Ok := False;
  H := F.Root.Child(skUnitHeader);
  if H = nil then
    H := F.Root.Child(skProgramHeader);
  { The unit's own name. }
  if H <> nil then
  begin
    Sec := FirstIdent(H);
    if (Sec <> nil) and SameText(HeaderUnitName(H), AName) then
    begin
      R.Ok := True;
      R.F := F;
      R.Offset := Sec.Start();
      R.IsUnit := True;
      Exit(True);
    end;
  end;
  Sec := F.Root.Child(skInterfaceSection);
  if (Sec <> nil) and InSection(F, Sec, AName, R) then
    Exit(True);
  if AInterfaceOnly then
    Exit(False);
  Sec := F.Root.Child(skImplementationSection);
  if (Sec <> nil) and InSection(F, Sec, AName, R) then
    Exit(True);
  { A program's declarations sit at the top level. }
  Result := InSection(F, F.Root, AName, R);
end;

function TResolver.InUsedUnits(F: TParsedFile; AOffset: Int; const AName: string; out R: TFound): Boolean;
var
  Units: TList<string>;
  I: Int;
  U: TParsedFile;
begin
  R.Ok := False;
  Units := UsedUnits(F, True, AOffset);
  { Last in uses wins. }
  for I := Units.Count - 1 downto 0 do
  begin
    U := FileOfUnit(Units[I]);
    if (U <> nil) and InUnit(U, AName, True, R) then
      Exit(True);
  end;
  Result := False;
end;

{ The type ATypeName as seen from AOffset in F. }
function TResolver.TypeNamed(F: TParsedFile; AOffset: Int; const ATypeName: string; out R: TFound): Boolean;
var
  Dot: Int;
  U: TParsedFile;
begin
  R.Ok := False;
  if ATypeName = '' then
    Exit(False);
  Dot := LastDot(ATypeName);
  if Dot >= 0 then
  begin
    U := FileOfUnit(Copy(ATypeName, 0, Dot));
    Result := (U <> nil) and InUnit(U, Copy(ATypeName, Dot + 1, Length(ATypeName) - Dot - 1), True, R) and R.IsType;
    Exit;
  end;
  Result := (InUnit(F, ATypeName, False, R) and R.IsType) or (InUsedUnits(F, AOffset, ATypeName, R) and R.IsType);
end;

{ A member of the class, record or interface type AType, or of its
  ancestors. }
function TResolver.Member(const AType: TFound; const AName: string; out R: TFound): Boolean;
var
  Struct, C, N, H: TSyntaxNode;
  Names: TList<TSyntaxNode>;
  Q, Parent: string;
  Toks: TList<TSyntaxNode>;
  Base: TFound;
  I: Int;
begin
  R.Ok := False;
  Result := False;
  if not AType.Ok or not AType.IsType or (FDepth > 32) then
    Exit;
  Struct := AType.Node.Child(skClassType);
  if Struct = nil then
    Struct := AType.Node.Child(skRecordType);
  if Struct = nil then
    Struct := AType.Node.Child(skInterfaceType);
  if Struct = nil then
    Exit;
  Parent := '';
  Toks := TList<TSyntaxNode>.Create();
  for C in Struct.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      Toks.Add(C);
  if (Toks.Count > 2) and (Toks[1].Kind() = skLParen) then
    for I := 2 to Toks.Count - 1 do
      if Toks[I].Kind() in [skRParen, skComma] then
        Break
      else
        Parent := Parent + Toks[I].Text();
  for C in Struct.Children() do
    case C.Kind() of
      skFieldDecl:
        begin
          Names := DeclaredNames(C);
          for N in Names do
            if SameText(N.Text(), AName) then
            begin
              R.Ok := True;
              R.F := AType.F;
              R.Offset := N.Start();
              R.TypeName := BaseTypeName(TypeText(C.Child(skTypeRef)));
              Exit(True);
            end;
        end;
      skMethodDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and SameText(N.Text(), AName) then
            begin
              R.Ok := True;
              R.F := AType.F;
              R.Offset := N.Start();
              R.TypeName := BaseTypeName(TypeText(H.Child(skTypeRef)));
              Exit(True);
            end;
          end;
        end;
      skPropertyDecl:
        begin
          Toks.Clear();
          for N in C.Children() do
            if N.IsToken() and not IsTrivia(N.Kind()) then
              Toks.Add(N);
          for I := 0 to Toks.Count - 2 do
            if SameText(Toks[I].Text(), 'property') and SameText(Toks[I + 1].Text(), AName) then
            begin
              R.Ok := True;
              R.F := AType.F;
              R.Offset := Toks[I + 1].Start();
              if (I + 3 < Toks.Count) and (Toks[I + 2].Kind() = skColon) then
                R.TypeName := Toks[I + 3].Text();
              Exit(True);
            end;
        end;
      skVarSection, skConstSection, skTypeSection:
        if InSection(AType.F, C.Parent(), AName, R) then
          Exit(True);
    end;
  { The ancestor's members. }
  if (Parent <> '') and TypeNamed(AType.F, AType.Offset, Parent, Base) then
  begin
    FDepth := FDepth + 1;
    Result := Member(Base, AName, R);
    FDepth := FDepth - 1;
  end;
end;

{ The declared type of a value (or the type itself, or the unit). }
function TResolver.ValueType(const AValue: TFound; out R: TFound): Boolean;
begin
  R.Ok := False;
  if not AValue.Ok then
    Exit(False);
  if AValue.IsType or AValue.IsUnit then
  begin
    R := AValue;
    Exit(True);
  end;
  Result := TypeNamed(AValue.F, AValue.Offset, AValue.TypeName, R);
end;

{ The declaration a name refers to at node AAt. }
function TResolver.Plain(F: TParsedFile; AAt: TSyntaxNode; const AName: string; out R: TFound): Boolean;
var
  N, Block, C, D, H, Nm: TSyntaxNode;
  Q, Ty: string;
  Names: TList<TSyntaxNode>;
  Cls: TFound;
begin
  R.Ok := False;
  N := AAt;
  while N <> nil do
  begin
    if (N.Kind() = skRoutineDecl) or (N.Kind() = skAnonMethod) then
    begin
      H := N.Child(skRoutineHeader);
      { Parameters. }
      if H <> nil then
        D := ParamNamed(H.Child(skParamList), AName, Ty)
      else
        D := ParamNamed(N.Child(skParamList), AName, Ty);
      if D <> nil then
      begin
        R.Ok := True;
        R.F := F;
        R.Offset := D.Start();
        R.TypeName := BaseTypeName(Ty);
        Exit(True);
      end;
      { Locals and nested routines. }
      Block := N.Child(skBlock);
      if (Block <> nil) and InSection(F, Block, AName, R) then
        Exit(True);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        { Result, and the routine itself. }
        if SameText(AName, 'Result') and (H.Child(skTypeRef) <> nil) then
        begin
          R.Ok := True;
          R.F := F;
          R.Offset := Nm.Start();
          R.TypeName := BaseTypeName(TypeText(H.Child(skTypeRef)));
          Exit(True);
        end;
        if (Nm <> nil) and (Q = '') and SameText(Nm.Text(), AName) then
        begin
          R.Ok := True;
          R.F := F;
          R.Offset := Nm.Start();
          Exit(True);
        end;
        { A method's class: Self, and its members. }
        if (Q <> '') and TypeNamed(F, N.Start(), Q, Cls) then
        begin
          if SameText(AName, 'Self') then
          begin
            R := Cls;
            Exit(True);
          end;
          if Member(Cls, AName, R) then
            Exit(True);
        end;
      end;
    end;
    { Inline var statements earlier in a compound statement. }
    if N.Kind() = skCompoundStatement then
      for C in N.Children() do
        if (C.Kind() = skVarStatement) and (C.Start() < AAt.Start()) then
        begin
          Names := DeclaredNames(C);
          for D in Names do
            if SameText(D.Text(), AName) then
            begin
              R.Ok := True;
              R.F := F;
              R.Offset := D.Start();
              R.TypeName := BaseTypeName(TypeText(C.Child(skTypeRef)));
              Exit(True);
            end;
        end;
    N := N.Parent();
  end;
  if InUnit(F, AName, False, R) then
    Exit(True);
  { A used unit's declarations, then a unit's own name. }
  Result := InUsedUnits(F, AAt.Start(), AName, R);
  if not Result then
  begin
    if FileOfUnit(AName) <> nil then
      Result := InUnit(FileOfUnit(AName), AName, True, R) and R.IsUnit;
  end;
end;

{ What an expression designates: a name, or a member chain. }
function TResolver.OfExpr(F: TParsedFile; AExpr: TSyntaxNode; out R: TFound): Boolean;
var
  Inner, NameTok: TSyntaxNode;
  Owner, Ty: TFound;
  C: TSyntaxNode;
begin
  R.Ok := False;
  case AExpr.Kind() of
    skNameRef:
      Exit(Plain(F, AExpr, FirstIdent(AExpr).Text(), R));
    skCallExpr, skParenExpr, skIndexExpr, skDerefExpr:
      begin
        for C in AExpr.Children() do
          if not C.IsToken() then
            Exit(OfExpr(F, C, R));
        Exit(False);
      end;
    skMemberExpr:
      begin
        Inner := nil;
        NameTok := nil;
        for C in AExpr.Children() do
          if not C.IsToken() and (Inner = nil) then
            Inner := C
          else if C.IsToken() and ((C.Kind() = skIdent) or IsKeyword(C.Kind())) then
            NameTok := C;
        if (Inner = nil) or (NameTok = nil) or not OfExpr(F, Inner, Owner) then
          Exit(False);
        if Owner.IsUnit then
          Exit(InUnit(Owner.F, NameTok.Text(), True, R));
        if not ValueType(Owner, Ty) then
          Exit(False);
        Exit(Member(Ty, NameTok.Text(), R));
      end;
  end;
  Result := False;
end;

function FindDeclaration(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
var
  Rs: TResolver;
  F: TParsedFile;
  Tok, P: TSyntaxNode;
  R: TFound;
  Ok: Boolean;
begin
  Result.Found := False;
  Result.Path := '';
  Result.Offset := -1;
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  Tok := F.Root.TokenAt(AOffset);
  if ((Tok = nil) or (Tok.Kind() <> skIdent)) and (AOffset > 0) then
    Tok := F.Root.TokenAt(AOffset - 1);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit;
  P := Tok.Parent();
  if P = nil then
    Exit;
  if P.Kind() = skNameRef then
    Ok := Rs.OfExpr(F, P, R)
  else if P.Kind() = skMemberExpr then
    Ok := Rs.OfExpr(F, P, R)
  else
    { A name in a declaration, a type reference, a uses clause. }
    Ok := Rs.Plain(F, Tok, Tok.Text(), R);
  if Ok and R.Ok then
  begin
    Result.Found := True;
    Result.Path := R.F.Path;
    Result.Offset := R.Offset;
  end;
end;

end.
