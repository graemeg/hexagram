{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.localhistory.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.files, hx.core.memfs,
  hx.core.localhistory;

type
  TLocalHistoryTests = class(TTestCase)
  private
    FFs: TMemoryFileSystem;
    function History(): TLocalHistory;
  protected
    procedure SetUp; override;
  published
    procedure TestEmpty;
    procedure TestRecordNewestFirst;
    procedure TestSameTextIsNotRecordedTwice;
    procedure TestTextOfARevision;
    procedure TestFilesAreKeptApart;
    procedure TestSurvivesAReload;
    procedure TestOldRevisionsArePruned;
    procedure TestTooManyRevisionsArePruned;
    procedure TestLabelsStayOnOneLine;
    procedure TestRecentChanges;
  end;

implementation

const
  Dir = '/p/.ide/history';
  Day = 24 * 60 * 60 * 1000;
  T0 = Int64(1800000000000);

procedure TLocalHistoryTests.SetUp;
begin
  FFs := TMemoryFileSystem.Create();
end;

function TLocalHistoryTests.History(): TLocalHistory;
begin
  Result := TLocalHistory.Create(FFs, Dir, 5, 4);
end;

procedure TLocalHistoryTests.TestEmpty;
begin
  AssertEquals(0, History().Revisions('/p/a.pas').Count);
end;

procedure TLocalHistoryTests.TestRecordNewestFirst;
var
  H: TLocalHistory;
  R: TList<TRevision>;
begin
  H := History();
  AssertTrue(H.Add('/p/a.pas', 'one', 'Saved', T0));
  AssertTrue(H.Add('/p/a.pas', 'two', 'External change', T0 + 1000));
  R := H.Revisions('/p/a.pas');
  AssertEquals(2, R.Count);
  AssertEquals('External change', R[0].Caption);
  AssertTrue(R[0].Time = T0 + 1000);
  AssertEquals('Saved', R[1].Caption);
  AssertTrue(R[1].Time = T0);
end;

procedure TLocalHistoryTests.TestSameTextIsNotRecordedTwice;
var
  H: TLocalHistory;
begin
  H := History();
  AssertTrue(H.Add('/p/a.pas', 'one', 'Saved', T0));
  AssertFalse(H.Add('/p/a.pas', 'one', 'Saved', T0 + 1000));
  AssertEquals(1, H.Revisions('/p/a.pas').Count);
  { The same text as an older revision is a change all the same. }
  AssertTrue(H.Add('/p/a.pas', 'two', 'Saved', T0 + 2000));
  AssertTrue(H.Add('/p/a.pas', 'one', 'Saved', T0 + 3000));
  AssertEquals(3, H.Revisions('/p/a.pas').Count);
end;

procedure TLocalHistoryTests.TestTextOfARevision;
var
  H: TLocalHistory;
  R: TList<TRevision>;
begin
  H := History();
  H.Add('/p/a.pas', 'one' + #10 + 'line', 'Saved', T0);
  H.Add('/p/a.pas', 'two', 'Saved', T0 + 1000);
  R := H.Revisions('/p/a.pas');
  AssertEquals('two', H.TextOf('/p/a.pas', R[0]));
  AssertEquals('one' + #10 + 'line', H.TextOf('/p/a.pas', R[1]));
end;

procedure TLocalHistoryTests.TestFilesAreKeptApart;
var
  H: TLocalHistory;
begin
  H := History();
  H.Add('/p/a.pas', 'one', 'Saved', T0);
  H.Add('/p/b.pas', 'one', 'Saved', T0);
  H.Add('/p/b.pas', 'two', 'Saved', T0 + 1);
  AssertEquals(1, H.Revisions('/p/a.pas').Count);
  AssertEquals(2, H.Revisions('/p/b.pas').Count);
  AssertEquals('one', H.TextOf('/p/a.pas', H.Revisions('/p/a.pas')[0]));
end;

procedure TLocalHistoryTests.TestSurvivesAReload;
var
  R: TList<TRevision>;
begin
  History().Add('/p/a.pas', 'one', 'Saved', T0);
  History().Add('/p/a.pas', 'two', 'Saved', T0 + 1000);
  R := History().Revisions('/p/a.pas');
  AssertEquals(2, R.Count);
  AssertEquals('one', History().TextOf('/p/a.pas', R[1]));
  { The newest revision is still known after a reload. }
  AssertFalse(History().Add('/p/a.pas', 'two', 'Saved', T0 + 2000));
end;

procedure TLocalHistoryTests.TestOldRevisionsArePruned;
var
  H: TLocalHistory;
  R: TList<TRevision>;
  Blobs: Int;
begin
  H := History();
  H.Add('/p/a.pas', 'one', 'Saved', T0);
  H.Add('/p/a.pas', 'two', 'Saved', T0 + Day);
  H.Add('/p/a.pas', 'three', 'Saved', T0 + 6 * Day);
  R := H.Revisions('/p/a.pas');
  AssertEquals(2, R.Count);
  AssertEquals('three', H.TextOf('/p/a.pas', R[0]));
  AssertEquals('two', H.TextOf('/p/a.pas', R[1]));
  { The pruned revision's text is deleted too. }
  Blobs := FFs.List(H.DirOf('/p/a.pas')).Count;
  AssertEquals('index and two texts', 3, Blobs);
end;

procedure TLocalHistoryTests.TestTooManyRevisionsArePruned;
var
  H: TLocalHistory;
  R: TList<TRevision>;
  I: Int;
begin
  H := History();
  for I := 1 to 6 do
    H.Add('/p/a.pas', 'text ' + IntToStr(I), 'Saved', T0 + I);
  R := H.Revisions('/p/a.pas');
  AssertEquals(4, R.Count);
  AssertEquals('text 6', H.TextOf('/p/a.pas', R[0]));
  AssertEquals('text 3', H.TextOf('/p/a.pas', R[3]));
end;

procedure TLocalHistoryTests.TestLabelsStayOnOneLine;
var
  H: TLocalHistory;
  R: TList<TRevision>;
begin
  H := History();
  H.Add('/p/a.pas', 'one', 'Before' + #10 + 'revert' + #9 + 'x', T0);
  R := History().Revisions('/p/a.pas');
  AssertEquals(1, R.Count);
  AssertEquals('Before revert x', R[0].Caption);
end;

procedure TLocalHistoryTests.TestRecentChanges;
var
  H: TLocalHistory;
  C: TList<TRecentChange>;
begin
  H := History();
  H.Add('/p/a.pas', 'one', 'Saved', T0);
  H.Add('/p/b.pas', 'one', 'Saved', T0 + 2000);
  H.Add('/p/a.pas', 'two', 'External change', T0 + 1000);
  C := History().RecentChanges(10);
  AssertEquals(3, C.Count);
  AssertEquals('/p/b.pas', C[0].Path);
  AssertEquals('/p/a.pas', C[1].Path);
  AssertEquals('External change', C[1].Revision.Caption);
  AssertEquals('/p/a.pas', C[2].Path);
  AssertEquals(2, History().RecentChanges(2).Count);
end;

initialization
  RegisterTest(TLocalHistoryTests);

end.
