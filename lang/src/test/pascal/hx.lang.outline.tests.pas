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
  SysUtils, Generics.Collections, blaise.testing, hx.lang.parser, hx.lang.outline;

type
  TOutlineTests = class(TTestCase)
  published
    procedure TestUnit;
    procedure TestOffsets;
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

initialization
  RegisterTest(TOutlineTests);
end.
