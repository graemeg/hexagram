{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.resolve.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.resolve;

type
  TResolveTests = class(TTestCase)
  private
    FUnits: TDictionary<string, string>;
    function Find(const AText, AAt: string; ADelta: Int = 0): TDeclTarget;
  protected
    procedure SetUp; override;
  published
    procedure TestLocalsAndParameters;
    procedure TestNestedRoutineAndResult;
    procedure TestClassMembersFromAMethod;
    procedure TestInheritedMembers;
    procedure TestMemberChains;
    procedure TestUnitLevelAndUsedUnits;
    procedure TestLastUnitWins;
    procedure TestUnresolved;
    procedure TestProgramAndDottedUnit;
  end;

implementation

const
  Main =
    'unit main;' + #10 +
    'interface' + #10 +
    'uses shapes, colours;' + #10 +
    'type' + #10 +
    '  TBase = class' + #10 +
    '    FId: Int;' + #10 +
    '  end;' + #10 +
    '  TWidget = class(TBase)' + #10 +
    '    FShape: TShape;' + #10 +
    '    FCount: Int;' + #10 +
    '    procedure Paint(ACanvas: Int);' + #10 +
    '    property Count: Int read FCount;' + #10 +
    '  end;' + #10 +
    'const' + #10 +
    '  Limit = 10;' + #10 +
    'implementation' + #10 +
    'procedure TWidget.Paint(ACanvas: Int);' + #10 +
    'var' + #10 +
    '  Total: Int;' + #10 +
    '  function Twice(N: Int): Int;' + #10 +
    '  begin' + #10 +
    '    Result := N * 2;' + #10 +
    '  end;' + #10 +
    'begin' + #10 +
    '  Total := Twice(ACanvas) + FCount + Limit + FId;' + #10 +
    '  FShape.Area();' + #10 +
    '  Self.FShape.Name := Red;' + #10 +
    '  shapes.MakeShape();' + #10 +
    '  Unknown := Mystery;' + #10 +
    'end;' + #10 +
    'end.';

  Shapes =
    'unit shapes;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class' + #10 +
    '    Name: string;' + #10 +
    '    function Area(): Float64;' + #10 +
    '  end;' + #10 +
    'const' + #10 +
    '  Red = 1;' + #10 +
    'function MakeShape(): TShape;' + #10 +
    'implementation' + #10 +
    'end.';

  Colours =
    'unit colours;' + #10 +
    'interface' + #10 +
    'const' + #10 +
    '  Red = 2;' + #10 +
    'implementation' + #10 +
    'end.';

procedure TResolveTests.SetUp;
begin
  FUnits := TDictionary<string, string>.Create();
  FUnits['shapes'] := Shapes;
  FUnits['colours'] := Colours;
end;

{ Resolve the identifier at the ADelta'th byte of the first AAt in AText. }
function TResolveTests.Find(const AText, AAt: string; ADelta: Int = 0): TDeclTarget;
var
  Units: TDictionary<string, string>;
begin
  Units := FUnits;
  Result := FindDeclaration('main.pas', AText, Pos(AAt, AText) + ADelta,
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Units.TryGetValue(LowerCase(AUnit), AText);
      APath := LowerCase(AUnit) + '.pas';
    end);
end;

procedure TResolveTests.TestLocalsAndParameters;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'Total := Twice');
  AssertTrue(T.Found);
  AssertEquals('main.pas', T.Path);
  AssertEquals('the local', Pos('Total: Int', Main), T.Offset);
  T := Find(Main, 'ACanvas) + FCount');
  AssertEquals('the parameter of the implementation', Pos('ACanvas: Int);' + #10 + 'var', Main), T.Offset);
end;

procedure TResolveTests.TestNestedRoutineAndResult;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'Twice(ACanvas)');
  AssertEquals('the nested function', Pos('Twice(N: Int)', Main), T.Offset);
  T := Find(Main, 'N * 2');
  AssertEquals('its parameter', Pos('N: Int): Int;', Main), T.Offset);
end;

procedure TResolveTests.TestClassMembersFromAMethod;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'FCount + Limit');
  AssertEquals('a field of the method''s class', Pos('FCount: Int;', Main), T.Offset);
  T := Find(Main, 'Limit + FId');
  AssertEquals('a unit constant', Pos('Limit = 10', Main), T.Offset);
end;

procedure TResolveTests.TestInheritedMembers;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'FId;' + #10 + '  FShape');
  AssertEquals('a field of the ancestor', Pos('FId: Int;', Main), T.Offset);
end;

procedure TResolveTests.TestMemberChains;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'Area();', 0);
  AssertTrue(T.Found);
  AssertEquals('through the field''s type, in another unit', 'shapes.pas', T.Path);
  AssertEquals(Pos('Area(): Float64', Shapes), T.Offset);
  T := Find(Main, 'Name := Red');
  AssertEquals('Self.FShape.Name', Pos('Name: string', Shapes), T.Offset);
  T := Find(Main, 'MakeShape();' + #10 + '  Unknown');
  AssertEquals('a unit-qualified routine', 'shapes.pas', T.Path);
  AssertEquals(Pos('MakeShape(): TShape', Shapes), T.Offset);
  T := Find(Main, 'TShape;' + #10 + '    FCount');
  AssertEquals('a type in a used unit', Pos('TShape = class', Shapes), T.Offset);
end;

procedure TResolveTests.TestUnitLevelAndUsedUnits;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'shapes.MakeShape');
  AssertEquals('the unit name itself', 'shapes.pas', T.Path);
  AssertEquals(Pos('shapes;', Shapes), T.Offset);
end;

procedure TResolveTests.TestLastUnitWins;
var
  T: TDeclTarget;
begin
  { uses shapes, colours: both export Red; colours is later. }
  T := Find(Main, 'Red;' + #10 + '  shapes');
  AssertEquals('colours.pas', T.Path);
  AssertEquals(Pos('Red = 2', Colours), T.Offset);
end;

procedure TResolveTests.TestUnresolved;
begin
  AssertFalse('never guessed', Find(Main, 'Mystery').Found);
  AssertFalse(Find(Main, 'Unknown :=').Found);
  AssertFalse('not on a name', Find(Main, ':= Mystery').Found);
end;

procedure TResolveTests.TestProgramAndDottedUnit;
var
  Src: string;
  T: TDeclTarget;
begin
  FUnits['app.util'] := 'unit app.util;' + #10 + 'interface' + #10 + 'function Helper(): Int;' + #10 +
    'implementation' + #10 + 'function Helper(): Int; begin Result := 1; end;' + #10 + 'end.';
  Src := 'program App;' + #10 + 'uses app.util;' + #10 + 'var' + #10 + '  N: Int;' + #10 + 'begin' + #10 +
    '  N := Helper();' + #10 + 'end.';
  T := Find(Src, 'Helper()', 1);
  AssertTrue('found', T.Found);
  AssertEquals('app.util.pas', T.Path);
  T := Find(Src, 'N := ');
  AssertEquals('a program variable', Pos('N: Int', Src), T.Offset);
end;

initialization
  RegisterTest(TResolveTests);
end.
