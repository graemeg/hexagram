{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.json.tests;

interface

uses
  SysUtils, blaise.testing, json.types, json.parser,
  hx.project.model, hx.project.resolve, hx.project.json;

type
  TProjectJsonTests = class(TTestCase)
  private
    function Exported(): TJSONObject;
  published
    procedure TestProjectFields;
    procedure TestModules;
    procedure TestModuleDependencies;
    procedure TestLibraries;
  end;

implementation

const
  AggregatorJson: string = {$EMBEDSTR 'fixtures/aggregator.json'};

function TProjectJsonTests.Exported(): TJSONObject;
var
  P: TProject;
begin
  P := ParseResolveOutput(AggregatorJson, '/work/ui/project.xml');
  Result := TJSONObject(TJSONParser.Create(ProjectToJson(P)).Parse());
end;

procedure TProjectJsonTests.TestProjectFields;
var
  J: TJSONObject;
begin
  J := Exported();
  AssertEquals('blaise-canvas-ui', J.Find('name').AsString);
  AssertEquals('0.1.0-SNAPSHOT', J.Find('version').AsString);
  AssertEquals('/work/ui/project.xml', J.Find('projectFile').AsString);
  AssertTrue('aggregator', J.Find('aggregator').AsBoolean);
  AssertEquals('debug', TJSONArray(J.Find('activeProfiles'))[0].AsString);
end;

procedure TProjectJsonTests.TestModules;
var
  Mods: TJSONArray;
  M: TJSONObject;
begin
  Mods := TJSONArray(Exported().Find('modules'));
  AssertEquals(4, Mods.Count);
  M := TJSONObject(Mods[3]);
  AssertEquals('example-ide', M.Find('name').AsString);
  AssertEquals('application', M.Find('kind').AsString);
  AssertEquals('/work/ui/examples/ide/src/main/pascal', M.Find('sourceRoot').AsString);
  AssertEquals('/work/ui/examples/ide/src/test/pascal', M.Find('testRoot').AsString);
end;

procedure TProjectJsonTests.TestModuleDependencies;
var
  M, D: TJSONObject;
begin
  M := TJSONObject(TJSONArray(Exported().Find('modules'))[2]);
  D := TJSONObject(TJSONArray(M.Find('dependencies'))[0]);
  AssertEquals('cui-toolkit', D.Find('name').AsString);
  AssertEquals('module', D.Find('kind').AsString);
end;

procedure TProjectJsonTests.TestLibraries;
var
  Libs: TJSONArray;
  L: TJSONObject;
  I: Int;
  Found: Boolean;
begin
  Libs := TJSONArray(Exported().Find('libraries'));
  Found := False;
  for I := 0 to Libs.Count - 1 do
  begin
    L := TJSONObject(Libs[I]);
    if L.Find('name').AsString = 'cui-graphics' then
    begin
      Found := True;
      AssertEquals('external-module', L.Find('kind').AsString);
      AssertEquals('/work/ui/graphics/src/main/pascal', L.Find('sourceDir').AsString);
    end;
  end;
  AssertTrue('cui-graphics listed', Found);
end;

initialization
  RegisterTest(TProjectJsonTests);

end.
