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
{ ASource as one node of AKind, for an incremental re-parse:
  skCompoundStatement (begin ... end), skRoutineDecl (AImpl: in an
  implementation, with its body) or skTypeDecl.  True, with the node in
  ANode, only when ASource is exactly that: it starts as the parser
  starts that node (begin; a routine keyword; a name and '='), it ends
  with a real end or ';', nothing is left over, and it holds no compiler
  directive, so it parses here as it does in its file. }
function ParseFragment(const ASource: string; AKind: TSyntaxKind; AImpl: Boolean; out ANode: TGreen): Boolean;

implementation

uses
  SysUtils, hx.lang.lexer, hx.lang.conditionals;

type
  TParser = class
  private
    FSrc: string;
    { The tokens, as plain arrays (a TList of records copies the record
      on every read). }
    FKinds: array of TSyntaxKind;
    FStarts, FLens: array of Int;
    FCount: Int;
    FPos: Int;
    { The significant (non-trivia) tokens: FSig[K] is the K-th one's
      index and FSigKind[K] its kind; FSigFrom[I] is the ordinal of the
      first one at or after token I.  Look-ahead is then O(1). }
    FSig: array of Int;
    FSigKind: array of TSyntaxKind;
    FSigFrom: array of Int;
    procedure IndexSignificant();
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
    procedure Missing(AExpected: TSyntaxKind = skEOF);
    procedure ErrorToken();
    function AtRoutine(): Boolean;
    function AtVisibility(): Boolean;
    function AtDirective(): Boolean;
    function SectionOpensBody(): Boolean;
    function SkipAttributes(): Int;
    function StrayBracket(): Boolean;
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
    procedure AsmStatement();
    procedure StatementsUntilSection();
    function MarkHere(): Int;
    function AtStatementStop(const AStops: array of TSyntaxKind): Boolean;
    function CanStartStatement(): Boolean;
    procedure StatementList(const AStops: array of TSyntaxKind);
    procedure Statement();
    procedure StatementOpt();
    procedure Expression();
    procedure RangeExpression();
    procedure Binary(ALevel: Int);
    function OperatorLevel(AKind: TSyntaxKind): Int;
    procedure Unary();
    procedure Postfix();
    procedure Primary();
    procedure ArgList();
    procedure TypeArgs();
    function TypeArgsAhead(N: Int): Boolean;
    function LambdaParamsAhead(): Boolean;
    procedure AnonMethod();
    procedure InlineTypeRef();
  public
    constructor Create(const ASource: string; ADefines: TList<string>);
    function Run(): TGreen;
    function RunFragment(AKind: TSyntaxKind; AImpl: Boolean; out ANode: TGreen): Boolean;
  end;

constructor TParser.Create(const ASource: string; ADefines: TList<string>);
var
  Tokens: TList<TLexToken>;
  T: TLexToken;
  I: Int;
begin
  FSrc := ASource;
  Tokens := Lex(ASource);
  ApplyConditionals(Tokens, ASource, ADefines);
  FCount := Tokens.Count;
  SetLength(FKinds, FCount);
  SetLength(FStarts, FCount);
  SetLength(FLens, FCount);
  for I := 0 to FCount - 1 do
  begin
    T := Tokens[I];
    FKinds[I] := T.Kind;
    FStarts[I] := T.Start;
    FLens[I] := T.Len;
  end;
  IndexSignificant();
  FPos := 0;
  B := TTreeBuilder.Create();
end;

procedure TParser.IndexSignificant();
var
  I, K, N: Int;
begin
  N := 0;
  for I := 0 to FCount - 1 do
    if not IsTrivia(FKinds[I]) then
      N := N + 1;
  SetLength(FSig, N);
  SetLength(FSigKind, N);
  SetLength(FSigFrom, FCount + 1);
  K := 0;
  for I := 0 to FCount - 1 do
  begin
    FSigFrom[I] := K;
    if not IsTrivia(FKinds[I]) then
    begin
      FSig[K] := I;
      FSigKind[K] := FKinds[I];
      K := K + 1;
    end;
  end;
  FSigFrom[FCount] := K;
