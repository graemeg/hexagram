{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ One debugging session over the Debug Adapter Protocol (docs/plan.adoc,
  Phase 2): the client side of the conversation with a debug adapter such
  as pdr-dap.  It sends requests through ASink and is given the adapter's
  messages with Receive, both on one thread; the view hears of every
  change.

  Start sends initialize, then launch; on the adapter's "initialized"
  event every file's breakpoints go out, then configurationDone.  On each
  stop the session asks for the stack, then the selected frame's scopes
  and their variables.  Lines are 0-based here (the editor's) and 1-based
  on the wire. }

unit hx.core.debugsession;

interface

uses
  Generics.Collections, json.types, hx.core.process, hx.core.breakpoints;

type
  TDebugState = (dbsNone, dbsStarting, dbsRunning, dbsPaused, dbsEnded);

  TDebugFrame = record
    Name: string;
    { As the adapter reports it (absolute, or as given to the compiler);
      '' without debug information. }
    Path: string;
    Line: Int;
  end;

  { A routine's parameter, one of its other locals, or a global. }
  TDebugVariableKind = (dvkLocal, dvkParameter, dvkGlobal);

  TDebugVariable = record
    Scope: string;
    Kind: TDebugVariableKind;
    Name: string;
    Value: string;
    TypeName: string;
  end;

  TDapSink = reference to procedure(const ABody: string);

  TDebugLaunch = record
    Program_: string;
    Args: TArgs;
    WorkingDirectory: string;
    StopOnEntry: Boolean;
  end;

  IDebugView = interface
    { State, frames or variables changed. }
    procedure StateChanged();
    procedure Output(const AText: string; AError: Boolean);
    procedure Evaluated(const AExpression, AResult: string; AOk: Boolean);
  end;

  { The answer to an EvaluateFor. }
  TEvaluateReply = reference to procedure(const AResult: string; AOk: Boolean);

  TPendingRequest = record
    Command: string;
    { The scope name of a variables request; the expression of an
      evaluate. }
    Tag: string;
    { The watch an evaluate is for; -1 for the console's. }
    Watch: Int;
    { Whom an EvaluateFor answers. }
    Reply: TEvaluateReply;
  end;

  TWatchValue = record
    Expression: string;
    { The value, or why there is none; '' while the program runs. }
    Value: string;
    Ok: Boolean;
  end;

  TDebugSession = class
  private
    FSink: TDapSink;
    FView: IDebugView;
    FBreakpoints: TBreakpoints;
    FLaunch: TDebugLaunch;
    FSeq: Int;
    FPending: TDictionary<Int, TPendingRequest>;
    FState: TDebugState;
    FFrames: TList<TDebugFrame>;
    FVariables: TList<TDebugVariable>;
    FSelected: Int;
    FStopReason, FStopText: string;
    FExitCode: Int;
    FCatchExceptions: Boolean;
    FWatches: TList<TWatchValue>;
    { Each scope's kind of variable, by scope name, from the last scopes
      answer. }
    FScopeKinds: TDictionary<string, TDebugVariableKind>;
    { A Run to Cursor's temporary breakpoint, until the next stop. }
    FRunToPath: string;
    FRunToLine: Int;
    FStopId: Int;
    function Live(): Boolean;
    procedure SetCatchExceptions(AValue: Boolean);
    procedure SendExceptionFilters();
    procedure EvaluateWatches();
    procedure ClearWatchValues();
    procedure WatchArrived(AIndex: Int; const AExpression, AValue: string; AOk: Boolean);
    function Send(const ACommand: string; AArgs: TJSONObject; const ATag: string = ''): Int;
    procedure SendBreakpoints(const APath: string);
    procedure Running(const ACommand: string);
    procedure HandleResponse(AMsg: TJSONObject);
    procedure HandleEvent(AMsg: TJSONObject);
    procedure StackArrived(ABody: TJSONObject);
    procedure ScopesArrived(ABody: TJSONObject);
    procedure VariablesArrived(const AScope: string; ABody: TJSONObject);
    procedure Ended();
  public
    constructor Create(ASink: TDapSink; AView: IDebugView; ABreakpoints: TBreakpoints;
      const ALaunch: TDebugLaunch);
    procedure Start();
    { A message (JSON body) from the adapter. }
    procedure Receive(const ABody: string);
    procedure Resume();
    procedure StepOver();
    procedure StepIn();
    procedure StepOut();
    { End the session and the program. }
    procedure Stop();
    procedure SelectFrame(AIndex: Int);
    procedure Evaluate(const AExpression: string);
    { Evaluate in the selected frame with ADAPContext ('hover', 'watch')
      and give the answer to AReply, not the console. }
    procedure EvaluateFor(const AExpression, AContext: string; AReply: TEvaluateReply);
    { APath's breakpoints changed; a live session tells the adapter. }
    procedure BreakpointsChanged(const APath: string);
    { Interrupt the running program. }
    procedure Pause();
    { Continue to ALine of APath, with a breakpoint there that lasts until
      the next stop. }
    procedure RunToCursor(const APath: string; ALine: Int);
    { Watched expressions, evaluated in the selected frame at each stop. }
    procedure AddWatch(const AExpression: string);
    procedure RemoveWatch(AIndex: Int);
    function WatchCount(): Int;
    function Watch(AIndex: Int): TWatchValue;
    { Requests are awaiting their responses. }
    function Waiting(): Boolean;
    property State: TDebugState read FState;
    property Frames: TList<TDebugFrame> read FFrames;
    property Variables: TList<TDebugVariable> read FVariables;
    property SelectedFrame: Int read FSelected;
    { Changes at each stop and frame selection: values evaluated before
      may differ now. }
    property StopId: Int read FStopId;
    property StopReason: string read FStopReason;
    { An exception's class and message when StopReason is 'exception'. }
    property StopText: string read FStopText;
    property ExitCode: Int read FExitCode;
    { Stop when the program raises an exception (the adapter's "raised"
      filter); on by default. }
    property CatchExceptions: Boolean read FCatchExceptions write SetCatchExceptions;
  end;

implementation

uses
  SysUtils, json.parser;

function Obj(AData: TJSONData): TJSONObject;
begin
  if (AData <> nil) and (AData.JSONType = jtObject) then
    Result := TJSONObject(AData)
  else
    Result := nil;
end;

function Str(AObj: TJSONObject; const AName: string): string;
var
  D: TJSONData;
begin
  Result := '';
  if AObj = nil then
    Exit;
  D := AObj.Find(AName);
  if (D <> nil) and not D.IsNull() then
    Result := D.AsString;
end;

function Num(AObj: TJSONObject; const AName: string; ADefault: Int): Int;
var
  D: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtNumber) then
    Result := Int(D.AsInt64);
end;

function Arr(AObj: TJSONObject; const AName: string): TJSONArray;
var
  D: TJSONData;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtArray) then
    Result := TJSONArray(D);
end;

constructor TDebugSession.Create(ASink: TDapSink; AView: IDebugView; ABreakpoints: TBreakpoints;
  const ALaunch: TDebugLaunch);
begin
  FSink := ASink;
  FView := AView;
  FBreakpoints := ABreakpoints;
  FLaunch := ALaunch;
  FPending := TDictionary<Int, TPendingRequest>.Create();
  FFrames := TList<TDebugFrame>.Create();
  FVariables := TList<TDebugVariable>.Create();
  FWatches := TList<TWatchValue>.Create();
  FScopeKinds := TDictionary<string, TDebugVariableKind>.Create();
  FCatchExceptions := True;
  FRunToLine := -1;
  FState := dbsNone;
end;

function TDebugSession.Send(const ACommand: string; AArgs: TJSONObject; const ATag: string = ''): Int;
var
  M: TJSONObject;
  P: TPendingRequest;
begin
  FSeq := FSeq + 1;
  M := TJSONObject.Create();
  M.Add('seq', Int64(FSeq));
  M.Add('type', 'request');
  M.Add('command', ACommand);
  if AArgs <> nil then
    M.Add('arguments', AArgs);
  P.Command := ACommand;
  P.Tag := ATag;
  P.Watch := -1;
  P.Reply := nil;
  FPending[FSeq] := P;
  FSink(M.AsJSON());
  Result := FSeq;
end;

procedure TDebugSession.Start();
var
  A: TJSONObject;
begin
  FState := dbsStarting;
  A := TJSONObject.Create();
  A.Add('clientID', 'hexagram');
  A.Add('adapterID', 'pdr');
  A.Add('linesStartAt1', True);
  A.Add('columnsStartAt1', True);
  A.Add('pathFormat', 'path');
  Send('initialize', A);
  FView.StateChanged();
end;

procedure TDebugSession.SendBreakpoints(const APath: string);
var
  A, Src, B: TJSONObject;
  List: TJSONArray;
  Lines: TList<Int>;
  I: Int;
begin
  A := TJSONObject.Create();
  Src := TJSONObject.Create();
  Src.Add('path', APath);
  A.Add('source', Src);
  List := TJSONArray.Create();
  Lines := FBreakpoints.Lines(APath);
  if (APath = FRunToPath) and (Lines.IndexOf(FRunToLine) < 0) then
  begin
    I := 0;
    while (I < Lines.Count) and (Lines[I] < FRunToLine) do
      I := I + 1;
    Lines.Insert(I, FRunToLine);
  end;
  for I := 0 to Lines.Count - 1 do
  begin
    B := TJSONObject.Create();
    B.Add('line', Int64(Lines[I] + 1));
    if FBreakpoints.Condition(APath, Lines[I]) <> '' then
      B.Add('condition', FBreakpoints.Condition(APath, Lines[I]));
    List.Add(B);
  end;
  A.Add('breakpoints', List);
  Send('setBreakpoints', A);
end;

procedure TDebugSession.Receive(const ABody: string);
var
  D: TJSONData;
  M: TJSONObject;
begin
  try
    D := TJSONParser.Create(ABody).Parse();
  except
    on E: Exception do
      Exit;
  end;
  M := Obj(D);
  if M = nil then
    Exit;
  if Str(M, 'type') = 'response' then
    HandleResponse(M)
  else if Str(M, 'type') = 'event' then
    HandleEvent(M);
end;

procedure TDebugSession.HandleResponse(AMsg: TJSONObject);
var
  Seq: Int;
  P: TPendingRequest;
  Ok: Boolean;
  D: TJSONData;
  A: TJSONObject;
  L: TJSONArray;
  I: Int;
begin
  Seq := Num(AMsg, 'request_seq', -1);
  if not FPending.TryGetValue(Seq, P) then
    Exit;
  FPending.Remove(Seq);
  D := AMsg.Find('success');
  Ok := (D <> nil) and D.AsBoolean;
  if (P.Command = 'evaluate') and (P.Reply <> nil) then
  begin
    if Ok then
      P.Reply(Str(Obj(AMsg.Find('body')), 'result'), True)
    else
      P.Reply(Str(AMsg, 'message'), False);
    Exit;
  end;
  if (P.Command = 'evaluate') and (P.Watch >= 0) then
  begin
    if Ok then
      WatchArrived(P.Watch, P.Tag, Str(Obj(AMsg.Find('body')), 'result'), True)
    else
      WatchArrived(P.Watch, P.Tag, Str(AMsg, 'message'), False);
    Exit;
  end;
  if P.Command = 'evaluate' then
  begin
    if Ok then
      FView.Evaluated(P.Tag, Str(Obj(AMsg.Find('body')), 'result'), True)
    else
      FView.Evaluated(P.Tag, Str(AMsg, 'message'), False);
    Exit;
  end;
  if not Ok then
  begin
    FView.Output(P.Command + ' failed: ' + Str(AMsg, 'message') + #10, True);
    if (P.Command = 'initialize') or (P.Command = 'launch') then
      Ended();
    Exit;
  end;
  if P.Command = 'initialize' then
  begin
    A := TJSONObject.Create();
    A.Add('program', FLaunch.Program_);
    L := TJSONArray.Create();
    for I := 0 to Length(FLaunch.Args) - 1 do
      L.Add(FLaunch.Args[I]);
    A.Add('args', L);
    if FLaunch.WorkingDirectory <> '' then
      A.Add('cwd', FLaunch.WorkingDirectory);
    A.Add('stopOnEntry', FLaunch.StopOnEntry);
    Send('launch', A);
  end
  else if P.Command = 'stackTrace' then
    StackArrived(Obj(AMsg.Find('body')))
  else if P.Command = 'scopes' then
    ScopesArrived(Obj(AMsg.Find('body')))
  else if P.Command = 'variables' then
    VariablesArrived(P.Tag, Obj(AMsg.Find('body')));
end;

procedure TDebugSession.HandleEvent(AMsg: TJSONObject);
var
  Name: string;
  Body, A: TJSONObject;
  Paths: TList<string>;
  I: Int;
begin
  Name := Str(AMsg, 'event');
  Body := Obj(AMsg.Find('body'));
  if Name = 'initialized' then
  begin
    Paths := FBreakpoints.Paths();
    for I := 0 to Paths.Count - 1 do
      SendBreakpoints(Paths[I]);
    SendExceptionFilters();
    Send('configurationDone', nil);
    FState := dbsRunning;
    FView.StateChanged();
  end
  else if Name = 'stopped' then
  begin
    FState := dbsPaused;
    FStopId := FStopId + 1;
    FStopReason := Str(Body, 'reason');
    FStopText := Str(Body, 'text');
    FSelected := 0;
    A := TJSONObject.Create();
    A.Add('threadId', Int64(Num(Body, 'threadId', 1)));
    Send('stackTrace', A);
    if FRunToPath <> '' then
    begin
      Paths := TList<string>.Create();
      Paths.Add(FRunToPath);
      FRunToPath := '';
      FRunToLine := -1;
      SendBreakpoints(Paths[0]);
    end;
    FView.StateChanged();
  end
  else if Name = 'output' then
    FView.Output(Str(Body, 'output'), Str(Body, 'category') = 'stderr')
  else if Name = 'exited' then
    FExitCode := Num(Body, 'exitCode', 0)
  else if Name = 'terminated' then
    Ended();
end;

procedure TDebugSession.StackArrived(ABody: TJSONObject);
var
  L: TJSONArray;
  I: Int;
  F: TJSONObject;
  Fr: TDebugFrame;
  A: TJSONObject;
begin
  FFrames.Clear();
  L := Arr(ABody, 'stackFrames');
  if L <> nil then
    for I := 0 to L.Count - 1 do
    begin
      F := Obj(L[I]);
      Fr.Name := Str(F, 'name');
      Fr.Path := Str(Obj(F.Find('source')), 'path');
      Fr.Line := Num(F, 'line', 0) - 1;
      FFrames.Add(Fr);
    end;
  { A stop in a routine with no source (the runtime's raise hook) shows
    the first frame that has some: where the program raised. }
  FSelected := 0;
  for I := FFrames.Count - 1 downto 0 do
    if FFrames[I].Path <> '' then
      FSelected := I;
  FVariables.Clear();
  if FFrames.Count > 0 then
  begin
    A := TJSONObject.Create();
    A.Add('frameId', Int64(FSelected));
    Send('scopes', A);
    EvaluateWatches();
  end;
  FView.StateChanged();
end;

procedure TDebugSession.ScopesArrived(ABody: TJSONObject);
var
  L: TJSONArray;
  I: Int;
  S, A: TJSONObject;
begin
  FVariables.Clear();
  FScopeKinds.Clear();
  L := Arr(ABody, 'scopes');
  if L = nil then
    Exit;
  for I := 0 to L.Count - 1 do
  begin
    S := Obj(L[I]);
    if Num(S, 'variablesReference', 0) <= 0 then
      Continue;
    { DAP's hints name arguments and locals; globals have none. }
    if Str(S, 'presentationHint') = 'arguments' then
      FScopeKinds[Str(S, 'name')] := dvkParameter
    else if (Str(S, 'presentationHint') = 'globals') or SameText(Str(S, 'name'), 'Globals') then
      FScopeKinds[Str(S, 'name')] := dvkGlobal
    else
      FScopeKinds[Str(S, 'name')] := dvkLocal;
    A := TJSONObject.Create();
    A.Add('variablesReference', Int64(Num(S, 'variablesReference', 0)));
    Send('variables', A, Str(S, 'name'));
  end;
end;

procedure TDebugSession.VariablesArrived(const AScope: string; ABody: TJSONObject);
var
  L: TJSONArray;
  I: Int;
  V: TJSONObject;
  Var_: TDebugVariable;
begin
  L := Arr(ABody, 'variables');
  if L <> nil then
    for I := 0 to L.Count - 1 do
    begin
      V := Obj(L[I]);
      Var_.Scope := AScope;
      if not FScopeKinds.TryGetValue(AScope, Var_.Kind) then
        Var_.Kind := dvkLocal;
      Var_.Name := Str(V, 'name');
      Var_.Value := Str(V, 'value');
      Var_.TypeName := Str(V, 'type');
      FVariables.Add(Var_);
    end;
  FView.StateChanged();
end;

procedure TDebugSession.Ended();
begin
  FState := dbsEnded;
  FFrames.Clear();
  FVariables.Clear();
  FView.StateChanged();
end;

procedure TDebugSession.Running(const ACommand: string);
var
  A: TJSONObject;
begin
  if FState <> dbsPaused then
    Exit;
  FState := dbsRunning;
  FFrames.Clear();
  FVariables.Clear();
  ClearWatchValues();
  A := TJSONObject.Create();
  A.Add('threadId', Int64(1));
  Send(ACommand, A);
  FView.StateChanged();
end;

procedure TDebugSession.Resume();
begin
  Running('continue');
end;

procedure TDebugSession.StepOver();
begin
  Running('next');
end;

procedure TDebugSession.StepIn();
begin
  Running('stepIn');
end;

procedure TDebugSession.StepOut();
begin
  Running('stepOut');
end;

procedure TDebugSession.Stop();
var
  A: TJSONObject;
begin
  if (FState = dbsNone) or (FState = dbsEnded) then
    Exit;
  A := TJSONObject.Create();
  A.Add('terminateDebuggee', True);
  Send('disconnect', A);
  Ended();
end;

procedure TDebugSession.SelectFrame(AIndex: Int);
var
  A: TJSONObject;
begin
  if (FState <> dbsPaused) or (AIndex < 0) or (AIndex >= FFrames.Count) then
    Exit;
  FSelected := AIndex;
  FStopId := FStopId + 1;
  FVariables.Clear();
  A := TJSONObject.Create();
  A.Add('frameId', Int64(AIndex));
  Send('scopes', A);
  EvaluateWatches();
  FView.StateChanged();
end;

procedure TDebugSession.Evaluate(const AExpression: string);
var
  A: TJSONObject;
begin
  if FState <> dbsPaused then
  begin
    FView.Evaluated(AExpression, 'the program is not paused', False);
    Exit;
  end;
  A := TJSONObject.Create();
  A.Add('expression', AExpression);
  A.Add('frameId', Int64(FSelected));
  A.Add('context', 'watch');
  Send('evaluate', A, AExpression);
end;

procedure TDebugSession.EvaluateFor(const AExpression, AContext: string; AReply: TEvaluateReply);
var
  A: TJSONObject;
  Seq: Int;
  P: TPendingRequest;
begin
  if FState <> dbsPaused then
  begin
    AReply('the program is not paused', False);
    Exit;
  end;
  A := TJSONObject.Create();
  A.Add('expression', AExpression);
  A.Add('frameId', Int64(FSelected));
  A.Add('context', AContext);
  Seq := Send('evaluate', A, AExpression);
  P := FPending[Seq];
  P.Reply := AReply;
  FPending[Seq] := P;
end;

function TDebugSession.Waiting(): Boolean;
begin
  Result := FPending.Count > 0;
end;

procedure TDebugSession.BreakpointsChanged(const APath: string);
begin
  if Live() then
    SendBreakpoints(APath);
end;

function TDebugSession.Live(): Boolean;
begin
  Result := (FState = dbsRunning) or (FState = dbsPaused);
end;

procedure TDebugSession.SendExceptionFilters();
var
  A: TJSONObject;
  F: TJSONArray;
begin
  A := TJSONObject.Create();
  F := TJSONArray.Create();
  if FCatchExceptions then
    F.Add('raised');
  A.Add('filters', F);
  Send('setExceptionBreakpoints', A);
end;

procedure TDebugSession.SetCatchExceptions(AValue: Boolean);
begin
  if FCatchExceptions = AValue then
    Exit;
  FCatchExceptions := AValue;
  if Live() then
    SendExceptionFilters();
end;

procedure TDebugSession.Pause();
var
  A: TJSONObject;
begin
  if FState <> dbsRunning then
    Exit;
  A := TJSONObject.Create();
  A.Add('threadId', Int64(1));
  Send('pause', A);
end;

procedure TDebugSession.RunToCursor(const APath: string; ALine: Int);
begin
  if FState <> dbsPaused then
    Exit;
  if not FBreakpoints.Has(APath, ALine) then
  begin
    FRunToPath := APath;
    FRunToLine := ALine;
    SendBreakpoints(APath);
  end;
  Running('continue');
end;

procedure TDebugSession.AddWatch(const AExpression: string);
var
  W: TWatchValue;
begin
  W.Expression := AExpression;
  W.Value := '';
  W.Ok := False;
  FWatches.Add(W);
  if (FState = dbsPaused) and (FFrames.Count > 0) then
    EvaluateWatches();
  FView.StateChanged();
end;

procedure TDebugSession.RemoveWatch(AIndex: Int);
begin
  if (AIndex < 0) or (AIndex >= FWatches.Count) then
    Exit;
  FWatches.Delete(AIndex);
  FView.StateChanged();
end;

function TDebugSession.WatchCount(): Int;
begin
  Result := FWatches.Count;
end;

function TDebugSession.Watch(AIndex: Int): TWatchValue;
begin
  Result := FWatches[AIndex];
end;

procedure TDebugSession.EvaluateWatches();
var
  I, Seq: Int;
  A: TJSONObject;
  P: TPendingRequest;
begin
  for I := 0 to FWatches.Count - 1 do
  begin
    A := TJSONObject.Create();
    A.Add('expression', FWatches[I].Expression);
    A.Add('frameId', Int64(FSelected));
    A.Add('context', 'watch');
    Seq := Send('evaluate', A, FWatches[I].Expression);
    P := FPending[Seq];
    P.Watch := I;
    FPending[Seq] := P;
  end;
end;

procedure TDebugSession.WatchArrived(AIndex: Int; const AExpression, AValue: string; AOk: Boolean);
var
  W: TWatchValue;
begin
  { The program ran on, or the watch was removed, since the request. }
  if (FState <> dbsPaused) or (AIndex >= FWatches.Count) or (FWatches[AIndex].Expression <> AExpression) then
    Exit;
  W := FWatches[AIndex];
  W.Value := AValue;
  W.Ok := AOk;
  FWatches[AIndex] := W;
  FView.StateChanged();
end;

procedure TDebugSession.ClearWatchValues();
var
  I: Int;
  W: TWatchValue;
begin
  for I := 0 to FWatches.Count - 1 do
  begin
    W := FWatches[I];
    W.Value := '';
    W.Ok := False;
    FWatches[I] := W;
  end;
end;

end.
