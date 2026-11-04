{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.fuzz.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  hx.lang.syntax, hx.lang.lexer, hx.lang.tree, hx.lang.parser, hx.lang.fuzz;

type
  TFuzzTests = class(TTestCase)
  published
    procedure TestOneTokenChanges;
    procedure TestSameSeedSameMutation;
    procedure TestBothKindsHappen;
    procedure TestNothingToMutate;
    procedure TestMutantsParseAndRoundTrip;
  end;

implementation

const
  Src = 'program p;' + #10 + 'begin' + #10 + '  { note }' + #10 + '  X := Y(1) + 2;' + #10 + 'end.';

{ The non-trivia tokens' texts, in order. }
function Words(const S: string): TList<string>;
var
  T: TList<TLexToken>;
  I: Int;
begin
  Result := TList<string>.Create();
  T := Lex(S);
  for I := 0 to T.Count - 1 do
    if not IsTrivia(T[I].Kind) then
      Result.Add(Copy(S, T[I].Start, T[I].Len));
end;

procedure TFuzzTests.TestOneTokenChanges;
var
  Seed: UInt32;
  M: TMutation;
  I: Int;
  Before, After: TList<string>;
begin
  Before := Words(Src);
  Seed := 1;
  for I := 1 to 50 do
  begin
    M := Mutate(Src, Seed);
    After := Words(M.Text);
    AssertTrue('changed: ' + M.Description, M.Text <> Src);
    { The neighbours of a deleted or inserted token may merge (deleting
      '(' from Y(1) leaves Y1), so counts move by one or two. }
    if M.Kind = mkDelete then
      AssertTrue('fewer tokens: ' + M.Description,
        (After.Count < Before.Count) and (After.Count >= Before.Count - 2))
    else
      AssertTrue('at most one more: ' + M.Description,
        (After.Count <= Before.Count + 1) and (After.Count >= Before.Count - 1));
    AssertTrue('the comment is trivia, never touched: ' + M.Description, Pos('{ note }', M.Text) >= 0);
    AssertEquals('the edit it describes', M.Text,
      Copy(Src, 0, M.Start) + Copy(M.Text, M.Start, M.Inserted) + Copy(Src, M.Start + M.Removed, Length(Src)));
  end;
end;

procedure TFuzzTests.TestSameSeedSameMutation;
var
  A, B: UInt32;
begin
  A := 42;
  B := 42;
  AssertEquals(Mutate(Src, A).Text, Mutate(Src, B).Text);
  AssertEquals('the seed advances alike', Int(A), Int(B));
  AssertTrue('and the next differs', Mutate(Src, A).Text <> Mutate(Src, A).Text);
end;

procedure TFuzzTests.TestBothKindsHappen;
var
  Seed: UInt32;
  I, Deletes, Inserts: Int;
begin
  Seed := 7;
  Deletes := 0;
  Inserts := 0;
  for I := 1 to 100 do
    if Mutate(Src, Seed).Kind = mkDelete then
      Deletes := Deletes + 1
    else
      Inserts := Inserts + 1;
  AssertTrue('deletions', Deletes > 10);
  AssertTrue('insertions', Inserts > 10);
end;

procedure TFuzzTests.TestNothingToMutate;
var
  Seed: UInt32;
  M: TMutation;
begin
  Seed := 3;
  M := Mutate('  { only trivia }' + #10, Seed);
  AssertTrue(M.Kind = mkNone);
  AssertEquals('  { only trivia }' + #10, M.Text);
end;

procedure TFuzzTests.TestMutantsParseAndRoundTrip;
var
  Seed: UInt32;
  M: TMutation;
  I: Int;
begin
  Seed := 11;
  for I := 1 to 200 do
  begin
    M := Mutate(Src, Seed);
    AssertEquals('round trip: ' + M.Description, M.Text, GreenText(Parse(M.Text)));
  end;
end;

initialization
  RegisterTest(TFuzzTests);
end.
