{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Debug tool window (Alt+5): builds a run configuration's module with
  the debug profile, starts the debug adapter (pdr-dap) and drives a
  TDebugSession through it.  Laid out as IntelliJ IDEA's: a tool bar (the
  stepping actions, the two views, the state), then either Threads &
  Variables (the frames, activating one selects it, beside an Evaluate
  field over one tree of the last evaluation, the watched expressions,
  kept from one session to the next, and the selected frame's parameters,
  locals and globals) or the Console (the program's output).

  A worker thread (TDebugJob) builds, starts the adapter and reads it:
  complete DAP messages and stderr text are posted to the UI thread, where
  the session handles them; requests are written from the UI thread. }

unit hx.ui.debugpanel;

interface

uses
  SysUtils, Classes, Generics.Collections,
  bui.core.signals, bui.platform,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.platform.events,
  bui.widgets.basic, bui.widgets.controls, bui.widgets.edit, bui.widgets.containers, bui.widgets.views, bui.widgets.codeedit,
  hx.core.process, hx.core.dap, hx.core.breakpoints, hx.core.debugsession, hx.core.consolefilter,
  hx.project.buildtool, hx.project.runconfig;

type
  TDebugJob = class;

  TDebugJobStarted = reference to procedure(AJob: TDebugJob; AProcess: IRunningProcess);
  TDebugJobMessage = reference to procedure(AJob: TDebugJob; const ABody: string);
  TDebugJobOutput = reference to procedure(AJob: TDebugJob; const AText: string);
  TDebugJobBuildFailed = reference to procedure(AJob: TDebugJob; const AResult: TProcessResult);
  TDebugJobFinished = reference to procedure(AJob: TDebugJob; const AStatus: string);

  TDebugCallbacks = record
    Started: TDebugJobStarted;
    Message: TDebugJobMessage;
    Output: TDebugJobOutput;
    BuildFailed: TDebugJobBuildFailed;
    Finished: TDebugJobFinished;
  end;

  TDebugJob = class(TThread)
  private
    FTool: IBuildTool;
    FLauncher: IProcessLauncher;
    FPlatform: IPlatform;
    FProjectFile, FModule: string;
    FSpec: TProcessSpec;
    FProfiles: TArgs;
    FCallbacks: TDebugCallbacks;
    procedure PostStarted(P: IRunningProcess);
    procedure PostMessage(const ABody: string);
    procedure PostOutput(const AText: string);
    procedure PostBuildFailed(const AResult: TProcessResult);
    procedure PostFinished(const AStatus: string);
  protected
    procedure Execute; override;
  public
    constructor Create(ATool: IBuildTool; ALauncher: IProcessLauncher; APlatform: IPlatform;
      const AProjectFile, AModule: string; const AProfiles: TArgs; const ASpec: TProcessSpec; const ACallbacks: TDebugCallbacks);
  end;

  { The panel's two views. }
  TDebugPanelView = (dpvVariables, dpvConsole);

  TDebugPanel = class(TVBox, IDebugView)
  private
    FTool: IBuildTool;
    FLauncher: IProcessLauncher;
    FProjectFile, FAdapter: string;
    FBreakpoints: TBreakpoints;
    FStatus: TLabel;
    FFrames: TListView;
    FFrameModel: TStringListModel;
    FVariables: TTreeView;
    FPages: TTabControl;
    FVariablesButton, FConsoleButton: TToolButton;
    { The last evaluation, shown at the top of the tree; '' for none. }
    FEvalText: string;
    FConsoleFilter: TConsoleFilter;
    FWatchExprs: TList<string>;
    FCatchExceptions: Boolean;
    FConsole: TCodeEditor;
    FEvalInput: TEdit;
    FJob: TDebugJob;
    { Jobs a new Debug replaced, kept until they finish: releasing a job
      whose thread still runs destroys it under the thread, which then
      posts its Finished with the freed job (GitHub issue 5). }
    FRetiredJobs: TList<TDebugJob>;
    FProcess: IRunningProcess;
    FSession: TDebugSession;
    FLast: TRunConfig;
    FWasPaused: Boolean;
    procedure Append(const AText: string);
    procedure SendToAdapter(const ABody: string);
    procedure JobStarted(AJob: TDebugJob; AProcess: IRunningProcess);
    procedure JobMessage(AJob: TDebugJob; const ABody: string);
    procedure JobOutput(AJob: TDebugJob; const AText: string);
    procedure JobBuildFailed(AJob: TDebugJob; const AResult: TProcessResult);
    procedure JobFinished(AJob: TDebugJob; const AStatus: string);
    procedure ShowState();
    procedure ShowTree();
    function AddRow(const AIcon, AText, ADetail: string): TTreeItem;
    function EvalRowShown(): Boolean;
    function RowsText(AWithIcons: Boolean; AFirst, ACount: Int): string;
    procedure SetCatchExceptions(AValue: Boolean);
    function GetView(): TDebugPanelView;
    procedure SetView(AValue: TDebugPanelView);
  protected
    function KeyDown(const E: TKeyEvent): Boolean; override;
  public
    BuildFailed: TSignal<TProcessResult>;
    { A frame was selected (the top one on every stop): the main window
      shows its source. }
    FrameSelected: TSignal<Int>;
    { The session ran on or ended: the execution point is gone. }
    Resumed: TNotifySignal;
    { The session's state, frames or variables changed. }
    Changed: TNotifySignal;
    { A watch was added or removed. }
    WatchesChanged: TNotifySignal;
    constructor Create(AParent: TWidget; ATool: IBuildTool; ALauncher: IProcessLauncher;
      const AProjectFile, AAdapter: string; ABreakpoints: TBreakpoints);
    procedure Debug(AConfig: TRunConfig);
    procedure Resume();
    procedure StepOver();
    procedure StepIn();
    procedure StepOut();
    procedure Stop();
    procedure Pause();
    { Continue to ALine (0-based) of APath. }
    procedure RunToCursor(const APath: string; ALine: Int);
    procedure Evaluate(const AExpression: string);
    procedure AddWatch(const AExpression: string);
    procedure RemoveWatch(AIndex: Int);
    { One line per watch: "expression = value" when paused. }
    function WatchesText(): string;
    { The watched expressions. }
    function WatchExpressions(): TList<string>;
    { One line per row of the variables tree: its icon's name and text. }
    function TreeText(): string;
    { One line per frame, as shown. }
    function FramesText(): string;
    procedure BreakpointsChanged(const APath: string);
    { The adapter or its build is running. }
    function Active(): Boolean;
    function Session(): TDebugSession;
    function FrameCount(): Int;
    function VariablesText(): string;
    function ConsoleText(): string;
    function EvaluationText(): string;
    function Status(): string;
    function LastConfig(): TRunConfig;
    { IDebugView }
    procedure StateChanged();
    procedure Output(const AText: string; AError: Boolean);
    procedure Evaluated(const AExpression, AResult: string; AOk: Boolean);
    property Frames: TListView read FFrames;
    { The last evaluation, the watches, then the selected frame's
      parameters, locals and globals. }
    property Variables: TTreeView read FVariables;
    property View: TDebugPanelView read GetView write SetView;
    { Stop when the program raises an exception; on by default. }
    property CatchExceptions: Boolean read FCatchExceptions write SetCatchExceptions;
  end;

implementation

uses
  bui.core.geometry, bui.toolkit.types, hx.core.paths, hx.ui.icons;

const
  ReadTimeoutMs = 100;

type
  { A variables tree row's icon name (TreeText reports it). }
  TRowIcon = class
  public
    Name: string;
    constructor Create(const AName: string);
  end;

constructor TRowIcon.Create(const AName: string);
begin
  Name := AName;
end;

{ ---------------------------------------------------------------------------
  TDebugJob
  --------------------------------------------------------------------------- }

constructor TDebugJob.Create(ATool: IBuildTool; ALauncher: IProcessLauncher; APlatform: IPlatform;
  const AProjectFile, AModule: string; const AProfiles: TArgs; const ASpec: TProcessSpec; const ACallbacks: TDebugCallbacks);
begin
  FTool := ATool;
  FLauncher := ALauncher;
  FPlatform := APlatform;
  FProjectFile := AProjectFile;
  FModule := AModule;
  FProfiles := AProfiles;
  FSpec := ASpec;
  FCallbacks := ACallbacks;
  inherited Create(False);
  { Execute hands Self to the closures it posts (the UI thread's callbacks
    name the job): the thread holds a reference of its own until Execute
    returns, so an owner letting go meanwhile cannot destroy the job under
    it (classes.pas, TThread). }
  FreeOnTerminate := True;
end;

procedure TDebugJob.PostStarted(P: IRunningProcess);
var
  Cb: TDebugJobStarted;
  Job: TDebugJob;
begin
  Cb := FCallbacks.Started;
  Job := Self;
  FPlatform.InvokeLater(procedure () begin Cb(Job, P); end);
end;

procedure TDebugJob.PostMessage(const ABody: string);
var
  Cb: TDebugJobMessage;
  Job: TDebugJob;
  B: string;
begin
  Cb := FCallbacks.Message;
  Job := Self;
  B := ABody;
  FPlatform.InvokeLater(procedure () begin Cb(Job, B); end);
end;

procedure TDebugJob.PostOutput(const AText: string);
var
  Cb: TDebugJobOutput;
  Job: TDebugJob;
  T: string;
begin
  Cb := FCallbacks.Output;
  Job := Self;
  T := AText;
  FPlatform.InvokeLater(procedure () begin Cb(Job, T); end);
end;

procedure TDebugJob.PostBuildFailed(const AResult: TProcessResult);
var
  Cb: TDebugJobBuildFailed;
  Job: TDebugJob;
  R: TProcessResult;
begin
  Cb := FCallbacks.BuildFailed;
  Job := Self;
  R := AResult;
  FPlatform.InvokeLater(procedure () begin Cb(Job, R); end);
end;

procedure TDebugJob.PostFinished(const AStatus: string);
var
  Cb: TDebugJobFinished;
  Job: TDebugJob;
  S: string;
begin
  Cb := FCallbacks.Finished;
  Job := Self;
  S := AStatus;
  FPlatform.InvokeLater(procedure () begin Cb(Job, S); end);
end;

procedure TDebugJob.Execute;
var
  R: TProcessResult;
  P: IRunningProcess;
  O, E, Body: string;
  Decoder: TDapDecoder;
begin
  if (FTool <> nil) and (FModule <> '') then
  begin
    try
      R := FTool.RunGoal(FProjectFile, 'compile', FModule, FProfiles);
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
  end;
  try
    P := FLauncher.Launch(FSpec);
  except
    on X: Exception do
    begin
      PostFinished(X.Message + '.  Put pdr-dap on the PATH (or beside Hexagram), or set ' +
        'HEXAGRAM_DEBUG_ADAPTER to its full path.');
      Exit;
    end;
  end;
  PostStarted(P);
  Decoder := TDapDecoder.Create();
  while P.Read(ReadTimeoutMs, O, E) do
  begin
    if O <> '' then
    begin
      Decoder.Feed(O);
      while Decoder.Next(Body) do
        PostMessage(Body);
    end;
    if E <> '' then
      PostOutput(E);
  end;
  P.WaitForExit();
  PostFinished('');
end;

{ ---------------------------------------------------------------------------
  TDebugPanel
  --------------------------------------------------------------------------- }

constructor TDebugPanel.Create(AParent: TWidget; ATool: IBuildTool; ALauncher: IProcessLauncher;
  const AProjectFile, AAdapter: string; ABreakpoints: TBreakpoints);
var
  Bar, EvalRow: THBox;
  Right: TVBox;
  Split: TSplitter;
  B: TToolButton;
  Sep: TSeparator;
begin
  inherited Create(AParent);
  FTool := ATool;
  FLauncher := ALauncher;
  FProjectFile := AProjectFile;
  FAdapter := AAdapter;
  FBreakpoints := ABreakpoints;
  FWatchExprs := TList<string>.Create();
  FRetiredJobs := TList<TDebugJob>.Create();
  FConsoleFilter := TConsoleFilter.Create();
  FCatchExceptions := True;
  BuildFailed := TSignal<TProcessResult>.Create();
  FrameSelected := TSignal<Int>.Create();
  Resumed := TNotifySignal.Create();
  Changed := TNotifySignal.Create();
  WatchesChanged := TNotifySignal.Create();
  Padding := TInsets.Uniform(4);
  Spacing := 4;

  Bar := THBox.Create(Self);
  Bar.Spacing := 4;
  B := TToolButton.Create(Bar, 'Resume');
  B.Icon := Icon('resume');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Resume(); end);
  B := TToolButton.Create(Bar, 'Pause');
  B.Icon := Icon('pause');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Pause(); end);
  B := TToolButton.Create(Bar, 'Step Over');
  B.Icon := Icon('stepOver');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.StepOver(); end);
  B := TToolButton.Create(Bar, 'Step Into');
  B.Icon := Icon('stepInto');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.StepIn(); end);
  B := TToolButton.Create(Bar, 'Step Out');
  B.Icon := Icon('stepOut');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.StepOut(); end);
  B := TToolButton.Create(Bar, 'Stop');
  B.Icon := Icon('stop');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Stop(); end);
  Sep := TSeparator.Create(Bar, orVertical);
  Sep.Layout.Margin := TInsets.Create(4, 4, 4, 4);
  { The two views, as a segmented choice. }
  FVariablesButton := TToolButton.Create(Bar, 'Threads & Variables');
  FVariablesButton.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.View := dpvVariables;
    end);
  FConsoleButton := TToolButton.Create(Bar, 'Console');
  FConsoleButton.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.View := dpvConsole;
    end);
  FStatus := TLabel.Create(Bar, 'Not debugging');
  FStatus.ColorRole := crTextSecondary;
  FStatus.Layout.Stretch := 1;
  FStatus.Layout.HAlign := alStart;

  FPages := TTabControl.Create(Self);
  FPages.TabsVisible := False;
  FPages.Layout.Stretch := 1;

  { Threads & Variables: the frames beside the variables. }
  Split := TSplitter.Create(nil, orHorizontal);
  Split.AccessibleName := 'Frames and variables';
  Split.Position := 240;
  Split.MinPaneSize := 120;
  FFrameModel := TStringListModel.Create();
  FFrames := TListView.Create(Split);
  FFrames.Model := FFrameModel;
  FFrames.AccessibleName := 'Frames';
  FFrames.Activated.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if (Self <> nil) and (Self.FSession <> nil) then
      begin
        Self.FSession.SelectFrame(AIndex);
        Self.FrameSelected.Emit(AIndex);
      end;
    end);
  Right := TVBox.Create(Split);
  Right.Spacing := 4;
  EvalRow := THBox.Create(Right);
  EvalRow.Spacing := 4;
  FEvalInput := TEdit.Create(EvalRow);
  FEvalInput.AccessibleName := 'Evaluate';
  FEvalInput.Placeholder := 'Evaluate expression (Enter) or add a watch (Shift+Enter)';
  FEvalInput.Layout.Stretch := 1;
  B := TToolButton.Create(EvalRow, 'Add to Watches');
  B.Icon := Icon('add');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEvalInput.Text <> '') then
        Self.AddWatch(Self.FEvalInput.Text);
    end);
  FVariables := TTreeView.Create(Right);
  FVariables.AccessibleName := 'Variables';
  FVariables.Layout.Stretch := 1;
  FPages.AddTab('Threads & Variables', Split);

  { Console: the program's output. }
  FConsole := TCodeEditor.Create(nil);
  FConsole.AccessibleName := 'Debug console';
  FConsole.ReadOnly := True;
  FPages.AddTab('Console', FConsole);
  SetView(dpvVariables);
end;

function TDebugPanel.GetView(): TDebugPanelView;
begin
  if FPages.Current = 1 then
    Result := dpvConsole
  else
    Result := dpvVariables;
end;

procedure TDebugPanel.SetView(AValue: TDebugPanelView);
begin
  FPages.Current := Ord(AValue);
  FVariablesButton.Checked := AValue = dpvVariables;
  FConsoleButton.Checked := AValue = dpvConsole;
end;

procedure TDebugPanel.Debug(AConfig: TRunConfig);
var
  Spec: TProcessSpec;
  Cb: TDebugCallbacks;
begin
  if Window() = nil then
    Exit;
  Stop();
  if FJob <> nil then
    FRetiredJobs.Add(FJob);
  FLast := AConfig;
  FSession := nil;
  FProcess := nil;
  FWasPaused := False;
  FConsole.Text := '';
  FConsoleFilter := TConsoleFilter.Create();
  FFrameModel.Clear();
  FEvalText := '';
  ShowTree();
  if FTool <> nil then
    FStatus.Text := 'Building ' + AConfig.Module + ' (debug)…'
  else
    FStatus.Text := 'Starting…';
  Spec.Executable := FAdapter;
  Spec.Args := Args([]);
  Spec.WorkingDirectory := AConfig.WorkingDirectory;
  Cb.Started := procedure [Weak Self] (AJob: TDebugJob; AProcess: IRunningProcess)
    begin
      if Self <> nil then Self.JobStarted(AJob, AProcess);
    end;
  Cb.Message := procedure [Weak Self] (AJob: TDebugJob; const ABody: string)
    begin
      if Self <> nil then Self.JobMessage(AJob, ABody);
    end;
  Cb.Output := procedure [Weak Self] (AJob: TDebugJob; const AText: string)
    begin
      if Self <> nil then Self.JobOutput(AJob, AText);
    end;
  Cb.BuildFailed := procedure [Weak Self] (AJob: TDebugJob; const AResult: TProcessResult)
    begin
      if Self <> nil then Self.JobBuildFailed(AJob, AResult);
    end;
  Cb.Finished := procedure [Weak Self] (AJob: TDebugJob; const AStatus: string)
    begin
      if Self <> nil then Self.JobFinished(AJob, AStatus);
    end;
  FJob := TDebugJob.Create(FTool, FLauncher, Window().Backend(), FProjectFile, AConfig.Module, AConfig.Profiles, Spec, Cb);
end;

procedure TDebugPanel.SendToAdapter(const ABody: string);
begin
  if FProcess <> nil then
    FProcess.Write(DapEncode(ABody));
end;

procedure TDebugPanel.JobStarted(AJob: TDebugJob; AProcess: IRunningProcess);
var
  L: TDebugLaunch;
  I: Int;
begin
  if AJob <> FJob then
    Exit;
  FProcess := AProcess;
  L.Program_ := FLast.Executable;
  L.Args := FLast.Args;
  L.WorkingDirectory := FLast.WorkingDirectory;
  L.StopOnEntry := False;
  FSession := TDebugSession.Create(
    procedure [Weak Self] (const ABody: string)
    begin
      if Self <> nil then Self.SendToAdapter(ABody);
    end, Self, FBreakpoints, L);
  FSession.CatchExceptions := FCatchExceptions;
  for I := 0 to FWatchExprs.Count - 1 do
    FSession.AddWatch(FWatchExprs[I]);
  FSession.Start();
end;

procedure TDebugPanel.JobMessage(AJob: TDebugJob; const ABody: string);
begin
  if (AJob <> FJob) or (FSession = nil) then
    Exit;
  FSession.Receive(ABody);
  { The program has ended: let the adapter end too. }
  if (FSession.State = dbsEnded) and (FProcess <> nil) then
    FProcess.CloseInput();
end;

procedure TDebugPanel.JobOutput(AJob: TDebugJob; const AText: string);
var
  Shown: string;
begin
  if AJob <> FJob then
    Exit;
  { The adapter's stderr: the program's output among its diagnostics. }
  Shown := FConsoleFilter.Feed(AText);
  if Shown <> '' then
    Append(Shown);
end;

procedure TDebugPanel.JobBuildFailed(AJob: TDebugJob; const AResult: TProcessResult);
begin
  if AJob <> FJob then
    Exit;
  Append(AllOutput(AResult));
  View := dpvConsole;
  BuildFailed.Emit(AResult);
end;

procedure TDebugPanel.JobFinished(AJob: TDebugJob; const AStatus: string);
var
  Shown: string;
begin
  AJob.WaitFor();
  if FRetiredJobs.IndexOf(AJob) >= 0 then
    FRetiredJobs.Delete(FRetiredJobs.IndexOf(AJob));
  if AJob <> FJob then
    Exit;
  FJob := nil;
  FProcess := nil;
  Shown := FConsoleFilter.Flush();
  if Shown <> '' then
    Append(Shown);
  if (FSession <> nil) and (FSession.State <> dbsEnded) then
    FSession.Stop();
  if AStatus <> '' then
    FStatus.Text := AStatus;
end;

procedure TDebugPanel.Append(const AText: string);
var
  Last: Int;
begin
  Last := FConsole.LineCount() - 1;
  FConsole.ReadOnly := False;
  FConsole.SetCaret(Last, Length(FConsole.Line(Last)));
  FConsole.InsertText(AText);
  FConsole.ReadOnly := True;
end;

procedure TDebugPanel.ShowState();
var
  I: Int;
  F: TDebugFrame;
  Where: string;
begin
  FFrameModel.Clear();
  ShowTree();
  if FSession = nil then
    Exit;
  for I := 0 to FSession.Frames.Count - 1 do
  begin
    F := FSession.Frames[I];
    if F.Path <> '' then
      FFrameModel.Add(F.Name + ':' + IntToStr(F.Line + 1) + ', ' + BaseName(F.Path))
    else
      FFrameModel.Add(F.Name);
  end;
  { The selected frame is highlighted. }
  FFrames.Selection.Clear();
  if (FSession.SelectedFrame >= 0) and (FSession.SelectedFrame < FFrameModel.RowCount()) then
  begin
    FFrames.Selection.Select(FSession.SelectedFrame);
    FFrames.Selection.SetCurrent(FSession.SelectedFrame);
  end;
  case FSession.State of
    dbsStarting: FStatus.Text := 'Starting…';
    dbsRunning: FStatus.Text := 'Running';
    dbsPaused:
      begin
        Where := '';
        if FSession.Frames.Count > 0 then
        begin
          F := FSession.Frames[FSession.SelectedFrame];
          Where := ' in ' + F.Name;
          if F.Path <> '' then
            Where := Where + ' at ' + BaseName(F.Path) + ':' + IntToStr(F.Line + 1);
        end;
        if FSession.StopReason = 'exception' then
          FStatus.Text := 'Paused on ' + FSession.StopText + Where
        else
          FStatus.Text := 'Paused (' + FSession.StopReason + ')' + Where;
      end;
    dbsEnded: FStatus.Text := 'Finished with exit code ' + IntToStr(FSession.ExitCode);
  end;
end;

function TDebugPanel.AddRow(const AIcon, AText, ADetail: string): TTreeItem;
begin
  Result := FVariables.AddRoot(AText);
  Result.Icon := Icon(AIcon);
  { What the icon stands for, shown over it. }
  if AIcon = 'evaluateExpression' then
    Result.IconTooltip := 'Evaluated expression'
  else if AIcon = 'watch' then
    Result.IconTooltip := 'Watch'
  else if AIcon = 'parameter' then
    Result.IconTooltip := 'Parameter'
  else if AIcon = 'global' then
    Result.IconTooltip := 'Global variable'
  else
    Result.IconTooltip := 'Local variable';
  Result.Detail := ADetail;
  { The icon's name, for TreeText. }
  Result.Data := TRowIcon.Create(AIcon);
end;

function TDebugPanel.EvalRowShown(): Boolean;
begin
  Result := FEvalText <> '';
end;

{ The tree, top to bottom: the last evaluation, the watches, then the
  selected frame's parameters, locals and globals. }
procedure TDebugPanel.ShowTree();
const
  KindIcons: array[TDebugVariableKind] of string = ('variable', 'parameter', 'global');
  Order: array[0..2] of TDebugVariableKind = (dvkParameter, dvkLocal, dvkGlobal);
var
  I: Int;
  W: TWatchValue;
  V: TDebugVariable;
  K: TDebugVariableKind;
  Row, Current: Int;
begin
  Current := FVariables.CurrentRow();
  FVariables.ClearRoots();
  if EvalRowShown() then
    AddRow('evaluateExpression', FEvalText, '');
  for I := 0 to FWatchExprs.Count - 1 do
  begin
    if (FSession = nil) or (I >= FSession.WatchCount()) then
    begin
      AddRow('watch', FWatchExprs[I], '');
      Continue;
    end;
    W := FSession.Watch(I);
    if W.Value = '' then
      AddRow('watch', W.Expression, '')
    else if W.Ok then
      AddRow('watch', W.Expression + ' = ' + W.Value, '')
    else
      AddRow('watch', W.Expression + ': ' + W.Value, '');
  end;
  if FSession <> nil then
    for K in Order do
      for I := 0 to FSession.Variables.Count - 1 do
      begin
        V := FSession.Variables[I];
        if V.Kind = K then
          AddRow(KindIcons[V.Kind], V.Name + ' = ' + V.Value, V.TypeName);
      end;
  FVariables.ItemsChanged();
  Row := FVariables.RootCount();
  if (Current >= 0) and (Current < Row) then
  begin
    FVariables.Selection.Select(Current);
    FVariables.Selection.SetCurrent(Current);
  end;
end;

function TDebugPanel.RowsText(AWithIcons: Boolean; AFirst, ACount: Int): string;
var
  I: Int;
  It: TTreeItem;
begin
  Result := '';
  for I := AFirst to AFirst + ACount - 1 do
  begin
    It := FVariables.Root(I);
    if AWithIcons then
      Result := Result + TRowIcon(It.Data).Name + ' ';
    Result := Result + It.Text + #10;
  end;
end;

procedure TDebugPanel.AddWatch(const AExpression: string);
begin
  FWatchExprs.Add(AExpression);
  if FSession <> nil then
    FSession.AddWatch(AExpression);
  ShowTree();
  WatchesChanged.Emit();
end;

procedure TDebugPanel.RemoveWatch(AIndex: Int);
begin
  if (AIndex < 0) or (AIndex >= FWatchExprs.Count) then
    Exit;
  FWatchExprs.Delete(AIndex);
  if FSession <> nil then
    FSession.RemoveWatch(AIndex);
  ShowTree();
  WatchesChanged.Emit();
end;

function TDebugPanel.WatchesText(): string;
begin
  Result := RowsText(False, Ord(EvalRowShown()), FWatchExprs.Count);
end;

function TDebugPanel.WatchExpressions(): TList<string>;
begin
  Result := FWatchExprs;
end;

function TDebugPanel.TreeText(): string;
begin
  Result := RowsText(True, 0, FVariables.RootCount());
end;

function TDebugPanel.FramesText(): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to FFrameModel.RowCount() - 1 do
    Result := Result + FFrameModel.Text(I) + #10;
end;

procedure TDebugPanel.SetCatchExceptions(AValue: Boolean);
begin
  FCatchExceptions := AValue;
  if FSession <> nil then
    FSession.CatchExceptions := AValue;
end;

procedure TDebugPanel.Pause();
begin
  if FSession <> nil then FSession.Pause();
end;

procedure TDebugPanel.RunToCursor(const APath: string; ALine: Int);
begin
  if FSession <> nil then FSession.RunToCursor(APath, ALine);
end;

procedure TDebugPanel.StateChanged();
var
  Paused: Boolean;
begin
  ShowState();
  Paused := (FSession <> nil) and (FSession.State = dbsPaused) and (FSession.Frames.Count > 0);
  { The stack has just arrived for a new stop: show the session's frame
    (the top one, or at an exception the one that raised). }
  if Paused and not FWasPaused then
    FrameSelected.Emit(FSession.SelectedFrame)
  else if not Paused and FWasPaused then
    Resumed.Emit();
  FWasPaused := Paused;
  Changed.Emit();
end;

procedure TDebugPanel.Output(const AText: string; AError: Boolean);
begin
  Append(AText);
end;

procedure TDebugPanel.Evaluated(const AExpression, AResult: string; AOk: Boolean);
begin
  if AOk then
    FEvalText := AExpression + ' = ' + AResult
  else
    FEvalText := AExpression + ': ' + AResult;
  ShowTree();
end;

procedure TDebugPanel.Resume();
begin
  if FSession <> nil then FSession.Resume();
end;

procedure TDebugPanel.StepOver();
begin
  if FSession <> nil then FSession.StepOver();
end;

procedure TDebugPanel.StepIn();
begin
  if FSession <> nil then FSession.StepIn();
end;

procedure TDebugPanel.StepOut();
begin
  if FSession <> nil then FSession.StepOut();
end;

procedure TDebugPanel.Stop();
begin
  if FSession <> nil then
    FSession.Stop();
  if FProcess <> nil then
    FProcess.CloseInput();
end;

procedure TDebugPanel.Evaluate(const AExpression: string);
begin
  if FSession <> nil then
    FSession.Evaluate(AExpression)
  else
  begin
    FEvalText := 'Not debugging';
    ShowTree();
  end;
end;

procedure TDebugPanel.BreakpointsChanged(const APath: string);
begin
  if FSession <> nil then
    FSession.BreakpointsChanged(APath);
end;

function TDebugPanel.KeyDown(const E: TKeyEvent): Boolean;
var
  I: Int;
begin
  if (E.Phase = kpDown) and (E.Key = kcEnter) and FEvalInput.HasFocus() then
  begin
    if FEvalInput.Text <> '' then
    begin
      if mdShift in E.Modifiers then
        AddWatch(FEvalInput.Text)
      else
        Evaluate(FEvalInput.Text);
    end;
    Exit(True);
  end;
  { Delete on a watch removes it. }
  if (E.Phase = kpDown) and ((E.Key = kcDelete) or (E.Key = kcBackspace)) and FVariables.HasFocus() then
  begin
    I := FVariables.CurrentRow() - Ord(EvalRowShown());
    if (I >= 0) and (I < FWatchExprs.Count) then
    begin
      RemoveWatch(I);
      Exit(True);
    end;
  end;
  Result := inherited KeyDown(E);
end;

function TDebugPanel.Active(): Boolean;
begin
  Result := FJob <> nil;
end;

function TDebugPanel.Session(): TDebugSession;
begin
  Result := FSession;
end;

function TDebugPanel.FrameCount(): Int;
begin
  Result := FFrameModel.RowCount();
end;

function TDebugPanel.VariablesText(): string;
var
  First: Int;
begin
  First := Ord(EvalRowShown()) + FWatchExprs.Count;
  Result := RowsText(False, First, FVariables.RootCount() - First);
end;

function TDebugPanel.ConsoleText(): string;
begin
  Result := FConsole.Text;
end;

function TDebugPanel.EvaluationText(): string;
begin
  Result := FEvalText;
end;

function TDebugPanel.Status(): string;
begin
  Result := FStatus.Text;
end;

function TDebugPanel.LastConfig(): TRunConfig;
begin
  Result := FLast;
end;

end.
