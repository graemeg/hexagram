{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Test Runner tool window: builds each module's tests
  (test-compile), runs its TestRunner with --format=json and lists every
  test as its result arrives, marked passed, failed, error or ignored.
  Selecting a test shows its message; activating it asks the main window
  to open the test.  Rerun Failed runs only the tests that did not pass.

  The work runs on a worker thread (TTestJob), which posts each output
  line to the UI thread. }

unit hx.ui.testpanel;

interface

uses
  SysUtils, Classes, Generics.Collections,
  bui.core.geometry, bui.core.signals, bui.platform, bui.graphics.canvas,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.containers, bui.widgets.views, bui.widgets.codeedit,
  hx.core.process, hx.project.model, hx.project.buildtool, hx.project.testrun;

type
  TTestJob = class;

  TTestJobModule = reference to procedure(AJob: TTestJob; const AModule: string);
  TTestJobLine = reference to procedure(AJob: TTestJob; const AModule, ALine: string);
  TTestJobBuildFailed = reference to procedure(AJob: TTestJob; const AResult: TProcessResult);
  TTestJobFinished = reference to procedure(AJob: TTestJob; const AStatus: string);

  TTestCallbacks = record
    ModuleStarted: TTestJobModule;
    Line: TTestJobLine;
    BuildFailed: TTestJobBuildFailed;
    Finished: TTestJobFinished;
  end;

  { One module's run: its name and how to start its runner. }
  TTestTarget = record
    Module: string;
    Spec: TProcessSpec;
  end;

  TTestJob = class(TThread)
  private
    FTool: IBuildTool;
    FLauncher: IProcessLauncher;
    FPlatform: IPlatform;
    FProjectFile: string;
    FTargets: TList<TTestTarget>;
    FCallbacks: TTestCallbacks;
    FStop: Boolean;
    procedure PostModule(const AModule: string);
    procedure PostLine(const AModule, ALine: string);
    procedure PostBuildFailed(const AResult: TProcessResult);
    procedure PostFinished(const AStatus: string);
  protected
    procedure Execute; override;
  public
    constructor Create(ATool: IBuildTool; ALauncher: IProcessLauncher; APlatform: IPlatform;
      const AProjectFile: string; ATargets: TList<TTestTarget>; const ACallbacks: TTestCallbacks);
    procedure RequestStop();
  end;

  TTestList = class(TListView)
  public
    Outcomes: TList<TRunnerOutcome>;
  protected
    procedure PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean); override;
  end;

  TTestPanel = class(TVBox)
  private
    FTool: IBuildTool;
    FLauncher: IProcessLauncher;
    FProjectFile: string;
    FStatus: TLabel;
    FResults: TTestList;
    FModel: TStringListModel;
    FDetail: TCodeEditor;
    FJob: TTestJob;
    { Jobs a new run replaced, kept until they finish: releasing a job
      whose thread still runs destroys it under the thread, which then
      posts its Finished with the freed job (GitHub issue 5). }
    FRetiredJobs: TList<TTestJob>;
    FModules: TList<TModule>;
    FCurrentModule: string;
    procedure Start(ATargets: TList<TTestTarget>);
    procedure JobModule(AJob: TTestJob; const AModule: string);
    procedure JobLine(AJob: TTestJob; const AModule, ALine: string);
    procedure JobBuildFailed(AJob: TTestJob; const AResult: TProcessResult);
    procedure JobFinished(AJob: TTestJob; const AStatus: string);
    procedure ShowCounts();
    procedure ShowDetail();
    function ModuleNamed(const AName: string): TModule;
  public
    BuildFailed: TSignal<TProcessResult>;
    { A test was activated: the main window opens it. }
    TestActivated: TSignal<TRunnerOutcome>;
    { Rerun Tests with nothing run yet: the main window runs every
      module's tests. }
    RunAllRequested: TSignal<Boolean>;
    constructor Create(AParent: TWidget; ATool: IBuildTool; ALauncher: IProcessLauncher;
      const AProjectFile: string);
    procedure RunTests(AModules: TList<TModule>);
    { AModule's tests that AFilter names (a class, or Class.Test). }
    procedure RunMatching(AModule: TModule; const AFilter: string);
    { Run the last modules' tests again; all tests when none has run. }
    procedure Rerun();
    procedure RerunFailed();
    procedure Stop();
    function Running(): Boolean;
    function OutcomeCount(): Int;
    function Outcome(AIndex: Int): TRunnerOutcome;
    function Status(): string;
    function DetailText(): string;
    property Results: TTestList read FResults;
  end;

implementation

uses
  bui.core.colour, bui.graphics.paint, bui.text.layout, bui.toolkit.types, bui.toolkit.theme, hx.ui.icons;

const
  ReadTimeoutMs = 100;

{ ---------------------------------------------------------------------------
  TTestJob
  --------------------------------------------------------------------------- }

constructor TTestJob.Create(ATool: IBuildTool; ALauncher: IProcessLauncher; APlatform: IPlatform;
  const AProjectFile: string; ATargets: TList<TTestTarget>; const ACallbacks: TTestCallbacks);
begin
  FTool := ATool;
  FLauncher := ALauncher;
  FPlatform := APlatform;
  FProjectFile := AProjectFile;
  FTargets := ATargets;
  FCallbacks := ACallbacks;
  inherited Create(False);
  { Execute hands Self to the closures it posts (the UI thread's callbacks
    name the job): the thread holds a reference of its own until Execute
    returns, so an owner letting go meanwhile cannot destroy the job under
    it (classes.pas, TThread). }
  FreeOnTerminate := True;
end;

procedure TTestJob.RequestStop();
begin
  FStop := True;
end;

procedure TTestJob.PostModule(const AModule: string);
var
  Cb: TTestJobModule;
  Job: TTestJob;
  M: string;
begin
  Cb := FCallbacks.ModuleStarted;
  Job := Self;
  M := AModule;
  FPlatform.InvokeLater(procedure () begin Cb(Job, M); end);
end;

procedure TTestJob.PostLine(const AModule, ALine: string);
var
  Cb: TTestJobLine;
  Job: TTestJob;
  M, L: string;
begin
  Cb := FCallbacks.Line;
  Job := Self;
  M := AModule;
  L := ALine;
  FPlatform.InvokeLater(procedure () begin Cb(Job, M, L); end);
end;

procedure TTestJob.PostBuildFailed(const AResult: TProcessResult);
var
  Cb: TTestJobBuildFailed;
  Job: TTestJob;
  R: TProcessResult;
begin
  Cb := FCallbacks.BuildFailed;
  Job := Self;
  R := AResult;
  FPlatform.InvokeLater(procedure () begin Cb(Job, R); end);
end;

procedure TTestJob.PostFinished(const AStatus: string);
var
  Cb: TTestJobFinished;
  Job: TTestJob;
  S: string;
begin
  Cb := FCallbacks.Finished;
  Job := Self;
  S := AStatus;
  FPlatform.InvokeLater(procedure () begin Cb(Job, S); end);
end;

procedure TTestJob.Execute;
var
  I, NL: Int;
  T: TTestTarget;
  R: TProcessResult;
  P: IRunningProcess;
  O, E, Pending: string;
begin
  for I := 0 to FTargets.Count - 1 do
  begin
    if FStop then
      Break;
    T := FTargets[I];
    PostModule(T.Module);
    try
      R := FTool.RunGoal(FProjectFile, 'test-compile', T.Module, Args([]));
    except
      on X: Exception do
      begin
        R.ExitCode := -1;
        R.Output := X.Message;
        R.Error := '';
      end;
    end;
    if R.ExitCode <> 0 then
    begin
      PostBuildFailed(R);
      PostFinished('Build failed');
      Exit;
    end;
    try
      P := FLauncher.Launch(T.Spec);
    except
      on X: Exception do
      begin
        PostFinished(X.Message);
        Exit;
      end;
    end;
    Pending := '';
    while P.Read(ReadTimeoutMs, O, E) do
    begin
      Pending := Pending + O;
      NL := Pos(#10, Pending);
      while NL >= 0 do
      begin
        PostLine(T.Module, Copy(Pending, 0, NL));
        Pending := Copy(Pending, NL + 1, Length(Pending) - NL - 1);
        NL := Pos(#10, Pending);
      end;
      if FStop then
        P.Terminate();
    end;
    if Pending <> '' then
      PostLine(T.Module, Pending);
    P.WaitForExit();
  end;
  PostFinished('');
end;

{ ---------------------------------------------------------------------------
  TTestList
  --------------------------------------------------------------------------- }

procedure TTestList.PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean);
var
  T: TTheme;
  O: TRunnerOutcome;
  L: TTextLine;
  Mark: TColor;
  Y, X: Float32;
begin
  if (Outcomes = nil) or (ARow >= Outcomes.Count) then
    Exit;
  T := Theme();
  O := Outcomes[ARow];
  case O.State of
    tsPassed: Mark := TColor.FromHex('#5fb865');
    tsFailed: Mark := TColor.FromHex('#db3b4b');
    tsError: Mark := TColor.FromHex('#e66d17');
  else
    Mark := TColor.FromHex('#8c8c8c');
  end;
  ACanvas.FillEllipse(RectF(R.Left + 8, R.Top + R.Height / 2 - 4, 8, 8), PaintSolid(Mark));
  L := TTextLine.Create(T.Font(tsBody), O.Suite + '.' + O.Test);
  Y := R.Top + (R.Height - L.Height()) / 2;
  X := R.Left + 24;
  L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(T.RowTextColor(ASelected, HasFocus())));
  X := X + L.Width() + 12;
  L := TTextLine.Create(T.Font(tsBody), O.Module);
  L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(T.Color(crTextSecondary)));
end;

{ ---------------------------------------------------------------------------
  TTestPanel
  --------------------------------------------------------------------------- }

constructor TTestPanel.Create(AParent: TWidget; ATool: IBuildTool; ALauncher: IProcessLauncher;
  const AProjectFile: string);
var
  Bar, Body: THBox;
  B: TToolButton;
begin
  inherited Create(AParent);
  FTool := ATool;
  FLauncher := ALauncher;
  FProjectFile := AProjectFile;
  FModules := TList<TModule>.Create();
  FRetiredJobs := TList<TTestJob>.Create();
  BuildFailed := TSignal<TProcessResult>.Create();
  TestActivated := TSignal<TRunnerOutcome>.Create();
  RunAllRequested := TSignal<Boolean>.Create();
  Padding := TInsets.Uniform(4);
  Spacing := 4;

  Bar := THBox.Create(Self);
  Bar.Spacing := 4;
  B := TToolButton.Create(Bar, 'Rerun Tests');
  B.Icon := Icon('rerun');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.Rerun();
    end);
  B := TToolButton.Create(Bar, 'Rerun Failed Tests');
  B.Icon := Icon('run');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.RerunFailed(); end);
  B := TToolButton.Create(Bar, 'Stop');
  B.Icon := Icon('stop');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Stop(); end);
  FStatus := TLabel.Create(Bar, 'No tests run yet');
  FStatus.Layout.Stretch := 1;
  FStatus.Layout.HAlign := alStart;

  Body := THBox.Create(Self);
  Body.Spacing := 8;
  Body.Layout.Stretch := 1;
  FModel := TStringListModel.Create();
  FResults := TTestList.Create(Body);
  FResults.Outcomes := TList<TRunnerOutcome>.Create();
  FResults.Model := FModel;
  FResults.AccessibleName := 'Test results';
  FResults.Layout.Stretch := 1;
  FResults.Selection.Changed.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowDetail();
    end);
  FResults.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if (Self <> nil) and (ARow < Self.FResults.Outcomes.Count) then
        Self.TestActivated.Emit(Self.FResults.Outcomes[ARow]);
    end);
  FDetail := TCodeEditor.Create(Body);
  FDetail.AccessibleName := 'Test output';
  FDetail.ReadOnly := True;
  FDetail.Layout.Stretch := 1;
