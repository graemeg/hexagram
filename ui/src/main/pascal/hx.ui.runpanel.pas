{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Run tool window (Alt+4): builds a run configuration's module, starts
  its program, and shows what it prints as it prints it, stderr lines
  marked.  A line typed in the input field goes to the program's stdin.
  Rerun and Stop act on the last configuration; running again stops the
  program first.

  The build and the program run on a worker thread (TRunJob), which
  posts each event to the UI thread.  Events from an earlier run that
  arrive after a new one has started are ignored. }

unit hx.ui.runpanel;

interface

uses
  SysUtils, Classes, Generics.Collections,
  bui.core.signals, bui.platform,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.platform.events,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.containers, bui.widgets.codeedit,
  hx.core.process, hx.project.buildtool, hx.project.runconfig;

type
  TRunJob = class;

  TRunStarted = reference to procedure(AJob: TRunJob; AProcess: IRunningProcess);
  TRunOutput = reference to procedure(AJob: TRunJob; const AOutput, AError: string);
  TRunBuildFailed = reference to procedure(AJob: TRunJob; const AResult: TProcessResult);
  TRunFinished = reference to procedure(AJob: TRunJob; const AStatus: string);

  TRunCallbacks = record
    Started: TRunStarted;
    Output: TRunOutput;
    BuildFailed: TRunBuildFailed;
    Finished: TRunFinished;
  end;

  { Build (when ATool is set), launch and read one program on a worker
    thread.  Every callback runs on the UI thread. }
  TRunJob = class(TThread)
  private
    FTool: IBuildTool;
    FLauncher: IProcessLauncher;
    FPlatform: IPlatform;
    FProjectFile, FModule: string;
    FSpec: TProcessSpec;
    FProfiles: TArgs;
    FCallbacks: TRunCallbacks;
    FStop: Boolean;
    procedure PostStarted(P: IRunningProcess);
    procedure PostOutput(const AOutput, AError: string);
    procedure PostBuildFailed(const AResult: TProcessResult);
    procedure PostFinished(const AStatus: string);
  protected
    procedure Execute; override;
  public
    constructor Create(ATool: IBuildTool; ALauncher: IProcessLauncher; APlatform: IPlatform;
      const AProjectFile, AModule: string; const AProfiles: TArgs; const ASpec: TProcessSpec; const ACallbacks: TRunCallbacks);
    { Stop before the program starts (Stop on the process otherwise). }
    procedure RequestStop();
  end;

  TRunPanel = class(TVBox)
  private
    FTool: IBuildTool;
    FLauncher: IProcessLauncher;
    FProjectFile: string;
    FTitle, FStatus: TLabel;
    FConsole: TCodeEditor;
    FInput: TEdit;
    FJob: TRunJob;
    { Jobs a new Run replaced, kept until they finish: releasing a job
      whose thread still runs destroys it under the thread, which then
      posts its Finished with the freed job (GitHub issue 5). }
    FRetiredJobs: TList<TRunJob>;
    FProcess: IRunningProcess;
    FLast: TRunConfig;
    FErrorLines: TList<Int>;
    procedure Append(const AText: string; AError: Boolean);
    procedure MarkErrors();
    procedure JobStarted(AJob: TRunJob; AProcess: IRunningProcess);
    procedure JobOutput(AJob: TRunJob; const AOutput, AError: string);
    procedure JobBuildFailed(AJob: TRunJob; const AResult: TProcessResult);
    procedure JobFinished(AJob: TRunJob; const AStatus: string);
  protected
    function KeyDown(const E: TKeyEvent): Boolean; override;
  public
    { The build before a run failed: the main window shows its problems. }
    BuildFailed: TSignal<TProcessResult>;
    constructor Create(AParent: TWidget; ATool: IBuildTool; ALauncher: IProcessLauncher;
      const AProjectFile: string);
    { Build AConfig's module, then run its program. }
    procedure Run(AConfig: TRunConfig);
    procedure Rerun();
    procedure Stop();
    procedure SendInput(const ALine: string);
    { Building or running. }
    function Running(): Boolean;
    { The program is running. }
    function Started(): Boolean;
    function ConsoleText(): string;
    function ErrorLineCount(): Int;
    function Status(): string;
    function LastConfig(): TRunConfig;
    property Console: TCodeEditor read FConsole;
    property Input: TEdit read FInput;
  end;

implementation

uses
  bui.core.geometry, bui.toolkit.types, hx.ui.icons;

const
  ReadTimeoutMs = 100;

{ ---------------------------------------------------------------------------
  TRunJob
  --------------------------------------------------------------------------- }

constructor TRunJob.Create(ATool: IBuildTool; ALauncher: IProcessLauncher; APlatform: IPlatform;
  const AProjectFile, AModule: string; const AProfiles: TArgs; const ASpec: TProcessSpec; const ACallbacks: TRunCallbacks);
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

procedure TRunJob.RequestStop();
begin
  FStop := True;
end;

{ Each Post method's parameters are its own, so the closure it posts keeps
  the values of this call. }
procedure TRunJob.PostStarted(P: IRunningProcess);
var
  Cb: TRunStarted;
  Job: TRunJob;
begin
  Cb := FCallbacks.Started;
  Job := Self;
  FPlatform.InvokeLater(procedure () begin Cb(Job, P); end);
end;

procedure TRunJob.PostOutput(const AOutput, AError: string);
var
  Cb: TRunOutput;
  Job: TRunJob;
  O, E: string;
begin
  Cb := FCallbacks.Output;
  Job := Self;
  O := AOutput;
  E := AError;
  FPlatform.InvokeLater(procedure () begin Cb(Job, O, E); end);
end;

procedure TRunJob.PostBuildFailed(const AResult: TProcessResult);
var
  Cb: TRunBuildFailed;
  Job: TRunJob;
  R: TProcessResult;
begin
  Cb := FCallbacks.BuildFailed;
  Job := Self;
  R := AResult;
  FPlatform.InvokeLater(procedure () begin Cb(Job, R); end);
end;

procedure TRunJob.PostFinished(const AStatus: string);
var
  Cb: TRunFinished;
  Job: TRunJob;
  S: string;
begin
  Cb := FCallbacks.Finished;
  Job := Self;
  S := AStatus;
  FPlatform.InvokeLater(procedure () begin Cb(Job, S); end);
end;

procedure TRunJob.Execute;
var
  R: TProcessResult;
  P: IRunningProcess;
  O, E: string;
  Killed: Boolean;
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
  if FStop then
  begin
    PostFinished('Stopped');
    Exit;
  end;
  try
    P := FLauncher.Launch(FSpec);
  except
    on X: Exception do
    begin
      PostFinished(X.Message);
      Exit;
    end;
  end;
  PostStarted(P);
  Killed := False;
  while P.Read(ReadTimeoutMs, O, E) do
  begin
    if (O <> '') or (E <> '') then
      PostOutput(O, E);
    if FStop and not Killed then
    begin
      P.Terminate();
      Killed := True;
    end;
  end;
  PostFinished('Process finished with exit code ' + IntToStr(P.WaitForExit()));
end;

{ ---------------------------------------------------------------------------
  TRunPanel
  --------------------------------------------------------------------------- }

constructor TRunPanel.Create(AParent: TWidget; ATool: IBuildTool; ALauncher: IProcessLauncher;
  const AProjectFile: string);
var
  Bar, InputRow: THBox;
  B: TToolButton;
begin
  inherited Create(AParent);
  FTool := ATool;
  FLauncher := ALauncher;
  FProjectFile := AProjectFile;
  FErrorLines := TList<Int>.Create();
  FRetiredJobs := TList<TRunJob>.Create();
  BuildFailed := TSignal<TProcessResult>.Create();
  Padding := TInsets.Uniform(4);
  Spacing := 4;

  Bar := THBox.Create(Self);
  Bar.Spacing := 6;
  B := TToolButton.Create(Bar, 'Rerun');
  B.Icon := Icon('rerun');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Rerun(); end);
  B := TToolButton.Create(Bar, 'Stop');
  B.Icon := Icon('stop');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Stop(); end);
  FTitle := TLabel.Create(Bar, 'Nothing has run yet');
  FTitle.Layout.HAlign := alStart;
  FStatus := TLabel.Create(Bar, '');
  FStatus.ColorRole := crTextSecondary;
  FStatus.Layout.Stretch := 1;
  FStatus.Layout.HAlign := alEnd;

  FConsole := TCodeEditor.Create(Self);
  FConsole.AccessibleName := 'Run console';
  FConsole.ReadOnly := True;
  FConsole.Layout.Stretch := 1;

  InputRow := THBox.Create(Self);
  FInput := TEdit.Create(InputRow);
  FInput.AccessibleName := 'Program input';
  FInput.Placeholder := 'Input for the program (Enter sends a line)';
  FInput.Layout.Stretch := 1;
