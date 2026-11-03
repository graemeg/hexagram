{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The tolerant parser (docs/plan.adoc, "Language engine"): recursive
  descent over the lexer's tokens into a lossless green tree.  Every input
  gives a tree whose text is the input; what does not fit the grammar
  becomes skError nodes, and parsing resynchronises at section keywords,
  routine headers, `begin` and `end`.

  This first grammar covers a file's structure: unit and program headers,
  uses clauses, sections, type, const and var declarations, classes,
  records and interfaces with their members, routine headers and
  directives, and routine bodies as matched `begin` ... `end` blocks.
  Statements and expressions inside bodies are kept as tokens for now. }

unit hx.lang.parser;

interface

uses
  Generics.Collections, hx.lang.syntax, hx.lang.tree;

function Parse(const ASource: string): TGreen; overload;
{ With these conditional symbols defined (upper case). }
function Parse(const ASource: string; ADefines: TList<string>): TGreen; overload;

implementation

uses
  SysUtils, hx.lang.lexer, hx.lang.conditionals;

type
  TParser = class
  private
    FSrc: string;
    FTokens: TList<TLexToken>;
    FPos: Int;
    B: TTreeBuilder;
    function SigIndex(AFrom: Int): Int;
    function Cur(): TSyntaxKind;
    function Peek(N: Int): TSyntaxKind;
    function CurText(): string;
    function PeekText(N: Int): string;
    function IsWord(const AWord: string): Boolean;
    function AtEnd(): Boolean;
    procedure Trivia();
    procedure Bump();
    procedure Start(AKind: TSyntaxKind);
    procedure Finish();
    function Eat(AKind: TSyntaxKind): Boolean;
    procedure Expect(AKind: TSyntaxKind);
    procedure Missing();
    procedure ErrorToken();
    function AtRoutine(): Boolean;
    function AtVisibility(): Boolean;
    function AtDirective(): Boolean;
    function SkipAttributes(): Int;
    procedure QualifiedName();
    procedure UsesClause();
    procedure Attribute();
    procedure Declarations(AImpl: Boolean);
    function AtDeclarationEnd(): Boolean;
    procedure TypeSection();
    procedure TypeDecl();
    procedure TypeExpr();
    procedure StructType(AKind: TSyntaxKind);
    procedure Members();
    procedure FieldDecl();
    procedure PropertyDecl();
    procedure ConstSection();
    procedure VarSection();
    procedure TypeRef();
    procedure RoutineDecl(AImpl, AMember: Boolean);
    procedure RoutineHeader();
    function Directives(): Boolean;
    procedure Block();
    procedure CompoundStatement();
    procedure StatementsUntilSection();
  public
    constructor Create(const ASource: string; ADefines: TList<string>);
    function Run(): TGreen;
  end;

constructor TParser.Create(const ASource: string; ADefines: TList<string>);
begin
  FSrc := ASource;
  FTokens := Lex(ASource);
  ApplyConditionals(FTokens, ASource, ADefines);
  FPos := 0;
  B := TTreeBuilder.Create();
end;

{ The index of the first non-trivia token at or after AFrom (the token
  count when there is none). }
function TParser.SigIndex(AFrom: Int): Int;
begin
  Result := AFrom;
  while (Result < FTokens.Count) and IsTrivia(FTokens[Result].Kind) do
    Result := Result + 1;
end;

function TParser.Peek(N: Int): TSyntaxKind;
var
  I: Int;
begin
  I := SigIndex(FPos);
  while (N > 0) and (I < FTokens.Count) do
  begin
    I := SigIndex(I + 1);
    N := N - 1;
  end;
  if I >= FTokens.Count then
    Result := skEOF
  else
    Result := FTokens[I].Kind;
end;

function TParser.Cur(): TSyntaxKind;
begin
  Result := Peek(0);
end;

function TParser.PeekText(N: Int): string;
var
  I: Int;
begin
  I := SigIndex(FPos);
  while (N > 0) and (I < FTokens.Count) do
  begin
    I := SigIndex(I + 1);
    N := N - 1;
  end;
  if I >= FTokens.Count then
    Result := ''
  else
    Result := Copy(FSrc, FTokens[I].Start, FTokens[I].Len);
