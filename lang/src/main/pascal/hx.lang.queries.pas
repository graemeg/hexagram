{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Questions the editor asks of a syntax tree: its syntax errors, the next
  larger range for Extend Selection, and a routine's other half (its
  declaration in a class or interface section, and its implementation). }

unit hx.lang.queries;

interface

uses
  Generics.Collections, hx.lang.tree;

type
  TSyntaxError = record
    Offset, Length: Int;
    Message: string;
  end;

function SyntaxErrors(ARoot: TGreen): TList<TSyntaxError>;
{ The smallest node or token that contains AStart..AEnd and is larger than
  it; False when the range is already the whole file. }
function ExtendSelection(ARoot: TGreen; AStart, AEnd: Int; out ANewStart, ANewEnd: Int): Boolean;
{ For an offset in a method declared in a class (or a routine declared in an
  interface section), the offset of its implementation's name, and the
  other way round; -1 when there is none. }
function Counterpart(ARoot: TGreen; AOffset: Int): Int;
{ At a block keyword (begin, try, case, repeat, record, class, asm, end,
  until) or a bracket, the opener's and closer's offsets and lengths. }
function MatchingPair(ARoot: TGreen; AOffset: Int; out AOpen, AClose, AOpenLength, ACloseLength: Int): Boolean;

type
  { A range the editor can fold: [Start, EndOffset). }
  TFoldRange = record
    Start, EndOffset: Int;
  end;

{ The foldable ranges over more than one line, in document order: uses
  clauses, class, record and interface types, routines, begin ... end
  blocks, try, case, repeat and asm statements, anonymous methods, and
  comments. }
function FoldRanges(ARoot: TGreen): TList<TFoldRange>;