end;

function TTestPanel.ModuleNamed(const AName: string): TModule;
var
  I: Int;
begin
  for I := 0 to FModules.Count - 1 do
    if FModules[I].Name = AName then
      Exit(FModules[I]);
  Result := nil;
end;

procedure TTestPanel.Start(ATargets: TList<TTestTarget>);
var
  Cb: TTestCallbacks;
begin
  if Window() = nil then
    Exit;
  Stop();
  if FJob <> nil then
    FRetiredJobs.Add(FJob);
  FResults.Outcomes.Clear();
  FModel.Clear();
  FDetail.Text := '';
  FStatus.Text := 'Building tests…';
  Cb.ModuleStarted := procedure [Weak Self] (AJob: TTestJob; const AModule: string)
    begin
      if Self <> nil then Self.JobModule(AJob, AModule);
    end;
  Cb.Line := procedure [Weak Self] (AJob: TTestJob; const AModule, ALine: string)
    begin
      if Self <> nil then Self.JobLine(AJob, AModule, ALine);
    end;
  Cb.BuildFailed := procedure [Weak Self] (AJob: TTestJob; const AResult: TProcessResult)
    begin
      if Self <> nil then Self.JobBuildFailed(AJob, AResult);
    end;
  Cb.Finished := procedure [Weak Self] (AJob: TTestJob; const AStatus: string)
    begin
      if Self <> nil then Self.JobFinished(AJob, AStatus);
    end;
  FJob := TTestJob.Create(FTool, FLauncher, Window().Backend(), FProjectFile, ATargets, Cb);
