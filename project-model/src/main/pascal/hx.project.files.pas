{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The files of a project: every file in each module's directory (without
  build output and hidden directories) and the sources of its external
  libraries, which are read-only.  Feeds Go to File, Find in Files and the
  Project tool window. }

unit hx.project.files;

interface

uses
  Generics.Collections, hx.core.files, hx.project.model;

type
  TProjectFile = record
    Path: string;
    { Relative to the module directory or the library's source directory. }
    RelativePath: string;
    { Module or library name. }
    Owner: string;
    ReadOnly: Boolean;
  end;

function CollectProjectFiles(AProject: TProject; AFs: IFileSystem): TList<TProjectFile>;
{ The module or library holding APath, or ''. }
function OwnerOf(AProject: TProject; const APath: string): string;
function IsLibraryPath(AProject: TProject; const APath: string): Boolean;
{ Directories never listed: build output, VCS and IDE state. }
function IsSkippedDirectory(const AName: string): Boolean;

implementation

uses
  SysUtils;

function IsSkippedDirectory(const AName: string): Boolean;
begin
  Result := (AName = 'target') or (AName = 'node_modules') or
    ((Length(AName) > 0) and (AName[0] = 46));  { hidden: .git, .ide, .codegraph }
end;

procedure Walk(AFs: IFileSystem; const ARoot, ADir, AOwner: string; AReadOnly: Boolean;
  AOut: TList<TProjectFile>; ASkipModules: TList<string>);
var
  E: TList<TDirEntry>;
  I: Int;
  P: string;
  F: TProjectFile;
begin
  E := AFs.List(ADir);
  for I := 0 to E.Count - 1 do
  begin
    P := ADir + '/' + E[I].Name;
    if E[I].IsDir then
    begin
      if not IsSkippedDirectory(E[I].Name) and (ASkipModules.IndexOf(P) < 0) then
        Walk(AFs, ARoot, P, AOwner, AReadOnly, AOut, ASkipModules);
    end
    else
    begin
      F.Path := P;
      F.RelativePath := Copy(P, Length(ARoot) + 1, Length(P) - Length(ARoot) - 1);
      F.Owner := AOwner;
      F.ReadOnly := AReadOnly;
      AOut.Add(F);
    end;
  end;
end;

function CollectProjectFiles(AProject: TProject; AFs: IFileSystem): TList<TProjectFile>;
var
  I, J: Int;
  Others: TList<string>;
begin
  Result := TList<TProjectFile>.Create();
  for I := 0 to AProject.Modules.Count - 1 do
  begin
    { A module's directory may contain other modules (an aggregator's root
      holds them all); each is listed under its own name. }
    Others := TList<string>.Create();
    for J := 0 to AProject.Modules.Count - 1 do
      if J <> I then
        Others.Add(AProject.Modules[J].ProjectDir);
    Walk(AFs, AProject.Modules[I].ProjectDir, AProject.Modules[I].ProjectDir, AProject.Modules[I].Name,
      False, Result, Others);
  end;
  for I := 0 to AProject.Libraries.Count - 1 do
    if (AProject.Libraries[I].SourceDir <> '') and AFs.IsDirectory(AProject.Libraries[I].SourceDir) then
      Walk(AFs, AProject.Libraries[I].SourceDir, AProject.Libraries[I].SourceDir,
        AProject.Libraries[I].Name, True, Result, TList<string>.Create());
end;

function Under(const APath, ADir: string): Boolean;
begin
  Result := (ADir <> '') and (Copy(APath, 0, Length(ADir) + 1) = ADir + '/');
end;

function OwnerOf(AProject: TProject; const APath: string): string;
var
  I: Int;
  Best: Int;
begin
  Result := '';
  Best := -1;
  for I := 0 to AProject.Modules.Count - 1 do
    if Under(APath, AProject.Modules[I].ProjectDir) and (Length(AProject.Modules[I].ProjectDir) > Best) then
    begin
      Result := AProject.Modules[I].Name;
      Best := Length(AProject.Modules[I].ProjectDir);
    end;
  if Result <> '' then
    Exit;
  for I := 0 to AProject.Libraries.Count - 1 do
    if Under(APath, AProject.Libraries[I].SourceDir) then
      Exit(AProject.Libraries[I].Name);
end;

function IsLibraryPath(AProject: TProject; const APath: string): Boolean;
var
  I: Int;
begin
  for I := 0 to AProject.Libraries.Count - 1 do
    if Under(APath, AProject.Libraries[I].SourceDir) then
      Exit(True);
  Result := False;
end;

end.
