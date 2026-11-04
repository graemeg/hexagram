{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.index.code.tests;

interface

uses
  SysUtils, StrUtils, Generics.Collections, blaise.testing, hx.lang.outline, hx.index.code;

type
  TCodeIndexTests = class(TTestCase)
  private
    function Names(L: TList<TCodeSymbol>): string;
  published
    procedure TestSymbolsOfAUnit;
    procedure TestTypesOnly;
    procedure TestQualifiedPattern;
    procedure TestUpdateAndRemove;
    procedure TestFilesMentioning;
  end;

implementation

const
  Shapes =
    'unit demo.shapes;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class' + #10 +
    '    function Area(): Float64; virtual;' + #10 +
    '  end;' + #10 +
    '  TPoint = record' + #10 +
    '    X, Y: Int;' + #10 +
    '  end;' + #10 +
    'const' + #10 +
    '  MaxShapes = 10;' + #10 +
    'function ShapeCount(): Int;' + #10 +
    'implementation' + #10 +
    'function TShape.Area(): Float64;' + #10 +
    'begin' + #10 +
    '  Result := 0' + #10 +
    'end;' + #10 +
    'function ShapeCount(): Int;' + #10 +
    'begin' + #10 +
    '  Result := MaxShapes { not Area }' + #10 +
    'end;' + #10 +
    'end.';

  Main =
    'program main;' + #10 +
    'uses demo.shapes;' + #10 +
    'var' + #10 +
    '  S: TShape;' + #10 +
    'begin' + #10 +
    '  WriteLn(S.Area(), ''Area'')' + #10 +
    'end.';

function TCodeIndexTests.Names(L: TList<TCodeSymbol>): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to L.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    if L[I].Container <> '' then
      Result := Result + L[I].Container + '.';
    Result := Result + L[I].Name;
  end;
end;

procedure TCodeIndexTests.TestSymbolsOfAUnit;
var
  X: TCodeIndex;
  L: TList<TCodeSymbol>;
begin
  X := TCodeIndex.Create();
  X.Update('/w/demo.shapes.pas', Shapes);
  AssertEquals(1, X.FileCount());
  AssertEquals('the unit', '/w/demo.shapes.pas', X.UnitFile('Demo.Shapes'));
  { Declarations once each: an implementation is not another symbol. }
  AssertEquals(7, X.SymbolCount());
  L := X.FindSymbols('area', False, 10);
  AssertEquals('TShape.Area', Names(L));
  AssertEquals('/w/demo.shapes.pas', L[0].Path);
  AssertEquals('at its name', Pos('Area(): Float64; virtual', Shapes), L[0].Offset);
  AssertTrue('a function', L[0].Kind = okFunction);
  AssertEquals('(): Float64', L[0].Detail);
  AssertEquals('demo.shapes', L[0].UnitName);
  L := X.FindSymbols('sha', False, 10);
  AssertEquals('best first: a prefix, then word starts, the shorter first', 'ShapeCount TShape MaxShapes',
    Names(L));
end;

procedure TCodeIndexTests.TestTypesOnly;
var
  X: TCodeIndex;
begin
  X := TCodeIndex.Create();
  X.Update('/w/demo.shapes.pas', Shapes);
  AssertEquals('TPoint TShape', Names(X.FindSymbols('t', True, 10)));
  AssertEquals('at most', 'TPoint', Names(X.FindSymbols('t', True, 1)));
end;

procedure TCodeIndexTests.TestQualifiedPattern;
var
  X: TCodeIndex;
begin
  X := TCodeIndex.Create();
  X.Update('/w/demo.shapes.pas', Shapes);
  AssertEquals('TPoint.X', Names(X.FindSymbols('tpoint.x', False, 10)));
end;

procedure TCodeIndexTests.TestUpdateAndRemove;
var
  X: TCodeIndex;
begin
  X := TCodeIndex.Create();
  X.Update('/w/demo.shapes.pas', Shapes);
  X.Update('/w/demo.shapes.pas', ReplaceAll(Shapes, 'TPoint', 'TSpot'));
  AssertEquals(1, X.FileCount());
  AssertEquals('replaced', '', Names(X.FindSymbols('tpoint', True, 10)));
  AssertEquals('TSpot', Names(X.FindSymbols('tspot', True, 10)));
  X.Remove('/w/demo.shapes.pas');
  AssertEquals(0, X.FileCount());
  AssertEquals(0, X.SymbolCount());
  AssertEquals('', X.UnitFile('demo.shapes'));
end;

procedure TCodeIndexTests.TestFilesMentioning;
var
  X: TCodeIndex;
  L: TList<string>;
begin
  X := TCodeIndex.Create();
  X.Update('/w/demo.shapes.pas', Shapes);
  X.Update('/w/main.pas', Main);
  L := X.FilesMentioning('AREA');
  AssertEquals('as a name, in both (comments and strings are not names)', 2, L.Count);
  AssertEquals(2, X.OccurrencesIn('/w/demo.shapes.pas', 'area').Count);
  AssertEquals('one use in main', 1, X.OccurrencesIn('/w/main.pas', 'Area').Count);
  AssertEquals(Pos('Area(), ', Main), X.OccurrencesIn('/w/main.pas', 'Area')[0]);
  AssertEquals(1, X.FilesMentioning('MaxShapes').Count);
  AssertEquals(0, X.FilesMentioning('Nowhere').Count);
end;

initialization
  RegisterTest(TCodeIndexTests);
end.