end;

procedure TRunPanel.Run(AConfig: TRunConfig);
var
  Spec: TProcessSpec;
  Cb: TRunCallbacks;
begin
  if Window() = nil then
    Exit;
  Stop();
  if FJob <> nil then
    FRetiredJobs.Add(FJob);
  FLast := AConfig;
  FProcess := nil;
  FConsole.Text := '';
  FErrorLines.Clear();
  FConsole.ClearMarks();
  FTitle.Text := AConfig.Name;
  if FTool <> nil then
    FStatus.Text := 'Building ' + AConfig.Module + '…'
  else
    FStatus.Text := 'Running…';
  Spec.Executable := AConfig.Executable;
  Spec.Args := AConfig.Args;
  Spec.WorkingDirectory := AConfig.WorkingDirectory;
  Cb.Started := procedure [Weak Self] (AJob: TRunJob; AProcess: IRunningProcess)
    begin
      if Self <> nil then Self.JobStarted(AJob, AProcess);
    end;
  Cb.Output := procedure [Weak Self] (AJob: TRunJob; const AOutput, AError: string)
    begin
      if Self <> nil then Self.JobOutput(AJob, AOutput, AError);
    end;
  Cb.BuildFailed := procedure [Weak Self] (AJob: TRunJob; const AResult: TProcessResult)
    begin
      if Self <> nil then Self.JobBuildFailed(AJob, AResult);
    end;
  Cb.Finished := procedure [Weak Self] (AJob: TRunJob; const AStatus: string)
    begin
      if Self <> nil then Self.JobFinished(AJob, AStatus);
    end;
  FJob := TRunJob.Create(FTool, FLauncher, Window().Backend(), FProjectFile, AConfig.Module, AConfig.Profiles, Spec, Cb);
