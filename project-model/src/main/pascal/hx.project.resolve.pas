{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Builds a TProject from `pasbuild resolve` JSON (PasBuild 1.11 format):
  either a single module (keys at the root) or an aggregator ("modules"
  array plus "buildOrder").

  PasBuild 1.11 reports artefact dependencies by name and version only, and
  transitive artefacts only as unit paths.  Libraries are therefore also
  derived from unit paths of the form
  <repo>/repository/<name>/<version>/<target>/units, whose sources sit in
  the sibling src/ directory.  docs/upstream-gaps.adoc tracks the PasBuild
  change that makes this unnecessary; explicit sourceDir/unitDir values win
  when present. }

unit hx.project.resolve;

interface

uses
  SysUtils, hx.project.model;

type
  EResolveError = class(Exception);

{ AOutput is the resolve command's output (text around the JSON object is
  ignored); AProjectFile is the project.xml it was run for. }
function ParseResolveOutput(const AOutput, AProjectFile: string): TProject;

implementation

uses
  Generics.Collections, json.types, json.parser, hx.core.paths;

function Str(AObj: TJSONObject; const AName: string): string;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D = nil) or D.IsNull() then
    Exit('');
  Result := D.AsString;
end;

function Obj(AObj: TJSONObject; const AName: string): TJSONObject;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtObject) then
    Result := TJSONObject(D)
  else
    Result := nil;
end;

function Arr(AObj: TJSONObject; const AName: string): TJSONArray;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtArray) then
    Result := TJSONArray(D)
  else
    Result := nil;
end;

procedure AddStrings(AArr: TJSONArray; AList: TList<string>; const ABase: string);
var
  I: Int;
  S: string;
begin
  if AArr = nil then
    Exit;
  for I := 0 to AArr.Count - 1 do
  begin
    S := AArr[I].AsString;
    if ABase <> '' then
      S := NormalisePath(JoinPath(ABase, S));
    AList.Add(S);
  end;
end;

function KindOf(const AType: string): TModuleKind;
begin
  if AType = 'application' then
    Result := mkApplication
  else if AType = 'library' then
    Result := mkLibrary
  else if AType = 'pom' then
    Result := mkAggregator
  else
    Result := mkUnknown;
end;

function ParseModule(AJson: TJSONObject; const AName, AVersion, ADir: string): TModule;
var
  Dirs, Info, Output: TJSONObject;
  Deps: TJSONArray;
  D: TJSONObject;
  Dep: TDependency;
  I: Int;
  Source, Test, Kind, ExeName, ExePath, OutDir: string;
begin
  Result := TModule.Create();
  Result.Name := AName;
  Result.Version := AVersion;
  Result.ProjectDir := ADir;
  Source := 'src/main/pascal';
  Test := 'src/test/pascal';
  { An aggregator's module carries projectType itself; a single-module
    project reports it under "project". }
  Info := Obj(AJson, 'project');
  Kind := Str(AJson, 'projectType');
  if (Kind = '') and (Info <> nil) then
    Kind := Str(Info, 'projectType');
  Result.Kind := KindOf(Kind);
  Result.MainSource := Str(AJson, 'mainSource');
  ExeName := Str(AJson, 'executableName');
  if Info <> nil then
  begin
    if Result.MainSource = '' then
      Result.MainSource := Str(Info, 'mainSource');
    if ExeName = '' then
      ExeName := Str(Info, 'executableName');
  end;
  if Result.Kind = mkApplication then
  begin
    Output := Obj(AJson, 'output');
    ExePath := '';
    OutDir := 'target';
    if Output <> nil then
    begin
      ExePath := Str(Output, 'executable');
      if Str(Output, 'directory') <> '' then
        OutDir := Str(Output, 'directory');
    end;
    if (ExePath = '') and (ExeName <> '') then
      ExePath := JoinPath(OutDir, ExeName);
    if ExePath <> '' then
      Result.Executable := NormalisePath(JoinPath(ADir, ExePath));
  end;
  Dirs := Obj(AJson, 'directories');
  if Dirs <> nil then
  begin
    if Str(Dirs, 'source') <> '' then
      Source := Str(Dirs, 'source');
    if Str(Dirs, 'testSource') <> '' then
      Test := Str(Dirs, 'testSource');
  end;
  Result.SourceRoot := NormalisePath(JoinPath(ADir, Source));
  Result.TestRoot := NormalisePath(JoinPath(ADir, Test));
  AddStrings(Arr(AJson, 'unitPaths'), Result.UnitPaths, ADir);
  AddStrings(Arr(AJson, 'defines'), Result.Defines, '');
  Deps := Arr(AJson, 'dependencies');
  if Deps <> nil then
    for I := 0 to Deps.Count - 1 do
    begin
      D := TJSONObject(Deps[I]);
      Dep := TDependency.Create();
      Dep.Name := Str(D, 'name');
      Dep.Version := Str(D, 'version');
      if Str(D, 'type') = 'local' then
        Dep.Kind := dkLocal
      else
        Dep.Kind := dkArtefact;
      Dep.SourceDir := Str(D, 'sourceDir');
      Dep.UnitDir := Str(D, 'unitDir');
      Result.Dependencies.Add(Dep);
    end;
end;

procedure AddLibrary(AProject: TProject; const AName, AVersion: string; AKind: TLibraryKind;
  const ASourceDir, AUnitDir: string);
var
  L: TLibrary;
