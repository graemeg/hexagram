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

initialization
  RegisterTest(TQueryTests);
end.