{ The expression a debugger shows the value of for the identifier at
  AOffset: a name, or a member chain up to it (P.X, Items[I].Size).  None
  when it would call something (Get(I).Y, WriteLn): evaluating it runs
  the program's code. }
function ExpressionAt(ARoot: TGreen; AOffset: Int; out AStart, ALength: Int): Boolean;

type
  TNameUse = record
    Offset: Int;
    Name: string;
  end;

{ The names a debugger shows inline values for, stopped at AStopOffset of
  AText: those used in the routine around it up to the end of the stop's
  line, and its parameters, in order (called routines left out). }
function InlineNames(ARoot: TGreen; const AText: string; AStopOffset: Int): TList<TNameUse>;

implementation

uses
  SysUtils, hx.lang.syntax, hx.lang.outline;

const
  { Unit level, not local to MatchingPair and FoldRanges, until a released
    Blaise fixes issue 17 (docs/blaise-patches): a set constant of more than
    64 elements declared inside a routine gives wrong answers on Linux
    x86_64 and does not link on Windows. }
  Openers = [skKwBegin, skKwTry, skKwCase, skKwRepeat, skKwRecord, skKwClass, skKwAsm, skKwInterface,
    skLParen, skLBracket];
  Closers = [skKwEnd, skKwUntil, skRParen, skRBracket];
  Foldable = [skUsesClause, skClassType, skRecordType, skInterfaceType, skRoutineDecl,
    skCompoundStatement, skTryStatement, skCaseStatement, skRepeatStatement, skAsmStatement,
    skAnonMethod];

procedure CollectErrors(AGreen: TGreen; AOffset: Int; AList: TList<TSyntaxError>);
var
  I, At, Len: Int;
  E: TSyntaxError;
  Text: string;
begin
  if AGreen.IsToken() then
    Exit;
  if AGreen.Kind = skError then
  begin
    E.Offset := AOffset;
    E.Length := AGreen.Width;
    if AGreen.Width = 0 then
    begin
      if (AGreen.Children.Count = 1) and (AGreen.Children[0].Kind >= skSourceFile) then
        E.Message := 'Expected an expression'
      else if (AGreen.Children.Count = 1) and (AGreen.Children[0].Kind = skIdent) then
        E.Message := 'Expected a name'
      else if AGreen.Children.Count = 1 then
        E.Message := 'Expected ''' + KindName(AGreen.Children[0].Kind) + ''''
      else
        E.Message := 'Syntax error';
    end
    else
    begin
      { The text without its trivia at either end. }
      Text := Trim(GreenText(AGreen));
      E.Message := 'Unexpected ''' + Text + '''';
      { Start and length cover the significant text. }
      Len := Length(GreenText(AGreen));
      I := 0;
      while (I < Len) and (GreenText(AGreen)[I] <= 32) do
        I := I + 1;
      E.Offset := AOffset + I;
      E.Length := Length(Text);
    end;
    AList.Add(E);
    Exit;
  end;
  At := AOffset;
  for I := 0 to AGreen.Children.Count - 1 do
  begin
    CollectErrors(AGreen.Children[I], At, AList);
    At := At + AGreen.Children[I].Width;
  end;
end;

function SyntaxErrors(ARoot: TGreen): TList<TSyntaxError>;
begin
  Result := TList<TSyntaxError>.Create();
  CollectErrors(ARoot, 0, Result);
end;

function ExtendSelection(ARoot: TGreen; AStart, AEnd: Int; out ANewStart, ANewEnd: Int): Boolean;
var
  N, C, Next: TSyntaxNode;
  Starts, Ends: TList<Int>;
  I: Int;

  function Contains(X: TSyntaxNode): Boolean;
  begin
    if AStart = AEnd then
      Result := (X.Start() <= AStart) and (AStart < X.EndOffset())
    else
      Result := (X.Start() <= AStart) and (AEnd <= X.EndOffset());
  end;

begin
  Result := False;
  ANewStart := AStart;
  ANewEnd := AEnd;
  Starts := TList<Int>.Create();
  Ends := TList<Int>.Create();
  N := TSyntaxNode.Create(ARoot, 0, nil);
  { The chain of elements containing the range, outermost first. }
  while N <> nil do
  begin
    Starts.Add(N.Start());
    Ends.Add(N.EndOffset());
    Next := nil;
    if not N.IsToken() then
      for C in N.Children() do
        if not (C.IsToken() and IsTrivia(C.Kind())) and (C.Width() > 0) and Contains(C) then
        begin
          Next := C;
          Break;
        end;
    N := Next;
  end;
  for I := Starts.Count - 1 downto 0 do
    if (Starts[I] < AStart) or (Ends[I] > AEnd) then
    begin
      ANewStart := Starts[I];
      ANewEnd := Ends[I];
      Exit(True);
    end;
end;

function MatchingPair(ARoot: TGreen; AOffset: Int; out AOpen, AClose, AOpenLength, ACloseLength: Int): Boolean;
var
  Root, Tok, P, C, First, Last: TSyntaxNode;
begin
  Result := False;
  AOpen := -1;
  AClose := -1;
  AOpenLength := 0;
  ACloseLength := 0;
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  Tok := Root.TokenAt(AOffset);
  if ((Tok = nil) or not ((Tok.Kind() in Openers) or (Tok.Kind() in Closers))) and (AOffset > 0) then
    Tok := Root.TokenAt(AOffset - 1);
  if (Tok = nil) or not ((Tok.Kind() in Openers) or (Tok.Kind() in Closers)) then
    Exit;
  P := Tok.Parent();
  if P = nil then
    Exit;
  { The node's first opener and last closer among its own tokens. }
  First := nil;
  Last := nil;
  for C in P.Children() do
    if C.IsToken() and (C.Width() > 0) then
    begin
      if (First = nil) and (C.Kind() in Openers) then
        First := C;
      if C.Kind() in Closers then
        Last := C;
    end;
  if (First = nil) or (Last = nil) or ((Tok <> First) and (Tok <> Last)) then
    Exit;
  { Brackets pair with brackets, keywords with end or until. }
  if (First.Kind() in [skLParen, skLBracket]) <> (Last.Kind() in [skRParen, skRBracket]) then
    Exit;
  AOpen := First.Start();
  AClose := Last.Start();
  AOpenLength := First.Width();
  ACloseLength := Last.Width();
  Result := True;
end;

function Counterpart(ARoot: TGreen; AOffset: Int): Int;
var
  Items: TList<TOutlineItem>;
  I, Here: Int;
  Owner, Target, Name: string;
  Owners: TList<string>;
begin
  Result := -1;
  Items := Outline(ARoot);
  { The owning type of each item, and the innermost routine at AOffset. }
  Owners := TList<string>.Create();
  Owner := '';
  Here := -1;
  for I := 0 to Items.Count - 1 do
  begin
    if Items[I].Depth = 0 then
      Owner := Items[I].Name;
    Owners.Add(Owner);
    if (Items[I].Kind in [okConstructor, okDestructor, okProcedure, okFunction, okOperator]) and
      (Items[I].DeclStart <= AOffset) and (AOffset < Items[I].DeclEnd) then
      Here := I;
  end;
  if Here < 0 then
    Exit;
  Name := Items[Here].Name;
  if Items[Here].Depth = 1 then
    Target := Owners[Here] + '.' + Name
  else
    Target := Name;
  for I := 0 to Items.Count - 1 do
    if (I <> Here) and (Items[I].Kind = Items[Here].Kind) then
    begin
      if Items[Here].Depth = 1 then
      begin
        if (Items[I].Depth = 0) and SameText(Items[I].Name, Target) then
          Exit(Items[I].Offset);
      end
      else if Pos('.', Name) >= 0 then
      begin
        { TShape.Area: the member Area of TShape. }
        if (Items[I].Depth = 1) and SameText(Owners[I] + '.' + Items[I].Name, Name) then
          Exit(Items[I].Offset);
      end
      else if (Items[I].Depth = 0) and SameText(Items[I].Name, Name) then
        Exit(Items[I].Offset);
    end;
end;


function FoldRanges(ARoot: TGreen): TList<TFoldRange>;
var
  Ranges: TList<TFoldRange>;

  function HasBreak(AGreen: TGreen): Boolean;
  var
    I: Int;
  begin
    if AGreen.IsToken() then
      Exit(Pos(#10, AGreen.Text) >= 0);
    for I := 0 to AGreen.Children.Count - 1 do
      if HasBreak(AGreen.Children[I]) then
        Exit(True);
    Result := False;
  end;

  procedure Add(AStart, AEnd: Int);
  var
    R: TFoldRange;
  begin
    R.Start := AStart;
    R.EndOffset := AEnd;
    Ranges.Add(R);
  end;

  procedure Walk(AGreen: TGreen; AOffset: Int);
  var
    I, Off: Int;
    C: TGreen;
  begin
    if AGreen.IsToken() then
    begin
      if (AGreen.Kind = skComment) and (Pos(#10, AGreen.Text) >= 0) then
        Add(AOffset, AOffset + AGreen.Width);
      Exit;
    end;
    { Only a node's breaks between its own tokens count: trailing line
      breaks belong to what follows. }
    if (AGreen.Kind in Foldable) and HasBreak(AGreen) then
      Add(AOffset, AOffset + AGreen.Width);
    Off := AOffset;
    for I := 0 to AGreen.Children.Count - 1 do
    begin
      C := AGreen.Children[I];
      Walk(C, Off);
      Off := Off + C.Width;
    end;
  end;

begin
  Ranges := TList<TFoldRange>.Create();
  Walk(ARoot, 0);
  Result := Ranges;
end;

{ A routine called: the first node of a call. }
function IsCallee(N: TSyntaxNode): Boolean;
var
  P, C: TSyntaxNode;
begin
  P := N.Parent();
  if (P = nil) or (P.Kind() <> skCallExpr) then
    Exit(False);
  for C in P.Children() do
    if not C.IsToken() then
      Exit(C = N);
  Result := False;
end;

function HasCall(N: TSyntaxNode): Boolean;
var
  C: TSyntaxNode;
begin
  if N.IsToken() then
    Exit(False);
  if N.Kind() = skCallExpr then
    Exit(True);
  for C in N.Children() do
    if HasCall(C) then
      Exit(True);
  Result := False;
end;

function ExpressionAt(ARoot: TGreen; AOffset: Int; out AStart, ALength: Int): Boolean;
var
  Root, Tok, P, E: TSyntaxNode;
begin
  AStart := -1;
  ALength := 0;
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  Tok := Root.TokenAt(AOffset);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit(False);
  P := Tok.Parent();
  E := Tok;
  if (P <> nil) and ((P.Kind() = skNameRef) or (P.Kind() = skMemberExpr)) then
    E := P;
  if not E.IsToken() and (IsCallee(E) or HasCall(E)) then
    Exit(False);
  AStart := E.Start();
  ALength := E.Width();
  Result := True;
end;

procedure CollectNames(N: TSyntaxNode; ALimit: Int; AList: TList<TNameUse>);
var
  C, Tok: TSyntaxNode;
  U: TNameUse;
  InType: Boolean;
begin
  if N.Start() > ALimit then
    Exit;
  if N.Kind() = skParamList then
  begin
    InType := False;
    for Tok in N.Children() do
      if Tok.IsToken() then
        if Tok.Kind() = skColon then
          InType := True
        else if (Tok.Kind() = skSemi) or (Tok.Kind() = skRParen) then
          InType := False
        else if (Tok.Kind() = skIdent) and not InType then
        begin
          U.Offset := Tok.Start();
          U.Name := Tok.Text();
          AList.Add(U);
        end;
    Exit;
  end;
  if (N.Kind() = skNameRef) and not IsCallee(N) then
  begin
    for Tok in N.Children() do
      if Tok.IsToken() and (Tok.Kind() = skIdent) then
      begin
        U.Offset := Tok.Start();
        U.Name := Tok.Text();
        AList.Add(U);
      end;
    Exit;
  end;
  { Declarations name things; they are not uses. }
  if N.Kind() in [skVarSection, skConstSection, skTypeSection] then
    Exit;
  for C in N.Children() do
    if not C.IsToken() then
      CollectNames(C, ALimit, AList)
    else if (N.Kind() = skForStatement) and (C.Kind() = skIdent) and (C.Start() <= ALimit) then
    begin
      { The control variable: for I := ..., for var X in ... }
      U.Offset := C.Start();
      U.Name := C.Text();
      AList.Add(U);
    end;
end;

function InlineNames(ARoot: TGreen; const AText: string; AStopOffset: Int): TList<TNameUse>;
var
  Root, N, Routine: TSyntaxNode;
  LineEnd: Int;
begin
  Result := TList<TNameUse>.Create();
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  N := Root.TokenAt(AStopOffset);
  Routine := nil;
  while (N <> nil) and (Routine = nil) do
  begin
    if N.Kind() = skRoutineDecl then
      Routine := N;
    N := N.Parent();
  end;
  if Routine = nil then
    Exit;
  LineEnd := AStopOffset;
  while (LineEnd < Length(AText)) and (AText[LineEnd] <> 10) do
    LineEnd := LineEnd + 1;
  CollectNames(Routine, LineEnd, Result);
end;

end.
