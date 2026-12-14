{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Code generation in a class: Override Methods, Implement Methods,
  Generate (a constructor, a destructor) and Class Completion, as edits.

  A declaration goes into the class's section of its visibility, after the
  section's last field (a field) or member (a method); a section the class
  lacks is made before the first one that comes after it in the order
  private, protected, public, published, else before the class's end.  A
  body goes after the last body of a method of the class, else at the end
  of the implementation section (a unit) or before the main block (a
  program).  Generic classes are not handled yet. }
unit hx.lang.generate;

interface

uses
  Generics.Collections, hx.lang.tree, hx.lang.resolve, hx.lang.edits;

{ The name of the class around AOffset (ClassDeclAt), or ''. }
function ClassNameAt(ARoot: TGreen; AOffset: Int): string;
{ Override AMethods (from OverridableMethods) in the class at AOffset: each
  declared with override, its body calling the inherited method unless it
  is abstract. }
function OverrideMethods(ARoot: TGreen; const AText: string; AOffset: Int; AMethods: TList<TMethodSig>): TList<TSourceEdit>;
{ Implement AMethods (from UnimplementedMethods) in the class at AOffset:
  declared public, with empty bodies. }
function ImplementMethods(ARoot: TGreen; const AText: string; AOffset: Int; AMethods: TList<TMethodSig>): TList<TSourceEdit>;
{ Class Completion for the class at AOffset: bodies for the methods it
  declares without one, the fields and methods its properties read and
  write that it lacks (private; a setter writes the field), and
  declarations (private) for the bodies it has without one.  Empty when
  there is nothing to do. }
function ClassCompletion(ARoot: TGreen; const AText: string; AOffset: Int): TList<TSourceEdit>;
{ A public constructor Create() calling the inherited one; empty when the
  class has a Create. }
function GenerateConstructor(ARoot: TGreen; const AText: string; AOffset: Int): TList<TSourceEdit>;
{ destructor Destroy(); override; empty when the class has a Destroy. }
function GenerateDestructor(ARoot: TGreen; const AText: string; AOffset: Int): TList<TSourceEdit>;

implementation

uses
  SysUtils, hx.lang.syntax;

type
  { What to add: a declaration in the class (Declaration '' for none) and
    a body (Body '' for none). }
  TNewMember = record
    Visibility: string;
    IsField: Boolean;
    Declaration: string;
    Body: string;
  end;

  TInsert = record
    Offset: Int;
    Text: string;
  end;

function NewMember(const AVisibility: string; AIsField: Boolean; const ADeclaration, ABody: string): TNewMember;
begin
  Result.Visibility := AVisibility;
  Result.IsField := AIsField;
  Result.Declaration := ADeclaration;
  Result.Body := ABody;
end;

procedure AddTokens(N: TSyntaxNode; AList: TList<TSyntaxNode>);
var
  C: TSyntaxNode;
begin
  if N.IsToken() then
  begin
    if not IsTrivia(N.Kind()) then
      AList.Add(N);
    Exit;
  end;
  for C in N.Children() do
    AddTokens(C, AList);
end;

