{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Fakes of the build tool and process ports for the UI tests. }

unit hx.ui.fakes;

interface

uses
  SysUtils, Classes, Generics.Collections, json.types, json.parser,
  hx.core.process, hx.core.dap, hx.core.files, hx.project.model, hx.project.buildtool, hx.project.files,
  hx.project.diagnostics, hx.project.checker;

type
  { Records the goals it is asked for; answers with ExitCode and Output
    (by default a failed build with one compiler error). }
  TFakeBuildTool = class(IBuildTool)
  public
    Goals: string;
    LastProfiles: string;
    ExitCode: Int;
    Output: string;
    constructor Create();
    function Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
    function RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
  end;

  { A process that prints Chunks (lines starting "!" go to stderr), then
    echoes each line written to it as "got <line>" until its input is
    closed or it is stopped. }
  TFakeProcess = class(IRunningProcess)
  private
    FLock: TCriticalSection;
    FPending: TList<string>;
    FInputOpen: Boolean;
    FStopped: Boolean;
    FExitCode: Int;
  public
    Written: string;
    { WaitForExit takes this long, as a program does to end. }
    ExitDelayMs: Int;
    constructor Create(const AChunks: array of string; AExitCode: Int; AInteractive: Boolean);
    function Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
    function Write(const AData: string): Boolean;
    procedure CloseInput();
    function Running(): Boolean;
    function WaitForExit(): Int;
    procedure Terminate();
    procedure Kill();
  end;

  { A debug adapter that answers like pdr-dap: the program stops at the
    first breakpoint set (or on entry), next stops a line further on,
    continue ends it.  Its stderr carries the program's output. }
  TFakeAdapter = class(IRunningProcess)
  private
    FLock: TCriticalSection;
    FDecoder: TDapDecoder;
    FOut: TList<string>;
    FErr: TList<string>;
    FSeq: Int;
    FClosed: Boolean;
    FLine: Int;
    procedure Reply(ARequest: TJSONObject; const ABody: string);
    procedure Emit(const AEvent, ABody: string);
    procedure Handle(const ABody: string);
  public
    Requests: TList<string>;
    BreakLine: Int;
    { continue keeps the program running until a pause. }
    RunForever: Boolean;
    { continue stops at the last line of the last setBreakpoints. }
    ContinueStops: Boolean;
    { The last setExceptionBreakpoints' filters, joined by ';'. }
    ExceptionFilters: string;
    { The last setBreakpoints' lines (1-based), each followed by ';'. }
    LastBreakpoints: string;
    { Above 0: the program raises at this line (1-based) once it starts,
      and stops there as pdr-dap does: in the runtime's raise hook, a frame
      with no source, above the routine that raised. }
    RaiseAt: Int;
    { WaitForExit takes this long, as pdr-dap does to end the program. }
    ExitDelayMs: Int;
    constructor Create();
    function Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
    function Write(const AData: string): Boolean;
    procedure CloseInput();
    function Running(): Boolean;
    function WaitForExit(): Int;
    procedure Terminate();
    procedure Kill();
  end;

  { A file watcher fed by the test: Push queues an event that the next Wait
    returns; Wait waits up to its timeout for one.  Thread-safe. }
  TFakeWatcher = class(IFileWatcher)
  private
    FLock: TCriticalSection;
    FEvents: TList<TFileEvent>;
    FWatched: TList<string>;
    FWatchCalls: Int;
  public
    constructor Create();
    function Watch(const APath: string): Boolean;
    procedure Unwatch(const APath: string);
    function Wait(ATimeoutMs: Int32): TList<TFileEvent>;
    procedure Push(const APath: string; ADeleted: Boolean);
    function IsWatched(const APath: string): Boolean;
    function WatchCalls(): Int;
  end;

  { Reports one error on line 2 of every file it is asked about. }
  TFakeChecker = class(ICodeChecker)
  public
    Checked: string;
    function Check(AProject: TProject; AFiles: TList<TProjectFile>; const APath: string): TList<TDiagnostic>;
  end;

  { Answers each command line (arguments joined by spaces) with a scripted
    result, under a lock (git runs on a worker thread); an unscripted one
    exits 128, as git does for a bad request. }
  TScriptedRunner = class(IProcessRunner)
  private
    FLock: TCriticalSection;
    FAnswers: TDictionary<string, TProcessResult>;
    FCalls: Int;
    FCommands: TList<string>;
    FInputs: TList<string>;
  public
    constructor Create();
    procedure Answer(const AArgs: string; AExitCode: Int; const AOutput: string);
    procedure AnswerError(const AArgs: string; AExitCode: Int; const AError: string);
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
    function RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
    { Logged twice: as the arguments alone, and with the variables first
      as a shell would show them. }
    function RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
      const AEnv: TArgs): TProcessResult;
    function Calls(): Int;
    { Whether a command line (arguments joined by spaces) ran. }
    function Ran(const AArgs: string): Boolean;
    { What RunInput was last given; '' when it never ran. }
    function LastInput(): string;
  end;

  TFakeLauncher = class(IProcessLauncher)
  public
    Launched: TList<TProcessSpec>;
    Next: TFakeProcess;
    NextAdapter: TFakeAdapter;
    Fail: Boolean;
    constructor Create();
    function Launch(const ASpec: TProcessSpec): IRunningProcess;
  end;

implementation

constructor TFakeWatcher.Create();
begin
  FLock := TCriticalSection.Create();
  FEvents := TList<TFileEvent>.Create();
  FWatched := TList<string>.Create();
end;

function TFakeWatcher.Watch(const APath: string): Boolean;
begin
  FLock.Enter();
  try
    FWatchCalls := FWatchCalls + 1;
    if FWatched.IndexOf(APath) < 0 then
      FWatched.Add(APath);
  finally
    FLock.Leave();
  end;
  Result := True;
end;

procedure TFakeWatcher.Unwatch(const APath: string);
begin
  FLock.Enter();
  try
    if FWatched.IndexOf(APath) >= 0 then
      FWatched.Delete(FWatched.IndexOf(APath));
  finally
    FLock.Leave();
  end;
end;

function TFakeWatcher.Wait(ATimeoutMs: Int32): TList<TFileEvent>;
var
  Tries: Int;
begin
  Result := TList<TFileEvent>.Create();
  for Tries := 1 to ATimeoutMs do
  begin
    FLock.Enter();
    try
      if FEvents.Count > 0 then
      begin
        Result.AddRange(FEvents);
        FEvents.Clear();
        Exit;
      end;
    finally
      FLock.Leave();
    end;
    Sleep(1);
  end;
end;

procedure TFakeWatcher.Push(const APath: string; ADeleted: Boolean);
var
  E: TFileEvent;
begin
  E.Path := APath;
  E.Deleted := ADeleted;
  FLock.Enter();
  try
    FEvents.Add(E);
    if ADeleted then
      if FWatched.IndexOf(APath) >= 0 then
      FWatched.Delete(FWatched.IndexOf(APath));
  finally
    FLock.Leave();
  end;
end;

function TFakeWatcher.IsWatched(const APath: string): Boolean;
begin
  FLock.Enter();
  try
    Result := FWatched.IndexOf(APath) >= 0;
  finally
    FLock.Leave();
  end;
end;

function TFakeWatcher.WatchCalls(): Int;
begin
  FLock.Enter();
  try
    Result := FWatchCalls;
  finally
    FLock.Leave();
  end;
end;

constructor TFakeBuildTool.Create();
begin
  ExitCode := 1;
  Output := '[ERROR]   Semantic error: Undeclared identifier ''Foo'' at line 3 col 5 in app.util';
end;

function TFakeBuildTool.Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
begin
  raise EBuildToolError.Create('not in this test');
end;

function TFakeBuildTool.RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
begin
  Goals := Goals + AGoal;
  if AModule <> '' then
    Goals := Goals + ' -m ' + AModule;
  Goals := Goals + ';';
  LastProfiles := JoinArgs(AProfiles);
  Result.ExitCode := ExitCode;
  Result.Output := Output;
  Result.Error := '';
end;

constructor TFakeProcess.Create(const AChunks: array of string; AExitCode: Int; AInteractive: Boolean);
var
  I: Int;
begin
  FLock := TCriticalSection.Create();
  FPending := TList<string>.Create();
  for I := 0 to Length(AChunks) - 1 do
    FPending.Add(AChunks[I]);
  FExitCode := AExitCode;
  FInputOpen := AInteractive;
end;

function TFakeProcess.Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
var
  S: string;
begin
  AOutput := '';
  AError := '';
  FLock.Enter();
  try
    if FPending.Count > 0 then
    begin
      S := FPending[0];
      FPending.Delete(0);
      if (Length(S) > 0) and (S[0] = 33) then
        AError := Copy(S, 1, Length(S) - 1)
      else
        AOutput := S;
      Exit(True);
    end;
    Result := FInputOpen and not FStopped;
  finally
    FLock.Leave();
  end;
end;

function TFakeProcess.Write(const AData: string): Boolean;
begin
  FLock.Enter();
  try
    Written := Written + AData;
    Result := FInputOpen and not FStopped;
    if Result then
      FPending.Add('got ' + AData);
  finally
    FLock.Leave();
  end;
end;

procedure TFakeProcess.CloseInput();
begin
  FLock.Enter();
  FInputOpen := False;
  FLock.Leave();
end;

function TFakeProcess.Running(): Boolean;
begin
  Result := not FStopped;
end;

function TFakeProcess.WaitForExit(): Int;
begin
  if ExitDelayMs > 0 then
    Sleep(ExitDelayMs);
  if FStopped then
    Result := 143
  else
    Result := FExitCode;
end;

procedure TFakeProcess.Terminate();
begin
  FLock.Enter();
  FStopped := True;
  FLock.Leave();
end;

procedure TFakeProcess.Kill();
begin
  Terminate();
end;

constructor TFakeLauncher.Create();
begin
  Launched := TList<TProcessSpec>.Create();
end;

function TFakeLauncher.Launch(const ASpec: TProcessSpec): IRunningProcess;
begin
  if Fail then
    raise EProcessError.Create('cannot start ' + ASpec.Executable + ': No such file or directory');
  Launched.Add(ASpec);
  if NextAdapter <> nil then
  begin
    Result := NextAdapter;
    NextAdapter := nil;
    Exit;
  end;
  if Next = nil then
    Next := TFakeProcess.Create(['hello' + #10], 0, False);
  Result := Next;
  Next := nil;
end;

constructor TFakeAdapter.Create();
begin
  FLock := TCriticalSection.Create();
  FDecoder := TDapDecoder.Create();
  FOut := TList<string>.Create();
  FErr := TList<string>.Create();
  Requests := TList<string>.Create();
end;

procedure TFakeAdapter.Reply(ARequest: TJSONObject; const ABody: string);
begin
  FSeq := FSeq + 1;
  FOut.Add(DapEncode('{"seq": ' + IntToStr(FSeq) + ', "type": "response", "request_seq": ' +
    ARequest.Find('seq').AsString + ', "success": true, "command": "' + ARequest.Find('command').AsString +
    '", "body": ' + ABody + '}'));
end;

procedure TFakeAdapter.Emit(const AEvent, ABody: string);
begin
  FSeq := FSeq + 1;
  FOut.Add(DapEncode('{"seq": ' + IntToStr(FSeq) + ', "type": "event", "event": "' + AEvent +
    '", "body": ' + ABody + '}'));
end;

{ The last number of a list such as '7;10;'. }
function LastLine(const AList: string): Int;
var
  I, Start: Int;
begin
  Result := 0;
  Start := 0;
  for I := 0 to Length(AList) - 1 do
    if AList[I] = Ord(';') then
    begin
      Result := StrToInt(Copy(AList, Start, I - Start));
      Start := I + 1;
    end;
end;

procedure TFakeAdapter.Handle(const ABody: string);
var
  R, A: TJSONObject;
  Cmd: string;
  Bps, Filters: TJSONArray;
  I: Int;
begin
  R := TJSONObject(TJSONParser.Create(ABody).Parse());
  Cmd := R.Find('command').AsString;
  Requests.Add(Cmd);
  A := nil;
  if R.Find('arguments') <> nil then
    A := TJSONObject(R.Find('arguments'));
  if Cmd = 'launch' then
  begin
    Reply(R, '{}');
    Emit('initialized', '{}');
  end
  else if Cmd = 'setBreakpoints' then
  begin
    Bps := TJSONArray(A.Find('breakpoints'));
    LastBreakpoints := '';
    for I := 0 to Bps.Count - 1 do
      LastBreakpoints := LastBreakpoints + IntToStr(TJSONObject(Bps[I]).Find('line').AsInt64) + ';';
    if (Bps.Count > 0) and (BreakLine = 0) then
      BreakLine := Int(TJSONObject(Bps[0]).Find('line').AsInt64);
    Reply(R, '{"breakpoints": []}');
  end
  else if Cmd = 'configurationDone' then
  begin
    Reply(R, '{}');
    { The adapter's own diagnostics share stderr with the program. }
    FErr.Add('[INFO] Program started and paused at entry point' + #10);
    FErr.Add('program output' + #10);
    FErr.Add('#0  Work at App.pas:' + IntToStr(BreakLine) + #10);
    if BreakLine = 0 then
      BreakLine := 1;
    FLine := BreakLine;
    if RaiseAt > 0 then
    begin
      FLine := RaiseAt;
      Emit('stopped', '{"reason": "exception", "text": "Exception: too big", "threadId": 1}');
    end
    else
      Emit('stopped', '{"reason": "breakpoint", "threadId": 1}');
  end
  else if (Cmd = 'stackTrace') and (RaiseAt > 0) then
    Reply(R, '{"stackFrames": [{"id": 0, "name": "<unknown>", "line": 0}, ' +
      '{"id": 1, "name": "Work", "line": ' + IntToStr(FLine) +
      ', "source": {"name": "App.pas", "path": "App.pas"}}, ' +
      '{"id": 2, "name": "main", "line": 4, "source": {"name": "App.pas", "path": "App.pas"}}]}')
  else if Cmd = 'stackTrace' then
    Reply(R, '{"stackFrames": [{"id": 0, "name": "Work", "line": ' + IntToStr(FLine) +
      ', "source": {"name": "App.pas", "path": "App.pas"}}, ' +
      '{"id": 1, "name": "main", "line": 4, "source": {"name": "App.pas", "path": "App.pas"}}]}')
  else if Cmd = 'scopes' then
    Reply(R, '{"scopes": [' +
      '{"name": "Arguments", "presentationHint": "arguments", "variablesReference": 2000000},' +
      '{"name": "Locals", "presentationHint": "locals", "variablesReference": 1},' +
      '{"name": "Globals", "variablesReference": 1000000}]}')
  else if (Cmd = 'variables') and (A.Find('variablesReference').AsInt64 = 2000000) then
    Reply(R, '{"variables": [{"name": "A", "value": "5", "type": "Int64", "variablesReference": 0}]}')
  else if (Cmd = 'variables') and (A.Find('variablesReference').AsInt64 = 1000000) then
    Reply(R, '{"variables": [{"name": "Total", "value": "9", "type": "Int64", "variablesReference": 0}]}')
  else if Cmd = 'variables' then
    Reply(R, '{"variables": [{"name": "N", "value": "' + IntToStr(FLine) + '", "type": "Int64", "variablesReference": 0}]}')
  else if Cmd = 'evaluate' then
    Reply(R, '{"result": "42", "type": "Int64", "variablesReference": 0}')
  else if (Cmd = 'next') or (Cmd = 'stepIn') or (Cmd = 'stepOut') then
  begin
    Reply(R, '{}');
    FLine := FLine + 1;
    Emit('stopped', '{"reason": "step", "threadId": 1}');
  end
  else if Cmd = 'setExceptionBreakpoints' then
  begin
    Filters := TJSONArray(A.Find('filters'));
    ExceptionFilters := '';
    for I := 0 to Filters.Count - 1 do
      ExceptionFilters := ExceptionFilters + Filters[I].AsString + ';';
    Reply(R, '{}');
  end
  else if Cmd = 'pause' then
  begin
    Reply(R, '{}');
    Emit('stopped', '{"reason": "pause", "threadId": 1}');
  end
  else if (Cmd = 'continue') and RunForever then
    Reply(R, '{"allThreadsContinued": true}')
  else if (Cmd = 'continue') and ContinueStops then
  begin
    Reply(R, '{"allThreadsContinued": true}');
    FLine := LastLine(LastBreakpoints);
    Emit('stopped', '{"reason": "breakpoint", "threadId": 1}');
  end
  else if Cmd = 'continue' then
  begin
    Reply(R, '{"allThreadsContinued": true}');
    Emit('exited', '{"exitCode": 0}');
    Emit('terminated', '{}');
  end
  else if Cmd = 'disconnect' then
  begin
    Reply(R, '{}');
    FClosed := True;
  end
  else
    Reply(R, '{}');
end;

function TFakeAdapter.Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
begin
  AOutput := '';
  AError := '';
  FLock.Enter();
  try
    if FOut.Count > 0 then
    begin
      AOutput := FOut[0];
      FOut.Delete(0);
    end;
    if FErr.Count > 0 then
    begin
      AError := FErr[0];
      FErr.Delete(0);
    end;
    Result := (AOutput <> '') or (AError <> '') or not FClosed;
  finally
    FLock.Leave();
  end;
end;

function TFakeAdapter.Write(const AData: string): Boolean;
var
  Body: string;
begin
  FLock.Enter();
  try
    FDecoder.Feed(AData);
    while FDecoder.Next(Body) do
      Handle(Body);
    Result := not FClosed;
  finally
    FLock.Leave();
  end;
end;

procedure TFakeAdapter.CloseInput();
begin
  FLock.Enter();
  FClosed := True;
  FLock.Leave();
end;

function TFakeAdapter.Running(): Boolean;
begin
  Result := not FClosed;
end;

function TFakeAdapter.WaitForExit(): Int;
begin
  if ExitDelayMs > 0 then
    Sleep(ExitDelayMs);
  Result := 0;
end;

procedure TFakeAdapter.Terminate();
begin
  CloseInput();
end;

procedure TFakeAdapter.Kill();
begin
  CloseInput();
end;

function TFakeChecker.Check(AProject: TProject; AFiles: TList<TProjectFile>;
  const APath: string): TList<TDiagnostic>;
var
  D: TDiagnostic;
begin
  Checked := Checked + APath + ';';
  Result := TList<TDiagnostic>.Create();
  D.Severity := dsError;
  D.Message := 'Undeclared variable ''Frob''';
  D.Path := APath;
  D.Unit_ := '';
  D.Line := 1;
  D.Col := 0;
  Result.Add(D);
end;

constructor TScriptedRunner.Create();
begin
  FLock := TCriticalSection.Create();
  FAnswers := TDictionary<string, TProcessResult>.Create();
  FCommands := TList<string>.Create();
  FInputs := TList<string>.Create();
end;

procedure TScriptedRunner.AnswerError(const AArgs: string; AExitCode: Int; const AError: string);
var
  R: TProcessResult;
begin
  R.ExitCode := AExitCode;
  R.Output := '';
  R.Error := AError;
  FLock.Enter();
  try
    FAnswers[AArgs] := R;
  finally
    FLock.Leave();
  end;
end;

function TScriptedRunner.RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
begin
  FLock.Enter();
  try
    FInputs.Add(AInput);
  finally
    FLock.Leave();
  end;
  Result := Run(AExecutable, AArgs);
end;

function TScriptedRunner.RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
  const AEnv: TArgs): TProcessResult;
begin
  Result := RunInput(AExecutable, AArgs, AInput);
  FLock.Enter();
  try
    FCommands.Add(JoinArgs(AEnv) + ' ' + JoinArgs(AArgs));
  finally
    FLock.Leave();
  end;
end;

function TScriptedRunner.Ran(const AArgs: string): Boolean;
begin
  FLock.Enter();
  try
    Result := FCommands.IndexOf(AArgs) >= 0;
  finally
    FLock.Leave();
  end;
end;

function TScriptedRunner.LastInput(): string;
begin
  FLock.Enter();
  try
    if FInputs.Count = 0 then
      Result := ''
    else
      Result := FInputs[FInputs.Count - 1];
  finally
    FLock.Leave();
  end;
end;

procedure TScriptedRunner.Answer(const AArgs: string; AExitCode: Int; const AOutput: string);
var
  R: TProcessResult;
begin
  R.ExitCode := AExitCode;
  R.Output := AOutput;
  R.Error := '';
  FLock.Enter();
  try
    FAnswers[AArgs] := R;
  finally
    FLock.Leave();
  end;
end;

function TScriptedRunner.Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
var
  Line: string;
begin
  Line := JoinArgs(AArgs);
  FLock.Enter();
  try
    FCalls := FCalls + 1;
    FCommands.Add(Line);
    if FAnswers.ContainsKey(Line) then
      Result := FAnswers[Line]
    else
    begin
      Result.ExitCode := 128;
      Result.Output := '';
      Result.Error := 'fatal: unscripted: ' + Line;
    end;
  finally
    FLock.Leave();
  end;
end;

function TScriptedRunner.Calls(): Int;
begin
  FLock.Enter();
  try
    Result := FCalls;
  finally
    FLock.Leave();
  end;
end;

end.
