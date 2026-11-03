{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The project model built from `pasbuild resolve` output.  Fixtures are real
  PasBuild 1.11 output with machine paths replaced by /work and /home/dev. }

unit hx.project.resolve.tests;

interface

uses
  SysUtils, blaise.testing, hx.project.model, hx.project.resolve;

type
  TResolveTests = class(TTestCase)
  private
    function Single(): TProject;
    function Aggregator(): TProject;
  published
    procedure TestSingleModuleProject;
    procedure TestSingleModuleRoots;
    procedure TestDirectDependenciesOfArtefacts;
    procedure TestArtefactLibrariesFromUnitPaths;
    procedure TestArtefactLibraryPaths;
    procedure TestAggregatorModulesInBuildOrder;
    procedure TestAggregatorModulesInheritVersion;
    procedure TestAggregatorProfiles;
    procedure TestRelativeUnitPathsAreAbsolute;
    procedure TestLocalDependencyOnModuleIsNotALibrary;
    procedure TestLocalDependencyOutsideProjectIsALibrary;
    procedure TestFindModule;
    procedure TestMalformedJsonRaises;
    procedure TestOutputAroundJsonIsIgnored;
    procedure TestApplicationExecutable;
    procedure TestExecutableWithoutOutputPath;
  end;

implementation

const
  SingleJson: string = {$EMBEDSTR 'fixtures/single-with-artefacts.json'};
  AggregatorJson: string = {$EMBEDSTR 'fixtures/aggregator.json'};

function TResolveTests.Single(): TProject;
begin
  Result := ParseResolveOutput(SingleJson, '/work/probe/project.xml');
end;

function TResolveTests.Aggregator(): TProject;
begin
  Result := ParseResolveOutput(AggregatorJson, '/work/ui/project.xml');
end;

procedure TResolveTests.TestSingleModuleProject;
var
  P: TProject;
begin
  P := Single();
  AssertEquals('probe', P.Name);
  AssertEquals('0.1.0', P.Version);
  AssertEquals('/work/probe', P.ProjectDir);
  AssertEquals('/work/probe/project.xml', P.ProjectFile);
  AssertFalse('not an aggregator', P.IsAggregator);
  AssertEquals(1, P.Modules.Count);
  AssertEquals('probe', P.Modules[0].Name);
  AssertTrue('application', P.Modules[0].Kind = mkApplication);
end;

procedure TResolveTests.TestSingleModuleRoots;
var
  M: TModule;
begin
  M := Single().Modules[0];
  AssertEquals('/work/probe/src/main/pascal', M.SourceRoot);
  AssertEquals('/work/probe/src/test/pascal', M.TestRoot);
end;

procedure TResolveTests.TestDirectDependenciesOfArtefacts;
var
  M: TModule;
begin
  M := Single().Modules[0];
  AssertEquals(2, M.Dependencies.Count);
  AssertEquals('cui-widgets', M.Dependencies[0].Name);
  AssertEquals('0.1.0-SNAPSHOT', M.Dependencies[0].Version);
  AssertTrue('artefact', M.Dependencies[0].Kind = dkArtefact);
  AssertEquals('cui-platform-default', M.Dependencies[1].Name);
end;

procedure TResolveTests.TestArtefactLibrariesFromUnitPaths;
var
  P: TProject;
begin
  { PasBuild 1.11 reports only direct artefact dependencies, without paths;
    the full set comes from the unit paths (docs/upstream-gaps.adoc). }
  P := Single();
  AssertEquals(11, P.Libraries.Count);
  AssertTrue('widgets', P.FindLibrary('cui-widgets') <> nil);
  AssertTrue('transitive core', P.FindLibrary('cui-core') <> nil);
  AssertTrue('transitive x11', P.FindLibrary('cui-platform-x11') <> nil);
end;

procedure TResolveTests.TestArtefactLibraryPaths;
var
  L: TLibrary;
begin
  L := Single().FindLibrary('cui-widgets');
  AssertEquals('0.1.0-SNAPSHOT', L.Version);
  AssertTrue('artefact', L.Kind = lkArtefact);
  AssertEquals('/home/dev/.pasbuild/repository/cui-widgets/0.1.0-SNAPSHOT/' +
    'blaise-aarch64-darwin-0.16.0-SNAPSHOT/units', L.UnitDir);
  AssertEquals('/home/dev/.pasbuild/repository/cui-widgets/0.1.0-SNAPSHOT/' +
    'blaise-aarch64-darwin-0.16.0-SNAPSHOT/src', L.SourceDir);
