{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.diff.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.diff;

type
  TDiffTests = class(TTestCase)
  private
    function Lines(const AText: string): TList<string>;
    function Script(ARuns: TList<TDiffRun>): string;
    function Apply(AOld, ANew: TList<string>; ARuns: TList<TDiffRun>): string;
    function Edits(ARuns: TList<TDiffRun>): Int;
  published
    procedure TestSplitLines;
    procedure TestIdenticalAndEmpty;
    procedure TestInsertDeleteReplace;
    procedure TestMyersExample;
    procedure TestRandomScriptsRebuildAndAreMinimal;
    procedure TestWords;
    procedure TestUnified;
    { Side by side: runs of deleted and inserted lines joined into one
      hunk, each a change, an insertion or a deletion. }
    procedure TestSideBySideHunks;
    procedure TestSideBySideOfEqualTexts;
    { Within a changed hunk, the words that differ on each side, by line
      and column; none for an insertion or a deletion. }
    procedure TestSideBySideWords;
    procedure TestSideBySideWordsAcrossLines;
    { Committing part of a file: the old text with the chosen hunks as the
      new text has them, the others as they were. }
    procedure TestPartialText;
    { A hunk's key is its lines, so it survives changes elsewhere. }
    procedure TestHunkKeys;
    procedure TestPartialTextKeepsLineEnds;
  end;

implementation

{ One line per character of AText, so 'abc' is three lines. }
function TDiffTests.Lines(const AText: string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 0 to Length(AText) - 1 do
    Result.Add(Copy(AText, I, 1));
end;

{ '=2 -1 +3' for Equal 2, Delete 1, Insert 3. }
function TDiffTests.Script(ARuns: TList<TDiffRun>): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to ARuns.Count - 1 do
  begin
    if Result <> '' then
      Result := Result + ' ';
    case ARuns[I].Kind of
      dkEqual: Result := Result + '=' + IntToStr(ARuns[I].OldCount);
      dkDelete: Result := Result + '-' + IntToStr(ARuns[I].OldCount);
      dkInsert: Result := Result + '+' + IntToStr(ARuns[I].NewCount);
    end;
  end;
end;

{ Rebuild the new sequence from the old one and the runs. }
function TDiffTests.Apply(AOld, ANew: TList<string>; ARuns: TList<TDiffRun>): string;
var
  I, J: Int;
  R: TDiffRun;
begin
  Result := '';
  for I := 0 to ARuns.Count - 1 do
  begin
    R := ARuns[I];
    case R.Kind of
      dkEqual:
        for J := 0 to R.OldCount - 1 do
          Result := Result + AOld[R.OldStart + J];
      dkInsert:
        for J := 0 to R.NewCount - 1 do
          Result := Result + ANew[R.NewStart + J];
    end;
  end;
end;

function TDiffTests.Edits(ARuns: TList<TDiffRun>): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to ARuns.Count - 1 do
    if ARuns[I].Kind <> dkEqual then
      Result := Result + ARuns[I].OldCount + ARuns[I].NewCount;
end;

{ Edits of a shortest script: N + M - 2 * LCS, by dynamic programming. }
function ShortestEdits(const A, B: string): Int;
var
  T: array of Int;
  I, J, W: Int;
begin
  W := Length(B) + 1;
  SetLength(T, (Length(A) + 1) * W);
  for I := Length(A) - 1 downto 0 do
    for J := Length(B) - 1 downto 0 do
      if A[I] = B[J] then
        T[I * W + J] := T[(I + 1) * W + J + 1] + 1
      else if T[(I + 1) * W + J] > T[I * W + J + 1] then
        T[I * W + J] := T[(I + 1) * W + J]
      else
        T[I * W + J] := T[I * W + J + 1];
  Result := Length(A) + Length(B) - 2 * T[0];
end;

procedure TDiffTests.TestSplitLines;
var
  L: TList<string>;
begin
  L := SplitLines('a' + #10 + 'b' + #13#10 + 'c');
  AssertEquals(3, L.Count);
  AssertEquals('b', L[1]);
  AssertEquals('a final line break ends the last line', 2, SplitLines('a' + #10 + 'b' + #10).Count);
  AssertEquals(0, SplitLines('').Count);
  AssertEquals(1, SplitLines(#10).Count);
end;

procedure TDiffTests.TestIdenticalAndEmpty;
begin
  AssertEquals('=3', Script(DiffLines(Lines('abc'), Lines('abc'))));
  AssertEquals('', Script(DiffLines(Lines(''), Lines(''))));
  AssertEquals('+2', Script(DiffLines(Lines(''), Lines('ab'))));
  AssertEquals('-2', Script(DiffLines(Lines('ab'), Lines(''))));
end;

procedure TDiffTests.TestInsertDeleteReplace;
var
  R: TList<TDiffRun>;
begin
  AssertEquals('=2 +1 =2', Script(DiffLines(Lines('abde'), Lines('abcde'))));
  AssertEquals('=1 -2 =1', Script(DiffLines(Lines('abcd'), Lines('ad'))));
  R := DiffLines(Lines('axc'), Lines('ayc'));
  AssertEquals('a replacement deletes then inserts', '=1 -1 +1 =1', Script(R));
  AssertEquals(1, R[1].OldStart);
  AssertEquals(1, R[2].NewStart);
  AssertEquals('positions run on', 2, R[3].OldStart);
end;

procedure TDiffTests.TestMyersExample;
var
  A, B: TList<string>;
  R: TList<TDiffRun>;
begin
  { The example of Myers' paper: D = 5. }
  A := Lines('abcabba');
  B := Lines('cbabac');
  R := DiffLines(A, B);
  AssertEquals(5, Edits(R));
  AssertEquals('cbabac', Apply(A, B, R));
end;

procedure TDiffTests.TestRandomScriptsRebuildAndAreMinimal;
var
  Seed: UInt32;
  N, I, Len: Int;
  SA, SB: string;
  R: TList<TDiffRun>;

  function Next(AMax: Int): Int;
  begin
    Seed := Seed * 1103515245 + 12345;
    Result := Int((Seed shr 16) mod UInt32(AMax));
  end;

begin
  Seed := 42;
  for N := 1 to 300 do
  begin
    SA := '';
    SB := '';
    Len := Next(25);
    for I := 1 to Len do
      SA := SA + Chr(Ord('a') + Next(4));
    Len := Next(25);
    for I := 1 to Len do
      SB := SB + Chr(Ord('a') + Next(4));
    R := DiffLines(Lines(SA), Lines(SB));
    AssertEquals('rebuilds ' + SA + ' -> ' + SB, SB, Apply(Lines(SA), Lines(SB), R));
    AssertEquals('shortest for ' + SA + ' -> ' + SB, ShortestEdits(SA, SB), Edits(R));
  end;
end;

procedure TDiffTests.TestWords;
var
  R: TList<TDiffRun>;
begin
  R := DiffWords('the quick brown fox', 'the slow brown fox');
  AssertEquals('=4 -5 +4 =10', Script(R));
  AssertEquals('byte offsets in the old text', 4, R[1].OldStart);
  AssertEquals('and in the new', 4, R[2].NewStart);
  AssertEquals('=6', Script(DiffWords('a, b.c', 'a, b.c')));
  AssertEquals('punctuation is its own word', '=4 -1 +1', Script(DiffWords('a, b.', 'a, b;')));
end;

function Numbered(ACount: Int; AChanged: Int; const AWith: string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 1 to ACount do
    if I = AChanged then
      Result.Add(AWith)
    else
      Result.Add('line ' + IntToStr(I));
end;

procedure TDiffTests.TestUnified;
var
  Old, New_: TList<string>;
begin
  { Changes whose contexts meet make one hunk. }
  Old := SplitLines('one' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10 + 'five' + #10);
  New_ := SplitLines('one' + #10 + 'TWO' + #10 + 'three' + #10 + 'four' + #10 + 'five' + #10 + 'six' + #10);
  AssertEquals(
    '--- a.pas' + #10 +
    '+++ b.pas' + #10 +
    '@@ -1,5 +1,6 @@' + #10 +
    ' one' + #10 + '-two' + #10 + '+TWO' + #10 + ' three' + #10 + ' four' + #10 + ' five' + #10 + '+six' + #10,
    UnifiedDiff('a.pas', 'b.pas', Old, New_, 3));
  { Distant changes make two. }
  Old := Numbered(15, 0, '');
  New_ := Numbered(15, 2, 'changed');
  New_[13] := 'also';
  AssertEquals(
    '--- a' + #10 + '+++ b' + #10 +
    '@@ -1,5 +1,5 @@' + #10 +
    ' line 1' + #10 + '-line 2' + #10 + '+changed' + #10 + ' line 3' + #10 + ' line 4' + #10 + ' line 5' + #10 +
    '@@ -11,5 +11,5 @@' + #10 +
    ' line 11' + #10 + ' line 12' + #10 + ' line 13' + #10 + '-line 14' + #10 + '+also' + #10 + ' line 15' + #10,
    UnifiedDiff('a', 'b', Old, New_, 3));
  AssertEquals('no changes, no output', '', UnifiedDiff('a', 'b', Old, Old, 3));
end;

procedure TDiffTests.TestSideBySideHunks;
var
  S: TSideBySide;
begin
  S := SideBySide('a' + #10 + 'b' + #10 + 'c' + #10 + 'd' + #10 + 'e' + #10 + 'f' + #10,
    'a' + #10 + 'B' + #10 + 'c' + #10 + 'x' + #10 + 'y' + #10 + 'd' + #10 + 'f' + #10);
  AssertEquals('hunks', 3, S.Hunks.Count);
  AssertEquals('changed old', 1, S.Hunks[0].OldLine);
  AssertEquals('changed old count', 1, S.Hunks[0].OldCount);
  AssertEquals('changed new', 1, S.Hunks[0].NewLine);
  AssertEquals('changed new count', 1, S.Hunks[0].NewCount);
  AssertEquals('inserted at', 3, S.Hunks[1].OldLine);
  AssertEquals('inserted none old', 0, S.Hunks[1].OldCount);
  AssertEquals('inserted new', 3, S.Hunks[1].NewLine);
  AssertEquals('inserted two', 2, S.Hunks[1].NewCount);
  AssertEquals('deleted old', 4, S.Hunks[2].OldLine);
  AssertEquals('deleted one', 1, S.Hunks[2].OldCount);
  AssertEquals('deleted before', 6, S.Hunks[2].NewLine);
  AssertEquals('deleted none new', 0, S.Hunks[2].NewCount);
  AssertEquals('b to B', 1, S.OldWords.Count);
  AssertEquals('no words of an insertion or deletion', 1, S.NewWords.Count);
end;

procedure TDiffTests.TestSideBySideOfEqualTexts;
var
  S: TSideBySide;
begin
  S := SideBySide('a' + #10 + 'b', 'a' + #10 + 'b');
  AssertEquals(0, S.Hunks.Count);
  AssertEquals(0, S.OldWords.Count);
  S := SideBySide('', 'a' + #10);
  AssertEquals('all inserted', 1, S.Hunks.Count);
  AssertEquals(0, S.Hunks[0].OldCount);
  AssertEquals(1, S.Hunks[0].NewCount);
end;

procedure TDiffTests.TestSideBySideWords;
var
  S: TSideBySide;
begin
  S := SideBySide('begin' + #10 + '  x := Foo(1);' + #10 + 'end.', 'begin' + #10 + '  x := Bar(1, 2);' + #10 + 'end.');
  AssertEquals(1, S.Hunks.Count);
  AssertEquals('old words', 1, S.OldWords.Count);
  AssertEquals(1, S.OldWords[0].Line);
  AssertEquals(7, S.OldWords[0].Col);
  AssertEquals(3, S.OldWords[0].Length);
  AssertEquals('new words: Bar and the second argument', 2, S.NewWords.Count);
  AssertEquals(7, S.NewWords[0].Col);
  AssertEquals(3, S.NewWords[0].Length);
  AssertEquals(12, S.NewWords[1].Col);
  AssertEquals(3, S.NewWords[1].Length);
end;

procedure TDiffTests.TestSideBySideWordsAcrossLines;
var
  S: TSideBySide;
begin
  S := SideBySide('a b' + #10 + 'c d' + #10, 'a B' + #10 + 'c D' + #10);
  AssertEquals(1, S.Hunks.Count);
  AssertEquals(2, S.OldWords.Count);
  AssertEquals(0, S.OldWords[0].Line);
  AssertEquals(2, S.OldWords[0].Col);
  AssertEquals(1, S.OldWords[1].Line);
  AssertEquals(2, S.OldWords[1].Col);
  AssertEquals(1, S.NewWords[1].Line);
  AssertEquals(1, S.NewWords[1].Length);
end;

const
  POld = 'a'#10'b'#10'c'#10'd'#10'e'#10'f'#10;
  PNew = 'a'#10'B'#10'c'#10'x'#10'y'#10'd'#10'f'#10;

function Keys(const A: array of string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 0 to Length(A) - 1 do
    Result.Add(A[I]);
end;

procedure TDiffTests.TestPartialText;
var
  K: TList<string>;
begin
  K := HunkKeys(POld, PNew);
  AssertEquals('three hunks', 3, K.Count);
  AssertEquals('none left out: the new text', PNew, PartialText(POld, PNew, Keys([])));
  AssertEquals('all left out: the old text', POld, PartialText(POld, PNew, K));
  AssertEquals('without the insertion', 'a'#10'B'#10'c'#10'd'#10'f'#10, PartialText(POld, PNew, Keys([K[1]])));
  AssertEquals('without the change', 'a'#10'b'#10'c'#10'x'#10'y'#10'd'#10'f'#10,
    PartialText(POld, PNew, Keys([K[0]])));
  AssertEquals('without the deletion', 'a'#10'B'#10'c'#10'x'#10'y'#10'd'#10'e'#10'f'#10,
    PartialText(POld, PNew, Keys([K[2]])));
end;

procedure TDiffTests.TestHunkKeys;
var
  K, K2: TList<string>;
begin
  K := HunkKeys(POld, PNew);
  K2 := HunkKeys(POld, 'a'#10'B'#10'c'#10'x'#10'y'#10'd'#10'e'#10'f'#10'g'#10);
  AssertEquals('the same change, the same key', K[0], K2[0]);
  AssertEquals('the same insertion', K[1], K2[1]);
  AssertTrue('a different hunk', K[2] <> K2[2]);
end;

procedure TDiffTests.TestPartialTextKeepsLineEnds;
begin
  AssertEquals('CR LF kept', 'a'#13#10'B'#13#10'c'#13#10,
    PartialText('a'#13#10'b'#13#10'c'#13#10, 'a'#13#10'B'#13#10'c'#13#10'd'#13#10,
      Keys([HunkKeys('a'#13#10'b'#13#10'c'#13#10, 'a'#13#10'B'#13#10'c'#13#10'd'#13#10)[1]])));
  AssertEquals('a line after a last one without a break', 'a'#10'b',
    PartialText('a', 'a'#10'b', Keys([])));
end;

initialization
  RegisterTest(TDiffTests);
end.