{ N's tokens, trivia left out. }
function SolidTokens(N: TSyntaxNode): TList<TSyntaxNode>;
begin
  Result := TList<TSyntaxNode>.Create();
  AddTokens(N, Result);
end;

{ Where N's last token ends (its trailing comments and spaces not). }
function SolidEnd(N: TSyntaxNode): Int;
var
  T: TList<TSyntaxNode>;
begin
  T := SolidTokens(N);
  if T.Count = 0 then
    Result := N.Start()
  else
    Result := T[T.Count - 1].EndOffset();
end;

function LineStart(const AText: string; AOffset: Int): Int;
begin
  Result := AOffset;
  while (Result > 0) and (AText[Result - 1] <> 10) do
    Result := Result - 1;
end;

{ The indentation of the line holding AOffset. }
function IndentAt(const AText: string; AOffset: Int): string;
var
  S, E: Int;
begin
  S := LineStart(AText, AOffset);
  E := S;
  while (E < Length(AText)) and ((AText[E] = 32) or (AText[E] = 9)) do
    E := E + 1;
  Result := Copy(AText, S, E - S);
end;

function SameLine(const AText: string; A, B: Int): Boolean;
var
  I: Int;
begin
  if A > B then
  begin
    I := A;
    A := B;
    B := I;
  end;
  for I := A to B - 1 do
    if AText[I] = 10 then
      Exit(False);
  Result := True;
end;

function SectionRank(const AWord: string): Int;
begin
  if AWord = 'private' then
    Result := 0
  else if AWord = 'protected' then
    Result := 1
  else if AWord = 'public' then
    Result := 2
  else
    Result := 3;
end;

function SectionWordOf(ASection: TSyntaxNode): string;
var
  C: TSyntaxNode;
begin
  Result := '';
  for C in SolidTokens(ASection) do
    if not SameText(C.Text(), 'strict') then
      Result := LowerCase(C.Text());
end;

function ClassDecl(ARoot: TGreen; AOffset: Int): TSyntaxNode;
begin
  Result := ClassDeclAt(TSyntaxNode.Create(ARoot, 0, nil), AOffset);
end;

function ClassNameAt(ARoot: TGreen; AOffset: Int): string;
var
  TD: TSyntaxNode;
begin
  Result := '';
  TD := ClassDecl(ARoot, AOffset);
  if (TD <> nil) and (SolidTokens(TD).Count > 0) then
    Result := SolidTokens(TD)[0].Text();
end;

{ The routines (with bodies) of the class named AClass, in ARoot's
  implementation section or at its top level. }
function BodiesOf(ARoot: TSyntaxNode; const AClass: string): TList<TSyntaxNode>;
var
  Sec, C, H, Nm: TSyntaxNode;
  Q: string;
begin
  Result := TList<TSyntaxNode>.Create();
  Sec := ARoot.Child(skImplementationSection);
  if Sec = nil then
    Sec := ARoot;
  for C in Sec.Children() do
    if C.Kind() = skRoutineDecl then
    begin
      H := C.Child(skRoutineHeader);
      if H = nil then
        Continue;
      Nm := HeaderName(H, Q);
      if (Nm <> nil) and SameText(Q, AClass) then
        Result.Add(C);
    end;
end;

{ Where the class's new bodies go. }
function BodyOffset(ARoot: TSyntaxNode; const AClass: string): Int;
var
  Bodies, Toks: TList<TSyntaxNode>;
  Sec, Main, C: TSyntaxNode;
  I: Int;
begin
  Bodies := BodiesOf(ARoot, AClass);
  if Bodies.Count > 0 then
    Exit(SolidEnd(Bodies[Bodies.Count - 1]));
  Sec := ARoot.Child(skImplementationSection);
  if Sec <> nil then
    Exit(SolidEnd(Sec));
  { A program: before its main block, after what precedes it. }
  Main := nil;
  for C in ARoot.Children() do
    if C.Kind() = skBlock then
      Main := C;
  Toks := SolidTokens(ARoot);
  Result := 0;
  for I := 0 to Toks.Count - 1 do
  begin
    if (Main <> nil) and (Toks[I].Start() >= Main.Start()) then
      Break;
    Result := Toks[I].EndOffset();
  end;
end;

{ The members of the class ATD (its fields, methods, properties), by
  name in lower case. }
function MemberNames(ATD: TSyntaxNode): TList<string>;
var
  C, H, Nm, T: TSyntaxNode;
  Q: string;
  Toks: TList<TSyntaxNode>;
  I: Int;
begin
  Result := TList<string>.Create();
  for C in ATD.Child(skClassType).Children() do
    case C.Kind() of
      skMethodDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            Nm := HeaderName(H, Q);
            if Nm <> nil then
              Result.Add(LowerCase(Nm.Text()));
          end;
        end;
      skFieldDecl, skVarSection:
        begin
          { A, B: Int; names up to the colon. }
          Toks := SolidTokens(C);
          for T in Toks do
          begin
            if T.Kind() = skColon then
              Break;
            if T.Kind() = skIdent then
              Result.Add(LowerCase(T.Text()));
          end;
        end;
      skPropertyDecl:
        begin
          Toks := SolidTokens(C);
          for I := 0 to Toks.Count - 2 do
            if SameText(Toks[I].Text(), 'property') then
              Result.Add(LowerCase(Toks[I + 1].Text()));
        end;
    end;
end;

function Joined(L: TList<string>; const ASep: string): string;
var
  S: string;
begin
  Result := '';
  for S in L do
  begin
    if Result <> '' then
      Result := Result + ASep;
    Result := Result + S;
  end;
end;

{ A parameter without its default value. }
function WithoutDefault(const AParam: string): string;
var
  E: Int;
begin
  E := Pos(' = ', AParam);
  if E >= 0 then
    Result := Copy(AParam, 0, E)
  else
    Result := AParam;
end;

{ A parameter's name: 'const AValue: Int' gives AValue. }
function ParamName(const AParam: string): string;
var
  S: string;
  E: Int;
begin
  S := Trim(WithoutDefault(AParam));
  E := Pos(':', S);
  if E >= 0 then
    S := Trim(Copy(S, 0, E));
  E := Pos(' ', S);
  while E >= 0 do
  begin
    S := Copy(S, E + 1, Length(S) - E - 1);
    E := Pos(' ', S);
  end;
  Result := S;
end;

function Declaration(const ASig: TMethodSig; const ADirectives: string): string;
begin
  Result := ASig.Kind + ' ' + ASig.Name + '(' + Joined(ASig.Params, '; ') + ')';
  if ASig.ResultType <> '' then
    Result := Result + ': ' + ASig.ResultType;
  Result := Result + ';' + ADirectives;
end;

function Body(const ASig: TMethodSig; const AClass, AStatements: string): string;
var
  Params: TList<string>;
  P: string;
begin
  Params := TList<string>.Create();
  for P in ASig.Params do
    Params.Add(WithoutDefault(P));
  Result := ASig.Kind + ' ' + AClass + '.' + ASig.Name + '(' + Joined(Params, '; ') + ')';
  if ASig.ResultType <> '' then
    Result := Result + ': ' + ASig.ResultType;
  Result := Result + ';' + #10 + 'begin' + #10;
  if AStatements <> '' then
    Result := Result + '  ' + AStatements + #10;
  Result := Result + 'end;';
end;

function InheritedCall(const ASig: TMethodSig): string;
var
  Args: TList<string>;
  P: string;
begin
  Args := TList<string>.Create();
  for P in ASig.Params do
    Args.Add(ParamName(P));
  Result := 'inherited ' + ASig.Name + '(' + Joined(Args, ', ') + ');';
  if ASig.ResultType <> '' then
    Result := 'Result := ' + Result;
end;

procedure AddInsert(AInserts: TList<TInsert>; AOffset: Int; const AText: string);
var
  I: Int;
  T: TInsert;
begin
  for I := 0 to AInserts.Count - 1 do
    if AInserts[I].Offset = AOffset then
    begin
      T := AInserts[I];
      T.Text := T.Text + AText;
      AInserts[I] := T;
      Exit;
    end;
  T.Offset := AOffset;
  T.Text := AText;
  AInserts.Add(T);
end;

{ The edits that add AMembers to the class ATD. }
function MemberEdits(ARoot: TSyntaxNode; const AText: string; ATD: TSyntaxNode;
  AMembers: TList<TNewMember>): TList<TSourceEdit>;
var
  Struct, C, Sec, EndTok, Later: TSyntaxNode;
  TypeIndent, MemberIndent, ClassName, Vis, Fields, Methods, Bodies, Text: string;
  Visibilities: TList<string>;
  Inserts: TList<TInsert>;
  M: TNewMember;
  Toks: TList<TSyntaxNode>;
  FieldAt, MemberAt, At, I: Int;
  InSec: Boolean;
begin
  Result := TList<TSourceEdit>.Create();
  Inserts := TList<TInsert>.Create();
  Struct := ATD.Child(skClassType);
  ClassName := SolidTokens(ATD)[0].Text();
  TypeIndent := IndentAt(AText, SolidTokens(ATD)[0].Start());
  MemberIndent := TypeIndent + '  ';
  for C in Struct.Children() do
    if not C.IsToken() and (C.Kind() <> skVisibilitySection) then
    begin
      MemberIndent := IndentAt(AText, SolidTokens(C)[0].Start());
      Break;
    end;
  Toks := SolidTokens(Struct);
  EndTok := nil;
  for C in Struct.Children() do
    if C.IsToken() and (C.Kind() = skKwEnd) then
      EndTok := C;
  if EndTok = nil then
    Exit;
  { Declarations, by visibility, in the order first asked for. }
  Visibilities := TList<string>.Create();
  for M in AMembers do
    if (M.Declaration <> '') and (Visibilities.IndexOf(M.Visibility) < 0) then
      Visibilities.Add(M.Visibility);
  for Vis in Visibilities do
  begin
    Fields := '';
    Methods := '';
    for M in AMembers do
      if (M.Declaration <> '') and (M.Visibility = Vis) then
        if M.IsField then
          Fields := Fields + #10 + MemberIndent + M.Declaration
        else
          Methods := Methods + #10 + MemberIndent + M.Declaration;
    { The section, its last field and last member. }
    Sec := nil;
    InSec := False;
    FieldAt := -1;
    MemberAt := -1;
    for C in Struct.Children() do
    begin
      if C.IsToken() then
        Continue;
      if C.Kind() = skVisibilitySection then
      begin
        if InSec then
          Break;
        if (Sec = nil) and (SectionWordOf(C) = Vis) then
        begin
          Sec := C;
          InSec := True;
          FieldAt := SolidEnd(C);
          MemberAt := SolidEnd(C);
        end;
        Continue;
      end;
      if InSec then
      begin
        if (C.Kind() in [skFieldDecl, skVarSection]) and (MemberAt = FieldAt) then
          FieldAt := SolidEnd(C);
        MemberAt := SolidEnd(C);
      end;
    end;
    if Sec <> nil then
    begin
      AddInsert(Inserts, FieldAt, Fields);
      AddInsert(Inserts, MemberAt, Methods);
      Continue;
    end;
    { A new section: before the first that comes after it, else last. }
    Later := nil;
    for C in Struct.Children() do
      if (C.Kind() = skVisibilitySection) and (SectionRank(SectionWordOf(C)) > SectionRank(Vis)) then
      begin
        Later := C;
        Break;
      end;
    if Later <> nil then
    begin
      Text := TypeIndent + Vis + Fields + Methods + #10;
      AddInsert(Inserts, LineStart(AText, SolidTokens(Later)[0].Start()), Text);
    end
    else
    begin
      At := 0;
      for I := 0 to Toks.Count - 1 do
        if Toks[I].Start() < EndTok.Start() then
          At := Toks[I].EndOffset();
      Text := #10 + TypeIndent + Vis + Fields + Methods;
      if SameLine(AText, At, EndTok.Start()) then
        Text := Text + #10 + TypeIndent;
      AddInsert(Inserts, At, Text);
    end;
  end;
  { Bodies. }
  Bodies := '';
  for M in AMembers do
    if M.Body <> '' then
      Bodies := Bodies + #10 + #10 + M.Body;
  if Bodies <> '' then
    AddInsert(Inserts, BodyOffset(ARoot, ClassName), Bodies);
  for I := 0 to Inserts.Count - 1 do
    if Inserts[I].Text <> '' then
      Result.Add(SourceEdit(Inserts[I].Offset, 0, Inserts[I].Text));
end;

function OverrideMethods(ARoot: TGreen; const AText: string; AOffset: Int; AMethods: TList<TMethodSig>): TList<TSourceEdit>;
var
  Root, TD: TSyntaxNode;
  Members: TList<TNewMember>;
  S: TMethodSig;
  Cls, Stmt: string;
begin
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  TD := ClassDeclAt(Root, AOffset);
  if TD = nil then
    Exit(TList<TSourceEdit>.Create());
  Cls := SolidTokens(TD)[0].Text();
  Members := TList<TNewMember>.Create();
  for S in AMethods do
  begin
    Stmt := '';
    if not S.Abstract then
      Stmt := InheritedCall(S);
    Members.Add(NewMember(S.Visibility, False, Declaration(S, ' override;'), Body(S, Cls, Stmt)));
  end;
  Result := MemberEdits(Root, AText, TD, Members);
end;

function ImplementMethods(ARoot: TGreen; const AText: string; AOffset: Int; AMethods: TList<TMethodSig>): TList<TSourceEdit>;
var
  Root, TD: TSyntaxNode;
  Members: TList<TNewMember>;
  S: TMethodSig;
  Cls: string;
begin
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  TD := ClassDeclAt(Root, AOffset);
  if TD = nil then
    Exit(TList<TSourceEdit>.Create());
  Cls := SolidTokens(TD)[0].Text();
  Members := TList<TNewMember>.Create();
  for S in AMethods do
    Members.Add(NewMember('public', False, Declaration(S, ''), Body(S, Cls, '')));
  Result := MemberEdits(Root, AText, TD, Members);
end;

{ A field's name by convention: F then a capital. }
function IsFieldName(const AName: string): Boolean;
begin
  Result := (Length(AName) > 1) and (AName[0] = Ord('F')) and (AName[1] >= Ord('A')) and (AName[1] <= Ord('Z'));
end;

{ Has AMethod a body of its own: in the class, or among ABodies? }
function HasBody(AMethod: TSyntaxNode; ABodies: TList<TSyntaxNode>): Boolean;
var
  H, BH, Nm, BNm: TSyntaxNode;
  Q: string;
  Lo, Hi, BLo, BHi: Int;
  B: TSyntaxNode;
begin
  if AMethod.Child(skBlock) <> nil then
    Exit(True);
  H := AMethod.Child(skRoutineHeader);
  Nm := HeaderName(H, Q);
  Arity(H, Lo, Hi);
  for B in ABodies do
  begin
    BH := B.Child(skRoutineHeader);
    BNm := HeaderName(BH, Q);
    Arity(BH, BLo, BHi);
    if (BNm <> nil) and SameText(BNm.Text(), Nm.Text()) and (BHi = Hi) then
      Exit(True);
  end;
  Result := False;
end;

{ A method's own directives say it has no body here. }
function NeedsNoBody(AMethod: TSyntaxNode): Boolean;
var
  C: TSyntaxNode;
begin
  for C in AMethod.Children() do
    if C.IsToken() and ((C.Kind() = skKwExternal) or ((C.Kind() = skIdent) and SameText(C.Text(), 'abstract'))) then
      Exit(True);
  Result := False;
end;

function ClassCompletion(ARoot: TGreen; const AText: string; AOffset: Int): TList<TSourceEdit>;
var
  Root, TD, C, H, Nm: TSyntaxNode;
  Cls, Q, Prop, Ty, ReadName, WriteName, Target, Stmt: string;
  Bodies, Toks: TList<TSyntaxNode>;
  Names: TList<string>;
  Members, Later: TList<TNewMember>;
  S: TMethodSig;
  I, TyStart, TyEnd: Int;
  Indexed: Boolean;
begin
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  TD := ClassDeclAt(Root, AOffset);
  if TD = nil then
    Exit(TList<TSourceEdit>.Create());
  Cls := SolidTokens(TD)[0].Text();
  Bodies := BodiesOf(Root, Cls);
  Names := MemberNames(TD);
  Members := TList<TNewMember>.Create();
  { Bodies for the methods declared without one. }
  for C in TD.Child(skClassType).Children() do
    if (C.Kind() = skMethodDecl) and not NeedsNoBody(C) and not HasBody(C, Bodies) then
      Members.Add(NewMember('', False, '', Body(MethodSigOf(C, Cls, ''), Cls, '')));
  { What the properties read and write. }
  Later := TList<TNewMember>.Create();
  for C in TD.Child(skClassType).Children() do
  begin
    if C.Kind() <> skPropertyDecl then
      Continue;
    Toks := SolidTokens(C);
    Prop := '';
    Ty := '';
    ReadName := '';
    WriteName := '';
    Indexed := False;
    TyStart := -1;
    TyEnd := -1;
    for I := 0 to Toks.Count - 1 do
    begin
      if SameText(Toks[I].Text(), 'property') and (I + 1 < Toks.Count) then
        Prop := Toks[I + 1].Text()
      else if Toks[I].Kind() = skLBracket then
        Indexed := True
      else if (Toks[I].Kind() = skColon) and (TyStart < 0) and not Indexed then
        TyStart := I + 1
      else if (Toks[I].Kind() = skIdent) and SameText(Toks[I].Text(), 'read') and (I + 1 < Toks.Count) then
      begin
        if TyEnd < 0 then
          TyEnd := I;
        ReadName := Toks[I + 1].Text();
      end
      else if (Toks[I].Kind() = skIdent) and SameText(Toks[I].Text(), 'write') and (I + 1 < Toks.Count) then
      begin
        if TyEnd < 0 then
          TyEnd := I;
        WriteName := Toks[I + 1].Text();
      end;
    end;
    if Indexed or (Prop = '') or (TyStart < 0) or (TyEnd <= TyStart) then
      Continue;
    Ty := Copy(AText, Toks[TyStart].Start(), Toks[TyEnd - 1].EndOffset() - Toks[TyStart].Start());
    if (ReadName <> '') and (Names.IndexOf(LowerCase(ReadName)) < 0) then
    begin
      Names.Add(LowerCase(ReadName));
      if IsFieldName(ReadName) then
        Members.Add(NewMember('private', True, ReadName + ': ' + Ty + ';', ''))
      else
      begin
        Stmt := '';
        if Names.IndexOf(LowerCase('F' + Prop)) >= 0 then
          Stmt := 'Result := F' + Prop + ';';
        S.Kind := 'function';
        S.Name := ReadName;
        S.Params := TList<string>.Create();
        S.ResultType := Ty;
        Later.Add(NewMember('private', False, Declaration(S, ''), Body(S, Cls, Stmt)));
      end;
    end;
    if (WriteName <> '') and (Names.IndexOf(LowerCase(WriteName)) < 0) then
    begin
      Names.Add(LowerCase(WriteName));
      if IsFieldName(WriteName) then
        Members.Add(NewMember('private', True, WriteName + ': ' + Ty + ';', ''))
      else
      begin
        Target := '';
        if IsFieldName(ReadName) then
          Target := ReadName
        else if Names.IndexOf(LowerCase('F' + Prop)) >= 0 then
          Target := 'F' + Prop;
        Stmt := '';
        if Target <> '' then
          Stmt := Target + ' := AValue;';
        S.Kind := 'procedure';
        S.Name := WriteName;
        S.Params := TList<string>.Create();
        S.Params.Add('const AValue: ' + Ty);
        S.ResultType := '';
        Later.Add(NewMember('private', False, Declaration(S, ''), Body(S, Cls, Stmt)));
      end;
    end;
  end;
  for I := 0 to Later.Count - 1 do
    Members.Add(Later[I]);
  { Declarations for the bodies the class does not declare. }
  for C in Bodies do
  begin
    H := C.Child(skRoutineHeader);
    Nm := HeaderName(H, Q);
    if (Nm = nil) or (Names.IndexOf(LowerCase(Nm.Text())) >= 0) then
      Continue;
    Names.Add(LowerCase(Nm.Text()));
    Members.Add(NewMember('private', False, Declaration(MethodSigOf(C, Cls, 'private'), ''), ''));
  end;
  if Members.Count = 0 then
    Exit(TList<TSourceEdit>.Create());
  Result := MemberEdits(Root, AText, TD, Members);
end;

function Generate(ARoot: TGreen; const AText: string; AOffset: Int; const AName, AKind,
  ADirectives: string): TList<TSourceEdit>;
var
  Root, TD: TSyntaxNode;
  Members: TList<TNewMember>;
  S: TMethodSig;
  Cls: string;
begin
  Result := TList<TSourceEdit>.Create();
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  TD := ClassDeclAt(Root, AOffset);
  if (TD = nil) or (MemberNames(TD).IndexOf(LowerCase(AName)) >= 0) then
    Exit;
  Cls := SolidTokens(TD)[0].Text();
  S.Kind := AKind;
  S.Name := AName;
  S.Params := TList<string>.Create();
  S.ResultType := '';
  S.Abstract := False;
  Members := TList<TNewMember>.Create();
  Members.Add(NewMember('public', False, Declaration(S, ADirectives), Body(S, Cls, InheritedCall(S))));
  Result := MemberEdits(Root, AText, TD, Members);
end;

function GenerateConstructor(ARoot: TGreen; const AText: string; AOffset: Int): TList<TSourceEdit>;
begin
  Result := Generate(ARoot, AText, AOffset, 'Create', 'constructor', '');
end;

function GenerateDestructor(ARoot: TGreen; const AText: string; AOffset: Int): TList<TSourceEdit>;
begin
  Result := Generate(ARoot, AText, AOffset, 'Destroy', 'destructor', ' override;');
end;

end.
