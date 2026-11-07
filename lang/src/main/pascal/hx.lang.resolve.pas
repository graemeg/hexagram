{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The resolver (docs/plan.adoc, "Language engine"): the declaration an
  identifier refers to, for Go to Declaration.

  A plain name is looked up through the enclosing routines (parameters,
  locals, nested routines; Result), inline var and for var statements,
  the class of a method's implementation and its ancestors, the unit's
  own declarations, and then the used units' interfaces, last unit first
  (the uses clause's last-wins rule).

  A member A.B is looked up in the type of the expression A.  Expressions
  have types: a name's declared (or, for var X := E, inferred) type; a
  call's result (a constructor's is its class, a call of a type is a
  typecast); an index's element (an array's, or the type's default
  property's); P^'s target; X as T is T.  Types are followed through
  aliases (TItems = TList<TItem>), and a generic type's arguments are
  bound to its parameters, so TList<TItem>[0] is a TItem.  A call picks
  the overload whose parameters fit the number of arguments.

  A name that cannot be resolved this way is reported as not found, never
  guessed. }

unit hx.lang.resolve;

interface

uses
  Generics.Collections, hx.lang.tree;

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
{ Go to Super Method: for an offset in a method (its declaration in a class,
  or its implementation), the declaration of the method it overrides in an
  ancestor; not Found when there is none. }