end;

procedure TTestPanel.RunTests(AModules: TList<TModule>);
var
  Targets: TList<TTestTarget>;
  T: TTestTarget;
  I: Int;
begin
  if AModules <> FModules then
  begin
    FModules.Clear();
    FModules.AddRange(AModules);
  end;
  Targets := TList<TTestTarget>.Create();
  for I := 0 to FModules.Count - 1 do
  begin
    T.Module := FModules[I].Name;
    T.Spec := TestRunnerSpec(FModules[I], nil);
    Targets.Add(T);
  end;
  Start(Targets);
end;

procedure TTestPanel.RunMatching(AModule: TModule; const AFilter: string);
var
  Targets: TList<TTestTarget>;
  T: TTestTarget;
  F: TList<string>;
begin
  F := TList<string>.Create();
  F.Add(AFilter);
  T.Module := AModule.Name;
  T.Spec := TestRunnerSpec(AModule, F);
  Targets := TList<TTestTarget>.Create();
  Targets.Add(T);
  Start(Targets);
end;

procedure TTestPanel.Rerun();
begin
  if FModules.Count = 0 then
    RunAllRequested.Emit(True)
  else
    RunTests(FModules);
end;

procedure TTestPanel.RerunFailed();
var
  Targets: TList<TTestTarget>;
  Filters: TDictionary<string, TList<string>>;
  Names: TList<string>;
  I: Int;
  O: TRunnerOutcome;
  T: TTestTarget;
  M: TModule;
  L: TList<string>;
