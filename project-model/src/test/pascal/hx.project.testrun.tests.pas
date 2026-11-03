{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.testrun.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  hx.core.process, hx.core.memfs, hx.project.model, hx.project.testrun;

type
  TTestRunTests = class(TTestCase)
  private
    function Project(): TProject;
  published
    procedure TestOutcomeLine;
    procedure TestFailureMessage;
    procedure TestOtherLinesAreNotOutcomes;
    procedure TestSummaryLine;
    procedure TestRunnerSpecBasics;
    procedure TestRunnerSpecWithFilters;
    procedure TestModulesWithTests;
  end;

implementation

function TTestRunTests.Project(): TProject;
var
  M: TModule;
begin
  Result := TProject.Create();
  Result.ProjectDir := '/w';
  M := TModule.Create();
  M.Name := 'core';
  M.ProjectDir := '/w/core';
  M.SourceRoot := '/w/core/src/main/pascal';
  M.TestRoot := '/w/core/src/test/pascal';
  Result.Modules.Add(M);
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := '/w/app/src/main/pascal';
  M.TestRoot := '/w/app/src/test/pascal';
  Result.Modules.Add(M);
end;

procedure TTestRunTests.TestOutcomeLine;
var
  O: TRunnerOutcome;
begin
  AssertTrue(ParseTestOutcome('{"suite":"TDapTests","test":"TestEncode","outcome":"ok","message":""}', O));
  AssertEquals('TDapTests', O.Suite);
  AssertEquals('TestEncode', O.Test);
  AssertTrue(O.State = tsPassed);
end;

procedure TTestRunTests.TestFailureMessage;
var
  O: TRunnerOutcome;
begin
  AssertTrue(ParseTestOutcome('{"suite":"S","test":"T","outcome":"fail","message":"Expected: 2\nActual: 3"}', O));
  AssertTrue(O.State = tsFailed);
  AssertEquals('Expected: 2' + #10 + 'Actual: 3', O.Message);
  AssertTrue(ParseTestOutcome('{"suite":"S","test":"T","outcome":"error","message":"boom"}', O));
  AssertTrue(O.State = tsError);
  AssertTrue(ParseTestOutcome('{"suite":"S","test":"T","outcome":"ignored","message":"later"}', O));
  AssertTrue(O.State = tsIgnored);
end;

procedure TTestRunTests.TestOtherLinesAreNotOutcomes;
var
  O: TRunnerOutcome;
begin
  AssertFalse(ParseTestOutcome('note: something', O));
  AssertFalse(ParseTestOutcome('{"summary":{"tests":1}}', O));
  AssertFalse(ParseTestOutcome('{ broken', O));
end;

procedure TTestRunTests.TestSummaryLine;
var
  S: TTestSummary;
begin
  AssertTrue(ParseTestSummary('{"summary":{"tests":8,"failures":1,"errors":2,"ignored":3}}', S));
  AssertEquals(8, S.Tests);
  AssertEquals(1, S.Failures);
  AssertEquals(2, S.Errors);
  AssertEquals(3, S.Ignored);
  AssertFalse(ParseTestSummary('{"suite":"S","test":"T","outcome":"ok","message":""}', S));
end;

procedure TTestRunTests.TestRunnerSpecBasics;
var
  S: TProcessSpec;
begin
  S := TestRunnerSpec(Project().Modules[0], nil);
  AssertEquals('/w/core/target/TestRunner', S.Executable);
  AssertEquals('runs where pasbuild test runs it', '/w/core/target', S.WorkingDirectory);
  AssertEquals('--format=json', JoinArgs(S.Args));
end;

procedure TTestRunTests.TestRunnerSpecWithFilters;
var
  S: TProcessSpec;
  F: TList<string>;
begin
  F := TList<string>.Create();
  F.Add('TA.TestOne');
  F.Add('TB.TestTwo');
  S := TestRunnerSpec(Project().Modules[0], F);
  AssertEquals('--format=json --suite TA.TestOne,TB.TestTwo', JoinArgs(S.Args));
end;

procedure TTestRunTests.TestModulesWithTests;
var
  Fs: TMemoryFileSystem;
  L: TList<TModule>;
begin
  Fs := TMemoryFileSystem.Create();
  Fs.AddFile('/w/app/src/test/pascal/testrunner.pas', 'program t; begin end.');
  L := ModulesWithTests(Project(), Fs);
  AssertEquals(1, L.Count);
  AssertEquals('app', L[0].Name);
end;

initialization
  RegisterTest(TTestRunTests);
end.