end;

function TParser.CurText(): string;
begin
  Result := PeekText(0);
end;

function TParser.IsWord(const AWord: string): Boolean;
begin
  Result := (Cur() = skIdent) and SameText(CurText(), AWord);
end;

function TParser.AtEnd(): Boolean;
begin
  Result := Cur() = skEOF;
end;

procedure TParser.Trivia();
begin
  while (FPos < FTokens.Count) and IsTrivia(FTokens[FPos].Kind) do
  begin
    B.Token(FTokens[FPos].Kind, Copy(FSrc, FTokens[FPos].Start, FTokens[FPos].Len));
    FPos := FPos + 1;
  end;
end;

procedure TParser.Bump();
begin
  Trivia();
  if FPos < FTokens.Count then
  begin
    B.Token(FTokens[FPos].Kind, Copy(FSrc, FTokens[FPos].Start, FTokens[FPos].Len));
    FPos := FPos + 1;
  end;
end;

procedure TParser.Start(AKind: TSyntaxKind);
begin
  Trivia();
  B.StartNode(AKind);
end;

procedure TParser.Finish();
begin
  B.FinishNode();
end;

function TParser.Eat(AKind: TSyntaxKind): Boolean;
begin
  Result := Cur() = AKind;
  if Result then
    Bump();
end;

{ An empty error node marks a missing token. }
procedure TParser.Missing();
begin
  B.StartNode(skError);
  B.FinishNode();
end;

procedure TParser.Expect(AKind: TSyntaxKind);
begin
  if not Eat(AKind) then
    Missing();
end;

{ One unexpected token, joined to an error node just before it. }
procedure TParser.ErrorToken();
begin
  Start(skError);
  Bump();
  Finish();
end;

function TParser.AtRoutine(): Boolean;
var
  K: TSyntaxKind;
begin
  K := Cur();
  if (K = skKwProcedure) or (K = skKwFunction) or (K = skKwConstructor) or (K = skKwDestructor) then
    Exit(True);
  if IsWord('operator') then
    Exit(True);
  { class procedure, static function, class operator ... }
  if (K = skKwClass) or IsWord('static') then
  begin
    K := Peek(1);
    Exit((K = skKwProcedure) or (K = skKwFunction) or (K = skKwConstructor) or (K = skKwDestructor) or
      ((K = skIdent) and SameText(PeekText(1), 'operator')));
  end;
  Result := False;
end;

function TParser.AtVisibility(): Boolean;
begin
  Result := IsWord('private') or IsWord('protected') or IsWord('public') or IsWord('published') or
    (IsWord('strict') and ((Peek(1) = skIdent) and (SameText(PeekText(1), 'private') or
    SameText(PeekText(1), 'protected'))));
end;

const
  DirectiveWords: array[0..26] of string = (
    'overload', 'abstract', 'reintroduce', 'static', 'inline', 'cdecl', 'stdcall', 'register',
    'pascal', 'safecall', 'external', 'forward', 'varargs', 'assembler', 'nostackframe',
    'deprecated', 'platform', 'experimental', 'dynamic', 'message', 'final', 'export',
    'noreturn', 'unimplemented', 'local', 'public', 'sealed');