begin
  if (AName = '') or (AProject.FindModule(AName) <> nil) then
    Exit;
  L := AProject.FindLibrary(AName);
  if L = nil then
  begin
    L := TLibrary.Create();
    L.Name := AName;
    L.Version := AVersion;
    L.Kind := AKind;
    AProject.Libraries.Add(L);
  end;
  if (L.SourceDir = '') and (ASourceDir <> '') then
    L.SourceDir := ASourceDir;
  if (L.UnitDir = '') and (AUnitDir <> '') then
    L.UnitDir := AUnitDir;
end;

{ <...>/repository/<name>/<version>/<target>/units → True with the parts. }
function ArtefactUnitDir(const APath: string; out AName, AVersion: string): Boolean;
var
  S: TPathSegments;
  N: Int;
begin
  S := PathSegments(APath);
  N := Length(S);
  Result := (N >= 5) and (S[N - 1] = 'units') and (S[N - 5] = 'repository');
  if Result then
  begin
    AName := S[N - 4];
    AVersion := S[N - 3];
  end;
end;

procedure CollectLibraries(AProject: TProject);
var
  I, J: Int;
  M: TModule;
  Dep: TDependency;
  Name, Version: string;
begin
  for I := 0 to AProject.Modules.Count - 1 do
  begin
    M := AProject.Modules[I];
    for J := 0 to M.Dependencies.Count - 1 do
    begin
      Dep := M.Dependencies[J];
      if AProject.FindModule(Dep.Name) <> nil then
        Dep.Kind := dkModule
      else if Dep.Kind = dkLocal then
        AddLibrary(AProject, Dep.Name, Dep.Version, lkExternalModule, Dep.SourceDir, Dep.UnitDir)
      else
        AddLibrary(AProject, Dep.Name, Dep.Version, lkArtefact, Dep.SourceDir, Dep.UnitDir);
    end;
    for J := 0 to M.UnitPaths.Count - 1 do
      if ArtefactUnitDir(M.UnitPaths[J], Name, Version) then
        AddLibrary(AProject, Name, Version, lkArtefact,
          JoinPath(ParentDir(M.UnitPaths[J]), 'src'), M.UnitPaths[J]);
    { A direct artefact dependency was added above without paths; AddLibrary
      fills them in from its unit path here. }
  end;
end;

function ExtractJson(const AOutput: string): string;
var
  First, Last, I: Int;
begin
  First := -1;
  Last := -1;
  for I := 0 to Length(AOutput) - 1 do
    if AOutput[I] = 123 then  // opening brace
    begin
      First := I;
      Break;
    end;
  for I := Length(AOutput) - 1 downto 0 do
    if AOutput[I] = 125 then  // closing brace
    begin
      Last := I;
      Break;
    end;
  if (First < 0) or (Last < First) then
    raise EResolveError.Create('pasbuild resolve produced no JSON: ' + AOutput);
  Result := Copy(AOutput, First, Last - First + 1);
end;

function ParseResolveOutput(const AOutput, AProjectFile: string): TProject;
var
  Root, Info, MJson: TJSONObject;
  Data: TJSONData;
  Mods, Order: TJSONArray;
  ByName: TDictionary<string, TJSONObject>;
  I: Int;
  Name: string;
begin
  try
    Data := TJSONParser.Create(ExtractJson(AOutput)).Parse();
  except
    on E: EResolveError do
      raise;
    on E: Exception do
      raise EResolveError.Create('cannot parse pasbuild resolve output: ' + E.Message);
  end;
  if Data.JSONType <> jtObject then
    raise EResolveError.Create('pasbuild resolve output is not a JSON object');
  Root := TJSONObject(Data);
  Info := Obj(Root, 'project');
  if Info = nil then
    raise EResolveError.Create('pasbuild resolve output has no "project" object');

  Result := TProject.Create();
  Result.Name := Str(Info, 'name');
  Result.Version := Str(Info, 'version');
  Result.ProjectDir := Str(Info, 'projectDir');
  if Result.ProjectDir = '' then
    Result.ProjectDir := ParentDir(AProjectFile);
  Result.ProjectFile := AProjectFile;
  AddStrings(Arr(Root, 'activeProfiles'), Result.ActiveProfiles, '');
  AddStrings(Arr(Root, 'availableProfiles'), Result.AvailableProfiles, '');

  Mods := Arr(Root, 'modules');
  if Mods = nil then
    Result.Modules.Add(ParseModule(Root, Result.Name, Result.Version, Result.ProjectDir))
  else
  begin
    Result.IsAggregator := True;
    ByName := TDictionary<string, TJSONObject>.Create();
    for I := 0 to Mods.Count - 1 do
    begin
      MJson := TJSONObject(Mods[I]);
      ByName[Str(MJson, 'name')] := MJson;
    end;
    Order := Arr(Root, 'buildOrder');
    if Order = nil then
      Order := TJSONArray.Create();
    for I := 0 to Order.Count - 1 do
    begin
      Name := Order[I].AsString;
      if ByName.TryGetValue(Name, MJson) then
      begin
        Result.Modules.Add(ParseModule(MJson, Name, Result.Version, Str(MJson, 'projectDir')));
        ByName.Remove(Name);
      end;
    end;
    { Modules missing from buildOrder keep their listed order. }
    for I := 0 to Mods.Count - 1 do
    begin
      MJson := TJSONObject(Mods[I]);
      Name := Str(MJson, 'name');
      if ByName.ContainsKey(Name) then
        Result.Modules.Add(ParseModule(MJson, Name, Result.Version, Str(MJson, 'projectDir')));
    end;
  end;
  CollectLibraries(Result);
end;

end.
