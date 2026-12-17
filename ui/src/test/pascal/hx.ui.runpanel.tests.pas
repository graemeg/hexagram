{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.runpanel.tests;

interface

uses
  SysUtils, blaise.testing,
  bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  hx.core.process, hx.project.runconfig, hx.ui.fakes, hx.ui.runpanel;

type
  TRunPanelTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FTool: TFakeBuildTool;
    FLauncher: TFakeLauncher;
    FPanel: TRunPanel;
    function Driver(): TTestDriver;
    function Config(): TRunConfig;
    procedure WaitUntilDone();
  published
    procedure TestBuildsThenRuns;
    procedure TestOutputAndErrors;
    procedure TestFailedBuildDoesNotRun;
    procedure TestStartFailure;
    procedure TestInput;
    procedure TestStop;
    procedure TestRerun;
    procedure TestRunAgainWhileRunning;
  end;

implementation

function TRunPanelTests.Driver(): TTestDriver;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Run', 800, 400);
  FTool := TFakeBuildTool.Create();
  FTool.ExitCode := 0;
  FTool.Output := '[INFO] BUILD SUCCESS';
  FLauncher := TFakeLauncher.Create();
  FPanel := TRunPanel.Create(nil, FTool, FLauncher, '/w/app/project.xml');
  FWin.SetRoot(FPanel);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

function TRunPanelTests.Config(): TRunConfig;
begin
  Result := TRunConfig.Create();
  Result.Name := 'app';
  Result.Module := 'app';
  Result.Executable := '/w/app/target/app';
  Result.Args := Args(['--flag']);
  Result.WorkingDirectory := '/w/app';
end;

procedure TRunPanelTests.WaitUntilDone();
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

procedure TRunPanelTests.TestBuildsThenRuns;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Run(Config());
  WaitUntilDone();
  AssertEquals('compile -m app;', FTool.Goals);
  AssertEquals(1, FLauncher.Launched.Count);
  AssertEquals('/w/app/target/app', FLauncher.Launched[0].Executable);
  AssertEquals('--flag', FLauncher.Launched[0].Args[0]);
  AssertEquals('/w/app', FLauncher.Launched[0].WorkingDirectory);
  AssertEquals('hello' + #10, FPanel.ConsoleText());
  AssertEquals('Process finished with exit code 0', FPanel.Status());
end;

procedure TRunPanelTests.TestOutputAndErrors;
var
  D: TTestDriver;
begin
  D := Driver();
  FLauncher.Next := TFakeProcess.Create(['one' + #10, '!oops' + #10, 'two' + #10], 3, False);
  FPanel.Run(Config());
  WaitUntilDone();
  AssertEquals('one' + #10 + 'oops' + #10 + 'two' + #10, FPanel.ConsoleText());
  AssertEquals('stderr lines are marked', 1, FPanel.ErrorLineCount());
  AssertEquals('Process finished with exit code 3', FPanel.Status());
end;

procedure TRunPanelTests.TestFailedBuildDoesNotRun;
var
  D: TTestDriver;
  Failed: Boolean;
begin
  D := Driver();
  FTool.ExitCode := 1;
  Failed := False;
  FPanel.BuildFailed.Connect(procedure (R: TProcessResult) begin Failed := True; end);
  FPanel.Run(Config());
  WaitUntilDone();
  AssertEquals(0, FLauncher.Launched.Count);
  AssertTrue('reported', Failed);
  AssertEquals('Build failed', FPanel.Status());
end;

procedure TRunPanelTests.TestStartFailure;
var
  D: TTestDriver;
begin
  D := Driver();
  FLauncher.Fail := True;
  FPanel.Run(Config());
  WaitUntilDone();
  AssertTrue(FPanel.Status(), Pos('cannot start /w/app/target/app', FPanel.Status()) >= 0);
end;

procedure TRunPanelTests.TestInput;
var
  D: TTestDriver;
  P: TFakeProcess;
  Tries: Int;
begin
  D := Driver();
  P := TFakeProcess.Create([], 0, True);
  FLauncher.Next := P;
  FPanel.Run(Config());
  Tries := 0;
  while not FPanel.Started() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertTrue('started', FPanel.Started());
  FPanel.SendInput('ping');
  AssertEquals('ping' + #10, P.Written);
  P.CloseInput();
  WaitUntilDone();
  AssertEquals('echoed, then the reply', 'ping' + #10 + 'got ping' + #10, FPanel.ConsoleText());
end;

procedure TRunPanelTests.TestStop;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  FLauncher.Next := TFakeProcess.Create([], 0, True);
  FPanel.Run(Config());
  Tries := 0;
  while not FPanel.Started() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FPanel.Stop();
  WaitUntilDone();
  AssertEquals('Process finished with exit code 143', FPanel.Status());
end;

procedure TRunPanelTests.TestRerun;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Run(Config());
  WaitUntilDone();
  FPanel.Rerun();
  WaitUntilDone();
  AssertEquals(2, FLauncher.Launched.Count);
  AssertEquals('the console starts afresh', 'hello' + #10, FPanel.ConsoleText());
end;

{ Run pressed while the program runs stops it and starts another: the
  first job's thread still running must not be released (as GitHub
  issue 5 found for Debug). }
procedure TRunPanelTests.TestRunAgainWhileRunning;
var
  D: TTestDriver;
  First: TFakeProcess;
  Tries: Int;
begin
  D := Driver();
  First := TFakeProcess.Create([], 0, True);
  First.ExitDelayMs := 200;
  FLauncher.Next := First;
  FPanel.Run(Config());
  Tries := 0;
  while not FPanel.Started() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FPanel.Run(Config());
  WaitUntilDone();
  AssertEquals(2, FLauncher.Launched.Count);
  AssertEquals('Process finished with exit code 0', FPanel.Status());
end;

initialization
  RegisterTest(TRunPanelTests);
end.
