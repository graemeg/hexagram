{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.diskchange.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.diskchange;

type
  TDiskChangeTests = class(TTestCase)
  published
    procedure TestActions;
    procedure TestSummary;
  end;

implementation

procedure TDiskChangeTests.TestActions;
begin
  AssertTrue('gone', DiskChangeAction(False, False, 'a', '') = daDeleted);
  AssertTrue('our own save', DiskChangeAction(True, False, 'a', 'a') = daNone);
  AssertTrue('the same text, though edited', DiskChangeAction(True, True, 'a', 'a') = daNone);
  AssertTrue('unedited: reload', DiskChangeAction(True, False, 'a', 'b') = daReload);
  AssertTrue('edited: ask', DiskChangeAction(True, True, 'a', 'b') = daAsk);
end;

procedure TDiskChangeTests.TestSummary;
begin
  AssertEquals('1 line changed, 1 added',
    ChangeSummary('one' + #10 + 'two' + #10, 'one' + #10 + 'TWO' + #10 + 'three' + #10));
  AssertEquals('2 lines removed', ChangeSummary('a' + #10 + 'b' + #10 + 'c' + #10, 'a' + #10));
  AssertEquals('no differences', ChangeSummary('a', 'a'));
end;

initialization
  RegisterTest(TDiskChangeTests);
end.
