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
    procedure TestUnitFileAsTheUsingFileSeesIt;
    procedure TestFilesMentioning;
    procedure TestTypeHierarchy;
    procedure TestTopLevelNamed;
    procedure TestImplementations;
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

function JoinNames(L: TList<string>): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to L.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + L[I];
  end;
end;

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
  AssertEquals('the unit', '/w/demo.shapes.pas', X.UnitFile('', 'Demo.Shapes'));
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
  AssertEquals('', X.UnitFile('', 'demo.shapes'));
end;

{ Modules with a unit of the same name: a file uses its own module's, else
  the one in the nearest directory; a unit removed leaves the others. }
procedure TCodeIndexTests.TestUnitFileAsTheUsingFileSeesIt;
var
  X: TCodeIndex;
begin
  X := TCodeIndex.Create();
  X.Update('/p/step1/src/demo.shapes.pas', Shapes);
  X.Update('/p/step2/src/demo.shapes.pas', Shapes);
  X.Update('/p/lib/src/demo.shapes.pas', Shapes);
  AssertEquals('its own module''s', '/p/step2/src/demo.shapes.pas',
    X.UnitFile('/p/step2/src/app.pas', 'demo.shapes'));
  AssertEquals('/p/step1/src/demo.shapes.pas', X.UnitFile('/p/step1/src/app.pas', 'demo.shapes'));
  AssertEquals('from a test directory of the module', '/p/step2/src/demo.shapes.pas',
    X.UnitFile('/p/step2/test/app.tests.pas', 'demo.shapes'));
  AssertEquals('from nowhere in particular: the first by path', '/p/lib/src/demo.shapes.pas',
    X.UnitFile('', 'demo.shapes'));
  X.Remove('/p/step2/src/demo.shapes.pas');
  { Nearness counts whole directories: step1 is no nearer than lib. }
  AssertEquals('another, once its own is gone', '/p/lib/src/demo.shapes.pas',
    X.UnitFile('/p/step2/src/app.pas', 'demo.shapes'));
  X.Remove('/p/step1/src/demo.shapes.pas');
  X.Remove('/p/lib/src/demo.shapes.pas');
  AssertEquals('', X.UnitFile('/p/step2/src/app.pas', 'demo.shapes'));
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

{ Ancestors from the heritage list (a generic's arguments and a unit
  qualifier dropped); subtypes across files. }
procedure TCodeIndexTests.TestTypeHierarchy;
var
  X: TCodeIndex;
  S: TCodeSymbol;
