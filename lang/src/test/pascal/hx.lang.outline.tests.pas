{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.outline.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.tree, hx.lang.parser, hx.lang.outline;

type
  TOutlineTests = class(TTestCase)
  published
    procedure TestUnit;
    procedure TestOffsets;
    procedure TestBreadcrumbs;
  end;

implementation

const
  Src =
    'unit shapes;' + #10 +
    'interface' + #10 +
    'const' + #10 +
    '  Max = 10;' + #10 +
    'type' + #10 +
    '  TKind = (kOne, kTwo);' + #10 +
    '  TShape = class(TObject)' + #10 +
    '  private' + #10 +
    '    FName, FTitle: string;' + #10 +
    '  public' + #10 +
    '    constructor Create(const AName: string);' + #10 +
    '    function   Area():' + #10 +
    '      Float64; virtual;' + #10 +
    '    property Name: string read FName;' + #10 +
    '  end;' + #10 +
    '  IShape = interface' + #10 +
    '    procedure Draw();' + #10 +
    '  end;' + #10 +
    'var' + #10 +
    '  Count: Int;' + #10 +
    'function Make(): TShape;' + #10 +
    'implementation' + #10 +
    'constructor TShape.Create(const AName: string);' + #10 +
    'begin end;' + #10 +
    'function Make(): TShape; begin end;' + #10 +
    'end.';

function Show(AItems: TList<TOutlineItem>): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to AItems.Count - 1 do
  begin
    if AItems[I].Depth > 0 then
      Result := Result + '  ';
    Result := Result + OutlineKindName(AItems[I].Kind) + ' ' + AItems[I].Name + AItems[I].Detail + #10;
  end;
end;

procedure TOutlineTests.TestUnit;
begin
  AssertEquals(
    'const Max' + #10 +
    'type TKind' + #10 +
    'class TShape(TObject)' + #10 +
    '  field FName: string' + #10 +
    '  field FTitle: string' + #10 +
    '  constructor Create(const AName: string)' + #10 +
    '  function Area(): Float64' + #10 +
    '  property Name: string' + #10 +
    'interface IShape' + #10 +
    '  procedure Draw()' + #10 +
    'var Count: Int' + #10 +
    'function Make(): TShape' + #10 +
    'constructor TShape.Create(const AName: string)' + #10 +
    'function Make(): TShape' + #10,
    Show(Outline(Parse(Src))));
end;

procedure TOutlineTests.TestOffsets;
var
  L: TList<TOutlineItem>;
begin
  L := Outline(Parse(Src));
  AssertEquals('at the name', Pos('TShape = class', Src), L[2].Offset);
  AssertEquals(Pos('Area()', Src), L[6].Offset);
  AssertEquals('the implementation''s name', Pos('TShape.Create', Src), L[12].Offset);
end;

{ The navigation path at an offset: the unit, then each declaration
  around it, a method's body as its type and its name. }
procedure TOutlineTests.TestBreadcrumbs;
const
  Shapes = '''
    unit demo.shapes;
    interface
    type
      TShape = class
        function Area(): Float64;
      end;
    implementation
    function TShape.Area(): Float64;
    begin
      Result := 2 * 1;
    end;
    procedure Free();
    begin
    end;
    end.
    ''';
var
  Root: TGreen;
  At: Int;

  function Shown(const AWord: string): string;
  var
    L: TList<TCrumb>;
    I: Int;
  begin
    L := Breadcrumbs(Root, Outline(Root), Pos(AWord, Shapes));
    Result := '';
    for I := 0 to L.Count - 1 do
    begin
      if I > 0 then
        Result := Result + ' > ';
      Result := Result + L[I].Text;
    end;
  end;

begin
  Root := Parse(Shapes);
  AssertEquals('demo.shapes', UnitNameOf(Root));
  AssertEquals('demo.shapes', Shown('interface'));
  AssertEquals('demo.shapes > TShape', Shown('class'));
  AssertEquals('demo.shapes > TShape > Area', Shown('Area()'));
  AssertEquals('a body', 'demo.shapes > TShape > Area', Shown('2 * 1'));
  AssertEquals('demo.shapes > Free', Shown('Free'));
  At := Breadcrumbs(Root, Outline(Root), Pos('2 * 1', Shapes))[2].Offset;
  AssertEquals('the type''s crumb is its declaration', Pos('TShape = class', Shapes),
    Breadcrumbs(Root, Outline(Root), Pos('2 * 1', Shapes))[1].Offset);
  AssertTrue('the method''s crumb is its heading', (At >= Pos('TShape.Area', Shapes)) and
    (At < Pos('2 * 1', Shapes) - 20));
end;

initialization
  RegisterTest(TOutlineTests);
end.