begin
  Filters := TDictionary<string, TList<string>>.Create();
  Names := TList<string>.Create();
  for I := 0 to FResults.Outcomes.Count - 1 do
  begin
    O := FResults.Outcomes[I];
    if (O.State <> tsFailed) and (O.State <> tsError) then
      Continue;
    if not Filters.TryGetValue(O.Module, L) then
    begin
      L := TList<string>.Create();
      Filters[O.Module] := L;
      Names.Add(O.Module);
    end;
    L.Add(O.Suite + '.' + O.Test);
  end;
  if Names.Count = 0 then
  begin
    FStatus.Text := 'No failed tests to rerun';
    Exit;
  end;
  Targets := TList<TTestTarget>.Create();
  for I := 0 to Names.Count - 1 do
  begin
    M := ModuleNamed(Names[I]);
    if M = nil then
      Continue;
    T.Module := M.Name;
    T.Spec := TestRunnerSpec(M, Filters[Names[I]]);
    Targets.Add(T);
  end;
  Start(Targets);
end;

procedure TTestPanel.Stop();
begin
  if FJob <> nil then
    FJob.RequestStop();
end;

procedure TTestPanel.JobModule(AJob: TTestJob; const AModule: string);
begin
  if AJob <> FJob then
    Exit;
  FCurrentModule := AModule;
  FStatus.Text := 'Testing ' + AModule + '…';
