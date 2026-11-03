{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.breakpoints.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.breakpoints;

type
  TBreakpointsTests = class(TTestCase)
  published
    procedure TestToggle;
    procedure TestLinesAreSorted;
    procedure TestPaths;
    procedure TestShiftLines;
    procedure TestConditions;
  end;

implementation

procedure TBreakpointsTests.TestToggle;
var
  B: TBreakpoints;
begin
  B := TBreakpoints.Create();
  AssertTrue('set', B.Toggle('/a.pas', 4));
  AssertTrue(B.Has('/a.pas', 4));
  AssertFalse(B.Has('/b.pas', 4));
  AssertFalse('cleared', B.Toggle('/a.pas', 4));
  AssertFalse(B.Has('/a.pas', 4));
  AssertEquals(0, B.Count());
end;

procedure TBreakpointsTests.TestLinesAreSorted;
var
  B: TBreakpoints;
  L: TList<Int>;
begin
  B := TBreakpoints.Create();
  B.Toggle('/a.pas', 9);
  B.Toggle('/a.pas', 2);
  B.Toggle('/a.pas', 5);
  L := B.Lines('/a.pas');
  AssertEquals(3, L.Count);
  AssertEquals(2, L[0]);
  AssertEquals(5, L[1]);
  AssertEquals(9, L[2]);
  AssertEquals('none elsewhere', 0, B.Lines('/c.pas').Count);
end;

procedure TBreakpointsTests.TestPaths;
var
  B: TBreakpoints;
  P: TList<string>;
begin
  B := TBreakpoints.Create();
  B.Toggle('/b.pas', 1);
  B.Toggle('/a.pas', 1);
  B.Toggle('/b.pas', 2);
  P := B.Paths();
  AssertEquals(2, P.Count);
  AssertEquals('/a.pas', P[0]);
  AssertEquals(3, B.Count());
  B.Toggle('/a.pas', 1);
  AssertEquals('a file with none left is gone', 1, B.Paths().Count);
end;

procedure TBreakpointsTests.TestShiftLines;
var
  B: TBreakpoints;
begin
  B := TBreakpoints.Create();
  B.Toggle('/a.pas', 3);
  B.Toggle('/a.pas', 10);
  { Two lines inserted after line 5 move the breakpoints below them. }
  B.ShiftLines('/a.pas', 5, 2);
  AssertTrue(B.Has('/a.pas', 3));
  AssertTrue(B.Has('/a.pas', 12));
  { Deleting lines 11..13 removes the breakpoint on 12. }
  B.ShiftLines('/a.pas', 11, -3);
  AssertEquals(1, B.Count());
end;

procedure TBreakpointsTests.TestConditions;
var
  B: TBreakpoints;
begin
  B := TBreakpoints.Create();
  B.Toggle('/a.pas', 3);
  AssertEquals('', B.Condition('/a.pas', 3));
  B.SetCondition('/a.pas', 3, 'I > 2');
  AssertEquals('I > 2', B.Condition('/a.pas', 3));
  B.SetCondition('/a.pas', 7, 'Done');
  AssertTrue('a condition sets the breakpoint', B.Has('/a.pas', 7));
  B.ShiftLines('/a.pas', 0, 2);
  AssertEquals('moves with its line', 'I > 2', B.Condition('/a.pas', 5));
  AssertEquals('', B.Condition('/a.pas', 3));
  B.Toggle('/a.pas', 5);
  B.Toggle('/a.pas', 5);
  AssertEquals('cleared with its breakpoint', '', B.Condition('/a.pas', 5));
  B.SetCondition('/a.pas', 9, '');
  AssertEquals('an empty condition leaves a plain breakpoint', '', B.Condition('/a.pas', 9));
end;

initialization
  RegisterTest(TBreakpointsTests);
end.