function SuperMethod(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
{ The units the file uses as seen from AtOffset: the program's or
  interface's uses, and the implementation's from where it begins. }
function UsedUnitNames(ARoot: TGreen; AtOffset: Int): TList<string>;

type
  { What a declaration is, as Blaise's --emit-xref names it: Kind is
    local, global, member or enum; UnitName the declaring unit or program
    ('' for a local); Qualified the name with its type (TBox.FSize). }
  TDeclIdentity = record
    Kind, UnitName, Qualified: string;
  end;

{ The identity of the declaration whose name is at AOffset of AText, for a
  use written AUse (Result and Self name a routine's own). }
function DeclIdentity(const AText: string; AOffset: Int; const AUse: string): TDeclIdentity;

type
  { Many look-ups over the same sources: units are read and parsed once. }
  TDeclFinder = class
  private
    FResolver: TObject;
  public
    constructor Create(AUnits: TUnitSourceFunc);
    function Find(const APath, AText: string; AOffset: Int): TDeclTarget;
    { DeclIdentity of a declaration in a file the finder has read (or
      AText when it has not). }
    function Identity(const APath, AText: string; AOffset: Int; const AUse: string): TDeclIdentity;
  end;

implementation

uses
  SysUtils, Classes, Generics.Collections, hx.lang.syntax, hx.lang.tree, hx.lang.parser;

type
  TParsedFile = class
  public
    Path, Text: string;
    Root: TSyntaxNode;
  end;

  TTy = class;
  TBindings = TDictionary<string, TTy>;

  { A declaration found: where its name is, and what gives its type. }
  TFound = record
    Ok: Boolean;
    F: TParsedFile;
    Offset: Int;
    { A type declaration (members are looked up in Node) ... }
    IsType: Boolean;
    Node: TSyntaxNode;
    IsUnit: Boolean;
    { ... or a value whose type is written TypeToks (in F, with Bind for
      a generic type's parameters), ... }
    TypeToks: TList<TSyntaxNode>;
    Bind: TBindings;
    { ... inferred from an expression (var X := E), the element of one
      (for var X in E), or known already (a constructor's class). }
    Infer: TSyntaxNode;
    ElemOf: TSyntaxNode;
    Ty: TTy;
    { A property with parameters: Items[I]. }
    Indexed: Boolean;
  end;

  TTyKind = (tyNamed, tyArray, tyPointer);

  { A type: a named one (with its generic arguments), an array or a
    pointer. }
  TTy = class
  public
    Kind: TTyKind;
    Decl: TFound;
    Args: TList<TTy>;
    Elem: TTy;
  end;

  TResolver = class
  private
    FUnits: TUnitSourceFunc;
    FFiles: TDictionary<string, TParsedFile>;
    { By unit name; nil for one that is not found. }
    FUnitFiles: TDictionary<string, TParsedFile>;
    FDepth: Int;
    function FileOfUnit(const AName: string): TParsedFile;
    function UsedUnits(F: TParsedFile; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
    function InSection(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
      out R: TFound): Boolean;
    function InSectionPass(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
      AStrict: Boolean; out R: TFound): Boolean;
    function InUnit(F: TParsedFile; const AName: string; AInterfaceOnly: Boolean; AArgs: Int;
      out R: TFound): Boolean;
    function InUsedUnits(F: TParsedFile; AOffset: Int; const AName: string; AArgs: Int; out R: TFound): Boolean;
    function TypeNamed(F: TParsedFile; AOffset: Int; const ATypeName: string; out R: TFound): Boolean;
    { Types. }
    function ParseTy(AToks: TList<TSyntaxNode>; var I: Int; F: TParsedFile; AOffset: Int;
      ABind: TBindings): TTy;
    function TyOfToks(AToks: TList<TSyntaxNode>; F: TParsedFile; AOffset: Int; ABind: TBindings): TTy;
    function Named(const ADecl: TFound; AArgs: TList<TTy>): TTy;
    function Bindings(ATy: TTy): TBindings;
    function ParentTy(ATy: TTy): TTy;
    function Member(ATy: TTy; const AName: string; AArgs: Int; out R: TFound): Boolean;
    function MemberPass(ATy: TTy; const AName: string; AArgs: Int; AStrict: Boolean; out R: TFound): Boolean;
    function DefaultProperty(ATy: TTy; out R: TFound): Boolean;
    function ElementTy(ATy: TTy): TTy;
    function IteratedTy(ATy: TTy): TTy;
    function ValueTy(const R: TFound): TTy;
    function TypeOfExpr(F: TParsedFile; AExpr: TSyntaxNode): TTy;
    { Names. }
    function Plain(F: TParsedFile; AAt: TSyntaxNode; const AName: string; AArgs: Int; out R: TFound): Boolean;
    function OfExpr(F: TParsedFile; AExpr: TSyntaxNode; AArgs: Int; out R: TFound): Boolean;
  public
    constructor Create(AUnits: TUnitSourceFunc);
    function Load(const APath, AText: string): TParsedFile;
  end;

{ --- tree helpers ------------------------------------------------------- }

function NotFound(): TFound;
begin
  Result.Ok := False;
  Result.F := nil;
  Result.Offset := -1;
  Result.IsType := False;
  Result.Node := nil;
  Result.IsUnit := False;
  Result.TypeToks := nil;
  Result.Bind := nil;
  Result.Infer := nil;
  Result.ElemOf := nil;
  Result.Ty := nil;
  Result.Indexed := False;
end;

function FoundAt(F: TParsedFile; AName: TSyntaxNode): TFound;
begin
  Result := NotFound();
  Result.Ok := True;
  Result.F := F;
  Result.Offset := AName.Start();
end;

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

{ The tokens of N, trivia left out, nested nodes flattened. }
procedure AddTokens(N: TSyntaxNode; AList: TList<TSyntaxNode>);
var
  C: TSyntaxNode;
begin
  if N = nil then
    Exit;
  if N.IsToken() then
  begin
    if not IsTrivia(N.Kind()) then
      AList.Add(N);
    Exit;
  end;
  for C in N.Children() do
    AddTokens(C, AList);
end;

function Tokens(N: TSyntaxNode): TList<TSyntaxNode>;
begin
  Result := TList<TSyntaxNode>.Create();
  AddTokens(N, Result);
end;

{ N's own tokens (not those of its child nodes). }
function OwnTokens(N: TSyntaxNode): TList<TSyntaxNode>;
var
  C: TSyntaxNode;
begin
  Result := TList<TSyntaxNode>.Create();
  for C in N.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      Result.Add(C);
end;

{ The tokens of a type reference, or nil when there is none. }
function TypeTokens(ATypeRef: TSyntaxNode): TList<TSyntaxNode>;
begin
  Result := nil;
  if ATypeRef <> nil then
  begin
    Result := Tokens(ATypeRef);
    if Result.Count = 0 then
      Result := nil;
  end;
end;

function IsWord(N: TSyntaxNode; const AWord: string): Boolean;
begin
  Result := (N <> nil) and N.IsToken() and SameText(N.Text(), AWord);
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
      else if (C.Kind() = skColon) or (C.Kind() = skEq) or (C.Kind() = skAssign) then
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

function IsConstructor(AHeader: TSyntaxNode): Boolean;
var
  C: TSyntaxNode;
begin
  for C in AHeader.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      Exit(C.Kind() = skKwConstructor);
  Result := False;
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

{ The parameter named AName in a parameter list (const A, B: Int; var C:
  string), and its type's tokens (nil when untyped). }
function ParamNamed(AParams: TSyntaxNode; const AName: string; out AType: TList<TSyntaxNode>): TSyntaxNode;
var
  C: TSyntaxNode;
  Pending: TList<TSyntaxNode>;
  I: Int;
  InType: Boolean;
  Ty: TList<TSyntaxNode>;
begin
  Result := nil;
  AType := nil;
  if AParams = nil then
    Exit;
  Pending := TList<TSyntaxNode>.Create();
  Ty := TList<TSyntaxNode>.Create();
  InType := False;
  for C in Tokens(AParams) do
  begin
    if (C.Kind() = skSemi) or ((C.Kind() = skRParen) and (C.Parent() = AParams)) then
    begin
      for I := 0 to Pending.Count - 1 do
        if SameText(Pending[I].Text(), AName) then
        begin
          if Ty.Count > 0 then
            AType := Ty;
          Exit(Pending[I]);
        end;
      Pending.Clear();
      Ty := TList<TSyntaxNode>.Create();
      InType := False;
    end
    else if C.Kind() = skColon then
      InType := True
    else if InType then
    begin
      if C.Kind() = skEq then
        InType := False
      else
        Ty.Add(C);
    end
    else if C.Kind() = skIdent then
      Pending.Add(C);
  end;
end;

{ How many arguments a routine header takes: AMin without the defaulted
  ones. }
procedure Arity(AHeader: TSyntaxNode; out AMin, AMax: Int);
var
  C, Params: TSyntaxNode;
  Names: Int;
  InType, Defaulted: Boolean;
begin
  AMin := 0;
  AMax := 0;
  Params := AHeader.Child(skParamList);
  if Params = nil then
    Exit;
  Names := 0;
  InType := False;
  Defaulted := False;
  for C in OwnTokens(Params) do
  begin
    if (C.Kind() = skSemi) or (C.Kind() = skRParen) then
    begin
      AMax := AMax + Names;
      if not Defaulted then
        AMin := AMin + Names;
      Names := 0;
      InType := False;
      Defaulted := False;
    end
    else if C.Kind() = skColon then
      InType := True
    else if C.Kind() = skEq then
      Defaulted := True
    else if not InType and (C.Kind() = skIdent) then
      Names := Names + 1;
  end;
end;

function Fits(AHeader: TSyntaxNode; AArgs: Int): Boolean;
var
  Lo, Hi: Int;
begin
  if AArgs < 0 then
    Exit(True);
  Arity(AHeader, Lo, Hi);
  Result := (AArgs >= Lo) and (AArgs <= Hi);
end;

{ The arguments of a call. }
function ArgCount(ACall: TSyntaxNode): Int;
var
  L, C: TSyntaxNode;
begin
  Result := 0;
  L := ACall.Child(skArgList);
  if L = nil then
    Exit;
  for C in L.Children() do
    if not C.IsToken() then
      Result := Result + 1;
end;

{ The first child node (not a token) of N, or nil. }
function FirstNode(N: TSyntaxNode): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    if not C.IsToken() then
      Exit(C);
  Result := nil;
end;

{ The structure (class, record, interface) a type declaration declares,
  or nil (an alias, a forward declaration). }
function StructOf(ADecl: TSyntaxNode): TSyntaxNode;
begin
  Result := nil;
  if ADecl = nil then
    Exit;
  Result := ADecl.Child(skClassType);
  if Result = nil then
    Result := ADecl.Child(skRecordType);
  if Result = nil then
    Result := ADecl.Child(skInterfaceType);
end;

{ TFoo = class; }
function IsForward(ADecl: TSyntaxNode): Boolean;
var
  T: TList<TSyntaxNode>;
begin
  T := OwnTokens(ADecl);
  Result := (StructOf(ADecl) = nil) and (ADecl.Child(skTypeRef) = nil) and (T.Count >= 3) and
    (T[2].Kind() in [skKwClass, skKwInterface]);
end;

{ A generic type's parameter names: K and V in TDict<K, V: class>. }
function TypeParams(ADecl: TSyntaxNode): TList<string>;
var
  T: TList<TSyntaxNode>;
  I: Int;
  InConstraint: Boolean;
begin
  Result := TList<string>.Create();
  T := OwnTokens(ADecl);
  if (T.Count < 2) or (T[1].Kind() <> skLt) then
    Exit;
  InConstraint := False;
  for I := 2 to T.Count - 1 do
    case T[I].Kind() of
      skGt: Exit;
      skComma, skSemi: InConstraint := False;
      skColon: InConstraint := True;
    else
      if not InConstraint and (T[I].Kind() = skIdent) then
        Result.Add(LowerCase(T[I].Text()));
    end;
end;

{ A property's name, whether it has parameters, and its type's tokens. }
function PropertyParts(AProp: TSyntaxNode; out AName: TSyntaxNode; out AIndexed: Boolean): TList<TSyntaxNode>;
var
  T: TList<TSyntaxNode>;
  I, Depth: Int;
begin
  Result := nil;
  AName := nil;
  AIndexed := False;
  T := Tokens(AProp);
  I := 0;
  while (I < T.Count) and not IsWord(T[I], 'property') do
    I := I + 1;
  if I + 1 >= T.Count then
    Exit;
  AName := T[I + 1];
  I := I + 2;
  Depth := 0;
  while I < T.Count do
  begin
    if T[I].Kind() = skLBracket then
    begin
      AIndexed := True;
      Depth := Depth + 1;
    end
    else if T[I].Kind() = skRBracket then
      Depth := Depth - 1
    else if (Depth = 0) and (T[I].Kind() = skColon) then
      Break
    else if (Depth = 0) and (T[I].Kind() = skSemi) then
      Exit;
    I := I + 1;
  end;
  Result := TList<TSyntaxNode>.Create();
  I := I + 1;
  while (I < T.Count) and (T[I].Kind() <> skSemi) and not IsWord(T[I], 'read') and
    not IsWord(T[I], 'write') and not IsWord(T[I], 'index') and not IsWord(T[I], 'stored') and
    not IsWord(T[I], 'default') and not IsWord(T[I], 'implements') do
  begin
    Result.Add(T[I]);
    I := I + 1;
  end;
  if Result.Count = 0 then
    Result := nil;
end;

function IsDefaultProperty(AProp: TSyntaxNode): Boolean;
var
  T: TList<TSyntaxNode>;
  I: Int;
begin
  T := Tokens(AProp);
  for I := 1 to T.Count - 1 do
    if IsWord(T[I], 'default') and (T[I - 1].Kind() = skSemi) then
      Exit(True);
  Result := False;
end;

{ --- the resolver ------------------------------------------------------- }

constructor TResolver.Create(AUnits: TUnitSourceFunc);
begin
  FUnits := AUnits;
  FFiles := TDictionary<string, TParsedFile>.Create();
  FUnitFiles := TDictionary<string, TParsedFile>.Create();
end;

{ Parsed units, kept between look-ups while their text is the same: Go
  to Declaration through a 20,000-line unit parsed it again every time.
  Trees are immutable, so one can be shared; the cache is filled at unit
  initialisation and locked, as look-ups may come from any thread. }
type
  TParsedText = record
    Text: string;
    Tree: TGreen;
  end;

const
  ParseCacheSize = 256;

var
  GParsed: TDictionary<string, TParsedText>;
  GParsedLock: TCriticalSection;

function CachedParse(const APath, AText: string): TGreen;
var
  Key: string;
  E: TParsedText;
begin
  Key := LowerCase(APath);
  GParsedLock.Enter();
  try
    if GParsed.TryGetValue(Key, E) and (E.Text = AText) then
      Exit(E.Tree);
  finally
    GParsedLock.Leave();
  end;
  E.Text := AText;
  E.Tree := Parse(AText);
  GParsedLock.Enter();
  try
    if GParsed.Count >= ParseCacheSize then
      GParsed.Clear();
    GParsed[Key] := E;
  finally
    GParsedLock.Leave();
  end;
  Result := E.Tree;
end;

function TResolver.Load(const APath, AText: string): TParsedFile;
begin
  if FFiles.TryGetValue(LowerCase(APath), Result) then
    Exit;
  Result := TParsedFile.Create();
  Result.Path := APath;
  Result.Text := AText;
  Result.Root := TSyntaxNode.Create(CachedParse(APath, AText), 0, nil);
  FFiles[LowerCase(APath)] := Result;
end;

function TResolver.FileOfUnit(const AName: string): TParsedFile;
var
  P, T: string;
begin
  if FUnitFiles.TryGetValue(LowerCase(AName), Result) then
    Exit;
  Result := nil;
  if (FUnits <> nil) and FUnits(AName, P, T) then
    Result := Load(P, T);
  FUnitFiles[LowerCase(AName)] := Result;
end;

{ The units F uses (the interface's, and the implementation's when
  AIncludeImpl and AtOffset lies after it). }
function UsedUnitsOf(ARoot: TSyntaxNode; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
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
  for Sec in ARoot.Children() do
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


function UsedUnitNames(ARoot: TGreen; AtOffset: Int): TList<string>;
begin
  Result := UsedUnitsOf(TSyntaxNode.Create(ARoot, 0, nil), True, AtOffset);
end;

function TResolver.UsedUnits(F: TParsedFile; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
begin
  Result := UsedUnitsOf(F.Root, AIncludeImpl, AtOffset);
end;

{ A declaration named AName directly in a section (type, const, var,
  routine), or among the enum members of its types.  For a call
  (AArgs >= 0) a routine whose parameters fit comes first. }
function TResolver.InSection(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
  out R: TFound): Boolean;
begin
  Result := InSectionPass(F, ASection, AName, AArgs, True, R);
  if not Result and (AArgs >= 0) then
    Result := InSectionPass(F, ASection, AName, AArgs, False, R);
end;

function TResolver.InSectionPass(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
  AStrict: Boolean; out R: TFound): Boolean;
var
  C, D, N, H, TR: TSyntaxNode;
  Q: string;
  Names: TList<TSyntaxNode>;
  Forward: TFound;
begin
  R := NotFound();
  Forward := NotFound();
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
              R := FoundAt(F, N);
              R.IsType := True;
              R.Node := D;
              { TFoo = class; then the full declaration. }
              if not IsForward(D) then
                Exit(True);
              if not Forward.Ok then
                Forward := R;
              R := NotFound();
            end;
            { An enum's members: TColour = (cRed, cGreen). }
            TR := D.Child(skTypeRef);
            if (TR <> nil) and (N <> nil) and (FirstNode(TR) = nil) then
              for H in TR.Children() do
                if H.IsToken() and (H.Kind() = skIdent) and SameText(H.Text(), AName) and
                  (OwnTokens(TR).Count > 0) and (OwnTokens(TR)[0].Kind() = skLParen) then
                begin
                  R := FoundAt(F, H);
                  R.TypeToks := TList<TSyntaxNode>.Create();
                  R.TypeToks.Add(N);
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
                R := FoundAt(F, N);
                R.TypeToks := TypeTokens(D.Child(skTypeRef));
                Exit(True);
              end;
          end;
      skRoutineDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and (Q = '') and SameText(N.Text(), AName) and (not AStrict or Fits(H, AArgs)) then
            begin
              R := FoundAt(F, N);
              R.TypeToks := TypeTokens(H.Child(skTypeRef));
              Exit(True);
            end;
          end;
        end;
    end;
  end;
  R := Forward;
  Result := R.Ok;
end;

{ A declaration of the unit F: its interface, then (unless
  AInterfaceOnly) its implementation; a program's top level. }
function TResolver.InUnit(F: TParsedFile; const AName: string; AInterfaceOnly: Boolean; AArgs: Int;
  out R: TFound): Boolean;
var
  Sec, H: TSyntaxNode;
begin
  R := NotFound();
  H := F.Root.Child(skUnitHeader);
  if H = nil then
    H := F.Root.Child(skProgramHeader);
  { The unit's own name. }
  if H <> nil then
  begin
    Sec := FirstIdent(H);
    if (Sec <> nil) and SameText(HeaderUnitName(H), AName) then
    begin
      R := FoundAt(F, Sec);
      R.IsUnit := True;
      Exit(True);
    end;
  end;
  Sec := F.Root.Child(skInterfaceSection);
  if (Sec <> nil) and InSection(F, Sec, AName, AArgs, R) then
    Exit(True);
  if AInterfaceOnly then
    Exit(False);
  Sec := F.Root.Child(skImplementationSection);
  if (Sec <> nil) and InSection(F, Sec, AName, AArgs, R) then
    Exit(True);
  { A program's declarations sit at the top level. }
  Result := InSection(F, F.Root, AName, AArgs, R);
end;

function TResolver.InUsedUnits(F: TParsedFile; AOffset: Int; const AName: string; AArgs: Int;
  out R: TFound): Boolean;
var
  Units: TList<string>;
  I: Int;
  U: TParsedFile;
begin
  R := NotFound();
  Units := UsedUnits(F, True, AOffset);
  { Last in uses wins. }
  for I := Units.Count - 1 downto 0 do
  begin
    U := FileOfUnit(Units[I]);
    if (U <> nil) and InUnit(U, AName, True, AArgs, R) then
      Exit(True);
  end;
  Result := False;
end;

{ The type ATypeName as seen from AOffset in F. }
function TResolver.TypeNamed(F: TParsedFile; AOffset: Int; const ATypeName: string; out R: TFound): Boolean;
var
  Dot: Int;
  U: TParsedFile;
  N: TSyntaxNode;
begin
  R := NotFound();
  if ATypeName = '' then
    Exit(False);
  Dot := LastDot(ATypeName);
  if Dot >= 0 then
  begin
    U := FileOfUnit(Copy(ATypeName, 0, Dot));
    Result := (U <> nil) and InUnit(U, Copy(ATypeName, Dot + 1, Length(ATypeName) - Dot - 1), True, -1, R) and
      R.IsType;
    Exit;
  end;
  { A type declared in a routine around AOffset. }
  N := F.Root.TokenAt(AOffset);
  while N <> nil do
  begin
    if (N.Kind() in [skRoutineDecl, skAnonMethod]) and (N.Child(skBlock) <> nil) and
      InSection(F, N.Child(skBlock), ATypeName, -1, R) and R.IsType then
      Exit(True);
    N := N.Parent();
  end;
  Result := (InUnit(F, ATypeName, False, -1, R) and R.IsType) or
    (InUsedUnits(F, AOffset, ATypeName, -1, R) and R.IsType);
end;

{ --- types --------------------------------------------------------------- }

{ The type written at AToks[I] (I moves past it): ^T, array [...] of T,
  a name with generic arguments; a name in ABind is that binding.  nil
  when it is not one that has members (a set, a procedure type) or is not
  found. }
function TResolver.ParseTy(AToks: TList<TSyntaxNode>; var I: Int; F: TParsedFile; AOffset: Int;
  ABind: TBindings): TTy;
var
  T: TSyntaxNode;
  Name: string;
  Args: TList<TTy>;
  Depth: Int;
  D: TFound;
begin
  Result := nil;
  if (AToks = nil) or (I >= AToks.Count) or (FDepth > 48) then
    Exit;
  T := AToks[I];
  if T.Kind() = skCaret then
  begin
    I := I + 1;
    Result := TTy.Create();
    Result.Kind := tyPointer;
    Result.Elem := ParseTy(AToks, I, F, AOffset, ABind);
    Exit;
  end;
  if T.Kind() = skKwArray then
  begin
    I := I + 1;
    if (I < AToks.Count) and (AToks[I].Kind() = skLBracket) then
    begin
      Depth := 0;
      while I < AToks.Count do
      begin
        if AToks[I].Kind() = skLBracket then
          Depth := Depth + 1
        else if AToks[I].Kind() = skRBracket then
        begin
          Depth := Depth - 1;
          if Depth = 0 then
            Break;
        end;
        I := I + 1;
      end;
      I := I + 1;
    end;
    if (I < AToks.Count) and (AToks[I].Kind() = skKwOf) then
      I := I + 1;
    Result := TTy.Create();
    Result.Kind := tyArray;
    Result.Elem := ParseTy(AToks, I, F, AOffset, ABind);
    Exit;
  end;
  if T.Kind() <> skIdent then
    Exit;
  Name := T.Text();
  I := I + 1;
  while (I + 1 < AToks.Count) and (AToks[I].Kind() = skDot) and (AToks[I + 1].Kind() = skIdent) do
  begin
    Name := Name + '.' + AToks[I + 1].Text();
    I := I + 2;
  end;
  Args := TList<TTy>.Create();
  if (I < AToks.Count) and (AToks[I].Kind() = skLt) then
  begin
    I := I + 1;
    while I < AToks.Count do
    begin
      Args.Add(ParseTy(AToks, I, F, AOffset, ABind));
      if (I < AToks.Count) and (AToks[I].Kind() = skComma) then
        I := I + 1
      else
      begin
        if (I < AToks.Count) and (AToks[I].Kind() = skGt) then
          I := I + 1;
        Break;
      end;
    end;
  end;
  if (ABind <> nil) and (LastDot(Name) < 0) and ABind.TryGetValue(LowerCase(Name), Result) then
    Exit;
  if TypeNamed(F, AOffset, Name, D) then
    Result := Named(D, Args);
end;

function TResolver.TyOfToks(AToks: TList<TSyntaxNode>; F: TParsedFile; AOffset: Int; ABind: TBindings): TTy;
var
  I: Int;
begin
  I := 0;
  Result := ParseTy(AToks, I, F, AOffset, ABind);
end;

{ The type ADecl declares with AArgs: an alias is followed (TItems =
  TList<TItem>, TArr = array of T), so a type is always its structure. }
function TResolver.Named(const ADecl: TFound; AArgs: TList<TTy>): TTy;
var
  TR: TSyntaxNode;
  Toks: TList<TSyntaxNode>;
  Probe: TTy;
begin
  Result := TTy.Create();
  Result.Kind := tyNamed;
  Result.Decl := ADecl;
  Result.Args := AArgs;
  if Result.Args = nil then
    Result.Args := TList<TTy>.Create();
  TR := ADecl.Node.Child(skTypeRef);
  if (StructOf(ADecl.Node) <> nil) or (TR = nil) then
    Exit;
  Toks := Tokens(TR);
  if (Toks.Count = 0) or not (Toks[0].Kind() in [skIdent, skCaret, skKwArray]) then
    Exit;
  FDepth := FDepth + 1;
  try
    Probe := TyOfToks(Toks, ADecl.F, ADecl.Offset, Bindings(Result));
  finally
    FDepth := FDepth - 1;
  end;
  if Probe <> nil then
    Result := Probe;
end;

{ A generic type's parameters, bound to its arguments. }
function TResolver.Bindings(ATy: TTy): TBindings;
var
  P: TList<string>;
  I: Int;
begin
  Result := nil;
  if (ATy = nil) or (ATy.Kind <> tyNamed) or (ATy.Args.Count = 0) then
    Exit;
  P := TypeParams(ATy.Decl.Node);
  Result := TBindings.Create();
  for I := 0 to P.Count - 1 do
    if (I < ATy.Args.Count) and (ATy.Args[I] <> nil) then
      Result[P[I]] := ATy.Args[I];
end;

{ The ancestor of a class or interface: class(TList<TItem>, IFoo). }
function TResolver.ParentTy(ATy: TTy): TTy;
var
  Struct: TSyntaxNode;
  T: TList<TSyntaxNode>;
  I: Int;
begin
  Result := nil;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  T := OwnTokens(Struct);
  if (T.Count < 3) or (T[1].Kind() <> skLParen) then
    Exit;
  { The ancestor's tokens, nested nodes included. }
  T := Tokens(Struct);
  I := 2;
  Result := ParseTy(T, I, ATy.Decl.F, ATy.Decl.Offset, Bindings(ATy));
end;

{ A member of the type ATy (a pointer's target), or of its ancestors.  A
  call's overload whose parameters fit comes first. }
function TResolver.Member(ATy: TTy; const AName: string; AArgs: Int; out R: TFound): Boolean;
begin
  Result := MemberPass(ATy, AName, AArgs, True, R);
  if not Result and (AArgs >= 0) then
    Result := MemberPass(ATy, AName, AArgs, False, R);
end;

function TResolver.MemberPass(ATy: TTy; const AName: string; AArgs: Int; AStrict: Boolean;
  out R: TFound): Boolean;
var
  Struct, C, N, H: TSyntaxNode;
  Names: TList<TSyntaxNode>;
  Q: string;
  B: TBindings;
  Indexed: Boolean;
  PropTy: TList<TSyntaxNode>;
  Parent: TTy;
begin
  R := NotFound();
  Result := False;
  if (ATy = nil) or (FDepth > 32) then
    Exit;
  if ATy.Kind = tyPointer then
    Exit(MemberPass(ATy.Elem, AName, AArgs, AStrict, R));
  if ATy.Kind <> tyNamed then
    Exit;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  B := Bindings(ATy);
  for C in Struct.Children() do
    case C.Kind() of
      skFieldDecl:
        begin
          Names := DeclaredNames(C);
          for N in Names do
            if SameText(N.Text(), AName) then
            begin
              R := FoundAt(ATy.Decl.F, N);
              R.TypeToks := TypeTokens(C.Child(skTypeRef));
              R.Bind := B;
              Exit(True);
            end;
        end;
      skMethodDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and SameText(N.Text(), AName) and (not AStrict or Fits(H, AArgs)) then
            begin
              R := FoundAt(ATy.Decl.F, N);
              R.TypeToks := TypeTokens(H.Child(skTypeRef));
              R.Bind := B;
              if IsConstructor(H) then
                R.Ty := ATy;
              Exit(True);
            end;
          end;
        end;
      skPropertyDecl:
        begin
          PropTy := PropertyParts(C, N, Indexed);
          if (N <> nil) and SameText(N.Text(), AName) then
          begin
            R := FoundAt(ATy.Decl.F, N);
            R.TypeToks := PropTy;
            R.Bind := B;
            R.Indexed := Indexed;
            Exit(True);
          end;
        end;
      skVarSection, skConstSection, skTypeSection:
        if InSection(ATy.Decl.F, Struct, AName, AArgs, R) then
          Exit(True);
    end;
  Parent := ParentTy(ATy);
  if Parent <> nil then
  begin
    FDepth := FDepth + 1;
    try
      Result := MemberPass(Parent, AName, AArgs, AStrict, R);
    finally
      FDepth := FDepth - 1;
    end;
  end;
end;

{ The default property of ATy or its ancestors: property Items[...]: T
  ...; default; }
function TResolver.DefaultProperty(ATy: TTy; out R: TFound): Boolean;
var
  Struct, C, N: TSyntaxNode;
  Indexed: Boolean;
  PropTy: TList<TSyntaxNode>;
  Parent: TTy;
begin
  R := NotFound();
  Result := False;
  if (ATy = nil) or (ATy.Kind <> tyNamed) or (FDepth > 32) then
    Exit;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  for C in Struct.Children() do
    if (C.Kind() = skPropertyDecl) and IsDefaultProperty(C) then
    begin
      PropTy := PropertyParts(C, N, Indexed);
      if N <> nil then
      begin
        R := FoundAt(ATy.Decl.F, N);
        R.TypeToks := PropTy;
        R.Bind := Bindings(ATy);
        R.Indexed := Indexed;
        Exit(True);
      end;
    end;
  Parent := ParentTy(ATy);
  if Parent <> nil then
  begin
    FDepth := FDepth + 1;
    try
      Result := DefaultProperty(Parent, R);
    finally
      FDepth := FDepth - 1;
    end;
  end;
end;

{ What X[I] is when X is an ATy. }
function TResolver.ElementTy(ATy: TTy): TTy;
var
  R: TFound;
begin
  Result := nil;
  if ATy = nil then
    Exit;
  case ATy.Kind of
    tyArray, tyPointer: Result := ATy.Elem;
  else
    if DefaultProperty(ATy, R) then
      Result := ValueTy(R);
  end;
end;

{ What for X in E gives when E is an ATy: an array's element, the
  enumerator's Current, or the default property's type. }
function TResolver.IteratedTy(ATy: TTy): TTy;
var
  R, Cur: TFound;
  En: TTy;
begin
  Result := nil;
  if ATy = nil then
    Exit;
  if ATy.Kind = tyArray then
    Exit(ATy.Elem);
  if Member(ATy, 'GetEnumerator', 0, R) then
  begin
    En := ValueTy(R);
    if (En <> nil) and Member(En, 'Current', -1, Cur) then
    begin
      Result := ValueTy(Cur);
      if Result <> nil then
        Exit;
    end;
  end;
  Result := ElementTy(ATy);
end;

{ The type of a declaration's value (a type's is itself). }
function TResolver.ValueTy(const R: TFound): TTy;
begin
  Result := nil;
  if not R.Ok or R.IsUnit or (FDepth > 48) then
    Exit;
  if R.Ty <> nil then
    Exit(R.Ty);
  if R.IsType then
    Exit(Named(R, nil));
  FDepth := FDepth + 1;
  try
    if R.TypeToks <> nil then
      Result := TyOfToks(R.TypeToks, R.F, R.Offset, R.Bind)
    else if R.Infer <> nil then
      Result := TypeOfExpr(R.F, R.Infer)
    else if R.ElemOf <> nil then
      Result := IteratedTy(TypeOfExpr(R.F, R.ElemOf));
  finally
    FDepth := FDepth - 1;
  end;
end;

{ The type of an expression, or nil. }
{ The class operator an arithmetic token calls. }
function OperatorName(AKind: TSyntaxKind): string;
begin
  case AKind of
    skPlus: Result := 'Add';
    skMinus: Result := 'Subtract';
    skStar: Result := 'Multiply';
  else
    Result := 'Divide';
  end;
end;

function TResolver.TypeOfExpr(F: TParsedFile; AExpr: TSyntaxNode): TTy;
var
  Callee, Inner, Right, C: TSyntaxNode;
  R, Owner: TFound;
  OwnerTy: TTy;
  Toks: TList<TSyntaxNode>;
  I: Int;
begin
  Result := nil;
  if (AExpr = nil) or (FDepth > 48) then
    Exit;
  FDepth := FDepth + 1;
  try
    case AExpr.Kind() of
      skNameRef, skMemberExpr:
        if OfExpr(F, AExpr, -1, R) then
          Result := ValueTy(R);
      skGenericRef:
        begin
          { TList<TItem> written in an expression. }
          Toks := Tokens(AExpr);
          I := 0;
          Result := ParseTy(Toks, I, F, AExpr.Start(), nil);
        end;
      skCallExpr:
        begin
          Callee := FirstNode(AExpr);
          if Callee = nil then
            Exit;
          if OfExpr(F, Callee, ArgCount(AExpr), R) then
            Result := ValueTy(R)
          else if (Callee.Kind() = skMemberExpr) and IsWord(Callee.TokenOf(skIdent), 'Create') then
          begin
            { TFoo.Create() with the constructor inherited from a class
              whose source is not at hand: a TFoo all the same. }
            Inner := FirstNode(Callee);
            if (Inner <> nil) and OfExpr(F, Inner, -1, Owner) and Owner.IsType then
              Result := TypeOfExpr(F, Inner);
          end;
        end;
      skIndexExpr:
        begin
          Inner := FirstNode(AExpr);
          if Inner = nil then
            Exit;
          { Items[I] of an indexed property is the property's type. }
          if (Inner.Kind() in [skNameRef, skMemberExpr]) and OfExpr(F, Inner, -1, R) and R.Indexed then
            Result := ValueTy(R)
          else
            Result := ElementTy(TypeOfExpr(F, Inner));
        end;
      skDerefExpr:
        begin
          OwnerTy := TypeOfExpr(F, FirstNode(AExpr));
          if (OwnerTy <> nil) and (OwnerTy.Kind = tyPointer) then
            Result := OwnerTy.Elem;
        end;
      skParenExpr:
        Result := TypeOfExpr(F, FirstNode(AExpr));
      skBinaryExpr:
        begin
          Toks := OwnTokens(AExpr);
          Right := nil;
          for C in AExpr.Children() do
            if not C.IsToken() then
              Right := C;
          { X as T }
          if (Toks.Count > 0) and (Toks[0].Kind() = skKwAs) then
          begin
            if (Right <> nil) and OfExpr(F, Right, -1, R) and R.IsType then
              Result := ValueTy(R);
          end
          { A - B on records: the class operator's result. }
          else if (Toks.Count > 0) and (Toks[0].Kind() in [skPlus, skMinus, skStar, skSlash]) then
          begin
            OwnerTy := TypeOfExpr(F, FirstNode(AExpr));
            if (OwnerTy <> nil) and (OwnerTy.Kind = tyNamed) and
              Member(OwnerTy, OperatorName(Toks[0].Kind()), 2, R) then
              Result := ValueTy(R);
          end;
        end;
    end;
  finally
    FDepth := FDepth - 1;
  end;
end;

{ --- names ---------------------------------------------------------------- }

{ The declaration a name refers to at node AAt; AArgs is the number of
  arguments when it is called (-1 when it is not). }
function TResolver.Plain(F: TParsedFile; AAt: TSyntaxNode; const AName: string; AArgs: Int;
  out R: TFound): Boolean;
var
  N, Block, C, D, H, Nm, E: TSyntaxNode;
  Q: string;
  Ty: TList<TSyntaxNode>;
  Names, Toks: TList<TSyntaxNode>;
  Cls: TFound;
  I: Int;
begin
  R := NotFound();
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
        R := FoundAt(F, D);
        R.TypeToks := Ty;
        Exit(True);
      end;
      { Locals and nested routines. }
      Block := N.Child(skBlock);
      if (Block <> nil) and InSection(F, Block, AName, AArgs, R) then
        Exit(True);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        { Result, and the routine itself. }
        if SameText(AName, 'Result') and (H.Child(skTypeRef) <> nil) then
        begin
          R := FoundAt(F, Nm);
          R.TypeToks := TypeTokens(H.Child(skTypeRef));
          Exit(True);
        end;
        if (Nm <> nil) and (Q = '') and SameText(Nm.Text(), AName) then
        begin
          R := FoundAt(F, Nm);
          R.TypeToks := TypeTokens(H.Child(skTypeRef));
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
          if Member(Named(Cls, nil), AName, AArgs, R) then
            Exit(True);
        end;
      end;
    end;
    { A lambda's parameters: (A, B) -> ..., or X -> ... }
    if N.Kind() = skLambda then
    begin
      for C in N.Children() do
      begin
        if C.IsToken() and (C.Kind() = skArrow) then
          Break;
        if C.IsToken() and (C.Kind() = skIdent) and SameText(C.Text(), AName) then
        begin
          R := FoundAt(F, C);
          Exit(True);
        end;
        if (C.Kind() = skNameRef) and (FirstIdent(C) <> nil) and SameText(FirstIdent(C).Text(), AName) then
        begin
          R := FoundAt(F, FirstIdent(C));
          Exit(True);
        end;
      end;
    end;
    { An anonymous function's Result. }
    if (N.Kind() = skAnonMethod) and SameText(AName, 'Result') and (N.Child(skTypeRef) <> nil) then
    begin
      R := FoundAt(F, OwnTokens(N)[0]);
      R.TypeToks := TypeTokens(N.Child(skTypeRef));
      Exit(True);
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
              R := FoundAt(F, D);
              R.TypeToks := TypeTokens(C.Child(skTypeRef));
              if R.TypeToks = nil then
                for E in C.Children() do
                  if not E.IsToken() and (E.Kind() <> skTypeRef) then
                    R.Infer := E;
              Exit(True);
            end;
        end;
    { on E: T do }
    if N.Kind() = skExceptHandler then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 2) and (Toks[2].Kind() = skColon) and SameText(Toks[1].Text(), AName) then
      begin
        R := FoundAt(F, Toks[1]);
        for C in N.Children() do
          if not C.IsToken() then
          begin
            R.TypeToks := Tokens(C);
            Break;
          end;
        Exit(True);
      end;
    end;
    { for var X in E, for var I := A to B. }
    if N.Kind() = skForStatement then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 2) and (Toks[1].Kind() = skKwVar) and SameText(Toks[2].Text(), AName) then
      begin
        R := FoundAt(F, Toks[2]);
        R.TypeToks := TypeTokens(N.Child(skTypeRef));
        if (R.TypeToks = nil) and (Toks.Count > 3) and (Toks[3].Kind() = skKwIn) then
          for I := 0 to N.Children().Count - 1 do
            if not N.Children()[I].IsToken() and (N.Children()[I].Start() > Toks[3].Start()) then
            begin
              R.ElemOf := N.Children()[I];
              Break;
            end;
        Exit(True);
      end;
    end;
    N := N.Parent();
  end;
  if InUnit(F, AName, False, AArgs, R) then
    Exit(True);
  { A used unit's declarations, then a unit's own name. }
  Result := InUsedUnits(F, AAt.Start(), AName, AArgs, R);
  if not Result then
  begin
    if FileOfUnit(AName) <> nil then
      Result := InUnit(FileOfUnit(AName), AName, True, -1, R) and R.IsUnit;
  end;
end;

{ What an expression designates: a name, or a member chain. }
function TResolver.OfExpr(F: TParsedFile; AExpr: TSyntaxNode; AArgs: Int; out R: TFound): Boolean;
var
  Inner, NameTok, C: TSyntaxNode;
  Owner: TFound;
begin
  R := NotFound();
  case AExpr.Kind() of
    skNameRef:
      Exit(Plain(F, AExpr, FirstIdent(AExpr).Text(), AArgs, R));
    skGenericRef:
      Exit((FirstIdent(AExpr) <> nil) and Plain(F, AExpr, FirstIdent(AExpr).Text(), -1, R));
    skCallExpr:
      begin
        Inner := FirstNode(AExpr);
        Exit((Inner <> nil) and OfExpr(F, Inner, ArgCount(AExpr), R));
      end;
    skParenExpr, skIndexExpr, skDerefExpr:
      begin
        Inner := FirstNode(AExpr);
        Exit((Inner <> nil) and OfExpr(F, Inner, -1, R));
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
        if (Inner = nil) or (NameTok = nil) then
          Exit(False);
        { unit.Name }
        if (Inner.Kind() in [skNameRef, skMemberExpr]) and OfExpr(F, Inner, -1, Owner) and Owner.IsUnit then
          Exit(InUnit(Owner.F, NameTok.Text(), True, AArgs, R));
        Exit(Member(TypeOfExpr(F, Inner), NameTok.Text(), AArgs, R));
      end;
  end;
  Result := False;
end;

function FindWith(Rs: TResolver; const APath, AText: string; AOffset: Int): TDeclTarget;
var
  F: TParsedFile;
  Tok, P, Up: TSyntaxNode;
  R: TFound;
  Ok: Boolean;
  Args: Int;
begin
  Result.Found := False;
  Result.Path := '';
  Result.Offset := -1;
  F := Rs.Load(APath, AText);
  Tok := F.Root.TokenAt(AOffset);
  if ((Tok = nil) or (Tok.Kind() <> skIdent)) and (AOffset > 0) then
    Tok := F.Root.TokenAt(AOffset - 1);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit;
  P := Tok.Parent();
  if P = nil then
    Exit;
  if (P.Kind() = skNameRef) or (P.Kind() = skMemberExpr) then
  begin
    { A called name: the overload for its arguments. }
    Args := -1;
    Up := P.Parent();
    if (Up <> nil) and (Up.Kind() = skCallExpr) and (FirstNode(Up) = P) then
      Args := ArgCount(Up);
    Ok := Rs.OfExpr(F, P, Args, R);
  end
  else if (P.Kind() in [skFieldDecl, skVarDecl, skConstDecl, skTypeDecl, skPropertyDecl, skVarStatement]) and
    (DeclaredNames(P).IndexOf(Tok) >= 0) then
  begin
    { The name a declaration declares is that declaration. }
    Result.Found := True;
    Result.Path := F.Path;
    Result.Offset := Tok.Start();
    Exit;
  end
  else
    { A name in a declaration, a type reference, a uses clause. }
    Ok := Rs.Plain(F, Tok, Tok.Text(), -1, R);
  if Ok and R.Ok then
  begin
    Result.Found := True;
    Result.Path := R.F.Path;
    Result.Offset := R.Offset;
  end;
end;

function SuperMethod(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
var
  Rs: TResolver;
  F: TParsedFile;
  N, H, Nm, TD: TSyntaxNode;
  Q, Name: string;
  Cls, R: TFound;
  Parent: TTy;
begin
  Result.Found := False;
  Result.Path := '';
  Result.Offset := -1;
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  N := F.Root.TokenAt(AOffset);
  Q := '';
  Name := '';
  while N <> nil do
  begin
    if N.Kind() = skRoutineDecl then
    begin
      H := N.Child(skRoutineHeader);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        if (Nm <> nil) and (Q <> '') then
        begin
          Name := Nm.Text();
          Break;
        end;
      end;
    end
    else if N.Kind() = skMethodDecl then
    begin
      H := N.Child(skRoutineHeader);
      TD := N.Parent();
      while (TD <> nil) and (TD.Kind() <> skTypeDecl) do
        TD := TD.Parent();
      if (H <> nil) and (TD <> nil) and (FirstIdent(TD) <> nil) then
      begin
        Nm := HeaderName(H, Q);
        Q := FirstIdent(TD).Text();
        if Nm <> nil then
          Name := Nm.Text();
        Break;
      end;
    end;
    N := N.Parent();
  end;
  if (Name = '') or (Q = '') or not Rs.TypeNamed(F, AOffset, Q, Cls) then
    Exit;
  Parent := Rs.ParentTy(Rs.Named(Cls, nil));
  if (Parent <> nil) and Rs.Member(Parent, Name, -1, R) and R.Ok then
  begin
    Result.Found := True;
    Result.Path := R.F.Path;
    Result.Offset := R.Offset;
  end;
end;

function FindDeclaration(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
begin
  Result := FindWith(TResolver.Create(AUnits), APath, AText, AOffset);
end;

{ --- declaration identity ---------------------------------------------------- }

function IdentityIn(ARoot: TSyntaxNode; AOffset: Int; const AUse: string): TDeclIdentity;
var
  Tok, N, H, Nm, Owner: TSyntaxNode;
  Q, UnitName_, Name: string;
  InRoutine: Boolean;
begin
  Result.Kind := '';
  Result.UnitName := '';
  Result.Qualified := '';
  UnitName_ := '';
  H := ARoot.Child(skUnitHeader);
  if H = nil then
    H := ARoot.Child(skProgramHeader);
  if H <> nil then
    UnitName_ := HeaderUnitName(H);
  Tok := ARoot.TokenAt(AOffset);
  if (Tok = nil) or not ((Tok.Kind() = skIdent) or IsKeyword(Tok.Kind())) then
    Exit;
  Name := Tok.Text();
  { Result and Self are a routine's own. }
  if SameText(AUse, 'Result') or SameText(AUse, 'Self') then
  begin
    Result.Kind := 'local';
    Result.Qualified := AUse;
    Exit;
  end;
  Owner := nil;
  N := Tok.Parent();
  while N <> nil do
  begin
    case N.Kind() of
      skParamList, skVarStatement, skForStatement, skAnonMethod, skLambda, skExceptHandler:
        begin
          Result.Kind := 'local';
          Result.Qualified := Name;
          Exit;
        end;
      skFieldDecl, skMethodDecl, skPropertyDecl, skConstDecl, skVarDecl:
        if Owner = nil then
          Owner := N;
      skTypeDecl:
        begin
          if (Owner <> nil) and (StructOf(N) <> nil) then
          begin
            Result.Kind := 'member';
            Result.UnitName := UnitName_;
            Result.Qualified := FirstIdent(N).Text() + '.' + Name;
            Exit;
          end;
          if (FirstIdent(N) <> Tok) and (N.Child(skTypeRef) <> nil) and
             (Tok.Parent() = N.Child(skTypeRef)) then
          begin
            Result.Kind := 'enum';
            Result.UnitName := UnitName_;
            Result.Qualified := FirstIdent(N).Text() + '.' + Name;
            Exit;
          end;
        end;
      skRoutineDecl:
        begin
          H := N.Child(skRoutineHeader);
          Nm := nil;
          if H <> nil then
            Nm := HeaderName(H, Q);
          if Nm = Tok then
          begin
            { A routine's own name: a method's implementation, or a routine
              (local when nested in another). }
            if Q <> '' then
            begin
              if LastDot(Q) >= 0 then
                Q := Copy(Q, LastDot(Q) + 1, Length(Q) - LastDot(Q) - 1);
              Result.Kind := 'member';
              Result.UnitName := UnitName_;
              Result.Qualified := Q + '.' + Name;
              Exit;
            end;
            InRoutine := False;
            H := N.Parent();
            while H <> nil do
            begin
              if H.Kind() = skRoutineDecl then
                InRoutine := True;
              H := H.Parent();
            end;
          end
          else
            InRoutine := True;
          if InRoutine then
          begin
            Result.Kind := 'local';
            Result.Qualified := Name;
          end
          else
          begin
            Result.Kind := 'global';
            Result.UnitName := UnitName_;
            Result.Qualified := Name;
          end;
          Exit;
        end;
    end;
    N := N.Parent();
  end;
  Result.Kind := 'global';
  Result.UnitName := UnitName_;
  Result.Qualified := Name;
end;

function DeclIdentity(const AText: string; AOffset: Int; const AUse: string): TDeclIdentity;
begin
  Result := IdentityIn(TSyntaxNode.Create(Parse(AText), 0, nil), AOffset, AUse);
end;

constructor TDeclFinder.Create(AUnits: TUnitSourceFunc);
begin
  FResolver := TResolver.Create(AUnits);
end;

function TDeclFinder.Find(const APath, AText: string; AOffset: Int): TDeclTarget;
begin
  Result := FindWith(TResolver(FResolver), APath, AText, AOffset);
end;

function TDeclFinder.Identity(const APath, AText: string; AOffset: Int; const AUse: string): TDeclIdentity;
begin
  Result := IdentityIn(TResolver(FResolver).Load(APath, AText).Root, AOffset, AUse);
end;

initialization
  GParsed := TDictionary<string, TParsedText>.Create();
  GParsedLock := TCriticalSection.Create();
end.