end;

procedure TRunPanel.Rerun();
begin
  if FLast <> nil then
    Run(FLast);
end;

procedure TRunPanel.Stop();
begin
  if FProcess <> nil then
    FProcess.Terminate()
  else if FJob <> nil then
    FJob.RequestStop();
end;

procedure TRunPanel.SendInput(const ALine: string);
begin
  if FProcess = nil then
    Exit;
  Append(ALine + #10, False);
  FProcess.Write(ALine + #10);
end;

procedure TRunPanel.JobStarted(AJob: TRunJob; AProcess: IRunningProcess);
begin
  if AJob <> FJob then
    Exit;
  FProcess := AProcess;
  FStatus.Text := 'Running';
end;

procedure TRunPanel.JobOutput(AJob: TRunJob; const AOutput, AError: string);
begin
  if AJob <> FJob then
    Exit;
  if AOutput <> '' then
    Append(AOutput, False);
  if AError <> '' then
    Append(AError, True);
end;

procedure TRunPanel.JobBuildFailed(AJob: TRunJob; const AResult: TProcessResult);
begin
  if AJob <> FJob then
    Exit;
  Append(AllOutput(AResult), True);
  BuildFailed.Emit(AResult);
end;

procedure TRunPanel.JobFinished(AJob: TRunJob; const AStatus: string);
begin
  AJob.WaitFor();
  if FRetiredJobs.IndexOf(AJob) >= 0 then
    FRetiredJobs.Delete(FRetiredJobs.IndexOf(AJob));
  if AJob <> FJob then
    Exit;
  FJob := nil;
  FProcess := nil;
  FStatus.Text := AStatus;
end;

procedure TRunPanel.Append(const AText: string; AError: Boolean);
var
  First, Last, I: Int;
begin
  First := FConsole.LineCount() - 1;
  FConsole.ReadOnly := False;
  FConsole.SetCaret(First, Length(FConsole.Line(First)));
  FConsole.InsertText(AText);
  FConsole.ReadOnly := True;
  if AError then
  begin
    Last := FConsole.LineCount() - 1;
    { A trailing newline leaves an empty last line that is not part of
      the error text. }
    if FConsole.Line(Last) = '' then
      Last := Last - 1;
    for I := First to Last do
      if FErrorLines.IndexOf(I) < 0 then
        FErrorLines.Add(I);
    MarkErrors();
  end;
end;

procedure TRunPanel.MarkErrors();
var
  M: TCodeMarks;
  I: Int;
begin
  SetLength(M, FErrorLines.Count);
  for I := 0 to FErrorLines.Count - 1 do
    M[I] := CodeMark(FErrorLines[I], 0, Length(FConsole.Line(FErrorLines[I])));
  FConsole.SetMarks(M);
end;

function TRunPanel.KeyDown(const E: TKeyEvent): Boolean;
begin
  if (E.Phase = kpDown) and (E.Key = kcEnter) and FInput.HasFocus() then
  begin
    SendInput(FInput.Text);
    FInput.Text := '';
    Exit(True);
  end;
  Result := inherited KeyDown(E);
end;

function TRunPanel.Running(): Boolean;
begin
  Result := FJob <> nil;
end;

function TRunPanel.Started(): Boolean;
begin
  Result := FProcess <> nil;
end;

function TRunPanel.ConsoleText(): string;
begin
  Result := FConsole.Text;
end;

function TRunPanel.ErrorLineCount(): Int;
begin
  Result := FErrorLines.Count;
end;

function TRunPanel.Status(): string;
begin
  Result := FStatus.Text;
end;

function TRunPanel.LastConfig(): TRunConfig;
begin
  Result := FLast;
end;

end.
