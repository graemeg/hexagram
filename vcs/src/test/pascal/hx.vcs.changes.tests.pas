{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.changes.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.vcs.changes;

type
  TLineChangeTests = class(TTestCase)
  private
    function Describe(L: TList<TLineChange>): string;
  published
    procedure TestNoChange;
    procedure TestAddedLines;
    procedure TestModifiedLines;
    procedure TestDeletedLines;
    procedure TestDeletedAtTheEnd;
    procedure TestSeveralChanges;
    procedure TestChangeAtLine;
  end;

implementation

const
  Base = 'one' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10;

{ 'A2+1 M0+2' : kind, first line (0-based) and count in the current text;
  a deletion shows the line it precedes and how many base lines went. }
function TLineChangeTests.Describe(L: TList<TLineChange>): string;
var
  I: Int;
  C: TLineChange;
begin
  Result := '';
  for I := 0 to L.Count - 1 do
  begin
    C := L[I];
    if Result <> '' then
      Result := Result + ' ';
    case C.Kind of
      lcAdded: Result := Result + 'A' + IntToStr(C.Line) + '+' + IntToStr(C.Count);
      lcModified: Result := Result + 'M' + IntToStr(C.Line) + '+' + IntToStr(C.Count);
      lcDeleted: Result := Result + 'D' + IntToStr(C.Line) + '-' + IntToStr(C.BaseCount);
    end;
  end;
end;

procedure TLineChangeTests.TestNoChange;
begin
  AssertEquals('', Describe(LineChanges(Base, Base)));
end;

procedure TLineChangeTests.TestAddedLines;
begin
  AssertEquals('A1+2',
    Describe(LineChanges(Base, 'one' + #10 + 'new' + #10 + 'new2' + #10 + 'two' + #10 + 'three' + #10 + 'four' + #10)));
end;

procedure TLineChangeTests.TestModifiedLines;
var
  L: TList<TLineChange>;
begin
  L := LineChanges(Base, 'ONE' + #10 + 'TWO' + #10 + 'three' + #10 + 'four' + #10);
  AssertEquals('M0+2', Describe(L));
  { The base lines it replaced, for "show diff" and "rollback". }
  AssertEquals(0, L[0].BaseLine);
  AssertEquals(2, L[0].BaseCount);
end;

procedure TLineChangeTests.TestDeletedLines;
var
  L: TList<TLineChange>;
begin
  L := LineChanges(Base, 'one' + #10 + 'four' + #10);
  AssertEquals('D1-2', Describe(L));
  AssertEquals(1, L[0].BaseLine);
  AssertEquals(0, L[0].Count);
end;

procedure TLineChangeTests.TestDeletedAtTheEnd;
begin
  AssertEquals('D2-2', Describe(LineChanges(Base, 'one' + #10 + 'two' + #10)));
end;

procedure TLineChangeTests.TestSeveralChanges;
begin
  { A modification wider than what it replaced is one modified run. }
  AssertEquals('M0+1 M2+3',
    Describe(LineChanges(Base, 'ONE' + #10 + 'two' + #10 + 'x' + #10 + 'y' + #10 + 'z' + #10)));
end;

procedure TLineChangeTests.TestChangeAtLine;
var
  L: TList<TLineChange>;
begin
  L := LineChanges(Base, 'one' + #10 + 'TWO' + #10 + 'three' + #10 + 'four' + #10);
  AssertEquals(-1, ChangeAtLine(L, 0));
  AssertEquals(0, ChangeAtLine(L, 1));
  AssertEquals(-1, ChangeAtLine(L, 2));
  { A deletion belongs to the line it precedes. }
  L := LineChanges(Base, 'one' + #10 + 'four' + #10);
  AssertEquals(0, ChangeAtLine(L, 1));
end;

initialization
  RegisterTest(TLineChangeTests);
end.
