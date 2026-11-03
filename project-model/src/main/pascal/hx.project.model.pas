{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The workspace's view of a PasBuild project (docs/plan.adoc, "Project
  model and PasBuild").  Plain data: built by hx.project.resolve, read by
  the index, the build model and the UI.  Paths are absolute. }

unit hx.project.model;

interface

uses
  Generics.Collections;

type
  TModuleKind = (mkApplication, mkLibrary, mkAggregator, mkUnknown);

  { dkModule: another module of the opened project.
    dkLocal: a module outside it, referenced by path.
    dkArtefact: an installed artefact from the PasBuild repository. }
  TDependencyKind = (dkModule, dkLocal, dkArtefact);

  TDependency = class
  public
    Name: string;
    Version: string;
    Kind: TDependencyKind;
    { Empty when PasBuild does not report them (artefacts, PasBuild 1.11). }
    SourceDir: string;
    UnitDir: string;
  end;

  TModule = class
  public
    Name: string;
    Version: string;
    Kind: TModuleKind;
    ProjectDir: string;
    SourceRoot: string;
    TestRoot: string;
    { Applications: the program file (relative to SourceRoot) and the
      absolute path of the built executable; '' for libraries. }
    MainSource: string;
    Executable: string;
    UnitPaths: TList<string>;
    Defines: TList<string>;
    Dependencies: TList<TDependency>;
    constructor Create();
  end;

  { lkArtefact: installed in the PasBuild repository (read-only sources).
    lkExternalModule: a module outside the project, used through its path. }
  TLibraryKind = (lkArtefact, lkExternalModule);

  { A source root outside the project: shown under External Libraries and
    indexed as read-only. }
  TLibrary = class
  public
    Name: string;
    Version: string;
    Kind: TLibraryKind;
    SourceDir: string;
    UnitDir: string;
  end;

  TProject = class
  public
    Name: string;
    Version: string;
    ProjectFile: string;
    ProjectDir: string;
    IsAggregator: Boolean;
    ActiveProfiles: TList<string>;
    AvailableProfiles: TList<string>;
    { In PasBuild's build order; a single-module project has one. }
    Modules: TList<TModule>;
    Libraries: TList<TLibrary>;
    constructor Create();
    function FindModule(const AName: string): TModule;
    function FindLibrary(const AName: string): TLibrary;
  end;

function ModuleKindName(AKind: TModuleKind): string;
function LibraryKindName(AKind: TLibraryKind): string;
function DependencyKindName(AKind: TDependencyKind): string;

implementation

constructor TModule.Create();
begin
  UnitPaths := TList<string>.Create();
  Defines := TList<string>.Create();
  Dependencies := TList<TDependency>.Create();
end;

constructor TProject.Create();
begin
  ActiveProfiles := TList<string>.Create();
  AvailableProfiles := TList<string>.Create();
  Modules := TList<TModule>.Create();
  Libraries := TList<TLibrary>.Create();
end;

function TProject.FindModule(const AName: string): TModule;
var
  I: Int;
begin
  for I := 0 to Modules.Count - 1 do
    if Modules[I].Name = AName then
      Exit(Modules[I]);
  Result := nil;
end;

function TProject.FindLibrary(const AName: string): TLibrary;
var
  I: Int;
begin
  for I := 0 to Libraries.Count - 1 do
    if Libraries[I].Name = AName then
      Exit(Libraries[I]);
  Result := nil;
end;

function ModuleKindName(AKind: TModuleKind): string;
const
  Names: array[TModuleKind] of string = ('application', 'library', 'aggregator', 'unknown');
begin
  Result := Names[AKind];
end;

function LibraryKindName(AKind: TLibraryKind): string;
const
  Names: array[TLibraryKind] of string = ('artefact', 'external-module');
begin
  Result := Names[AKind];
end;

function DependencyKindName(AKind: TDependencyKind): string;
const
  Names: array[TDependencyKind] of string = ('module', 'local', 'artefact');
begin
  Result := Names[AKind];
end;

end.