end;

{ The index of the first non-trivia token at or after AFrom (the token
  count when there is none). }
function TParser.SigIndex(AFrom: Int): Int;
var
  K: Int;
begin
  K := FSigFrom[AFrom];
  if K < Length(FSig) then
    Result := FSig[K]
  else
    Result := FCount;
end;

function TParser.Peek(N: Int): TSyntaxKind;
var
  K: Int;
begin
  K := FSigFrom[FPos] + N;
  if K < Length(FSig) then
    Result := FSigKind[K]
  else
    Result := skEOF;
end;

function TParser.Cur(): TSyntaxKind;
begin
  Result := Peek(0);
end;

function TParser.PeekText(N: Int): string;
var
  K: Int;
begin
  K := FSigFrom[FPos] + N;
  if K < Length(FSig) then
    Result := Copy(FSrc, FStarts[FSig[K]], FLens[FSig[K]])
  else
    Result := '';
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
  while (FPos < FCount) and IsTrivia(FKinds[FPos]) do
  begin
    B.Token(FKinds[FPos], Copy(FSrc, FStarts[FPos], FLens[FPos]));
    FPos := FPos + 1;
  end;
end;

procedure TParser.Bump();
begin
  Trivia();
  if FPos < FCount then
  begin
    B.Token(FKinds[FPos], Copy(FSrc, FStarts[FPos], FLens[FPos]));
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
{ An error node marks a missing token: empty, or holding a zero-width
  token of the kind that was expected (for the message). }
procedure TParser.Missing(AExpected: TSyntaxKind = skEOF);
begin
  B.StartNode(skError);
  if AExpected <> skEOF then
    B.Token(AExpected, '');
  B.FinishNode();
end;

procedure TParser.Expect(AKind: TSyntaxKind);
begin
  if not Eat(AKind) then
    Missing(AKind);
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
  if (Cur() = skKwVirtual) or (Cur() = skKwOverride) or (Cur() = skKwExternal) then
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

{ Where an attribute cannot reach: it closes before the end of its
  declaration, so a '[' that is still open here is not an attribute (a
  half-typed one must not take the rest of the file). }
function AttributeStop(K: TSyntaxKind): Boolean;
begin
  Result := (K = skEOF) or (K = skSemi) or (K = skKwEnd) or (K = skKwBegin) or
    (K = skKwImplementation) or (K = skKwType) or (K = skKwVar) or (K = skKwConst);
end;

{ The number of significant tokens taken by complete attributes
  ([...] ...) here. }
function TParser.SkipAttributes(): Int;
var
  N, M, Depth: Int;
  K: TSyntaxKind;
begin
  N := 0;
  while Peek(N) = skLBracket do
  begin
    M := N;
    Depth := 0;
    repeat
      K := Peek(M);
      if K = skLBracket then Depth := Depth + 1
      else if K = skRBracket then Depth := Depth - 1
      else if AttributeStop(K) then
        Exit(N);
      M := M + 1;
    until Depth = 0;
    N := M;
  end;
  Result := N;
end;

{ A '[' that opens no attribute: an error token, and the section goes on. }
function TParser.StrayBracket(): Boolean;
begin
  Result := (Cur() = skLBracket) and (SkipAttributes() = 0);
  if Result then
    ErrorToken();
end;

{ An attribute; an unclosed one ends before its declaration does. }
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
  until (Depth = 0) or AttributeStop(Cur());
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
    if StrayBracket() then
      Continue;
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
  while True do
  begin
    if StrayBracket() then
      Continue;
    if not ((Peek(SkipAttributes()) = skIdent) and
      ((Peek(SkipAttributes() + 1) = skEq) or (Peek(SkipAttributes() + 1) = skColon)) and not AtVisibility()) then
      Break;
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
  while True do
  begin
    if StrayBracket() then
      Continue;
    if not ((Peek(SkipAttributes()) = skIdent) and
      ((Peek(SkipAttributes() + 1) = skColon) or (Peek(SkipAttributes() + 1) = skComma)) and not AtVisibility()) then
      Break;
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
    if IsWord('forward') or (Cur() = skKwExternal) then
      Result := True;
    while not AtEnd() and (Cur() <> skSemi) and not AtRoutine() and not AtDeclarationEnd() do
      Bump();
    Expect(skSemi);
  end;
