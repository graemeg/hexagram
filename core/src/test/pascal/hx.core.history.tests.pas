{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.history.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.history;

type
  THistoryTests = class(TTestCase)
  published
    procedure TestBackAndForward;
    procedure TestNewJumpClearsForward;
    procedure TestSameLineIsNotRecordedTwice;
    procedure TestCapacity;
    procedure TestEmpty;
    procedure TestRecentLocationsMostRecentFirst;
    procedure TestRecentLocationsMergeNearby;
    procedure TestRecentLocationsFollowEdits;
    procedure TestRecentLocationsCapacity;
    procedure TestLastEditLocation;
    procedure TestRememberMessage;
  end;

implementation

procedure THistoryTests.TestBackAndForward;
var
  H: TNavigationHistory;
  L: TLocation;
begin
  H := TNavigationHistory.Create(10);
  H.Remember(Location('/a.pas', 10, 0));
  H.Remember(Location('/b.pas', 20, 0));
  { Now at c.pas:30 }
  AssertTrue(H.Back(Location('/c.pas', 30, 0), L));
  AssertEquals('/b.pas', L.Path);
  AssertTrue(H.Back(L, L));
  AssertEquals('/a.pas', L.Path);
  AssertFalse('nothing further back', H.CanGoBack());
  AssertTrue(H.Forward(L, L));
  AssertEquals('/b.pas', L.Path);
  AssertTrue(H.Forward(L, L));
  AssertEquals('/c.pas', L.Path);
  AssertEquals(30, L.Line);
  AssertFalse(H.CanGoForward());
end;

procedure THistoryTests.TestNewJumpClearsForward;
var
  H: TNavigationHistory;
  L: TLocation;
begin
  H := TNavigationHistory.Create(10);
  H.Remember(Location('/a.pas', 1, 0));
  H.Back(Location('/b.pas', 2, 0), L);
  AssertTrue(H.CanGoForward());
  H.Remember(Location('/a.pas', 5, 0));
  AssertFalse(H.CanGoForward());
end;

procedure THistoryTests.TestSameLineIsNotRecordedTwice;
var
  H: TNavigationHistory;
begin
  H := TNavigationHistory.Create(10);
  H.Remember(Location('/a.pas', 1, 0));
  H.Remember(Location('/a.pas', 1, 7));
  AssertEquals(1, H.BackCount());
end;

procedure THistoryTests.TestCapacity;
var
  H: TNavigationHistory;
  I: Int;
begin
  H := TNavigationHistory.Create(3);
  for I := 1 to 5 do
    H.Remember(Location('/a.pas', I, 0));
  AssertEquals(3, H.BackCount());
end;

procedure THistoryTests.TestEmpty;
var
  H: TNavigationHistory;
  L: TLocation;
begin
  H := TNavigationHistory.Create(10);
  AssertFalse(H.Back(Location('/a.pas', 1, 0), L));
  AssertFalse(H.Forward(Location('/a.pas', 1, 0), L));
end;

function Shown(R: TRecentLocations): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to R.Count() - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + R.Item(I).Path + ':' + IntToStr(R.Item(I).Line);
    if R.Item(I).Changed then
      Result := Result + '*';
  end;
end;

{ Ctrl+Shift+E: the places visited and changed, the latest first. }
procedure THistoryTests.TestRecentLocationsMostRecentFirst;
var
  R: TRecentLocations;
begin
  R := TRecentLocations.Create();
  R.Visit(Location('/a.pas', 10, 0));
  R.Visit(Location('/b.pas', 4, 2));
  R.Change(Location('/c.pas', 7, 0));
  AssertEquals('/c.pas:7* /b.pas:4 /a.pas:10', Shown(R));
  R.Visit(Location('/a.pas', 40, 0));
  AssertEquals('/a.pas:40 /c.pas:7* /b.pas:4 /a.pas:10', Shown(R));
end;

{ A place a few lines from one already there is the same place: it moves
  to the front, and stays changed once it was. }
procedure THistoryTests.TestRecentLocationsMergeNearby;
var
  R: TRecentLocations;
begin
  R := TRecentLocations.Create();
  R.Change(Location('/a.pas', 10, 0));
  R.Visit(Location('/b.pas', 1, 0));
  R.Visit(Location('/a.pas', 12, 5));
  AssertEquals('/a.pas:12* /b.pas:1', Shown(R));
  R.Visit(Location('/a.pas', 20, 0));
  AssertEquals('far enough to be another', '/a.pas:20 /a.pas:12* /b.pas:1', Shown(R));
end;

{ Lines inserted or deleted above a place move it with its text; a place
  inside text that was replaced stays at its start. }
procedure THistoryTests.TestRecentLocationsFollowEdits;
var
  R: TRecentLocations;
begin
  R := TRecentLocations.Create();
  R.Visit(Location('/a.pas', 50, 0));
  R.Visit(Location('/a.pas', 20, 0));
  R.Visit(Location('/a.pas', 5, 0));
  R.Visit(Location('/b.pas', 50, 0));
  { Three lines typed at line 10. }
  R.Edited('/a.pas', 10, 10, 13);
  AssertEquals('/b.pas:50 /a.pas:5 /a.pas:23 /a.pas:53', Shown(R));
  { Lines 20 to 30 deleted. }
  R.Edited('/a.pas', 20, 30, 20);
  AssertEquals('/b.pas:50 /a.pas:5 /a.pas:20 /a.pas:43', Shown(R));
end;

procedure THistoryTests.TestRecentLocationsCapacity;
var
  R: TRecentLocations;
  I: Int;
begin
  R := TRecentLocations.Create(3);
  for I := 0 to 9 do
    R.Visit(Location('/f' + IntToStr(I) + '.pas', 1, 0));
  AssertEquals('/f9.pas:1 /f8.pas:1 /f7.pas:1', Shown(R));
end;

{ Last Edit Location steps back through the places edited, latest first,
  whatever was visited between; from a place not edited, the latest. }
procedure THistoryTests.TestLastEditLocation;
var
  R: TRecentLocations;
  T: TRecentLocation;
begin
  R := TRecentLocations.Create();
  AssertFalse('none yet', R.EditBefore(Location('/a', 0, 0), T));
  R.Change(Location('/a', 10, 0));
  R.Change(Location('/b', 20, 0));
  R.Visit(Location('/c', 5, 0));
  R.Change(Location('/a', 40, 0));
  AssertTrue(R.EditBefore(Location('/c', 5, 0), T));
  AssertEquals('the latest edit', 40, T.Line);
  R.Visit(Location('/a', 40, 0));
  AssertTrue(R.EditBefore(Location('/a', 40, 0), T));
  AssertEquals('/b', T.Path);
  R.Visit(Location('/b', 20, 0));
  AssertTrue(R.EditBefore(Location('/b', 20, 0), T));
  AssertEquals('/a', T.Path);
  AssertEquals(10, T.Line);
  R.Visit(Location('/a', 10, 0));
  AssertFalse('the first edit', R.EditBefore(Location('/a', 10, 0), T));
end;

{ Commit Message History: the latest first, once each, blank ones not
  kept, at most the capacity. }
procedure THistoryTests.TestRememberMessage;
var
  M: TList<string>;
begin
  M := TList<string>.Create();
  RememberMessage(M, 'Fix the build'#10, 3);
  AssertEquals(1, M.Count);
  AssertEquals('trailing blank lines dropped', 'Fix the build', M[0]);
  RememberMessage(M, 'Add a test', 3);
  AssertEquals('the latest first', 'Add a test', M[0]);
  RememberMessage(M, 'Fix the build', 3);
  AssertEquals('once each', 2, M.Count);
  AssertEquals('used again: moved to the front', 'Fix the build', M[0]);
  RememberMessage(M, '  '#10, 3);
  AssertEquals('a blank message is not kept', 2, M.Count);
  RememberMessage(M, 'Third', 3);
  RememberMessage(M, 'Fourth', 3);
  AssertEquals('at most the capacity', 3, M.Count);
  AssertEquals('the oldest dropped', 'Fix the build', M[2]);
end;

initialization
  RegisterTest(THistoryTests);

end.
