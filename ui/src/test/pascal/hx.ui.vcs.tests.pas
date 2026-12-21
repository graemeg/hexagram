{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.vcs.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, bui.core.colour, bui.widgets.codeedit,
  hx.vcs.status, hx.vcs.changes, hx.ui.vcs, Classes, bui.platform, bui.platform.headless;

type
  TVcsViewTests = class(TTestCase)
  published
    procedure TestStateColours;
    procedure TestChangeMarks;
    procedure TestBranchText;
    { A git job whose platform the owner lets go of while git runs still
      posts its result there (a test's window replaced by the next's). }
    procedure TestJobOutlivesThePlatformOwner;
    { A git job let go of while git runs is joined, not freed under its
      own Execute. }
    procedure TestJobReleasedWhileRunning;
  end;

implementation

const
  Changed: array[0..5] of TVcsFileState = (vfsModified, vfsAdded, vfsDeleted, vfsUntracked, vfsIgnored, vfsConflicted);

procedure TVcsViewTests.TestStateColours;
var
  Pass: Int;
  Dark: Boolean;
  Seen: TList<string>;
  S: TVcsFileState;
begin
  for Pass := 0 to 1 do
  begin
    Dark := Pass = 1;
    AssertEquals('an unmodified file keeps the theme''s colour', 0, Int(VcsStateColor(vfsUnmodified, Dark).A));
    Seen := TList<string>.Create();
    for S in Changed do
    begin
      AssertEquals('opaque', 255, Int(VcsStateColor(S, Dark).A));
      AssertFalse('each state its own colour', Seen.IndexOf(VcsStateColor(S, Dark).ToHex()) >= 0);
      Seen.Add(VcsStateColor(S, Dark).ToHex());
    end;
    AssertTrue('a rename reads as a change', VcsStateColor(vfsRenamed, Dark) = VcsStateColor(vfsModified, Dark));
  end;
end;

procedure TVcsViewTests.TestChangeMarks;
var
  M: TChangeMarks;
begin
  M := ChangeMarksOf(LineChanges('a' + #10 + 'b' + #10 + 'c' + #10, 'A' + #10 + 'b' + #10 + 'c' + #10 + 'd' + #10), False);
  AssertEquals(2, Length(M));
  AssertEquals(0, M[0].Line);
  AssertEquals(1, M[0].Count);
  AssertTrue('modified', M[0].Color = ChangeColor(lcModified, False));
  AssertEquals(3, M[1].Line);
  AssertTrue('added', M[1].Color = ChangeColor(lcAdded, False));
  M := ChangeMarksOf(LineChanges('a' + #10 + 'b' + #10, 'b' + #10), True);
  AssertEquals(1, Length(M));
  AssertEquals('a deletion has no lines', 0, M[0].Count);
  AssertTrue('deleted', M[0].Color = ChangeColor(lcDeleted, True));
end;

procedure TVcsViewTests.TestBranchText;
var
  S: TVcsStatus;
begin
  S := ParseStatus('# branch.oid 5d23372aa9' + #0 + '# branch.head main' + #0);
  AssertEquals('main', BranchText(S));
  S := ParseStatus('# branch.oid 5d23372aa9' + #0 + '# branch.head (detached)' + #0);
  AssertEquals('a detached HEAD shows its commit', '5d23372a', BranchText(S));
  S := ParseStatus('# branch.oid (initial)' + #0 + '# branch.head main' + #0);
  AssertEquals('main', BranchText(S));
end;

procedure TVcsViewTests.TestJobOutlivesThePlatformOwner;
var
  P: THeadlessPlatform;
  J: TGitJob;
  Got: Boolean;
begin
  Got := False;
  P := THeadlessPlatform.Create(1);
  J := TGitJob.Create(
    function (): TObject
    begin
      Sleep(100);
      Result := nil;
    end, P,
    procedure (AJob: TThread; AResult: TObject)
    begin
      Got := True;
    end);
  P := nil;
  J.WaitFor();
  AssertFalse('not run off the UI thread', Got);
end;

procedure TVcsViewTests.TestJobReleasedWhileRunning;
var
  P: THeadlessPlatform;
  J: TGitJob;
  Got: Boolean;
  Tries: Int;
begin
  Got := False;
  P := THeadlessPlatform.Create(1);
  J := TGitJob.Create(
    function (): TObject
    begin
      Sleep(100);
      Result := nil;
    end, P,
    procedure (AJob: TThread; AResult: TObject)
    begin
      Got := True;
    end);
  J := nil;
  Tries := 0;
  while not Got and (Tries < 400) do
  begin
    Sleep(5);
    P.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertTrue('the result delivered', Got);
end;

initialization
  RegisterTest(TVcsViewTests);
end.