end;

{ At a var, const or type after a method heading in a type: True when it
  opens the method's body (its locals, then begin), False when it opens the
  type's next section.  The compiler's rule: the first begin outside a local
  record or class means a body; the type's end, or the start of another
  member (a routine after a ';', a constructor, a visibility section, a
  property), means a section. }
function TParser.SectionOpensBody(): Boolean;
var
  N, Depth: Int;
  K, Prev: TSyntaxKind;
  W: string;
begin
  Depth := 0;
  N := 1;
  Prev := Cur();
  while True do
  begin
    K := Peek(N);
    case K of
      skEOF:
        Exit(False);
      skKwBegin:
        if Depth = 0 then
          Exit(True);
      skKwRecord:
        Depth := Depth + 1;
      skKwClass, skKwInterface:
        if (Prev = skEq) and not (Peek(N + 1) in [skKwOf, skSemi]) then
          Depth := Depth + 1
        else if (Depth = 0) and (Prev = skSemi) then
          Exit(False);
      skKwEnd:
        if Depth = 0 then
          Exit(False)
        else
          Depth := Depth - 1;
      skKwConstructor, skKwDestructor:
        if Depth = 0 then
          Exit(False);
      skKwProcedure, skKwFunction:
        if (Depth = 0) and (Prev = skSemi) then
          Exit(False);
      skIdent:
        if (Depth = 0) and (Prev = skSemi) and not (Peek(N + 1) in [skColon, skEq, skComma]) then
        begin
          W := LowerCase(PeekText(N));
          if (W = 'private') or (W = 'protected') or (W = 'public') or (W = 'published') or
            (W = 'strict') or (W = 'property') or (W = 'static') then
            Exit(False);
        end;
    end;
    Prev := K;
    N := N + 1;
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
  { A method's body in its class: begin, or locals then begin. }
  if AMember and not NoBody and ((Cur() = skKwBegin) or
    ((Cur() in [skKwVar, skKwConst, skKwType]) and SectionOpensBody())) then
  begin
    Block();
    Expect(skSemi);
  end
  else if AImpl and not NoBody then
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

procedure TParser.CompoundStatement();
begin
  if Cur() = skKwAsm then
  begin
    AsmStatement();
    Exit;
  end;
  Start(skCompoundStatement);
  Bump();
  StatementList([skKwEnd]);
  Expect(skKwEnd);
  Finish();
end;

{ asm ... end: assembly, kept as tokens. }
procedure TParser.AsmStatement();
begin
  Start(skAsmStatement);
  Bump();
  while not AtEnd() and (Cur() <> skKwEnd) do
    Bump();
  Expect(skKwEnd);
  Finish();
end;

{ Statements of an initialization or finalization part, up to the next
  part or the unit's closing end. }
procedure TParser.StatementsUntilSection();
begin
  StatementList([skKwFinalization, skKwEnd]);
end;

{ The builder's child count after the pending trivia: a node wrapped from
  here starts at the next real token. }
function TParser.MarkHere(): Int;
begin
  Trivia();
  Result := B.Mark();
end;

function TParser.AtStatementStop(const AStops: array of TSyntaxKind): Boolean;
var
  I: Int;
  K: TSyntaxKind;
begin
  K := Cur();
  if K = skEOF then
    Exit(True);
  for I := 0 to Length(AStops) - 1 do
    if K = AStops[I] then
      Exit(True);
  { Declarations do not start statements: an unclosed block stops here. }
  Result := (K = skKwProcedure) or (K = skKwFunction) or (K = skKwConstructor) or
    (K = skKwDestructor) or (K = skKwImplementation) or (K = skKwInitialization) or
    (K = skKwFinalization) or (K = skKwType) or (K = skKwConst);
end;

function TParser.CanStartStatement(): Boolean;
begin
  Result := Cur() in [skIdent, skKwBegin, skKwIf, skKwWhile, skKwRepeat, skKwFor, skKwCase, skKwTry, skKwRaise,
    skKwExit, skKwBreak, skKwContinue, skKwVar, skKwAsm, skKwInherited, skLParen, skAt, skAtAt];
end;

procedure TParser.StatementList(const AStops: array of TSyntaxKind);
var
  Before: Int;
begin
  while not AtStatementStop(AStops) do
  begin
    if Cur() = skSemi then
    begin
      Bump();
      Continue;
    end;
    if not CanStartStatement() then
    begin
      ErrorToken();
      Continue;
    end;
    Before := FPos;
    Statement();
    if FPos = Before then
      ErrorToken()
    else if not AtStatementStop(AStops) and (Cur() <> skSemi) and CanStartStatement() then
      { Two statements with no ';' between them (anything else after a
        statement is reported as unexpected on the next turn). }
      Missing(skSemi);
  end;
end;

{ A statement, or none where the statement may be empty. }
procedure TParser.StatementOpt();
var
  K: TSyntaxKind;
begin
  K := Cur();
  if (K = skSemi) or (K = skKwElse) or (K = skKwEnd) or (K = skKwUntil) or (K = skKwFinally) or
    (K = skKwExcept) or (K = skEOF) then
    Exit;
  Statement();
end;

procedure TParser.Statement();
var
  M: Int;
begin
  case Cur() of
    skKwBegin: CompoundStatement();
    skKwAsm: AsmStatement();
    skKwIf:
      begin
        Start(skIfStatement);
        Bump();
        Expression();
        Expect(skKwThen);
        StatementOpt();
        if Cur() = skKwElse then
        begin
          Bump();
          StatementOpt();
        end;
        Finish();
      end;
    skKwWhile:
      begin
        Start(skWhileStatement);
        Bump();
        Expression();
        Expect(skKwDo);
        StatementOpt();
        Finish();
      end;
    skKwRepeat:
      begin
        Start(skRepeatStatement);
        Bump();
        StatementList([skKwUntil, skKwEnd]);
        Expect(skKwUntil);
        Expression();
        Finish();
      end;
    skKwFor:
      begin
        Start(skForStatement);
        Bump();
        if Cur() = skKwVar then
          Bump();
        Expect(skIdent);
        if Cur() = skKwIn then
        begin
          Bump();
          Expression();
        end
        else
        begin
          Expect(skAssign);
          Expression();
          if (Cur() = skKwTo) or (Cur() = skKwDownto) then
            Bump()
          else
            Missing();
          Expression();
        end;
        Expect(skKwDo);
        StatementOpt();
        Finish();
      end;
    skKwCase:
      begin
        Start(skCaseStatement);
        Bump();
        Expression();
        Expect(skKwOf);
        while not AtEnd() and (Cur() <> skKwElse) and (Cur() <> skKwEnd) and not AtStatementStop([]) do
        begin
          if Cur() = skSemi then
          begin
            Bump();
            Continue;
          end;
          Start(skCaseBranch);
          M := FPos;
          RangeExpression();
          while Cur() = skComma do
          begin
            Bump();
            RangeExpression();
          end;
          Expect(skColon);
          StatementOpt();
          Finish();
          if FPos = M then
            ErrorToken();
        end;
        if Cur() = skKwElse then
        begin
          Bump();
          StatementList([skKwEnd]);
        end;
        Expect(skKwEnd);
        Finish();
      end;
    skKwTry:
      begin
        Start(skTryStatement);
        Bump();
        StatementList([skKwFinally, skKwExcept, skKwEnd]);
        if Cur() = skKwFinally then
        begin
          Bump();
          StatementList([skKwEnd]);
        end
        else if Cur() = skKwExcept then
        begin
          Bump();
          if IsWord('on') then
          begin
            while IsWord('on') do
            begin
              Start(skExceptHandler);
              Bump();
              if (Cur() = skIdent) and (Peek(1) = skColon) then
              begin
                Bump();
                Bump();
              end;
              Postfix();
              Expect(skKwDo);
              StatementOpt();
              Finish();
              while Cur() = skSemi do
                Bump();
            end;
            if Cur() = skKwElse then
            begin
              Bump();
              StatementList([skKwEnd]);
            end;
          end
          else
            StatementList([skKwEnd]);
        end;
        Expect(skKwEnd);
        Finish();
      end;
    skKwRaise:
      begin
        Start(skRaiseStatement);
        Bump();
        if not (Cur() in [skSemi, skKwEnd, skKwElse, skKwUntil, skKwFinally, skKwExcept, skEOF]) then
        begin
          Expression();
          if IsWord('at') then
          begin
            Bump();
            Expression();
          end;
        end;
        Finish();
      end;
    skKwExit, skKwBreak, skKwContinue:
      begin
        Start(skExitStatement);
        Bump();
        if Cur() = skLParen then
        begin
          Bump();
          if Cur() <> skRParen then
            Expression();
          Expect(skRParen);
        end;
        Finish();
      end;
    skKwVar:
      begin
        Start(skVarStatement);
        Bump();
        Expect(skIdent);
        { var R := T.Create(): the type is the value's. }
        if Cur() <> skAssign then
        begin
          Expect(skColon);
          InlineTypeRef();
        end;
        if Cur() = skAssign then
        begin
          Bump();
          Expression();
        end;
        Finish();
      end;
  else
    M := MarkHere();
    Expression();
    if Cur() = skAssign then
    begin
      Bump();
      Expression();
      B.WrapFrom(M, skAssignment);
    end
    else
      B.WrapFrom(M, skExpressionStatement);
  end;
end;

{ A type in an inline var statement: up to := or the statement's end. }
procedure TParser.InlineTypeRef();
var
  Depth: Int;
begin
  Start(skTypeRef);
  Depth := 0;
  while not AtEnd() and not ((Depth = 0) and (Cur() in [skAssign, skSemi, skKwEnd])) do
  begin
    if Cur() in [skLParen, skLBracket, skLt] then Depth := Depth + 1
    else if (Cur() in [skRParen, skRBracket, skGt]) and (Depth > 0) then Depth := Depth - 1;
    Bump();
  end;
  Finish();
end;

procedure TParser.Expression();
begin
  Binary(1);
end;

{ An expression or a range A..B (set elements, case labels). }
procedure TParser.RangeExpression();
var
  M: Int;
begin
  M := MarkHere();
  Expression();
  if Cur() = skDotDot then
  begin
    Bump();
    Expression();
    B.WrapFrom(M, skBinaryExpr);
  end;
end;

{ 1: is as; 2: comparisons and in; 3: + - or xor; 4: * / div mod and shl
  shr sar; 0 when AKind is not a binary operator. }
function TParser.OperatorLevel(AKind: TSyntaxKind): Int;
begin
  case AKind of
    skKwIs, skKwAs: Result := 1;
    skEq, skNotEq, skLt, skGt, skLe, skGe, skKwIn: Result := 2;
    skPlus, skMinus, skKwOr, skKwXor: Result := 3;
    skStar, skSlash, skKwDiv, skKwMod, skKwAnd, skKwShl, skKwShr, skKwSar, skStarStar: Result := 4;
  else
    Result := 0;
  end;
end;

procedure TParser.Binary(ALevel: Int);
var
  M: Int;
begin
  if ALevel > 4 then
  begin
    Unary();
    Exit;
  end;
  M := MarkHere();
  Binary(ALevel + 1);
  while OperatorLevel(Cur()) = ALevel do
  begin
    Bump();
    Binary(ALevel + 1);
    B.WrapFrom(M, skBinaryExpr);
  end;
end;

procedure TParser.Unary();
begin
  if Cur() in [skKwNot, skMinus, skPlus, skAt, skAtAt] then
  begin
    Start(skUnaryExpr);
    Bump();
    Unary();
    Finish();
  end
  else
    Postfix();
end;

procedure TParser.Postfix();
var
  M: Int;
begin
  M := MarkHere();
  Primary();
  while True do
  begin
    case Cur() of
      skDot:
        begin
          Bump();
          if (Cur() = skIdent) or IsKeyword(Cur()) then
          begin
            Bump();
            if (Cur() = skLt) and TypeArgsAhead(0) then
              TypeArgs();
          end
          else
            Missing();
          B.WrapFrom(M, skMemberExpr);
        end;
      skLParen:
        begin
          ArgList();
          B.WrapFrom(M, skCallExpr);
        end;
      skLBracket:
        begin
          Bump();
          if Cur() <> skRBracket then
          begin
            Expression();
            while Cur() = skComma do
            begin
              Bump();
              Expression();
            end;
          end;
          Expect(skRBracket);
          B.WrapFrom(M, skIndexExpr);
        end;
      skCaret:
        begin
          Bump();
          B.WrapFrom(M, skDerefExpr);
        end;
    else
      Exit;
    end;
  end;
end;

procedure TParser.Primary();
begin
  case Cur() of
    skIdent:
      if Peek(1) = skArrow then
      begin
        Start(skLambda);
        Start(skNameRef);
        Bump();
        Finish();
        Bump();
        if Cur() = skKwBegin then CompoundStatement() else Expression();
        Finish();
      end
      else if (Peek(1) = skLt) and TypeArgsAhead(1) then
      begin
        Start(skGenericRef);
        Bump();
        TypeArgs();
        Finish();
      end
      else
      begin
        Start(skNameRef);
        Bump();
        Finish();
      end;
    skNumber, skString, skTextBlock, skKwNil:
      begin
        Start(skLiteral);
        Bump();
        Finish();
      end;
    skLParen:
      if LambdaParamsAhead() then
      begin
        Start(skLambda);
        repeat
          Bump();
        until AtEnd() or (Cur() = skArrow);
        Bump();
        if Cur() = skKwBegin then CompoundStatement() else Expression();
        Finish();
      end
      else
      begin
        Start(skParenExpr);
        Bump();
        Expression();
        Expect(skRParen);
        Finish();
      end;
    skLBracket:
      begin
        Start(skSetLiteral);
        Bump();
        if Cur() <> skRBracket then
        begin
          RangeExpression();
          while Cur() = skComma do
          begin
            Bump();
            RangeExpression();
          end;
        end;
        Expect(skRBracket);
        Finish();
      end;
    skKwProcedure, skKwFunction: AnonMethod();
    skKwInherited:
      begin
        Start(skInheritedExpr);
        Bump();
        if (Cur() = skIdent) or IsKeyword(Cur()) and not (Cur() in [skSemi, skKwEnd, skKwElse]) then
          if Cur() = skIdent then
            Bump();
        if Cur() = skLParen then
          ArgList();
        Finish();
      end;
  else
    Missing(skNameRef);
  end;
end;

{ ( args ), each a Write-style A:W:D allowed. }
procedure TParser.ArgList();
begin
  Start(skArgList);
  Bump();
  if Cur() <> skRParen then
  begin
    Expression();
    while Cur() = skColon do
    begin
      Bump();
      Expression();
    end;
    while Cur() = skComma do
    begin
      Bump();
      Expression();
      while Cur() = skColon do
      begin
        Bump();
        Expression();
      end;
    end;
  end;
  Expect(skRParen);
  Finish();
end;

procedure TParser.TypeArgs();
var
  Depth: Int;
begin
  Start(skTypeArgs);
  Depth := 0;
  repeat
    if Cur() = skLt then Depth := Depth + 1
    else if Cur() = skGt then Depth := Depth - 1;
    Bump();
  until (Depth = 0) or AtEnd();
  Finish();
end;

{ Whether the '<' N tokens ahead opens type arguments (TList<Int>.Create)
  rather than a comparison: only type-name tokens up to the matching '>',
  and then something that can follow a type in an expression. }
function TParser.TypeArgsAhead(N: Int): Boolean;
var
  Depth, I: Int;
  K: TSyntaxKind;
begin
  Result := False;
  if Peek(N) <> skLt then
    Exit;
  Depth := 0;
  I := N;
  while I < N + 64 do
  begin
    K := Peek(I);
    if K = skLt then
      Depth := Depth + 1
    else if K = skGt then
    begin
      Depth := Depth - 1;
      if Depth = 0 then
        Exit(Peek(I + 1) in [skLParen, skDot, skRParen, skSemi, skComma, skRBracket, skKwDo, skKwThen,
          skKwOf, skKwEnd, skAssign, skEOF, skKwElse]);
    end
    else if not (K in [skIdent, skDot, skComma, skCaret, skKwArray, skKwOf, skKwSet]) then
      Exit;
    I := I + 1;
  end;
end;

{ '(' ... ')' '->': a lambda's parameter list. }
function TParser.LambdaParamsAhead(): Boolean;
var
  Depth, I: Int;
  K: TSyntaxKind;
begin
  Depth := 0;
  I := 0;
  while I < 128 do
  begin
    K := Peek(I);
    if K = skLParen then
      Depth := Depth + 1
    else if K = skRParen then
    begin
      Depth := Depth - 1;
      if Depth = 0 then
        Exit(Peek(I + 1) = skArrow);
    end
    else if K in [skEOF, skSemi, skKwBegin, skKwEnd] then
      Exit(False);
    I := I + 1;
  end;
  Result := False;
end;

{ procedure [Weak Self] (params): T begin ... end, as an expression. }
procedure TParser.AnonMethod();
var
  Depth: Int;
begin
  Start(skAnonMethod);
  Bump();
  if Cur() = skLBracket then
    Attribute();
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
    Start(skTypeRef);
    while not AtEnd() and not (Cur() in [skKwBegin, skKwVar, skKwConst, skKwType, skSemi]) do
      Bump();
    Finish();
  end;
  Block();
  Finish();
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

{ The last token of a green element, or nil. }
function LastToken(AGreen: TGreen): TGreen;
var
  I: Int;
begin
  if AGreen.IsToken() then
    Exit(AGreen);
  for I := AGreen.Children.Count - 1 downto 0 do
  begin
    Result := LastToken(AGreen.Children[I]);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function TParser.RunFragment(AKind: TSyntaxKind; AImpl: Boolean; out ANode: TGreen): Boolean;
var
  I: Int;
  Root, Last: TGreen;
begin
  ANode := nil;
  Result := False;
  for I := 0 to FCount - 1 do
    if FKinds[I] in [skDirective, skDisabled] then
      Exit;
  if (FCount = 0) or IsTrivia(FKinds[0]) then
    Exit;
  { The parser's own reasons for starting this node here. }
  case AKind of
    skCompoundStatement:
      if Cur() <> skKwBegin then
        Exit;
    skRoutineDecl:
      if not AtRoutine() then
        Exit;
    skTypeDecl:
      if not ((Peek(SkipAttributes()) = skIdent) and ((Peek(SkipAttributes() + 1) = skEq) or
        (Peek(SkipAttributes() + 1) = skLt))) or AtVisibility() then
        Exit;
  else
    Exit;
  end;
  B.StartNode(skError);
  case AKind of
    skCompoundStatement: CompoundStatement();
    skRoutineDecl: RoutineDecl(AImpl, False);
    skTypeDecl: TypeDecl();
  end;
  B.FinishNode();
  Root := B.Finish();
  if (FPos <> FCount) or (Root.Children.Count <> 1) then
    Exit;
  ANode := Root.Children[0];
  if ANode.Kind <> AKind then
    Exit;
  Last := LastToken(ANode);
  if (Last = nil) or (Last.Width = 0) then
    Exit;
  if AKind = skCompoundStatement then
    Result := Last.Kind = skKwEnd
  else
    Result := Last.Kind = skSemi;
end;

function Parse(const ASource: string): TGreen;
begin
  Result := TParser.Create(ASource, DefaultDefines()).Run();
end;

function Parse(const ASource: string; ADefines: TList<string>): TGreen;
begin
  Result := TParser.Create(ASource, ADefines).Run();
end;

function ParseFragment(const ASource: string; AKind: TSyntaxKind; AImpl: Boolean; out ANode: TGreen): Boolean;
begin
  Result := TParser.Create(ASource, DefaultDefines()).RunFragment(AKind, AImpl, ANode);
end;

end.