{ A routine directive after a header's ';'. }
function TParser.AtDirective(): Boolean;
var
  I: Int;
begin
  if (Cur() = skKwVirtual) or (Cur() = skKwOverride) then
    Exit(True);
  if Cur() <> skIdent then
    Exit(False);
  for I := 0 to Length(DirectiveWords) - 1 do
    if SameText(CurText(), DirectiveWords[I]) then
    begin
      { 'public' and 'static' also start members: only a directive when
        a ';' or a name follows on the same declaration. }
      if SameText(CurText(), 'static') and (Peek(1) <> skSemi) then
        Exit(False);
      if SameText(CurText(), 'public') and not ((Peek(1) = skIdent) and SameText(PeekText(1), 'name')) then
        Exit(False);
      Exit(True);
    end;
  Result := False;
end;

{ The number of significant tokens taken by attributes ([...] ...) here. }
function TParser.SkipAttributes(): Int;
var
  N, Depth: Int;
  K: TSyntaxKind;
begin
  N := 0;
  while Peek(N) = skLBracket do
  begin
    Depth := 0;
    repeat
      K := Peek(N);
      if K = skLBracket then Depth := Depth + 1
      else if K = skRBracket then Depth := Depth - 1;
      N := N + 1;
    until (Depth = 0) or (K = skEOF);
  end;
  Result := N;
end;

procedure TParser.Attribute();
var
  Depth: Int;
begin
  Start(skAttribute);
  Depth := 0;
  repeat
    if Cur() = skLBracket then Depth := Depth + 1
    else if Cur() = skRBracket then Depth := Depth - 1;
    Bump();
  until (Depth = 0) or AtEnd();
  Finish();
end;

procedure TParser.QualifiedName();
begin
  Expect(skIdent);
  while (Cur() = skDot) and ((Peek(1) = skIdent) or IsKeyword(Peek(1))) do
  begin
    Bump();
    Bump();
  end;
end;

procedure TParser.UsesClause();
begin
  Start(skUsesClause);
  Bump();
  while not AtEnd() and (Cur() <> skSemi) and not AtRoutine() and (Cur() <> skKwType) and
    (Cur() <> skKwImplementation) and (Cur() <> skKwBegin) do
    Bump();
  Expect(skSemi);
  Finish();
end;

function TParser.AtDeclarationEnd(): Boolean;
var
  K: TSyntaxKind;
begin
  K := Cur();
  Result := (K = skEOF) or (K = skKwImplementation) or (K = skKwInitialization) or
    (K = skKwFinalization) or (K = skKwBegin) or (K = skKwEnd) or (K = skKwAsm);
end;

procedure TParser.Declarations(AImpl: Boolean);
begin
  while not AtDeclarationEnd() do
  begin
    if Cur() = skKwType then
      TypeSection()
    else if Cur() = skKwConst then
      ConstSection()
    else if (Cur() = skKwVar) or (Cur() = skKwThreadVar) then
      VarSection()
    else if AtRoutine() then
      RoutineDecl(AImpl, False)
    else if (Cur() = skLBracket) and (SkipAttributes() > 0) then
      Attribute()
    else if Cur() = skKwUses then
      UsesClause()
    else
      ErrorToken();
  end;
end;

procedure TParser.TypeSection();
begin
  Start(skTypeSection);
  Bump();
  while not AtEnd() do
  begin
    { A declaration: a name, then '=' or a generic parameter list. }
    if not ((Peek(SkipAttributes()) = skIdent) and ((Peek(SkipAttributes() + 1) = skEq) or
      (Peek(SkipAttributes() + 1) = skLt))) then
      Break;
    if AtVisibility() then
      Break;
    TypeDecl();
  end;
  Finish();
end;

procedure TParser.TypeDecl();
var
  Depth: Int;
begin
  Start(skTypeDecl);
  while Cur() = skLBracket do
    Attribute();
  Bump();
  if Cur() = skLt then
  begin
    Depth := 0;
    repeat
      if Cur() = skLt then Depth := Depth + 1
      else if Cur() = skGt then Depth := Depth - 1;
      Bump();
    until (Depth = 0) or AtEnd() or (Cur() = skSemi);
  end;
  Expect(skEq);
  if Cur() = skKwType then
    Bump();
  TypeExpr();
  while AtDirective() do
    Bump();
  Expect(skSemi);
  Finish();
end;

procedure TParser.TypeExpr();
begin
  if Cur() = skKwPacked then
    Bump();
  if (Cur() = skKwClass) and (Peek(1) = skSemi) then
    Bump()
  else if (Cur() = skKwClass) and (Peek(1) <> skKwOf) then
    StructType(skClassType)
  else if Cur() = skKwRecord then
    StructType(skRecordType)
  else if Cur() = skKwInterface then
    StructType(skInterfaceType)
  else
    TypeRef();
end;

procedure TParser.StructType(AKind: TSyntaxKind);
var
  Depth: Int;
begin
  Start(AKind);
  Bump();
  if Cur() = skLParen then
  begin
    Depth := 0;
    repeat
      if Cur() = skLParen then Depth := Depth + 1
      else if Cur() = skRParen then Depth := Depth - 1;
      Bump();
    until (Depth = 0) or AtEnd();
  end;
  while IsWord('sealed') or IsWord('abstract') do
    Bump();
  { class(TBase); with no body }
  if Cur() <> skSemi then
  begin
    Members();
    Expect(skKwEnd);
  end;
  Finish();
end;

procedure TParser.Members();
var
  After: Int;
begin
  while not AtEnd() and (Cur() <> skKwEnd) do
  begin
    if (Cur() = skKwImplementation) or (Cur() = skKwInitialization) or (Cur() = skKwFinalization) or
      (Cur() = skKwBegin) then
      Exit;
    After := SkipAttributes();
    if AtVisibility() then
    begin
      Start(skVisibilitySection);
      if IsWord('strict') then
        Bump();
      Bump();
      Finish();
    end
    else if Cur() = skKwType then
      TypeSection()
    else if Cur() = skKwConst then
      ConstSection()
    else if (Cur() = skKwVar) or ((Cur() = skKwClass) and (Peek(1) = skKwVar)) then
      VarSection()
    else if (Peek(After) = skIdent) and SameText(PeekText(After), 'property') then
      PropertyDecl()
    else if (Cur() = skKwClass) and (Peek(1) = skIdent) and SameText(PeekText(1), 'property') then
      PropertyDecl()
    else if (After > 0) and (Peek(After) in [skKwProcedure, skKwFunction, skKwConstructor, skKwDestructor, skKwClass]) then
      RoutineDecl(False, True)
    else if AtRoutine() then
      RoutineDecl(False, True)
    else if (Peek(After) = skIdent) and ((Peek(After + 1) = skColon) or (Peek(After + 1) = skComma)) then
      FieldDecl()
    else if Cur() = skKwCase then
    begin
      { A record's variant part runs to the record's end. }
      Start(skFieldDecl);
      while not AtEnd() and (Cur() <> skKwEnd) do
        Bump();
      Finish();
    end
    else
      ErrorToken();
  end;
end;

procedure TParser.FieldDecl();
begin
  Start(skFieldDecl);
  while Cur() = skLBracket do
    Attribute();
  Bump();
  while Cur() = skComma do
  begin
    Bump();
    Expect(skIdent);
  end;
  Expect(skColon);
  TypeRef();
  Expect(skSemi);
  Finish();
end;

procedure TParser.PropertyDecl();
var
  Depth: Int;
begin
  Start(skPropertyDecl);
  while Cur() = skLBracket do
    Attribute();
  if Cur() = skKwClass then
    Bump();
  Bump();
  Depth := 0;
  while not AtEnd() and not ((Depth = 0) and (Cur() = skSemi)) and (Cur() <> skKwEnd) do
  begin
    if (Cur() = skLParen) or (Cur() = skLBracket) then Depth := Depth + 1
    else if (Cur() = skRParen) or (Cur() = skRBracket) then Depth := Depth - 1;
    Bump();
  end;
  Expect(skSemi);
  if IsWord('default') and (Peek(1) = skSemi) then
  begin
    Bump();
    Bump();
  end;
  Finish();
end;

procedure TParser.ConstSection();
var
  Depth: Int;
begin
  Start(skConstSection);
  Bump();
  while (Peek(SkipAttributes()) = skIdent) and
    ((Peek(SkipAttributes() + 1) = skEq) or (Peek(SkipAttributes() + 1) = skColon)) and not AtVisibility() do
  begin
    Start(skConstDecl);
    while Cur() = skLBracket do
      Attribute();
    Bump();
    Depth := 0;
    while not AtEnd() and not ((Depth = 0) and (Cur() = skSemi)) do
    begin
      if (Cur() = skLParen) or (Cur() = skLBracket) then Depth := Depth + 1
      else if (Cur() = skRParen) or (Cur() = skRBracket) then Depth := Depth - 1;
      Bump();
    end;
    Expect(skSemi);
    Finish();
  end;
  Finish();
end;

procedure TParser.VarSection();
begin
  Start(skVarSection);
  if Cur() = skKwClass then
    Bump();
  Bump();
  while (Peek(SkipAttributes()) = skIdent) and
    ((Peek(SkipAttributes() + 1) = skColon) or (Peek(SkipAttributes() + 1) = skComma)) and not AtVisibility() do
  begin
    Start(skVarDecl);
    while Cur() = skLBracket do
      Attribute();
    Bump();
    while Cur() = skComma do
    begin
      Bump();
      Expect(skIdent);
    end;
    Expect(skColon);
    TypeRef();
    Expect(skSemi);
    Finish();
  end;
  Finish();
end;

{ A type (or a type and an initialiser) up to the ';' that ends it,
  through brackets and nested record ... end. }
procedure TParser.TypeRef();
var
  Depth, Ends: Int;
  K: TSyntaxKind;
begin
  Start(skTypeRef);
  Depth := 0;
  Ends := 0;
  while not AtEnd() do
  begin
    K := Cur();
    if (Depth = 0) and (Ends = 0) and ((K = skSemi) or (K = skKwEnd) or (K = skKwBegin) or
      (K = skKwImplementation)) then
      Break;
    if (K = skLParen) or (K = skLBracket) then Depth := Depth + 1
    else if ((K = skRParen) or (K = skRBracket)) and (Depth > 0) then Depth := Depth - 1
    else if (K = skRParen) or (K = skRBracket) then Break
    else if K = skKwRecord then Ends := Ends + 1
    else if (K = skKwEnd) and (Ends > 0) then Ends := Ends - 1;
    Bump();
  end;
  Finish();
end;

procedure TParser.RoutineHeader();
var
  Depth: Int;
begin
  Start(skRoutineHeader);
  if (Cur() = skKwClass) or IsWord('static') then
    Bump();
  Bump();
  { Name, qualified for a method's implementation, with generic
    parameters on any part. }
  if (Cur() = skIdent) or IsKeyword(Cur()) and (Cur() <> skKwBegin) then
  begin
    Bump();
    while True do
    begin
      if Cur() = skLt then
      begin
        Depth := 0;
        repeat
          if Cur() = skLt then Depth := Depth + 1
          else if Cur() = skGt then Depth := Depth - 1;
          Bump();
        until (Depth = 0) or AtEnd() or (Cur() = skSemi);
      end;
      if (Cur() = skDot) and (Peek(1) <> skEOF) then
      begin
        Bump();
        Bump();
      end
      else
        Break;
    end;
  end;
  if Cur() = skLParen then
  begin
    Start(skParamList);
    Depth := 0;
    repeat
      if Cur() = skLParen then Depth := Depth + 1
      else if Cur() = skRParen then Depth := Depth - 1;
      Bump();
    until (Depth = 0) or AtEnd();
    Finish();
  end;
  if Cur() = skColon then
  begin
    Bump();
    TypeRef();
  end;
  Expect(skSemi);
  Finish();
end;

{ Directives after a header; True when they say there is no body here
  (forward, external). }
function TParser.Directives(): Boolean;
begin
  Result := False;
  while AtDirective() do
  begin
    if IsWord('forward') or IsWord('external') then
      Result := True;
    while not AtEnd() and (Cur() <> skSemi) and not AtRoutine() and not AtDeclarationEnd() do
      Bump();
    Expect(skSemi);
  end;
end;

procedure TParser.RoutineDecl(AImpl, AMember: Boolean);
var
  NoBody: Boolean;
begin
  if AMember then
    Start(skMethodDecl)
  else
    Start(skRoutineDecl);
  while Cur() = skLBracket do
    Attribute();
  RoutineHeader();
  NoBody := Directives();
  if AImpl and not NoBody then
  begin
    Block();
    Expect(skSemi);
  end;
  Finish();
end;

procedure TParser.Block();
begin
  Start(skBlock);
  while not AtEnd() and (Cur() <> skKwBegin) and (Cur() <> skKwAsm) do
  begin
    if Cur() = skKwType then
      TypeSection()
    else if Cur() = skKwConst then
      ConstSection()
    else if Cur() = skKwVar then
      VarSection()
    else if AtRoutine() then
      RoutineDecl(True, False)
    else if (Cur() = skKwImplementation) or (Cur() = skKwEnd) or (Cur() = skKwInitialization) then
      Break
    else
      ErrorToken();
  end;
  if (Cur() = skKwBegin) or (Cur() = skKwAsm) then
    CompoundStatement()
  else
    Missing();
  Finish();
end;

{ begin ... end, through nested blocks that also close with end. }
procedure TParser.CompoundStatement();
var
  Depth: Int;
  K: TSyntaxKind;
begin
  Start(skCompoundStatement);
  Depth := 0;
  repeat
    K := Cur();
    if (K = skKwBegin) or (K = skKwTry) or (K = skKwCase) or (K = skKwAsm) or (K = skKwRecord) then
      Depth := Depth + 1
    else if K = skKwEnd then
      Depth := Depth - 1;
    Bump();
  until (Depth = 0) or AtEnd();
  Finish();
end;

{ Statements of an initialization or finalization part, up to the next
  part or the unit's closing end. }
procedure TParser.StatementsUntilSection();
var
  Depth: Int;
  K: TSyntaxKind;
begin
  Depth := 0;
  while not AtEnd() do
  begin
    K := Cur();
    if (Depth = 0) and ((K = skKwFinalization) or ((K = skKwEnd) and (Peek(1) = skDot))) then
      Break;
    if (K = skKwBegin) or (K = skKwTry) or (K = skKwCase) or (K = skKwAsm) then
      Depth := Depth + 1
    else if (K = skKwEnd) and (Depth > 0) then
      Depth := Depth - 1;
    Bump();
  end;
end;

function TParser.Run(): TGreen;
begin
  B.StartNode(skSourceFile);
  if Cur() = skKwUnit then
  begin
    Start(skUnitHeader);
    Bump();
    QualifiedName();
    Expect(skSemi);
    Finish();
    if Cur() = skKwInterface then
    begin
      Start(skInterfaceSection);
      Bump();
      Declarations(False);
      Finish();
    end;
    if Cur() = skKwImplementation then
    begin
      Start(skImplementationSection);
      Bump();
      Declarations(True);
      Finish();
    end;
    if Cur() = skKwInitialization then
    begin
      Start(skInitializationSection);
      Bump();
      StatementsUntilSection();
      Finish();
    end;
    if Cur() = skKwFinalization then
    begin
      Start(skFinalizationSection);
      Bump();
      StatementsUntilSection();
      Finish();
    end;
    if Cur() = skKwBegin then
    begin
      Start(skInitializationSection);
      Bump();
      StatementsUntilSection();
      Finish();
    end;
    Expect(skKwEnd);
    Expect(skDot);
  end
  else
  begin
    if (Cur() = skKwProgram) or IsWord('library') then
    begin
      Start(skProgramHeader);
      Bump();
      QualifiedName();
      if Cur() = skLParen then
        while not AtEnd() and (Cur() <> skSemi) do
          Bump();
      Expect(skSemi);
      Finish();
    end;
    Declarations(True);
    Start(skBlock);
    if (Cur() = skKwBegin) or (Cur() = skKwAsm) then
      CompoundStatement()
    else
      Missing();
    Finish();
    Expect(skDot);
  end;
  { Text after the final end. is ignored by the compiler; anything else
    left over is an error. }
  if not AtEnd() then
  begin
    Start(skError);
    while not AtEnd() do
      Bump();
    Finish();
  end;
  Trivia();
  B.FinishNode();
  Result := B.Finish();
end;

function Parse(const ASource: string): TGreen;
begin
  Result := TParser.Create(ASource, DefaultDefines()).Run();
end;

function Parse(const ASource: string; ADefines: TList<string>): TGreen;
begin
  Result := TParser.Create(ASource, ADefines).Run();
end;

end.