end;

procedure TTestPanel.JobLine(AJob: TTestJob; const AModule, ALine: string);
var
  O: TRunnerOutcome;
begin
  if AJob <> FJob then
    Exit;
  if ParseTestOutcome(ALine, O) then
  begin
    O.Module := AModule;
    FResults.Outcomes.Add(O);
    FModel.Add(O.Suite + '.' + O.Test);
    ShowCounts();
  end;
end;

procedure TTestPanel.JobBuildFailed(AJob: TTestJob; const AResult: TProcessResult);
begin
  if AJob <> FJob then
    Exit;
  FDetail.Text := AllOutput(AResult);
  BuildFailed.Emit(AResult);
end;

procedure TTestPanel.JobFinished(AJob: TTestJob; const AStatus: string);
begin
  AJob.WaitFor();
  if FRetiredJobs.IndexOf(AJob) >= 0 then
    FRetiredJobs.Delete(FRetiredJobs.IndexOf(AJob));
  if AJob <> FJob then
    Exit;
  FJob := nil;
  if AStatus <> '' then
    FStatus.Text := AStatus
  else
    ShowCounts();
end;

procedure TTestPanel.ShowCounts();
var
  I, Passed, Failed, Errors, Ignored: Int;
  S: string;
begin
  Passed := 0;
  Failed := 0;
  Errors := 0;
  Ignored := 0;
  for I := 0 to FResults.Outcomes.Count - 1 do
    case FResults.Outcomes[I].State of
      tsPassed: Passed := Passed + 1;
      tsFailed: Failed := Failed + 1;
      tsError: Errors := Errors + 1;
      tsIgnored: Ignored := Ignored + 1;
    end;
  S := IntToStr(Passed) + ' passed';
  if Failed > 0 then
    S := S + ', ' + IntToStr(Failed) + ' failed';
  if Errors > 0 then
    S := S + ', ' + IntToStr(Errors) + ' errors';
  if Ignored > 0 then
    S := S + ', ' + IntToStr(Ignored) + ' ignored';
  if FJob <> nil then
    S := 'Testing ' + FCurrentModule + '… ' + S;
  FStatus.Text := S;
end;

procedure TTestPanel.ShowDetail();
var
  Row: Int;
begin
  Row := FResults.CurrentRow();
  if (Row >= 0) and (Row < FResults.Outcomes.Count) then
    FDetail.Text := FResults.Outcomes[Row].Message
  else
    FDetail.Text := '';
end;

function TTestPanel.Running(): Boolean;
begin
  Result := FJob <> nil;
end;

function TTestPanel.OutcomeCount(): Int;
begin
  Result := FResults.Outcomes.Count;
end;

function TTestPanel.Outcome(AIndex: Int): TRunnerOutcome;
begin
  Result := FResults.Outcomes[AIndex];
end;

function TTestPanel.Status(): string;
begin
  Result := FStatus.Text;
end;

function TTestPanel.DetailText(): string;
begin
  Result := FDetail.Text;
end;

end.