end;

procedure TResolveTests.TestAggregatorModulesInBuildOrder;
var
  P: TProject;
begin
  P := Aggregator();
  AssertEquals('blaise-canvas-ui', P.Name);
  AssertTrue('aggregator', P.IsAggregator);
  AssertEquals(4, P.Modules.Count);
  AssertEquals('cui-core', P.Modules[0].Name);
  AssertEquals('cui-toolkit', P.Modules[1].Name);
  AssertEquals('cui-widgets', P.Modules[2].Name);
  AssertEquals('example-ide', P.Modules[3].Name);
  AssertTrue('library', P.Modules[0].Kind = mkLibrary);
  AssertTrue('application', P.Modules[3].Kind = mkApplication);
end;

procedure TResolveTests.TestAggregatorModulesInheritVersion;
begin
  AssertEquals('0.1.0-SNAPSHOT', Aggregator().Modules[2].Version);
end;

procedure TResolveTests.TestAggregatorProfiles;
var
  P: TProject;
begin
  P := Aggregator();
  AssertEquals(1, P.ActiveProfiles.Count);
  AssertEquals('debug', P.ActiveProfiles[0]);
  AssertEquals(2, P.AvailableProfiles.Count);
  AssertEquals('release', P.AvailableProfiles[1]);
end;

procedure TResolveTests.TestRelativeUnitPathsAreAbsolute;
var
  M: TModule;
begin
  M := Aggregator().FindModule('cui-widgets');
  AssertEquals('/work/ui/widgets/src/main/pascal', M.UnitPaths[0]);
  AssertEquals('/work/ui/toolkit/target/units', M.UnitPaths[1]);
  AssertEquals('/work/ui/widgets/src/main/pascal', M.SourceRoot);
end;

procedure TResolveTests.TestLocalDependencyOnModuleIsNotALibrary;
var
  P: TProject;
begin
  P := Aggregator();
  AssertTrue('toolkit is a module', P.FindLibrary('cui-toolkit') = nil);
  AssertTrue('core is a module', P.FindLibrary('cui-core') = nil);
  AssertTrue('module dependency kind', P.FindModule('cui-widgets').Dependencies[0].Kind = dkModule);
end;

procedure TResolveTests.TestLocalDependencyOutsideProjectIsALibrary;
var
  L: TLibrary;
begin
  { cui-graphics is a local module that the opened project does not contain
    (as Maximus depends on ../framework). }
  L := Aggregator().FindLibrary('cui-graphics');
  AssertTrue('found', L <> nil);
  AssertTrue('external module', L.Kind = lkExternalModule);
  AssertEquals('/work/ui/graphics/src/main/pascal', L.SourceDir);
  AssertEquals('/work/ui/graphics/target/units', L.UnitDir);
end;

procedure TResolveTests.TestFindModule;
var
  P: TProject;
begin
  P := Aggregator();
  AssertEquals('example-ide', P.FindModule('example-ide').Name);
  AssertTrue('missing', P.FindModule('nope') = nil);
end;

procedure TResolveTests.TestMalformedJsonRaises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    ParseResolveOutput('{ "project": ', '/x/project.xml');
  except
    on E: EResolveError do
      Raised := True;
  end;
  AssertTrue('EResolveError', Raised);
end;

procedure TResolveTests.TestOutputAroundJsonIsIgnored;
var
  P: TProject;
begin
  { stdout and stderr arrive merged (docs/upstream-gaps.adoc). }
  P := ParseResolveOutput('[WARN] something' + #10 + SingleJson + #10, '/work/probe/project.xml');
  AssertEquals('probe', P.Name);
end;

procedure TResolveTests.TestApplicationExecutable;
var
  M: TModule;
begin
  M := Single().Modules[0];
  AssertEquals('Probe.pas', M.MainSource);
  AssertEquals('/work/probe/target/probe', M.Executable);
end;

procedure TResolveTests.TestExecutableWithoutOutputPath;
var
  P: TProject;
begin
  P := Aggregator();
  { Older PasBuild reports only executableName: the default output
    directory is assumed. }
  AssertEquals('/work/ui/examples/ide/target/mini-ide', P.FindModule('example-ide').Executable);
  AssertEquals('a library has none', '', P.FindModule('cui-core').Executable);
end;

initialization
  RegisterTest(TResolveTests);

end.
