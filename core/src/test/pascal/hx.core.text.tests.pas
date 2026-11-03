{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.text.tests;

interface

uses
  blaise.testing, hx.core.text;

type
  TTextTests = class(TTestCase)
  published
    procedure TestReplaceAll;
    procedure TestSplitLines;
    procedure TestStartsEndsWith;
  end;

implementation

procedure TTextTests.TestReplaceAll;
begin
  AssertEquals('Cmd+Shift+Cmd', ReplaceAll('Meta+Shift+Meta', 'Meta', 'Cmd'));
  AssertEquals('abc', ReplaceAll('abc', '', 'x'));
  AssertEquals('aXa', ReplaceAll('abba', 'bb', 'X'));
end;

procedure TTextTests.TestSplitLines;
begin
  AssertEquals(3, SplitLines('a' + #10 + 'b' + #13#10 + 'c').Count);
  AssertEquals('b', SplitLines('a' + #10 + 'b' + #13#10 + 'c')[1]);
  AssertEquals('trailing newline adds no line', 2, SplitLines('a' + #10 + 'b' + #10).Count);
  AssertEquals(0, SplitLines('').Count);
end;

procedure TTextTests.TestStartsEndsWith;
begin
  AssertTrue(StartsWith('hexagram', 'hexa'));
  AssertFalse(StartsWith('hex', 'hexa'));
  AssertTrue(EndsWith('main.pas', '.pas'));
  AssertFalse(EndsWith('as', '.pas'));
end;

initialization
  RegisterTest(TTextTests);

end.
