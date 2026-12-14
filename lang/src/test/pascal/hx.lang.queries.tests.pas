{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.queries.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.tree, hx.lang.parser, hx.lang.queries;

type
  TQueryTests = class(TTestCase)
  published
    procedure TestSyntaxErrors;
    procedure TestExtendSelection;
    procedure TestCounterpart;
    procedure TestMatchingPair;
    procedure TestFoldRanges;
    procedure TestExpressionAt;
    procedure TestInlineNames;
    procedure TestStatementSwap;
  end;

implementation

const
  Src =
    'unit shapes;' + #10 +                                   { 0 }
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class' + #10 +
    '    function Area(): Float64;' + #10 +
    '    procedure Draw(N: Int); overload;' + #10 +
    '  end;' + #10 +
    'function Make(): TShape;' + #10 +
    'implementation' + #10 +
    'function TShape.Area(): Float64;' + #10 +
    'begin' + #10 +
    '  Result := Width * (Height + 1);' + #10 +
    'end;' + #10 +
    'procedure TShape.Draw(N: Int);' + #10 +
    'begin end;' + #10 +
    'function Make(): TShape; begin end;' + #10 +
    'end.';

function Sel(const AText: string; AStart, AEnd: Int): string;
begin
  Result := Copy(AText, AStart, AEnd - AStart);
end;

procedure TQueryTests.TestSyntaxErrors;
var
  E: TList<TSyntaxError>;
  S: string;
begin
  AssertEquals(0, SyntaxErrors(Parse(Src)).Count);
  S := 'program p;' + #10 + 'begin' + #10 + '  if X Y := 1;' + #10 + 'end.';
  E := SyntaxErrors(Parse(S));
  AssertTrue('found', E.Count >= 1);
  AssertEquals('Expected ''then''', E[0].Message);
  AssertEquals('where it was missing', Pos(' Y', S), E[0].Offset);
  S := 'program p;' + #10 + 'begin' + #10 + '  X := 1 ) ;' + #10 + 'end.';
  E := SyntaxErrors(Parse(S));
  AssertEquals('Unexpected '')''', E[0].Message);
  AssertEquals(1, E[0].Length);
  AssertEquals(Pos(')', S), E[0].Offset);
end;

procedure TQueryTests.TestExtendSelection;
var
  G: TGreen;
  A, B, C, D: Int;
begin
  G := Parse(Src);
  { From the caret in 'Height': the word, then Height + 1, then the
    parentheses, then the whole expression, then the assignment. }
  A := Pos('Height', Src) + 2;
  AssertTrue(ExtendSelection(G, A, A, C, D));
  AssertEquals('Height', Sel(Src, C, D));
  AssertTrue(ExtendSelection(G, C, D, C, D));
  AssertEquals('Height + 1', Sel(Src, C, D));
  AssertTrue(ExtendSelection(G, C, D, C, D));
  AssertEquals('(Height + 1)', Sel(Src, C, D));
  AssertTrue(ExtendSelection(G, C, D, C, D));
  AssertEquals('Width * (Height + 1)', Sel(Src, C, D));
  AssertTrue(ExtendSelection(G, C, D, C, D));
  AssertEquals('Result := Width * (Height + 1)', Sel(Src, C, D));
  B := 0;
  while ExtendSelection(G, C, D, C, D) do
    B := B + 1;
  AssertEquals('ends at the whole file', Src, Sel(Src, C, D));
end;

procedure TQueryTests.TestCounterpart;
var
  G: TGreen;
  At: Int;
begin
  G := Parse(Src);
  At := Counterpart(G, Pos('Area(): Float64;' + #10 + '    procedure', Src));
  AssertEquals('declaration to implementation', Pos('TShape.Area', Src), At);
  At := Counterpart(G, Pos('Result :=', Src));
  AssertEquals('from inside the body, back to the declaration', Pos('Area(): Float64;' + #10 + '    procedure', Src), At);
  At := Counterpart(G, Pos('Draw(N: Int); overload', Src));
  AssertEquals(Pos('TShape.Draw', Src), At);
  At := Counterpart(G, Pos('Make(): TShape;' + #10 + 'implementation', Src));
  AssertEquals('a unit routine', Pos('Make(): TShape; begin', Src), At);
  AssertEquals('nothing to go to', -1, Counterpart(G, 2));
end;

procedure TQueryTests.TestMatchingPair;
var
  G: TGreen;
  A, B, L, LA: Int;
  S: string;
begin
  S := 'program p;' + #10 + 'begin' + #10 + '  try X(1) finally Y end;' + #10 + 'end.';
  G := Parse(S);
  AssertTrue('on begin', MatchingPair(G, Pos('begin', S) + 2, A, B, LA, L));
  AssertEquals(Pos('begin', S), A);
  AssertEquals('begin is five bytes', 5, LA);
  AssertEquals('end three', 3, L);
  AssertEquals('its end', Pos('end.', S), B);
  AssertTrue('on that end', MatchingPair(G, Pos('end.', S), A, B, LA, L));
  AssertEquals(Pos('begin', S), A);
  AssertTrue('try and its end', MatchingPair(G, Pos('try', S), A, B, LA, L));
  AssertEquals(Pos('end;', S), B);
  AssertTrue('a bracket', MatchingPair(G, Pos('(1)', S), A, B, LA, L));
  AssertEquals(Pos(')', S), B);
  AssertEquals('one byte each', 1, LA);
  AssertEquals(1, L);
  AssertFalse('not on a pair', MatchingPair(G, Pos('X(', S), A, B, LA, L));
end;

function LineOf(const S: string; AOffset: Int): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to AOffset - 1 do
    if S[I] = 10 then
      Result := Result + 1;
end;

procedure TQueryTests.TestFoldRanges;
var
  S, Got: string;
  R: TList<TFoldRange>;
  I: Int;
begin
  S := 'unit u;' + #10 +                                  { 0 }
    'interface' + #10 +
    'uses' + #10 + '  a,' + #10 + '  b;' + #10 +           { 2..4 }
    'type' + #10 +
    '  T = class' + #10 + '    X: Int;' + #10 + '  end;' + #10 +  { 6..8 }
    'implementation' + #10 +
    '{ two' + #10 + '  lines }' + #10 +                    { 10..11 }
    'procedure P();' + #10 +                               { 12 }
    'begin' + #10 +                                        { 13 }
    '  try X; finally Y; end;' + #10 +                     { one line: none }
    'end;' + #10 +                                         { 15 }
    'procedure Q(); begin end;' + #10 +                    { one line: none }
    'end.';
  R := FoldRanges(Parse(S));
  Got := '';
  for I := 0 to R.Count - 1 do
    Got := Got + IntToStr(LineOf(S, R[I].Start)) + '-' + IntToStr(LineOf(S, R[I].EndOffset - 1)) + ' ';
  AssertEquals('uses, the class, the comment, the routine and its body',
    '2-4 6-8 10-11 12-15 13-15 ', Got);
end;

const
  Dbg =
    'unit dbg;' + #10 +
    'implementation' + #10 +
    'procedure Run(N: Int; P: TPoint);' + #10 +
    'var' + #10 +
    '  I, Total: Int;' + #10 +
    'begin' + #10 +
    '  Total := N * 2 + P.X;' + #10 +
    '  for I := 0 to N do' + #10 +
    '    Total := Total + Get(I).Y + Items[I].Size;' + #10 +
    '  WriteLn(Total);' + #10 +
    'end;' + #10 +
    'end.';

function ExprText(const AAt: string; ADelta: Int): string;
var
  S, L: Int;
begin
  if ExpressionAt(Parse(Dbg), Pos(AAt, Dbg) + ADelta, S, L) then
    Result := Copy(Dbg, S, L)
  else
    Result := '-';
end;

procedure TQueryTests.TestExpressionAt;
begin
  AssertEquals('a name', 'Total', ExprText('Total := N', 1));
  AssertEquals('N', ExprText('N * 2', 0));
  AssertEquals('a member chain up to the name', 'P.X', ExprText('P.X;', 2));
  AssertEquals('its owner alone', 'P', ExprText('P.X;', 0));
  AssertEquals('an index', 'Items[I].Size', ExprText('Size;', 1));
  AssertEquals('never a call: it would run', '-', ExprText('Get(I)', 0));
  AssertEquals('nor through one', '-', ExprText('Y + Items', 0));
  AssertEquals('nor a routine called', '-', ExprText('WriteLn', 2));
  AssertEquals('a parameter''s declaration', 'N', ExprText('N: Int', 0));
  AssertEquals('not a keyword', '-', ExprText('begin', 1));
end;

procedure TQueryTests.TestInlineNames;
var
  L: TList<TNameUse>;
  S: string;
  I, Stop: Int;
begin
  Stop := Pos('Total := Total', Dbg);
  L := InlineNames(Parse(Dbg), Dbg, Stop);
  S := '';
  for I := 0 to L.Count - 1 do
    S := S + IntToStr(LineOf(Dbg, L[I].Offset)) + ':' + L[I].Name + ' ';
  AssertEquals('the routine''s names up to the stop line, not past it; parameters too; no calls',
    '2:N 2:P 6:Total 6:N 6:P 7:I 7:N 8:Total 8:Total 8:I 8:Items 8:I ', S);
  AssertEquals('outside a routine: none', 0, InlineNames(Parse(Dbg), Dbg, Pos('unit', Dbg)).Count);
end;

{ The statement or declaration at a line and the one above or below it in
  the same list, as line ranges. }
function Swap(const AText: string; ALine: Int; AUp: Boolean): string;
var
  A1, L1, A2, L2, I, Off: Int;
begin
  Off := 0;
  I := 0;
  while I < ALine do
  begin
    if AText[Off] = 10 then
      I := I + 1;
    Off := Off + 1;
  end;
  while (AText[Off] = 32) do
    Off := Off + 1;
  if StatementSwap(Parse(AText), AText, Off, AUp, A1, L1, A2, L2) then
    Result := IntToStr(A1) + '-' + IntToStr(L1) + ' ' + IntToStr(A2) + '-' + IntToStr(L2)
  else
    Result := 'none';
end;

procedure TQueryTests.TestStatementSwap;
const
  Code =
    'procedure P;' + #10 +           { 0 }
    'begin' + #10 +
    '  A := 1;' + #10 +              { 2 }
    '  if A > 0 then' + #10 +        { 3 }
    '  begin' + #10 +
    '    B();' + #10 +               { 5 }
    '    C()' + #10 +                { 6 }
    '  end;' + #10 +
    '  D()' + #10 +                  { 8 }
    'end;' + #10 +
    'procedure Q;' + #10 +           { 10 }
    'begin' + #10 +
    'end;';
begin
  AssertEquals('down past the if', '2-2 3-7', Swap(Code, 2, False));
  AssertEquals('the if up', '2-2 3-7', Swap(Code, 3, True));
  AssertEquals('the if down', '3-7 8-8', Swap(Code, 3, False));
  AssertEquals('within the inner block', '5-5 6-6', Swap(Code, 6, True));
  AssertEquals('the first of its list', 'none', Swap(Code, 2, True));
  AssertEquals('the last of its list', 'none', Swap(Code, 8, False));
  AssertEquals('a routine past the next', '0-9 10-12', Swap(Code, 0, False));
end;

initialization
  RegisterTest(TQueryTests);
end.
