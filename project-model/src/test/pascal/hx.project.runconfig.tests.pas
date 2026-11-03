{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.runconfig.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  hx.core.memfs, hx.core.process, hx.project.model, hx.project.resolve, hx.project.runconfig;

type
  TRunConfigTests = class(TTestCase)
  private
    function Aggregator(): TProject;
    function Fs(const ARunJson: string): TMemoryFileSystem;
  published
    procedure TestOnePerApplication;
    procedure TestSingleModuleApplication;
    procedure TestOverridesArgsAndDirectory;
    procedure TestAddsConfiguration;
    procedure TestUnknownModuleIsReported;
    procedure TestMalformedFileIsReported;
    procedure TestNoFile;
    procedure TestFind;
    procedure TestProfiles;
    procedure TestSaveAndLoad;
    procedure TestRemovedDetectedConfigStaysRemoved;
  end;

implementation

const
  AggregatorJson: string = {$EMBEDSTR 'fixtures/aggregator.json'};
  SingleJson: string = {$EMBEDSTR 'fixtures/single-with-artefacts.json'};

function TRunConfigTests.Aggregator(): TProject;
begin
  Result := ParseResolveOutput(AggregatorJson, '/work/ui/project.xml');
end;

function TRunConfigTests.Fs(const ARunJson: string): TMemoryFileSystem;
begin
  Result := TMemoryFileSystem.Create();
  if ARunJson <> '' then
    Result.AddFile('/work/ui/.ide/run.json', ARunJson);
end;

procedure TRunConfigTests.TestOnePerApplication;
var
  C: TRunConfigs;
  Problems: string;
begin
  C := LoadRunConfigs(Fs(''), Aggregator(), Problems);
  AssertEquals(1, C.Count);
  AssertEquals('example-ide', C[0].Name);
  AssertEquals('example-ide', C[0].Module);
  AssertEquals('/work/ui/examples/ide/target/mini-ide', C[0].Executable);
  AssertEquals('runs in its module', '/work/ui/examples/ide', C[0].WorkingDirectory);
  AssertEquals(0, Length(C[0].Args));
  AssertEquals('', Problems);
end;

procedure TRunConfigTests.TestSingleModuleApplication;
var
  C: TRunConfigs;
begin
  C := DeriveRunConfigs(ParseResolveOutput(SingleJson, '/work/probe/project.xml'));
  AssertEquals(1, C.Count);
  AssertEquals('probe', C[0].Name);
  AssertEquals('/work/probe/target/probe', C[0].Executable);
end;

procedure TRunConfigTests.TestOverridesArgsAndDirectory;
var
  C: TRunConfigs;
  Problems: string;
begin
  C := LoadRunConfigs(Fs('{"configurations": [{"name": "example-ide", "args": ["--demo", "a b"], ' +
    '"workingDirectory": "examples"}]}'), Aggregator(), Problems);
  AssertEquals(1, C.Count);
  AssertEquals(2, Length(C[0].Args));
  AssertEquals('a b', C[0].Args[1]);
  AssertEquals('relative to the project', '/work/ui/examples', C[0].WorkingDirectory);
  AssertEquals('', Problems);
end;

procedure TRunConfigTests.TestAddsConfiguration;
var
  C: TRunConfigs;
  Problems: string;
begin
  C := LoadRunConfigs(Fs('{"configurations": [{"name": "ide on a file", "module": "example-ide", ' +
    '"args": ["/tmp/x.pas"]}]}'), Aggregator(), Problems);
  AssertEquals(2, C.Count);
  AssertEquals('ide on a file', C[1].Name);
  AssertEquals('/work/ui/examples/ide/target/mini-ide', C[1].Executable);
  AssertEquals('/tmp/x.pas', C[1].Args[0]);
end;

procedure TRunConfigTests.TestUnknownModuleIsReported;
var
  C: TRunConfigs;
  Problems: string;
begin
  C := LoadRunConfigs(Fs('{"configurations": [{"name": "x", "module": "nope"}]}'), Aggregator(), Problems);
  AssertEquals(1, C.Count);
  AssertTrue(Problems, Pos('nope', Problems) >= 0);
end;

procedure TRunConfigTests.TestMalformedFileIsReported;
var
  C: TRunConfigs;
  Problems: string;
begin
  C := LoadRunConfigs(Fs('{"configurations": [ oops'), Aggregator(), Problems);
  AssertEquals('the derived ones remain', 1, C.Count);
  AssertTrue(Problems, Pos('run.json', Problems) >= 0);
end;

procedure TRunConfigTests.TestNoFile;
var
  C: TRunConfigs;
  Problems: string;
begin
  C := LoadRunConfigs(Fs(''), ParseResolveOutput(SingleJson, '/work/probe/project.xml'), Problems);
  AssertEquals(1, C.Count);
  AssertEquals('', Problems);
end;

procedure TRunConfigTests.TestFind;
var
  C: TRunConfigs;
begin
  C := DeriveRunConfigs(Aggregator());
  AssertTrue(FindRunConfig(C, 'example-ide') <> nil);
  AssertTrue(FindRunConfig(C, 'other') = nil);
end;

procedure TRunConfigTests.TestProfiles;
var
  C: TRunConfigs;
  Problems: string;
  P: TProject;
begin
  C := LoadRunConfigs(Fs('{"configurations": [{"name": "example-ide", "profiles": ["release"]}]}'), Aggregator(),
    Problems);
  AssertEquals('release', JoinArgs(C[0].Profiles));
  AssertTrue('detected from the project', C[0].Derived);
  P := Aggregator();
  P.AvailableProfiles.Clear();
  P.AvailableProfiles.Add('debug');
  P.AvailableProfiles.Add('release');
  AssertEquals('run builds with its profiles', 'release', JoinArgs(BuildProfiles(C[0], P, False)));
  AssertEquals('debugging needs the debug profile too', 'release debug', JoinArgs(BuildProfiles(C[0], P, True)));
  P.AvailableProfiles.Clear();
  AssertEquals('only when the project has one', 'release', JoinArgs(BuildProfiles(C[0], P, True)));
end;

procedure TRunConfigTests.TestSaveAndLoad;
var
  F: TMemoryFileSystem;
  C, Back: TRunConfigs;
  Problems: string;
  Added: TRunConfig;
begin
  F := Fs('');
  C := LoadRunConfigs(F, Aggregator(), Problems);
  C[0].Args := Args(['--demo']);
  C[0].Profiles := Args(['debug']);
  Added := TRunConfig.Create();
  Added.Name := 'ide on samples';
  Added.Module := 'example-ide';
  Added.WorkingDirectory := '/work/ui/samples';
  Added.Profiles := Args([]);
  C.Add(Added);
  SaveRunConfigs(F, Aggregator(), C);
  AssertTrue(F.Exists('/work/ui/.ide/run.json'));
  Back := LoadRunConfigs(F, Aggregator(), Problems);
  AssertEquals('', Problems);
  AssertEquals(2, Back.Count);
  AssertEquals('--demo', JoinArgs(Back[0].Args));
  AssertEquals('debug', JoinArgs(Back[0].Profiles));
  AssertEquals('ide on samples', Back[1].Name);
  AssertEquals('/work/ui/examples/ide/target/mini-ide', Back[1].Executable);
  AssertEquals('kept relative to the project', '/work/ui/samples', Back[1].WorkingDirectory);
  AssertTrue(Pos('"workingDirectory": "samples"', F.ReadText('/work/ui/.ide/run.json')) >= 0);
  AssertFalse(Back[1].Derived);
end;

procedure TRunConfigTests.TestRemovedDetectedConfigStaysRemoved;
var
  F: TMemoryFileSystem;
  C: TRunConfigs;
  Problems: string;
begin
  F := Fs('');
  C := LoadRunConfigs(F, Aggregator(), Problems);
  C.Delete(0);
  SaveRunConfigs(F, Aggregator(), C);
  AssertEquals(0, LoadRunConfigs(F, Aggregator(), Problems).Count);
end;

initialization
  RegisterTest(TRunConfigTests);
end.
