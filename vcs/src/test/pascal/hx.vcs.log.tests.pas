{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.log.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.vcs.log;

type
  TCommitLogTests = class(TTestCase)
  published
    procedure TestParseOneCommit;
    procedure TestParseSeveralWithBodiesAndMerges;
    procedure TestParseARootCommit;
    procedure TestParseNothing;
    procedure TestRefs;
    procedure TestTimeZone;
    procedure TestFormatDate;
    procedure TestFormatDateBeforeTheEpochAndLeapDays;
    procedure TestNameStatus;
    procedure TestNameStatusRenameAndCopy;
    procedure TestMatches;
    procedure TestShortName;
  end;

implementation

const
  US = #31;
  RS = #30;

{ One record as LogFormat writes it, git's line break after it included. }
function Rec(const AHash, AParents, AName, AMail, ADate, ARefs, ASubject, ABody: string): string;
begin
  Result := AHash + US + AParents + US + AName + US + AMail + US + ADate + US +
    'Committer' + US + 'c@x' + US + ADate + US + ARefs + US + ASubject + US + ABody + RS + #10;
end;

procedure TCommitLogTests.TestParseOneCommit;
var
  L: TList<TCommit>;
  C: TCommit;
begin
  L := ParseLog(Rec('aaaa1111', 'bbbb2222', 'Ann Author', 'ann@example.com', '1765800000 +0100',
    'HEAD -> main', 'Fix the thing', ''));
  AssertEquals(1, L.Count);
  C := L[0];
  AssertEquals('aaaa1111', C.Hash);
  AssertEquals(1, C.Parents.Count);
  AssertEquals('bbbb2222', C.Parents[0]);
  AssertEquals('Ann Author', C.AuthorName);
  AssertEquals('ann@example.com', C.AuthorMail);
  AssertEquals(Int64(1765800000), C.AuthorTime);
  AssertEquals(60, C.AuthorTz);
  AssertEquals('Committer', C.CommitterName);
  AssertEquals('Fix the thing', C.Subject);
  AssertEquals('', C.Body);
  AssertEquals('Fix the thing', C.Message());
end;

procedure TCommitLogTests.TestParseSeveralWithBodiesAndMerges;
var
  L: TList<TCommit>;
begin
  L := ParseLog(
    Rec('m1', 'p1 p2', 'A', 'a@x', '100 +0000', '', 'Merge branch x', 'Body line one' + #10 + #10 + 'two' + #10) +
    Rec('p1', 'r', 'B', 'b@x', '90 +0000', '', 'Second', ''));
  AssertEquals(2, L.Count);
  AssertEquals(2, L[0].Parents.Count);
  AssertEquals('p2', L[0].Parents[1]);
  AssertEquals('the body without its last line break', 'Body line one' + #10 + #10 + 'two', L[0].Body);
  AssertEquals('Merge branch x' + #10 + #10 + 'Body line one' + #10 + #10 + 'two', L[0].Message());
  AssertEquals('p1', L[1].Hash);
end;

procedure TCommitLogTests.TestParseARootCommit;
var
  L: TList<TCommit>;
begin
  L := ParseLog(Rec('r', '', 'A', 'a@x', '1 -0230', '', 'Initial', ''));
  AssertEquals(0, L[0].Parents.Count);
  AssertEquals(-150, L[0].AuthorTz);
end;

procedure TCommitLogTests.TestParseNothing;
begin
  AssertEquals(0, ParseLog('').Count);
  AssertEquals('a damaged record is skipped', 0, ParseLog('abc' + US + 'def' + RS + #10).Count);
end;

procedure TCommitLogTests.TestRefs;
var
  L: TList<TCommit>;
begin
  L := ParseLog(Rec('h', '', 'A', 'a@x', '1 +0000', 'HEAD -> main, origin/main, tag: v1.0', 'S', ''));
  AssertEquals(3, L[0].Refs.Count);
  AssertEquals('HEAD -> main', L[0].Refs[0]);
  AssertEquals('origin/main', L[0].Refs[1]);
  AssertEquals('tag: v1.0', L[0].Refs[2]);
end;

procedure TCommitLogTests.TestTimeZone;
begin
  AssertEquals(0, ParseTimeZone('+0000'));
  AssertEquals(330, ParseTimeZone('+0530'));
  AssertEquals(-420, ParseTimeZone('-0700'));
  AssertEquals('not a zone', 0, ParseTimeZone('x'));
end;

procedure TCommitLogTests.TestFormatDate;
begin
  { 2025-12-15 12:00:00 UTC. }
  AssertEquals('2025-12-15', FormatDate(1765800000, 0));
  AssertEquals('2025-12-15 12:00', FormatDateTime(1765800000, 0));
  AssertEquals('in the author''s zone', '2025-12-15 13:00', FormatDateTime(1765800000, 60));
  AssertEquals('across midnight', '2025-12-16 00:30', FormatDateTime(1765800000, 750));
  AssertEquals('1970-01-01 00:00', FormatDateTime(0, 0));
end;

procedure TCommitLogTests.TestFormatDateBeforeTheEpochAndLeapDays;
begin
  AssertEquals('1969-12-31 23:59', FormatDateTime(-60, 0));
  AssertEquals('2024-02-29', FormatDate(1709164800, 0));
  AssertEquals('2000-03-01', FormatDate(951868800, 0));
end;

procedure TCommitLogTests.TestNameStatus;
var
  F: TList<TCommitFile>;
begin
  F := ParseNameStatus('M' + #0 + 'src/a.pas' + #0 + 'A' + #0 + 'b c.pas' + #0 + 'D' + #0 + 'gone.pas' + #0);
  AssertEquals(3, F.Count);
  AssertTrue(F[0].Kind = cfModified);
  AssertEquals('src/a.pas', F[0].Path);
  AssertTrue(F[1].Kind = cfAdded);
  AssertEquals('b c.pas', F[1].Path);
  AssertTrue(F[2].Kind = cfDeleted);
  AssertEquals('', F[2].OldPath);
end;

procedure TCommitLogTests.TestNameStatusRenameAndCopy;
var
  F: TList<TCommitFile>;
begin
  F := ParseNameStatus('R087' + #0 + 'old.pas' + #0 + 'new.pas' + #0 + 'C100' + #0 + 'a.pas' + #0 + 'b.pas' + #0 +
    'T' + #0 + 'link' + #0);
  AssertEquals(3, F.Count);
  AssertTrue(F[0].Kind = cfRenamed);
  AssertEquals('new.pas', F[0].Path);
  AssertEquals('old.pas', F[0].OldPath);
  AssertTrue(F[1].Kind = cfCopied);
  AssertEquals('b.pas', F[1].Path);
  AssertTrue('a type change is a modification', F[2].Kind = cfModified);
end;

procedure TCommitLogTests.TestMatches;
var
  C: TCommit;
begin
  C := ParseLog(Rec('abcdef0123', '', 'Ann Author', 'ann@x', '1 +0000', '', 'Fix Parser crash', 'In the lexer.'))[0];
  AssertTrue('the subject, any case', C.Matches('parser'));
  AssertTrue('the body', C.Matches('LEXER'));
  AssertTrue('the author', C.Matches('ann'));
  AssertTrue('a hash prefix', C.Matches('abcd'));
  AssertFalse('a hash elsewhere', C.Matches('cdef'));
  AssertTrue('every word', C.Matches('ann crash'));
  AssertFalse(C.Matches('ann missing'));
  AssertTrue('nothing matches anything', C.Matches(''));
end;

procedure TCommitLogTests.TestShortName;
begin
  AssertEquals('Graeme Geldenhuys', ShortAuthor('Graeme Geldenhuys', 20));
  AssertEquals('a long name keeps its first word', 'Bartholomew', ShortAuthor('Bartholomew Montgomery-Smythe', 20));
  AssertEquals('and that is cut short', 'Barthol…', ShortAuthor('Bartholomew', 8));
  AssertEquals('never inside a character', 'Jo…', ShortAuthor('Joÿoÿoÿ', 4));
end;

initialization
  RegisterTest(TCommitLogTests);

end.
