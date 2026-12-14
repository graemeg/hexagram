{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.edits.tests;

interface

uses
  SysUtils, blaise.testing, hx.lang.parser, hx.lang.edits;

type
  TEditsTests = class(TTestCase)
  published
    procedure TestAddToProgramUses;
    procedure TestAddToSingleLineUses;
    procedure TestProgramWithoutUses;
    procedure TestInterfaceUses;
    procedure TestImplementationUses;
    procedure TestImplementationWithoutUses;
    procedure TestInterfaceWithoutUses;
    procedure TestAlreadyUsed;
    procedure TestLongLineWraps;
  end;

implementation

{ AText with the edit that adds AUnit as seen from the offset of AMark's
  first occurrence. }
function Added(const AText, AUnit, AMark: string): string;
var
  E: TSourceEdit;
begin
  if not AddUnitToUses(Parse(AText), AText, AUnit, Pos(AMark, AText), E) then
    Exit('(none)');
  Result := ApplyEdit(AText, E);
end;

procedure TEditsTests.TestAddToProgramUses;
begin
  AssertEquals('program P;' + #10 + 'uses' + #10 + '  A,' + #10 + '  B, numerics.money;' + #10 + 'begin' + #10 +
    '  X := 1;' + #10 + 'end.',
    Added('program P;' + #10 + 'uses' + #10 + '  A,' + #10 + '  B;' + #10 + 'begin' + #10 + '  X := 1;' + #10 +
    'end.', 'numerics.money', 'X :='));
end;

procedure TEditsTests.TestAddToSingleLineUses;
begin
  AssertEquals('program P;' + #10 + 'uses A, B;' + #10 + 'begin' + #10 + 'end.',
    Added('program P;' + #10 + 'uses A;' + #10 + 'begin' + #10 + 'end.', 'B', 'begin'));
end;

procedure TEditsTests.TestProgramWithoutUses;
begin
  AssertEquals('program P;' + #10 + #10 + 'uses' + #10 + '  B;' + #10 + #10 + 'begin' + #10 + 'end.',
    Added('program P;' + #10 + #10 + 'begin' + #10 + 'end.', 'B', 'begin'));
end;

{ A name used in the interface section needs the interface's uses. }
procedure TEditsTests.TestInterfaceUses;
begin
  AssertEquals('unit U;' + #10 + 'interface' + #10 + 'uses A, B;' + #10 + 'var X: TB;' + #10 + 'implementation' +
    #10 + 'uses C;' + #10 + 'end.',
    Added('unit U;' + #10 + 'interface' + #10 + 'uses A;' + #10 + 'var X: TB;' + #10 + 'implementation' + #10 +
    'uses C;' + #10 + 'end.', 'B', 'TB'));
end;

procedure TEditsTests.TestImplementationUses;
begin
  AssertEquals('unit U;' + #10 + 'interface' + #10 + 'uses A;' + #10 + 'implementation' + #10 + 'uses C, B;' + #10 +
    'var X: TB;' + #10 + 'end.',
    Added('unit U;' + #10 + 'interface' + #10 + 'uses A;' + #10 + 'implementation' + #10 + 'uses C;' + #10 +
    'var X: TB;' + #10 + 'end.', 'B', 'TB'));
end;

procedure TEditsTests.TestImplementationWithoutUses;
begin
  AssertEquals('unit U;' + #10 + 'interface' + #10 + 'uses A;' + #10 + 'implementation' + #10 + #10 + 'uses' + #10 +
    '  B;' + #10 + #10 + 'var X: TB;' + #10 + 'end.',
    Added('unit U;' + #10 + 'interface' + #10 + 'uses A;' + #10 + 'implementation' + #10 + #10 + 'var X: TB;' + #10 +
    'end.', 'B', 'TB'));
end;

procedure TEditsTests.TestInterfaceWithoutUses;
begin
  AssertEquals('unit U;' + #10 + 'interface' + #10 + #10 + 'uses' + #10 + '  B;' + #10 + #10 + 'var X: TB;' + #10 +
    'implementation' + #10 + 'end.',
    Added('unit U;' + #10 + 'interface' + #10 + #10 + 'var X: TB;' + #10 + 'implementation' + #10 + 'end.', 'B',
    'TB'));
end;

{ Already in the clause the offset sees (any case): nothing to do; the
  interface's clause also serves the implementation. }
procedure TEditsTests.TestAlreadyUsed;
begin
  AssertEquals('(none)', Added('program P;' + #10 + 'uses A, b;' + #10 + 'begin' + #10 + 'end.', 'B', 'begin'));
  AssertEquals('(none)', Added('unit U;' + #10 + 'interface' + #10 + 'uses B;' + #10 + 'implementation' + #10 +
    'var X: TB;' + #10 + 'end.', 'B', 'TB'));
end;

{ A unit that would take the clause's last line past 100 columns goes on a
  line of its own, indented as the clause's other lines. }
procedure TEditsTests.TestLongLineWraps;
var
  Long: string;
begin
  Long := '  bui.core.signals, bui.toolkit.widget, bui.toolkit.layouts, bui.widgets.basic, bui.widgets.views';
  AssertEquals('program P;' + #10 + 'uses' + #10 + Long + ',' + #10 + '  hx.ui.icons;' + #10 + 'begin' + #10 +
    'end.', Added('program P;' + #10 + 'uses' + #10 + Long + ';' + #10 + 'begin' + #10 + 'end.', 'hx.ui.icons',
    'begin'));
end;

initialization
  RegisterTest(TEditsTests);
end.
