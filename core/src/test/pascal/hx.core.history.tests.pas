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
  SysUtils, blaise.testing, hx.core.history;

type
  THistoryTests = class(TTestCase)
  published
    procedure TestBackAndForward;
    procedure TestNewJumpClearsForward;
    procedure TestSameLineIsNotRecordedTwice;
    procedure TestCapacity;
    procedure TestEmpty;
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

initialization
  RegisterTest(THistoryTests);

end.
