{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.debugpanel.tests;

interface

uses
  StrUtils, SysUtils, blaise.testing,
  bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing, bui.widgets.views, hx.core.process, hx.core.breakpoints, hx.core.debugsession, hx.project.runconfig,
  hx.ui.fakes, hx.ui.debugpanel;

type
  TDebugPanelTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FTool: TFakeBuildTool;
    FLauncher: TFakeLauncher;
    FAdapter: TFakeAdapter;
    FBreakpoints: TBreakpoints;
    FPanel: TDebugPanel;
    function Driver(): TTestDriver;
    function Config(): TRunConfig;
    procedure WaitFor(AState: TDebugState);
    { Until every request to the adapter is answered: how long that takes
      depends on the machine (an emulated one is several times slower). }
    procedure Settle();
    procedure WaitUntilDone();
  published
    procedure TestBuildsWithDebugProfileAndStops;
    procedure TestStepping;
    procedure TestSelectFrame;
    procedure TestEvaluate;
    procedure TestResumeToTheEnd;
    procedure TestStop;
    procedure TestDebugAgainWhileDebugging;
    procedure TestFailedBuild;
    procedure TestAdapterMissing;
    procedure TestWatches;
    procedure TestStopOnExceptions;
    procedure TestPause;
    procedure TestRunToCursor;
    procedure TestTwoViews;
    procedure TestVariablesTree;
    procedure TestEvaluationInTheTree;
    procedure TestFrames;
    procedure TestConsoleShowsTheProgramsOutput;
    procedure TestDeleteRemovesAWatch;
  end;

implementation

function TDebugPanelTests.Driver(): TTestDriver;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Debug', 900, 500);
  FTool := TFakeBuildTool.Create();
  FTool.ExitCode := 0;
  FTool.Output := '[INFO] BUILD SUCCESS';
  FLauncher := TFakeLauncher.Create();
  FAdapter := TFakeAdapter.Create();
  FLauncher.NextAdapter := FAdapter;
  FBreakpoints := TBreakpoints.Create();
  FBreakpoints.Toggle('/w/app/src/main/pascal/App.pas', 6);
  FPanel := TDebugPanel.Create(nil, FTool, FLauncher, '/w/app/project.xml', 'pdr-dap', FBreakpoints);
  FWin.SetRoot(FPanel);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

function TDebugPanelTests.Config(): TRunConfig;
begin
  Result := TRunConfig.Create();
  Result.Name := 'app';
  Result.Module := 'app';
  Result.Executable := '/w/app/target/app';
  Result.Args := Args([]);
  Result.WorkingDirectory := '/w/app';
  Result.Profiles := Args(['debug']);
end;

procedure TDebugPanelTests.Settle();
var
  Tries: Int;
begin
  Tries := 0;
  while (FPanel.Session() <> nil) and FPanel.Session().Waiting() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  for Tries := 1 to 100 do
    FPlatform.ProcessPending();
end;

procedure TDebugPanelTests.WaitFor(AState: TDebugState);
var
  Tries: Int;
begin
  Tries := 0;
  while ((FPanel.Session() = nil) or (FPanel.Session().State <> AState)) and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  { Let the stack and variables that follow a stop arrive. }
  Settle();
  AssertTrue('reached the state', (FPanel.Session() <> nil) and (FPanel.Session().State = AState));
end;

procedure TDebugPanelTests.WaitUntilDone();
var
  Tries: Int;
begin
  Tries := 0;
  while FPanel.Active() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertFalse('finished', FPanel.Active());
end;

procedure TDebugPanelTests.TestBuildsWithDebugProfileAndStops;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertEquals('compile -m app;', FTool.Goals);
  AssertEquals('debug', FTool.LastProfiles);
  AssertEquals('pdr-dap', FLauncher.Launched[0].Executable);
  AssertEquals('the breakpoint, 1-based', 7, FAdapter.BreakLine);
  AssertEquals(2, FPanel.FrameCount());
  AssertEquals('Work', FPanel.Session().Frames[0].Name);
  AssertEquals(6, FPanel.Session().Frames[0].Line);
  AssertTrue(FPanel.VariablesText(), Pos('N = 7', FPanel.VariablesText()) >= 0);
  AssertTrue(FPanel.Status(), Pos('Paused', FPanel.Status()) >= 0);
  AssertTrue('program output shown', Pos('program output', FPanel.ConsoleText()) >= 0);
end;

procedure TDebugPanelTests.TestStepping;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.StepOver();
  WaitFor(dbsPaused);
  AssertEquals(7, FPanel.Session().Frames[0].Line);
  FPanel.StepIn();
  WaitFor(dbsPaused);
  FPanel.StepOut();
  WaitFor(dbsPaused);
  AssertEquals(9, FPanel.Session().Frames[0].Line);
end;

procedure TDebugPanelTests.TestSelectFrame;
var
  D: TTestDriver;
  Selected: Int;
begin
  D := Driver();
  Selected := -1;
  FPanel.FrameSelected.Connect(procedure (AIndex: Int) begin Selected := AIndex; end);
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertEquals('the top frame on a stop', 0, Selected);
  FPanel.Frames.Activated.Emit(1);
  AssertEquals(1, FPanel.Session().SelectedFrame);
  AssertEquals(1, Selected);
end;

procedure TDebugPanelTests.TestEvaluate;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.Evaluate('N * 6');
  Tries := 0;
  while (FPanel.EvaluationText() = '') and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertEquals('N * 6 = 42', FPanel.EvaluationText());
end;

procedure TDebugPanelTests.TestResumeToTheEnd;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.Resume();
  WaitFor(dbsEnded);
  AssertTrue(FPanel.Status(), Pos('exit code 0', FPanel.Status()) >= 0);
  FPanel.Stop();
  WaitUntilDone();
end;

procedure TDebugPanelTests.TestStop;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.Stop();
  WaitUntilDone();
  AssertTrue(FAdapter.Requests.IndexOf('disconnect') >= 0);
  AssertTrue(FPanel.Session().State = dbsEnded);
end;

{ Debug pressed while a session is paused ends that session and starts
  another: the first job's thread still running must not be released
  (GitHub issue 5: a segfault). }
procedure TDebugPanelTests.TestDebugAgainWhileDebugging;
var
  D: TTestDriver;
  First: TFakeAdapter;
begin
  D := Driver();
  First := FAdapter;
  First.ExitDelayMs := 200;
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FAdapter := TFakeAdapter.Create();
  FLauncher.NextAdapter := FAdapter;
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertTrue('the first session was disconnected', First.Requests.IndexOf('disconnect') >= 0);
  AssertEquals(2, FLauncher.Launched.Count);
  FPanel.Stop();
  WaitUntilDone();
  AssertTrue(FPanel.Session().State = dbsEnded);
end;

procedure TDebugPanelTests.TestFailedBuild;
var
  D: TTestDriver;
  Failed: Boolean;
begin
  D := Driver();
  FTool.ExitCode := 1;
  Failed := False;
  FPanel.BuildFailed.Connect(procedure (R: TProcessResult) begin Failed := True; end);
  FPanel.Debug(Config());
  WaitUntilDone();
  AssertTrue(Failed);
  AssertEquals(0, FLauncher.Launched.Count);
  AssertEquals('Build failed', FPanel.Status());
end;

procedure TDebugPanelTests.TestAdapterMissing;
var
  D: TTestDriver;
begin
  D := Driver();
  FLauncher.Fail := True;
  FPanel.Debug(Config());
  WaitUntilDone();
  AssertTrue(FPanel.Status(), Pos('cannot start pdr-dap', FPanel.Status()) >= 0);
  AssertTrue('says what to do', Pos('HEXAGRAM_DEBUG_ADAPTER', FPanel.Status()) >= 0);
end;

procedure TDebugPanelTests.TestWatches;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.AddWatch('N + 1');
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertEquals('N + 1 = 42' + #10, FPanel.WatchesText());
  FPanel.Resume();
  WaitFor(dbsEnded);
  WaitUntilDone();
  AssertEquals('kept for the next session', 'N + 1' + #10, FPanel.WatchesText());
  FPanel.RemoveWatch(0);
  AssertEquals('', FPanel.WatchesText());
end;

procedure TDebugPanelTests.TestStopOnExceptions;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertEquals('raised;', FAdapter.ExceptionFilters);
  FPanel.CatchExceptions := False;
  WaitFor(dbsPaused);
  AssertEquals('', FAdapter.ExceptionFilters);
end;

procedure TDebugPanelTests.TestPause;
var
  D: TTestDriver;
begin
  D := Driver();
  FAdapter.RunForever := True;
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.Resume();
  WaitFor(dbsRunning);
  FPanel.Pause();
  WaitFor(dbsPaused);
  AssertTrue(FPanel.Status(), Pos('Paused (pause)', FPanel.Status()) >= 0);
end;

procedure TDebugPanelTests.TestRunToCursor;
var
  D: TTestDriver;
begin
  D := Driver();
  FAdapter.ContinueStops := True;
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.RunToCursor('/w/app/src/main/pascal/App.pas', 9);
  WaitFor(dbsPaused);
  AssertEquals('stopped at the cursor', 9, FPanel.Session().Frames[0].Line);
  AssertEquals('the temporary breakpoint is gone', '7;', FAdapter.LastBreakpoints);
end;

{ Threads & Variables and Console are two views of the panel, chosen by
  buttons in its tool bar. }
procedure TDebugPanelTests.TestTwoViews;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue('variables first', FPanel.View = dpvVariables);
  FPanel.View := dpvConsole;
  AssertTrue(FPanel.View = dpvConsole);
  FPanel.View := dpvVariables;
  AssertTrue(FPanel.View = dpvVariables);
end;

{ One tree: watches, then the frame's parameters, its locals and the
  globals, each with its own icon. }
procedure TDebugPanelTests.TestVariablesTree;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.AddWatch('N + 1');
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertEquals(
    'watch N + 1 = 42' + #10 +
    'parameter A = 5' + #10 +
    'variable N = 7' + #10 +
    'global Total = 9' + #10, FPanel.TreeText());
  AssertEquals('N + 1 = 42' + #10, FPanel.WatchesText());
  { Each icon says what it stands for. }
  AssertEquals('Watch', FPanel.Variables.Root(0).IconTooltip);
  AssertEquals('Parameter', FPanel.Variables.Root(1).IconTooltip);
  AssertEquals('Local variable', FPanel.Variables.Root(2).IconTooltip);
  AssertEquals('Global variable', FPanel.Variables.Root(3).IconTooltip);
end;

procedure TDebugPanelTests.TestEvaluationInTheTree;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  FPanel.Evaluate('N * 6');
  Tries := 0;
  while (FPanel.EvaluationText() = '') and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertTrue(FPanel.TreeText(), StartsStr('evaluateExpression N * 6 = 42' + #10, FPanel.TreeText()));
  AssertEquals('Evaluated expression', FPanel.Variables.Root(0).IconTooltip);
  FPanel.Evaluate('N * 7');
  Settle();
  AssertTrue('replaced, not added: ' + FPanel.TreeText(),
    Pos('N * 6', FPanel.TreeText()) < 0);
end;

procedure TDebugPanelTests.TestFrames;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertEquals('Work:7, App.pas' + #10 + 'main:4, App.pas' + #10, FPanel.FramesText());
  AssertTrue('the selected frame is highlighted', FPanel.Frames.Selection.IsSelected(0));
  FPanel.Session().SelectFrame(1);
  Settle();
  AssertTrue(FPanel.Frames.Selection.IsSelected(1));
  AssertFalse(FPanel.Frames.Selection.IsSelected(0));
end;

procedure TDebugPanelTests.TestConsoleShowsTheProgramsOutput;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.Debug(Config());
  WaitFor(dbsPaused);
  AssertTrue(FPanel.ConsoleText(), Pos('program output', FPanel.ConsoleText()) >= 0);
  AssertTrue('no adapter diagnostics: ' + FPanel.ConsoleText(), Pos('[INFO]', FPanel.ConsoleText()) < 0);
  AssertTrue('no adapter frames: ' + FPanel.ConsoleText(), Pos('#0  Work', FPanel.ConsoleText()) < 0);
end;

procedure TDebugPanelTests.TestDeleteRemovesAWatch;
var
  D: TTestDriver;
begin
  D := Driver();
  FPanel.AddWatch('N + 1');
  FPanel.AddWatch('N + 2');
  FPanel.Variables.SetFocus();
  FPanel.Variables.Selection.Select(1);
  FPanel.Variables.Selection.SetCurrent(1);
  D.PressKey(kcDelete, []);
  AssertEquals('N + 1' + #10, FPanel.WatchesText());
end;

initialization
  RegisterTest(TDebugPanelTests);
end.
