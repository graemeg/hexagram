{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
(* Run configurations (docs/plan.adoc, "Project model").  They are derived:
  one per application module, running its executable in the module's
  directory.  <project>/.ide/run.json, edited as text (there are no
  settings dialogs), adjusts them or adds more:

    {"configurations": [
      {"name": "app", "args": ["--verbose"]},
      {"name": "app on sample", "module": "app", "args": ["sample.txt"],
       "workingDirectory": "samples"}
    ]}

  An entry naming a derived configuration overrides its arguments or
  working directory; any other entry adds a configuration for "module".
  A relative working directory is taken from the project directory. *)

unit hx.project.runconfig;

interface

uses
  Generics.Collections, hx.core.process, hx.core.files, hx.project.model;

type
  TRunConfig = class
  public
    Name: string;
    Module: string;
    Executable: string;
    Args: TArgs;
    WorkingDirectory: string;
  end;

  TRunConfigs = TList<TRunConfig>;

function RunConfigPath(const AProjectDir: string): string;
function DeriveRunConfigs(AProject: TProject): TRunConfigs;
{ The derived configurations adjusted by .ide/run.json.  AProblems
  describes entries that were ignored, or a file that could not be read
  ('' when all is well). }
function LoadRunConfigs(AFs: IFileSystem; AProject: TProject; out AProblems: string): TRunConfigs;
function FindRunConfig(AConfigs: TRunConfigs; const AName: string): TRunConfig;

implementation

uses
  SysUtils, json.types, json.parser, hx.core.paths;

function RunConfigPath(const AProjectDir: string): string;
begin
  Result := JoinPath(AProjectDir, '.ide/run.json');
end;

function ConfigFor(AModule: TModule; const AName: string): TRunConfig;
begin
  Result := TRunConfig.Create();
  Result.Name := AName;
  Result.Module := AModule.Name;
  Result.Executable := AModule.Executable;
  Result.WorkingDirectory := AModule.ProjectDir;
  SetLength(Result.Args, 0);
end;

function DeriveRunConfigs(AProject: TProject): TRunConfigs;
var
  I: Int;
  M: TModule;
begin
  Result := TRunConfigs.Create();
  for I := 0 to AProject.Modules.Count - 1 do
  begin
    M := AProject.Modules[I];
    if (M.Kind = mkApplication) and (M.Executable <> '') then
      Result.Add(ConfigFor(M, M.Name));
  end;
end;

function FindRunConfig(AConfigs: TRunConfigs; const AName: string): TRunConfig;
var
  I: Int;
begin
  for I := 0 to AConfigs.Count - 1 do
    if AConfigs[I].Name = AName then
      Exit(AConfigs[I]);
  Result := nil;
end;

function StrField(AObj: TJSONObject; const AName: string): string;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D = nil) or (D.JSONType <> jtString) then
    Exit('');
  Result := D.AsString;
end;

procedure Note(var AProblems: string; const AText: string);
begin
  if AProblems <> '' then
    AProblems := AProblems + #10;
  AProblems := AProblems + AText;
end;

function LoadRunConfigs(AFs: IFileSystem; AProject: TProject; out AProblems: string): TRunConfigs;
var
  Path, Name, ModName, Dir: string;
  D, A: TJSONData;
  Root, E: TJSONObject;
  List, ArgList: TJSONArray;
  I, K: Int;
  C: TRunConfig;
  M: TModule;
begin
  AProblems := '';
  Result := DeriveRunConfigs(AProject);
  Path := RunConfigPath(AProject.ProjectDir);
  if not AFs.Exists(Path) then
    Exit;
  try
    D := TJSONParser.Create(AFs.ReadText(Path)).Parse();
  except
    on X: Exception do
    begin
      Note(AProblems, Path + ': ' + X.Message);
      Exit;
    end;
  end;
  if D.JSONType <> jtObject then
  begin
    Note(AProblems, Path + ': not a JSON object');
    Exit;
  end;
  Root := TJSONObject(D);
  A := Root.Find('configurations');
  if (A = nil) or (A.JSONType <> jtArray) then
    Exit;
  List := TJSONArray(A);
  for I := 0 to List.Count - 1 do
  begin
    if List[I].JSONType <> jtObject then
      Continue;
    E := TJSONObject(List[I]);
    Name := StrField(E, 'name');
    if Name = '' then
    begin
      Note(AProblems, Path + ': a configuration has no name');
      Continue;
    end;
    C := FindRunConfig(Result, Name);
    if C = nil then
    begin
      ModName := StrField(E, 'module');
      M := AProject.FindModule(ModName);
      if (M = nil) or (M.Executable = '') then
      begin
        Note(AProblems, Path + ': "' + Name + '": no application module "' + ModName + '"');
        Continue;
      end;
      C := ConfigFor(M, Name);
      Result.Add(C);
    end;
    A := E.Find('args');
    if (A <> nil) and (A.JSONType = jtArray) then
    begin
      ArgList := TJSONArray(A);
      SetLength(C.Args, ArgList.Count);
      for K := 0 to ArgList.Count - 1 do
        C.Args[K] := ArgList[K].AsString;
    end;
    Dir := StrField(E, 'workingDirectory');
    if Dir <> '' then
    begin
      if IsAbsolutePath(Dir) then
        C.WorkingDirectory := NormalisePath(Dir)
      else
        C.WorkingDirectory := NormalisePath(JoinPath(AProject.ProjectDir, Dir));
    end;
  end;
end;

end.
