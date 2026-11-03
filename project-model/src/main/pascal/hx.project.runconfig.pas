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
    { PasBuild profiles to build with. }
    Profiles: TArgs;
    { Detected from the project (one per application module) rather than
      added by the user. }
    Derived: Boolean;
  end;

  TRunConfigs = TList<TRunConfig>;

function RunConfigPath(const AProjectDir: string): string;
function DeriveRunConfigs(AProject: TProject): TRunConfigs;
{ The derived configurations adjusted by .ide/run.json.  AProblems
  describes entries that were ignored, or a file that could not be read
  ('' when all is well). }
function LoadRunConfigs(AFs: IFileSystem; AProject: TProject; out AProblems: string): TRunConfigs;
function FindRunConfig(AConfigs: TRunConfigs; const AName: string): TRunConfig;
{ Write AConfigs as .ide/run.json, recording the derived configurations
  that were removed. }
procedure SaveRunConfigs(AFs: IFileSystem; AProject: TProject; AConfigs: TRunConfigs);
{ The profiles to build AConfig with: its own, and for debugging the
  project's "debug" profile as well (without OPDF debug information there
  is nothing to debug). }
function BuildProfiles(AConfig: TRunConfig; AProject: TProject; ADebug: Boolean): TArgs;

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
  SetLength(Result.Profiles, 0);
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
    begin
      Result.Add(ConfigFor(M, M.Name));
      Result[Result.Count - 1].Derived := True;
    end;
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
    D := E.Find('removed');
    if (D <> nil) and (D.JSONType = jtBoolean) and D.AsBoolean then
    begin
      if C <> nil then
        Result.Delete(Result.IndexOf(C));
      Continue;
    end;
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
    A := E.Find('profiles');
    if (A <> nil) and (A.JSONType = jtArray) then
    begin
      ArgList := TJSONArray(A);
      SetLength(C.Profiles, ArgList.Count);
      for K := 0 to ArgList.Count - 1 do
        C.Profiles[K] := ArgList[K].AsString;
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

function StrArray(const A: TArgs): TJSONArray;
var
  I: Int;
begin
  Result := TJSONArray.Create();
  for I := 0 to Length(A) - 1 do
    Result.Add(A[I]);
end;

procedure SaveRunConfigs(AFs: IFileSystem; AProject: TProject; AConfigs: TRunConfigs);
var
  Root, E: TJSONObject;
  List: TJSONArray;
  Derived: TRunConfigs;
  I: Int;
  C: TRunConfig;
  Dir, Base: string;
begin
  Root := TJSONObject.Create();
  List := TJSONArray.Create();
  Base := IncludeTrailingPathDelimiter(AProject.ProjectDir);
  for I := 0 to AConfigs.Count - 1 do
  begin
    C := AConfigs[I];
    E := TJSONObject.Create();
    E.Add('name', C.Name);
    E.Add('module', C.Module);
    E.Add('args', StrArray(C.Args));
    Dir := C.WorkingDirectory;
    if Dir = AProject.ProjectDir then
      Dir := '.'
    else if Copy(Dir, 0, Length(Base)) = Base then
      Dir := Copy(Dir, Length(Base), Length(Dir) - Length(Base));
    E.Add('workingDirectory', Dir);
    E.Add('profiles', StrArray(C.Profiles));
    List.Add(E);
  end;
  { A detected configuration the user removed stays removed. }
  Derived := DeriveRunConfigs(AProject);
  for I := 0 to Derived.Count - 1 do
    if FindRunConfig(AConfigs, Derived[I].Name) = nil then
    begin
      E := TJSONObject.Create();
      E.Add('name', Derived[I].Name);
      E.Add('removed', True);
      List.Add(E);
    end;
  Root.Add('configurations', List);
  AFs.WriteText(RunConfigPath(AProject.ProjectDir), Root.FormatJSON() + #10);
end;

function BuildProfiles(AConfig: TRunConfig; AProject: TProject; ADebug: Boolean): TArgs;
var
  I: Int;
  Has: Boolean;
begin
  SetLength(Result, Length(AConfig.Profiles));
  for I := 0 to Length(AConfig.Profiles) - 1 do
    Result[I] := AConfig.Profiles[I];
  if not ADebug or (AProject.AvailableProfiles.IndexOf('debug') < 0) then
    Exit;
  Has := False;
  for I := 0 to Length(Result) - 1 do
    if Result[I] = 'debug' then
      Has := True;
  if not Has then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[Length(Result) - 1] := 'debug';
  end;
end;

end.
