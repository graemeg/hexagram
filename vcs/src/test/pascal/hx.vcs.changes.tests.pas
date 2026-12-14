{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.changes.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.vcs.changes;

type
  TLineChangeTests = class(TTestCase)
  private
    function Describe(L: TList<TLineChange>): string;
  published
    procedure TestNoChange;
    procedure TestAddedLines;
    procedure TestModifiedLines;
    procedure TestDeletedLines;
    procedure TestDeletedAtTheEnd;
    procedure TestSeveralChanges;
    procedure TestChangeAtLine;
    procedure TestRollbackEachKind;
    procedure TestRollbackOneOfSeveral;
    procedure TestRollbackAtTheEndWithoutALineBreak;
    procedure TestBaseText;
    procedure TestNextAndPreviousChange;
    procedure TestRollingBackEveryChangeGivesTheBase;
  end;

implementation

const
  Base = 'one' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10;

{ 'A2+1 M0+2' : kind, first line (0-based) and count in the current text;
  a deletion shows the line it precedes and how many base lines went. }
function TLineChangeTests.Describe(L: TList<TLineChange>): string;
var
  I: Int;
  C: TLineChange;
begin
  Result := '';
  for I := 0 to L.Count - 1 do
  begin
    C := L[I];
    if Result <> '' then
      Result := Result + ' ';
    case C.Kind of
      lcAdded: Result := Result + 'A' + IntToStr(C.Line) + '+' + IntToStr(C.Count);
      lcModified: Result := Result + 'M' + IntToStr(C.Line) + '+' + IntToStr(C.Count);
      lcDeleted: Result := Result + 'D' + IntToStr(C.Line) + '-' + IntToStr(C.BaseCount);
    end;
  end;
end;

procedure TLineChangeTests.TestNoChange;
begin
  AssertEquals('', Describe(LineChanges(Base, Base)));
end;

procedure TLineChangeTests.TestAddedLines;
begin
  AssertEquals('A1+2',
    Describe(LineChanges(Base, 'one' + #10 + 'new' + #10 + 'new2' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10)));
end;

procedure TLineChangeTests.TestModifiedLines;
var
  L: TList<TLineChange>;
begin
  L := LineChanges(Base, 'ONE' + #10 + 'TWO' + #10 + 'three' + #10 + 'four' + #10);
  AssertEquals('M0+2', Describe(L));
  { The base lines it replaced, for "show diff" and "rollback". }
  AssertEquals(0, L[0].BaseLine);
  AssertEquals(2, L[0].BaseCount);
end;

procedure TLineChangeTests.TestDeletedLines;
var
  L: TList<TLineChange>;
begin
  L := LineChanges(Base, 'one' + #10 + 'four' + #10);
  AssertEquals('D1-2', Describe(L));
  AssertEquals(1, L[0].BaseLine);
  AssertEquals(0, L[0].Count);
end;

procedure TLineChangeTests.TestDeletedAtTheEnd;
begin
  AssertEquals('D2-2', Describe(LineChanges(Base, 'one' + #10 + 'two' + #10)));
end;

procedure TLineChangeTests.TestSeveralChanges;
begin
  { A modification wider than what it replaced is one modified run. }
  AssertEquals('M0+1 M2+3',
    Describe(LineChanges(Base, 'ONE' + #10 + 'two' + #10 + 'x' + #10 + 'y' + #10 + 'z' + #10)));
end;

procedure TLineChangeTests.TestChangeAtLine;
var
  L: TList<TLineChange>;
begin
  L := LineChanges(Base, 'one' + #10 + 'TWO' + #10 + 'three' + #10 + 'four' + #10);
  AssertEquals(-1, ChangeAtLine(L, 0));
  AssertEquals(0, ChangeAtLine(L, 1));
  AssertEquals(-1, ChangeAtLine(L, 2));
  { A deletion belongs to the line it precedes. }
  L := LineChanges(Base, 'one' + #10 + 'four' + #10);
  AssertEquals(0, ChangeAtLine(L, 1));
end;

{ ACurrent with AEdit applied. }
function Applied(const ACurrent: string; const AEdit: TTextEdit): string;
begin
  Result := Copy(ACurrent, 0, AEdit.Start) + AEdit.Text +
    Copy(ACurrent, AEdit.Stop, Length(ACurrent) - AEdit.Stop);
end;

procedure TLineChangeTests.TestRollbackEachKind;
var
  Current: string;
  L: TList<TLineChange>;
begin
  { Modified, added, deleted: each rolled back gives HEAD's text. }
  Current := 'ONE' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10;
  L := LineChanges(Base, Current);
  AssertEquals(Base, Applied(Current, RollbackEdit(Current, Base, L[0])));
  Current := 'one' + #10 + 'two' + #10 + 'new' + #10 + 'three' + #10 + 'four' + #10;
  L := LineChanges(Base, Current);
  AssertEquals(Base, Applied(Current, RollbackEdit(Current, Base, L[0])));
  Current := 'one' + #10 + 'four' + #10;
  L := LineChanges(Base, Current);
  AssertEquals(Base, Applied(Current, RollbackEdit(Current, Base, L[0])));
end;

procedure TLineChangeTests.TestRollbackOneOfSeveral;
var
  Current, After: string;
  L: TList<TLineChange>;
begin
  Current := 'ONE' + #10 + 'two' + #10 + 'four' + #10 + 'five' + #10;
  L := LineChanges(Base, Current);
  AssertEquals('M0+1 D2-1 A3+1', Describe(L));
  After := Applied(Current, RollbackEdit(Current, Base, L[1]));
  AssertEquals('ONE' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10 + 'five' + #10, After);
  AssertEquals('the others stay', 'M0+1 A4+1', Describe(LineChanges(Base, After)));
end;

procedure TLineChangeTests.TestRollbackAtTheEndWithoutALineBreak;
var
  Current: string;
  L: TList<TLineChange>;
begin
  { The last line changed and lost its line break. }
  Current := 'one' + #10 + 'two' + #10 + 'three' + #10 + 'FOUR';
  L := LineChanges(Base, Current);
  AssertEquals(Base, Applied(Current, RollbackEdit(Current, Base, L[0])));
  { Lines added after a last line without one. }
  Current := 'one' + #10 + 'two';
  L := LineChanges('one' + #10 + 'two', 'one' + #10 + 'two' + #10 + 'three');
  AssertEquals('one' + #10 + 'two', Applied('one' + #10 + 'two' + #10 + 'three',
    RollbackEdit('one' + #10 + 'two' + #10 + 'three', 'one' + #10 + 'two', L[0])));
  { Lines deleted after a last line that now has no line break. }
  L := LineChanges('one' + #10 + 'two' + #10 + 'three', 'one' + #10 + 'two');
  AssertEquals('one' + #10 + 'two' + #10 + 'three', Applied('one' + #10 + 'two',
    RollbackEdit('one' + #10 + 'two', 'one' + #10 + 'two' + #10 + 'three', L[0])));
end;

procedure TLineChangeTests.TestBaseText;
var
  Current: string;
  L: TList<TLineChange>;
begin
  Current := 'one' + #10 + 'TWO' + #10 + 'THREE' + #10 + 'four' + #10;
  L := LineChanges(Base, Current);
  AssertEquals('HEAD''s lines, without the last line break', 'two' + #10 + 'three', BaseText(Base, L[0]));
  L := LineChanges(Base, Base + 'five' + #10);
  AssertEquals('an addition had none', '', BaseText(Base, L[0]));
end;

procedure TLineChangeTests.TestNextAndPreviousChange;
var
  L: TList<TLineChange>;
begin
  { Changes at lines 0, 2 and 5. }
  L := LineChanges('a' + #10 + 'b' + #10 + 'c' + #10 + 'd' + #10 + 'e' + #10 + 'f' + #10,
    'A' + #10 + 'b' + #10 + 'C' + #10 + 'd' + #10 + 'e' + #10 + 'F' + #10);
  AssertEquals(3, L.Count);
  AssertEquals(1, NextChange(L, 0));
  AssertEquals(1, NextChange(L, 1));
  AssertEquals(2, NextChange(L, 3));
  AssertEquals('wraps', 0, NextChange(L, 5));
  AssertEquals(1, PreviousChange(L, 5));
  AssertEquals(0, PreviousChange(L, 2));
  AssertEquals('wraps', 2, PreviousChange(L, 0));
  AssertEquals('none', -1, NextChange(TList<TLineChange>.Create(), 0));
end;

var
  Seed: UInt32;

{ 0 .. N - 1, from a fixed sequence (a linear congruential generator). }
function Rand(N: Int): Int;
begin
  Seed := Seed * 1664525 + 1013904223;
  Result := Int((Seed shr 16) mod UInt32(N));
end;

{ Lines drawn from a few words, so diffs find common lines; ending with a
  line break or not. }
function RandomText(): string;
var
  I, N: Int;
begin
  Result := '';
  N := Rand(7);
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      Result := Result + #10;
    Result := Result + Copy('abcde', Rand(5), 1);
  end;
  if (N > 0) and (Rand(2) = 0) then
    Result := Result + #10;
end;

function EndsWithBreak(const S: string): Boolean;
begin
  Result := (S <> '') and (S[Length(S) - 1] = 10);
end;

{ S without a final line break. }
function Trimmed(const S: string): string;
begin
  if EndsWithBreak(S) then
    Result := Copy(S, 0, Length(S) - 1)
  else
    Result := S;
end;

function Escaped(const S: string): string;
var
  I: Int;
begin
  Result := '"';
  for I := 0 to Length(S) - 1 do
    if S[I] = 10 then
      Result := Result + '|'
    else
      Result := Result + Copy(S, I, 1);
  Result := Result + '"';
end;

procedure TLineChangeTests.TestRollingBackEveryChangeGivesTheBase;
var
  Round, Steps, K: Int;
  B, Current, Trail, Original: string;
  L: TList<TLineChange>;
begin
  Seed := 20261214;
  for Round := 1 to 2000 do
  begin
    B := RandomText();
    Current := RandomText();
    Original := Current;
    Trail := Escaped(Current);
    Steps := 0;
    L := LineChanges(B, Current);
    while (L.Count > 0) and (Steps < 20) do
    begin
      { Any one of them, not always the first. }
      K := Rand(L.Count);
      Trail := Trail + ' [' + Describe(L) + ' #' + IntToStr(K) + '] ';
      Current := Applied(Current, RollbackEdit(Current, B, L[K]));
      Trail := Trail + Escaped(Current);
      L := LineChanges(B, Current);
      Steps := Steps + 1;
    end;
    { The same lines as the base.  A final line break is not a line, so
      no change marks it: the text ends as the base does, or as it did. }
    AssertEquals('round ' + IntToStr(Round) + ' base ' + Escaped(B) + ': ' + Trail,
      Escaped(Trimmed(B)), Escaped(Trimmed(Current)));
    AssertTrue('round ' + IntToStr(Round) + ' its last line break',
      (Current = B) or (EndsWithBreak(Current) = EndsWithBreak(Original)));
  end;
end;

initialization
  RegisterTest(TLineChangeTests);
end.
