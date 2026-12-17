{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.testpanel.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  hx.core.process, hx.project.model, hx.project.testrun, hx.ui.fakes, hx.ui.testpanel;

type
  TTestPanelTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FTool: TFakeBuildTool;
    FLauncher: TFakeLauncher;
    FPanel: TTestPanel;
    function Driver(): TTestDriver;
    function Modules(): TList<TModule>;
    procedure WaitUntilDone();
  published
    procedure TestRunsEachModule;
    procedure TestRunAgainWhileRunning;
    procedure TestOutcomesAndSummary;
    procedure TestSelectingShowsTheMessage;
    procedure TestRerunFailed;
    procedure TestFailedBuild;
  end;

implementation

const
  Ok1 = '{"suite":"TA","test":"TestOne","outcome":"ok","message":""}' + #10;
  Fail2 = '{"suite":"TA","test":"TestTwo","outcome":"fail","message":"Expected: 2\nActual: 3"}' + #10;
  Summary = '{"summary":{"tests":2,"failures":1,"errors":0,"ignored":0}}' + #10;

function TTestPanelTests.Driver(): TTestDriver;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Tests', 800, 400);
  FTool := TFakeBuildTool.Create();
  FTool.ExitCode := 0;
  FTool.Output := '[INFO] BUILD SUCCESS';
  FLauncher := TFakeLauncher.Create();
  FPanel := TTestPanel.Create(nil, FTool, FLauncher, '/w/project.xml');
  FWin.SetRoot(FPanel);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

function TTestPanelTests.Modules(): TList<TModule>;
var
  M: TModule;
begin
  Result := TList<TModule>.Create();
  M := TModule.Create();
  M.Name := 'core';
  M.ProjectDir := '/w/core';
  Result.Add(M);
end;

procedure TTestPanelTests.WaitUntilDone();
var
  Tries: Int;
begin
  Tries := 0;
  while FPanel.Running() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FPlatform.ProcessPending();
  AssertFalse('finished', FPanel.Running());
end;

procedure TTestPanelTests.TestRunsEachModule;
var
  D: TTestDriver;
begin
  D := Driver();
  { A line split across reads still makes one outcome. }
  FLauncher.Next := TFakeProcess.Create([Copy(Ok1, 0, 20), Copy(Ok1, 20, Length(Ok1) - 20), Summary], 0, False);
  FPanel.RunTests(Modules());
  WaitUntilDone();
  AssertEquals('test-compile -m core;', FTool.Goals);
  AssertEquals('/w/core/target/TestRunner', FLauncher.Launched[0].Executable);
  AssertEquals('/w/core/target', FLauncher.Launched[0].WorkingDirectory);
  AssertEquals(1, FPanel.OutcomeCount());
end;

{ Tests started while others run stop those and start afresh: the first
  job's thread still running must not be released (as GitHub issue 5
  found for Debug). }
procedure TTestPanelTests.TestRunAgainWhileRunning;
var
  D: TTestDriver;
  First: TFakeProcess;
  Tries: Int;
begin
  D := Driver();
  First := TFakeProcess.Create([], 0, True);
  First.ExitDelayMs := 200;
  FLauncher.Next := First;
  FPanel.RunTests(Modules());
  Tries := 0;
  while (FLauncher.Launched.Count = 0) and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FLauncher.Next := TFakeProcess.Create([Ok1, Summary], 0, False);
  FPanel.RunTests(Modules());
  WaitUntilDone();
  AssertEquals(2, FLauncher.Launched.Count);
  AssertEquals(1, FPanel.OutcomeCount());
end;

procedure TTestPanelTests.TestOutcomesAndSummary;
var
  D: TTestDriver;
begin
  D := Driver();
  FLauncher.Next := TFakeProcess.Create([Ok1, Fail2, Summary], 1, False);
  FPanel.RunTests(Modules());
  WaitUntilDone();
  AssertEquals(2, FPanel.OutcomeCount());
  AssertTrue(FPanel.Outcome(1).State = tsFailed);
  AssertEquals('core', FPanel.Outcome(1).Module);
  AssertEquals('1 passed, 1 failed', FPanel.Status());
end;

procedure TTestPanelTests.TestSelectingShowsTheMessage;
var
  D: TTestDriver;
begin
  D := Driver();
  FLauncher.Next := TFakeProcess.Create([Ok1, Fail2, Summary], 1, False);
  FPanel.RunTests(Modules());
  WaitUntilDone();
  FPanel.Results.SelectRow(1);
  AssertEquals('Expected: 2' + #10 + 'Actual: 3', FPanel.DetailText());
end;

procedure TTestPanelTests.TestRerunFailed;
var
  D: TTestDriver;
begin
  D := Driver();
  FLauncher.Next := TFakeProcess.Create([Ok1, Fail2, Summary], 1, False);
  FPanel.RunTests(Modules());
  WaitUntilDone();
  FLauncher.Next := TFakeProcess.Create([
    '{"suite":"TA","test":"TestTwo","outcome":"ok","message":""}' + #10], 0, False);
  FPanel.RerunFailed();
  WaitUntilDone();
  AssertEquals('only the failed test', '--format=json --suite TA.TestTwo', JoinArgs(FLauncher.Launched[1].Args));
  AssertEquals('1 passed', FPanel.Status());
end;

procedure TTestPanelTests.TestFailedBuild;
var
  D: TTestDriver;
  Failed: Boolean;
begin
  D := Driver();
  FTool.ExitCode := 1;
  Failed := False;
  FPanel.BuildFailed.Connect(procedure (R: TProcessResult) begin Failed := True; end);
  FPanel.RunTests(Modules());
  WaitUntilDone();
  AssertTrue(Failed);
  AssertEquals(0, FLauncher.Launched.Count);
  AssertEquals('Build failed', FPanel.Status());
end;

initialization
  RegisterTest(TTestPanelTests);
end.
