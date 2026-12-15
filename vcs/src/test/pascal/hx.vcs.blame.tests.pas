{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.blame.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.vcs.changes, hx.vcs.blame;

type
  TBlameTests = class(TTestCase)
  private
    function MapText(const ABase, ACurrent: string): string;
  published
    procedure TestParseGroupsAndRepeats;
    procedure TestParseOutOfOrderGroups;
    procedure TestUncommittedLines;
    procedure TestCommitHashes;
    procedure TestParseNothing;
    procedure TestBaseLinesUnchanged;
    procedure TestBaseLinesAddedModifiedDeleted;
    procedure TestBaseLinesEveryEditOfRandomTexts;
  end;

implementation

var
  Seed: UInt32;

function Rnd(N: Int): Int;
begin
  Seed := Seed * 1664525 + 1013904223;
  Result := Int((Seed shr 16) mod UInt32(N));
end;

const
  ShaA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  ShaB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  ShaZ = '0000000000000000000000000000000000000000';

function Meta(const ASha, AAuthor, ATime, ATz, ASummary: string): string;
begin
  Result := 'author ' + AAuthor + #10 + 'author-mail <' + LowerCase(AAuthor) + '@x>' + #10 +
    'author-time ' + ATime + #10 + 'author-tz ' + ATz + #10 +
    'committer C' + #10 + 'committer-mail <c@x>' + #10 + 'committer-time ' + ATime + #10 +
    'committer-tz +0000' + #10 + 'summary ' + ASummary + #10;
end;

procedure TBlameTests.TestParseGroupsAndRepeats;
var
  B: TBlame;
begin
  B := ParseBlame(
    ShaA + ' 1 1 2' + #10 + Meta(ShaA, 'Ann', '100', '+0100', 'first') + 'filename f.pas' + #10 + #9 + 'l1' + #10 +
    ShaA + ' 2 2' + #10 + 'filename f.pas' + #10 + #9 + 'l2' + #10 +
    ShaB + ' 1 3 1' + #10 + Meta(ShaB, 'Bob', '200', '-0500', 'second') +
    'previous ' + ShaA + ' f.pas' + #10 + 'filename f.pas' + #10 + #9 + 'author l3' + #10);
  AssertEquals(3, B.Lines.Count);
  AssertEquals(ShaA, B.Lines[0].Hash);
  AssertTrue('a repeated commit is the same entry', B.Lines[0] = B.Lines[1]);
  AssertEquals('Ann', B.Lines[1].Author);
  AssertEquals('the mail without its brackets', 'ann@x', B.Lines[0].AuthorMail);
  AssertEquals(Int64(100), B.Lines[0].AuthorTime);
  AssertEquals(60, B.Lines[0].AuthorTz);
  AssertEquals('first', B.Lines[0].Summary);
  AssertEquals('Bob', B.Lines[2].Author);
  AssertEquals(-300, B.Lines[2].AuthorTz);
  AssertEquals('a line''s text is never a field', 'second', B.Lines[2].Summary);
  AssertEquals('its line in that commit', 0, B.OriginalLines[2]);
end;

procedure TBlameTests.TestParseOutOfOrderGroups;
var
  B: TBlame;
begin
  B := ParseBlame(
    ShaB + ' 5 2 1' + #10 + Meta(ShaB, 'Bob', '200', '+0000', 's') + 'filename f' + #10 + #9 + 'two' + #10 +
    ShaA + ' 1 1 1' + #10 + Meta(ShaA, 'Ann', '100', '+0000', 's') + 'filename f' + #10 + #9 + 'one' + #10);
  AssertEquals(2, B.Lines.Count);
  AssertEquals('by final line', ShaA, B.Lines[0].Hash);
  AssertEquals(ShaB, B.Lines[1].Hash);
  AssertEquals(4, B.OriginalLines[1]);
end;

procedure TBlameTests.TestUncommittedLines;
var
  B: TBlame;
begin
  B := ParseBlame(ShaZ + ' 1 1 1' + #10 + Meta(ShaZ, 'Not Committed Yet', '300', '+0000', 'Version of f') +
    'filename f' + #10 + #9 + 'x' + #10);
  AssertTrue(B.Lines[0].Uncommitted());
  AssertEquals(0, B.CommitHashes().Count);
end;

procedure TBlameTests.TestCommitHashes;
var
  B: TBlame;
  H: TList<string>;
begin
  B := ParseBlame(
    ShaB + ' 1 1 1' + #10 + Meta(ShaB, 'Bob', '200', '+0000', 's') + 'filename f' + #10 + #9 + '1' + #10 +
    ShaA + ' 1 2 1' + #10 + Meta(ShaA, 'Ann', '100', '+0000', 's') + 'filename f' + #10 + #9 + '2' + #10 +
    ShaB + ' 2 3 1' + #10 + 'filename f' + #10 + #9 + '3' + #10);
  H := B.CommitHashes();
  AssertEquals('each once, in the order of the lines', 2, H.Count);
  AssertEquals(ShaB, H[0]);
  AssertEquals(ShaA, H[1]);
end;

procedure TBlameTests.TestParseNothing;
begin
  AssertEquals(0, ParseBlame('').Lines.Count);
  AssertEquals('not porcelain', 0, ParseBlame('fatal: no such path' + #10).Lines.Count);
end;

{ Each current line's base line, as 'b0 b1 - b3', '-' for none. }
function TBlameTests.MapText(const ABase, ACurrent: string): string;
var
  M: TLineMap;
  I, N: Int;
begin
  N := 0;
  for I := 0 to Length(ACurrent) - 1 do
    if ACurrent[I] = 10 then
      N := N + 1;
  M := BaseLines(LineChanges(ABase, ACurrent), N);
  Result := '';
  for I := 0 to Length(M) - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    if M[I] < 0 then
      Result := Result + '-'
    else
      Result := Result + IntToStr(M[I]);
  end;
end;

procedure TBlameTests.TestBaseLinesUnchanged;
begin
  AssertEquals('0 1 2', MapText('a' + #10 + 'b' + #10 + 'c' + #10, 'a' + #10 + 'b' + #10 + 'c' + #10));
end;

procedure TBlameTests.TestBaseLinesAddedModifiedDeleted;
const
  Base = 'a' + #10 + 'b' + #10 + 'c' + #10 + 'd' + #10;
begin
  AssertEquals('an added line', '0 - 1 2 3', MapText(Base, 'a' + #10 + 'new' + #10 + 'b' + #10 + 'c' + #10 + 'd' + #10));
  AssertEquals('a modified line', '0 - 2 3', MapText(Base, 'a' + #10 + 'B' + #10 + 'c' + #10 + 'd' + #10));
  AssertEquals('deleted lines', '0 3', MapText(Base, 'a' + #10 + 'd' + #10));
  AssertEquals('at the end', '0 1 2 3 -', MapText(Base, Base + 'e' + #10));
  AssertEquals('all new', '- -', MapText('', 'x' + #10 + 'y' + #10));
end;

{ Every line mapped to a base line has the base's text there, and every
  base line that survives unchanged is mapped once, in order. }
procedure TBlameTests.TestBaseLinesEveryEditOfRandomTexts;
var
  Run, I, N, Prev: Int;
  BaseL, CurL: TList<string>;
  Base, Cur: string;
  M: TLineMap;
begin
  Seed := 7;
  for Run := 1 to 300 do
  begin
    BaseL := TList<string>.Create();
    CurL := TList<string>.Create();
    N := Rnd(12);
    for I := 0 to N - 1 do
      BaseL.Add(IntToStr(Rnd(4)));
    for I := 0 to BaseL.Count - 1 do
    begin
      if Rnd(4) = 0 then
        CurL.Add('n' + IntToStr(Rnd(3)));
      if Rnd(5) <> 0 then
        CurL.Add(BaseL[I]);
    end;
    Base := '';
    for I := 0 to BaseL.Count - 1 do
      Base := Base + BaseL[I] + #10;
    Cur := '';
    for I := 0 to CurL.Count - 1 do
      Cur := Cur + CurL[I] + #10;
    M := BaseLines(LineChanges(Base, Cur), CurL.Count);
    AssertEquals(CurL.Count, Length(M));
    Prev := -1;
    for I := 0 to Length(M) - 1 do
      if M[I] >= 0 then
      begin
        AssertEquals('the same text', BaseL[M[I]], CurL[I]);
        AssertTrue('in order', M[I] > Prev);
        Prev := M[I];
      end;
  end;
end;

initialization
  RegisterTest(TBlameTests);

end.