begin
  X := TCodeIndex.Create();
  X.Update('/w/a.pas', 'unit a;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  IDraw = interface' + #10 + '  end;' + #10 +
    '  TBase = class(TObject, IDraw)' + #10 + '  end;' + #10 +
    '  TItems = class(TList<TBase>)' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  X.Update('/w/b.pas', 'unit b;' + #10 + 'interface' + #10 + 'uses a;' + #10 + 'type' + #10 +
    '  TMid = class(a.TBase)' + #10 + '  end;' + #10 +
    '  TLeaf = class(TMid)' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  AssertEquals('TObject IDraw', JoinNames(X.Ancestors('TBase')));
  AssertEquals('a generic''s base', 'TList', JoinNames(X.Ancestors('TItems')));
  AssertEquals('a unit qualifier dropped', 'TBase', JoinNames(X.Ancestors('TMid')));
  AssertEquals('direct subtypes', 'TMid', Names(X.Subtypes('tbase')));
  AssertEquals('of an interface', 'TBase', Names(X.Subtypes('IDraw')));
  AssertEquals('', Names(X.Subtypes('TLeaf')));
  AssertTrue(X.TypeSymbol('tleaf', S));
  AssertEquals('/w/b.pas', S.Path);
  AssertFalse('not indexed', X.TypeSymbol('TObject', S));
  X.Remove('/w/b.pas');
  AssertEquals('kept current', '', Names(X.Subtypes('TBase')));
end;

{ The unit-level declarations of a name, wherever they are: what Go to
  Declaration offers when the name is not visible from the file. }
procedure TCodeIndexTests.TestTopLevelNamed;
var
  X: TCodeIndex;
  L: TCodeSymbols;
begin
  X := TCodeIndex.Create();
  X.Update('/s/numerics.money.pas', 'unit numerics.money;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TMoney = record' + #10 + '    Amount: Int;' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  X.Update('/w/ledger.pas', 'unit ledger;' + #10 + 'interface' + #10 +
    'function TMoney(): Int;' + #10 + 'type' + #10 + '  TBook = class' + #10 +
    '    TMoney: Int;' + #10 + '  end;' + #10 + 'implementation' + #10 +
    'function TMoney(): Int; begin Result := 0; end;' + #10 + 'end.');
  L := X.TopLevelNamed('tmoney');
  AssertEquals('the type first, the routine once, no member', 2, L.Count);
  AssertEquals('numerics.money', L[0].UnitName);
  AssertEquals('TMoney', L[0].Name);
  AssertEquals('ledger', L[1].UnitName);
  AssertEquals('none', 0, X.TopLevelNamed('Amount').Count);
end;

{ Go to Implementation: a type's descendants (all of them, by name); a
  method's same-named methods in them (its overrides). }
procedure TCodeIndexTests.TestImplementations;
var
  X: TCodeIndex;
  Src: string;
  L: TCodeSymbols;

  function At(const AFile, AWord: string; ANth: Int): Int;
  var
    I, N: Int;
  begin
    N := 0;
    Result := Pos(AWord, AFile);
    while N < ANth do
    begin
      I := Pos(AWord, Copy(AFile, Result + 1, Length(AFile) - Result - 1));
      Result := Result + 1 + I;
      N := N + 1;
    end;
  end;

  function Show(L: TCodeSymbols): string;
  var
    I: Int;
    Sorted: TList<string>;
  begin
    Sorted := TList<string>.Create();
    for I := 0 to L.Count - 1 do
      if L[I].Container = '' then
        Sorted.Add(L[I].Name)
      else
        Sorted.Add(L[I].Container + '.' + L[I].Name);
    Sorted.Sort((A, B) -> CompareStr(A, B));
    Result := JoinNames(Sorted);
  end;

begin
  X := TCodeIndex.Create();
  Src := 'unit shapes;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  IShape = interface' + #10 + '    function Area(): Float64;' + #10 + '  end;' + #10 +
    '  TShape = class(TInterfacedObject, IShape)' + #10 +
    '    function Area(): Float64; virtual; abstract;' + #10 +
    '    procedure Draw();' + #10 + '  end;' + #10 +
    '  TBox = class(TShape)' + #10 + '    function Area(): Float64; override;' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'function TBox.Area(): Float64; begin Result := 1; end;' + #10 + 'end.';
  X.Update('/w/shapes.pas', Src);
  X.Update('/w/more.pas', 'unit more;' + #10 + 'interface' + #10 + 'uses shapes;' + #10 + 'type' + #10 +
    '  TSquare = class(TBox)' + #10 + '    function Area(): Float64; override;' + #10 + '  end;' + #10 +
    '  TCircle = class(shapes.TShape)' + #10 + '    function Area(): Float64; override;' + #10 +
    '    procedure Draw();' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  AssertEquals('descendants, not only children', 'TBox TCircle TSquare',
    Show(Implementations(X, '/w/shapes.pas', At(Src, 'TShape', 0))));
  AssertEquals('an interface''s implementers and theirs', 'TBox TCircle TShape TSquare',
    Show(Implementations(X, '/w/shapes.pas', At(Src, 'IShape', 0))));
  AssertEquals('overrides below the method', 'TBox.Area TCircle.Area TSquare.Area',
    Show(Implementations(X, '/w/shapes.pas', At(Src, 'Area', 1))));
  AssertEquals('below TBox only', 'TSquare.Area',
    Show(Implementations(X, '/w/shapes.pas', At(Src, 'Area', 2))));
  AssertEquals('an interface method', 'TBox.Area TCircle.Area TShape.Area TSquare.Area',
    Show(Implementations(X, '/w/shapes.pas', At(Src, 'Area', 0))));
  L := Implementations(X, '/w/shapes.pas', At(Src, 'Draw', 0));
  AssertEquals('a same-named method below', 'TCircle.Draw', Show(L));
  AssertEquals('a leaf', '', Show(Implementations(X, '/w/more.pas', 0)));
  AssertEquals('not a declaration', '', Show(Implementations(X, '/w/shapes.pas', 1)));
end;

initialization
  RegisterTest(TCodeIndexTests);
end.
