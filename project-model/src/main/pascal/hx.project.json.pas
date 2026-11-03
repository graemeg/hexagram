{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ TProject as JSON: the output of `hexagram-cli project`, and the form used
  for golden end-to-end tests. }

unit hx.project.json;

interface

uses
  hx.project.model;

{ Pretty-printed with two-space indentation. }
function ProjectToJson(AProject: TProject): string;

implementation

uses
  Generics.Collections, json.types;

function Strings(AList: TList<string>): TJSONArray;
var
  I: Int;
begin
  Result := TJSONArray.Create();
  for I := 0 to AList.Count - 1 do
    Result.Add(AList[I]);
end;

function ModuleJson(M: TModule): TJSONObject;
var
  Deps: TJSONArray;
  D: TJSONObject;
  I: Int;
begin
  Result := TJSONObject.Create();
  Result.Add('name', M.Name);
  Result.Add('version', M.Version);
  Result.Add('kind', ModuleKindName(M.Kind));
  Result.Add('projectDir', M.ProjectDir);
  Result.Add('sourceRoot', M.SourceRoot);
  Result.Add('testRoot', M.TestRoot);
  Result.Add('defines', Strings(M.Defines));
  Result.Add('unitPaths', Strings(M.UnitPaths));
  Deps := TJSONArray.Create();
  for I := 0 to M.Dependencies.Count - 1 do
  begin
    D := TJSONObject.Create();
    D.Add('name', M.Dependencies[I].Name);
    D.Add('version', M.Dependencies[I].Version);
    D.Add('kind', DependencyKindName(M.Dependencies[I].Kind));
    Deps.Add(D);
  end;
  Result.Add('dependencies', Deps);
end;

function ProjectToJson(AProject: TProject): string;
var
  Root, L: TJSONObject;
  Mods, Libs: TJSONArray;
  I: Int;
begin
  Root := TJSONObject.Create();
  Root.Add('name', AProject.Name);
  Root.Add('version', AProject.Version);
  Root.Add('projectFile', AProject.ProjectFile);
  Root.Add('projectDir', AProject.ProjectDir);
  Root.Add('aggregator', AProject.IsAggregator);
  Root.Add('activeProfiles', Strings(AProject.ActiveProfiles));
  Root.Add('availableProfiles', Strings(AProject.AvailableProfiles));
  Mods := TJSONArray.Create();
  for I := 0 to AProject.Modules.Count - 1 do
    Mods.Add(ModuleJson(AProject.Modules[I]));
  Root.Add('modules', Mods);
  Libs := TJSONArray.Create();
  for I := 0 to AProject.Libraries.Count - 1 do
  begin
    L := TJSONObject.Create();
    L.Add('name', AProject.Libraries[I].Name);
    L.Add('version', AProject.Libraries[I].Version);
    L.Add('kind', LibraryKindName(AProject.Libraries[I].Kind));
    L.Add('sourceDir', AProject.Libraries[I].SourceDir);
    L.Add('unitDir', AProject.Libraries[I].UnitDir);
    Libs.Add(L);
  end;
  Root.Add('libraries', Libs);
  Result := Root.FormatJSON();
end;

end.
