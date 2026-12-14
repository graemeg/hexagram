{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.debugsession.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  json.types, json.parser,
  hx.core.process, hx.core.breakpoints, hx.core.debugsession;

type
  TRecordingView = class(IDebugView)
  public
    Changes: Int;
    Out_: string;
    Evaluations: string;
    procedure StateChanged();
    procedure Output(const AText: string; AError: Boolean);
    procedure Evaluated(const AExpression, AResult: string; AOk: Boolean);
  end;

  TDebugSessionTests = class(TTestCase)
  private
    FSent: TList<string>;
    FAnswered: TList<Int>;
    FView: TRecordingView;
    FBreakpoints: TBreakpoints;
    FSession: TDebugSession;
    procedure NewSession(AStopOnEntry: Boolean);
    function Sent(AIndex: Int): TJSONObject;
    function LastSent(): TJSONObject;
    function Command(AIndex: Int): string;
    function Pending(const ACommand: string): Int;
    procedure Reply(const ACommand: string; const ABody: string);
    procedure ReplyFail(const ACommand, AMessage: string);
    procedure Event(const AName, ABody: string);
    procedure StartAndStop();
  published
    procedure TestHandshake;
    procedure TestLaunchFailure;
    procedure TestStopFetchesStackAndVariables;
    procedure TestVariableKinds;
    procedure TestStepping;
    procedure TestSelectFrame;
    procedure TestEvaluate;
    procedure TestEvaluateFor;
    procedure TestOutputAndExit;
    procedure TestBreakpointsWhileRunning;
    procedure TestStop;
    procedure TestConditionsGoOnTheWire;
    procedure TestExceptionFilters;
    procedure TestExceptionStopSelectsTheRaisingFrame;
    procedure TestWatches;
    procedure TestRunToCursor;
    procedure TestRunToCursorOnABreakpoint;
    procedure TestPause;
  end;

implementation

procedure TRecordingView.StateChanged();
begin
  Changes := Changes + 1;
end;

procedure TRecordingView.Output(const AText: string; AError: Boolean);
begin
  if AError then
    Out_ := Out_ + '!' + AText
  else
    Out_ := Out_ + AText;
end;

procedure TRecordingView.Evaluated(const AExpression, AResult: string; AOk: Boolean);
begin
  if AOk then
    Evaluations := Evaluations + AExpression + '=' + AResult + ';'
  else
    Evaluations := Evaluations + AExpression + '!' + AResult + ';';
end;

procedure TDebugSessionTests.NewSession(AStopOnEntry: Boolean);
var
  L: TDebugLaunch;
  Sent: TList<string>;
begin
  FSent := TList<string>.Create();
  FAnswered := TList<Int>.Create();
  Sent := FSent;
  FView := TRecordingView.Create();
  FBreakpoints := TBreakpoints.Create();
  FBreakpoints.Toggle('/w/app/src/main/pascal/App.pas', 11);
  L.Program_ := '/w/app/target/app';
  L.Args := Args(['x']);
  L.WorkingDirectory := '/w/app';
  L.StopOnEntry := AStopOnEntry;
  FSession := TDebugSession.Create(
    procedure (const ABody: string)
    begin
      Sent.Add(ABody);
    end, FView, FBreakpoints, L);
end;

function TDebugSessionTests.Sent(AIndex: Int): TJSONObject;
begin
  Result := TJSONObject(TJSONParser.Create(FSent[AIndex]).Parse());
end;

function TDebugSessionTests.LastSent(): TJSONObject;
begin
  Result := Sent(FSent.Count - 1);
end;

function TDebugSessionTests.Command(AIndex: Int): string;
begin
  Result := Sent(AIndex).Find('command').AsString;
end;

{ The earliest unanswered request for ACommand. }
function TDebugSessionTests.Pending(const ACommand: string): Int;
var
  I, Seq: Int;
begin
  for I := 0 to FSent.Count - 1 do
    if Command(I) = ACommand then
    begin
      Seq := Int(Sent(I).Find('seq').AsInt64);
      if FAnswered.IndexOf(Seq) < 0 then
      begin
        FAnswered.Add(Seq);
        Exit(Seq);
      end;
    end;
  Result := -1;
  AssertTrue('a ' + ACommand + ' request is waiting', False);
end;

procedure TDebugSessionTests.Reply(const ACommand: string; const ABody: string);
begin
  FSession.Receive('{"type": "response", "seq": 900, "request_seq": ' + IntToStr(Pending(ACommand)) +
    ', "success": true, "command": "' + ACommand + '", "body": ' + ABody + '}');
end;

procedure TDebugSessionTests.ReplyFail(const ACommand, AMessage: string);
begin
  FSession.Receive('{"type": "response", "seq": 901, "request_seq": ' + IntToStr(Pending(ACommand)) +
    ', "success": false, "command": "' + ACommand + '", "message": "' + AMessage + '"}');
end;

procedure TDebugSessionTests.Event(const AName, ABody: string);
begin
  FSession.Receive('{"type": "event", "seq": 902, "event": "' + AName + '", "body": ' + ABody + '}');
end;

{ Launch and stop at a breakpoint with two frames. }
procedure TDebugSessionTests.StartAndStop();
begin
  NewSession(False);
  FSession.Start();
  Reply('initialize', '{}');
  Reply('launch', '{}');
  Event('initialized', '{}');
  Reply('setBreakpoints', '{"breakpoints": [{"verified": true, "line": 12}]}');
  Reply('configurationDone', '{}');
  Event('stopped', '{"reason": "breakpoint", "threadId": 1}');
  Reply('stackTrace', '{"stackFrames": [' +
    '{"id": 0, "name": "Work", "line": 12, "source": {"name": "App.pas", "path": "/w/app/src/main/pascal/App.pas"}},' +
    '{"id": 1, "name": "main", "line": 30, "source": {"name": "App.pas", "path": "App.pas"}}]}');
  Reply('scopes', '{"scopes": [{"name": "Locals", "variablesReference": 1}, {"name": "Globals", "variablesReference": 1000000}]}');
end;

procedure TDebugSessionTests.TestHandshake;
var
  M, A, Bp: TJSONObject;
begin
  NewSession(False);
  AssertTrue(FSession.State = dbsNone);
  FSession.Start();
  AssertEquals('initialize', Command(0));
  AssertTrue(FSession.State = dbsStarting);
  Reply('initialize', '{"supportsConfigurationDoneRequest": true}');
  M := LastSent();
  AssertEquals('launch', M.Find('command').AsString);
  A := TJSONObject(M.Find('arguments'));
  AssertEquals('/w/app/target/app', A.Find('program').AsString);
  AssertEquals('/w/app', A.Find('cwd').AsString);
  AssertEquals('x', TJSONArray(A.Find('args'))[0].AsString);
  Reply('launch', '{}');
  Event('initialized', '{}');
  M := Sent(2);
  AssertEquals('setBreakpoints', M.Find('command').AsString);
  A := TJSONObject(M.Find('arguments'));
  AssertEquals('/w/app/src/main/pascal/App.pas', TJSONObject(A.Find('source')).Find('path').AsString);
  Bp := TJSONObject(TJSONArray(A.Find('breakpoints'))[0]);
  AssertEquals('1-based on the wire', 12, Int(Bp.Find('line').AsInt64));
  AssertEquals('setExceptionBreakpoints', Command(3));
  AssertEquals('configurationDone', Command(4));
  AssertTrue(FSession.State = dbsRunning);
end;

procedure TDebugSessionTests.TestLaunchFailure;
begin
  NewSession(False);
  FSession.Start();
  Reply('initialize', '{}');
  ReplyFail('launch', 'cannot load /w/app/target/app');
  AssertTrue(FSession.State = dbsEnded);
  AssertTrue(FView.Out_, Pos('cannot load', FView.Out_) >= 0);
end;

procedure TDebugSessionTests.TestStopFetchesStackAndVariables;
begin
  StartAndStop();
  AssertTrue(FSession.State = dbsPaused);
  AssertEquals('breakpoint', FSession.StopReason);
  AssertEquals(2, FSession.Frames.Count);
  AssertEquals('Work', FSession.Frames[0].Name);
  AssertEquals('0-based for the editor', 11, FSession.Frames[0].Line);
  AssertEquals('/w/app/src/main/pascal/App.pas', FSession.Frames[0].Path);
  AssertEquals(0, FSession.SelectedFrame);
  { Both scopes are asked for. }
  Reply('variables', '{"variables": [{"name": "N", "value": "3", "type": "Int64", "variablesReference": 0}]}');
  AssertEquals(1, FSession.Variables.Count);
  AssertEquals('N', FSession.Variables[0].Name);
  AssertEquals('3', FSession.Variables[0].Value);
  AssertEquals('Locals', FSession.Variables[0].Scope);
  AssertTrue('an adapter without hints: a local', FSession.Variables[0].Kind = dvkLocal);
  AssertTrue('the view hears of it', FView.Changes > 0);
end;

{ A variable's kind comes from its scope's presentation hint (a routine's
  Arguments, its Locals), or the scope's name for globals; not from the
  order the answers arrive in. }
procedure TDebugSessionTests.TestVariableKinds;
begin
  NewSession(False);
  FSession.Start();
  Reply('initialize', '{}');
  Reply('launch', '{}');
  Event('initialized', '{}');
  Reply('setBreakpoints', '{"breakpoints": [{"verified": true, "line": 12}]}');
  Reply('configurationDone', '{}');
  Event('stopped', '{"reason": "breakpoint", "threadId": 1}');
  Reply('stackTrace', '{"stackFrames": [{"id": 0, "name": "Log", "line": 12, "source": {"path": "/w/A.pas"}}]}');
  Reply('scopes', '{"scopes": [' +
    '{"name": "Arguments", "presentationHint": "arguments", "variablesReference": 2000000},' +
    '{"name": "Locals", "presentationHint": "locals", "variablesReference": 1},' +
    '{"name": "Globals", "variablesReference": 1000000}]}');
  Reply('variables', '{"variables": [{"name": "P", "value": "1", "variablesReference": 0}]}');
  Reply('variables', '{"variables": [{"name": "LS", "value": "2", "variablesReference": 0}]}');
  Reply('variables', '{"variables": [{"name": "S", "value": "3", "variablesReference": 0}]}');
  AssertEquals(3, FSession.Variables.Count);
  AssertTrue('a parameter', FSession.Variables[0].Kind = dvkParameter);
  AssertTrue('a local', FSession.Variables[1].Kind = dvkLocal);
  AssertTrue('a global', FSession.Variables[2].Kind = dvkGlobal);
end;

procedure TDebugSessionTests.TestStepping;
begin
  StartAndStop();
  FSession.StepOver();
  AssertEquals('next', LastSent().Find('command').AsString);
  AssertTrue(FSession.State = dbsRunning);
  AssertEquals('frames cleared while running', 0, FSession.Frames.Count);
  Event('stopped', '{"reason": "step", "threadId": 1}');
  AssertEquals('stackTrace', LastSent().Find('command').AsString);
  FSession.StepIn();
  AssertEquals('stepIn', LastSent().Find('command').AsString);
  Event('stopped', '{"reason": "step", "threadId": 1}');
  FSession.StepOut();
  AssertEquals('stepOut', LastSent().Find('command').AsString);
  Event('stopped', '{"reason": "step", "threadId": 1}');
  FSession.Resume();
  AssertEquals('continue', LastSent().Find('command').AsString);
end;

procedure TDebugSessionTests.TestSelectFrame;
var
  M: TJSONObject;
begin
  StartAndStop();
  FSession.SelectFrame(1);
  AssertEquals(1, FSession.SelectedFrame);
  M := LastSent();
  AssertEquals('scopes', M.Find('command').AsString);
  AssertEquals(1, Int(TJSONObject(M.Find('arguments')).Find('frameId').AsInt64));
end;

procedure TDebugSessionTests.TestEvaluate;
begin
  StartAndStop();
  FSession.Evaluate('N + 1');
  AssertEquals('evaluate', LastSent().Find('command').AsString);
  Reply('evaluate', '{"result": "4", "type": "Int64", "variablesReference": 0}');
  FSession.Evaluate('Nope');
  ReplyFail('evaluate', 'cannot evaluate Nope');
  AssertEquals('N + 1=4;Nope!cannot evaluate Nope;', FView.Evaluations);
end;

{ An evaluation whose answer goes to its caller (a hover), not the
  console. }
procedure TDebugSessionTests.TestEvaluateFor;
var
  Got: string;
  M: TJSONObject;
  Before: Int;
begin
  StartAndStop();
  Got := '';
  Before := FSession.StopId;
  FSession.EvaluateFor('P.X', 'hover', procedure (const AResult: string; AOk: Boolean)
    begin
      if AOk then
        Got := Got + AResult + ';'
      else
        Got := Got + '!' + AResult + ';';
    end);
  M := LastSent();
  AssertEquals('evaluate', M.Find('command').AsString);
  AssertEquals('hover', TJSONObject(M.Find('arguments')).Find('context').AsString);
  AssertEquals('P.X', TJSONObject(M.Find('arguments')).Find('expression').AsString);
  Reply('evaluate', '{"result": "7", "type": "Int64", "variablesReference": 0}');
  AssertEquals('7;', Got);
  AssertEquals('not the console''s', '', FView.Evaluations);
  FSession.EvaluateFor('Nope', 'hover', procedure (const AResult: string; AOk: Boolean)
    begin
      if not AOk then
        Got := Got + '!' + AResult + ';';
    end);
  ReplyFail('evaluate', 'cannot evaluate Nope');
  AssertEquals('7;!cannot evaluate Nope;', Got);
  FSession.SelectFrame(1);
  AssertTrue('another frame: other values', FSession.StopId <> Before);
  FSession.Resume();
  Got := '';
  FSession.EvaluateFor('P.X', 'hover', procedure (const AResult: string; AOk: Boolean)
    begin
      Got := AResult;
    end);
  AssertEquals('not while running', 'the program is not paused', Got);
end;

procedure TDebugSessionTests.TestOutputAndExit;
begin
  StartAndStop();
  Event('output', '{"category": "stdout", "output": "hello\n"}');
  Event('output', '{"category": "stderr", "output": "oops\n"}');
  AssertEquals('hello' + #10 + '!oops' + #10, FView.Out_);
  FSession.Resume();
  Event('exited', '{"exitCode": 3}');
  Event('terminated', '{}');
  AssertTrue(FSession.State = dbsEnded);
  AssertEquals(3, FSession.ExitCode);
end;

procedure TDebugSessionTests.TestBreakpointsWhileRunning;
var
  M: TJSONObject;
begin
  StartAndStop();
  FBreakpoints.Toggle('/w/app/src/main/pascal/App.pas', 20);
  FSession.BreakpointsChanged('/w/app/src/main/pascal/App.pas');
  M := LastSent();
  AssertEquals('setBreakpoints', M.Find('command').AsString);
  AssertEquals(2, TJSONArray(TJSONObject(M.Find('arguments')).Find('breakpoints')).Count);
end;

procedure TDebugSessionTests.TestStop;
var
  M: TJSONObject;
begin
  StartAndStop();
  FSession.Stop();
  M := LastSent();
  AssertEquals('disconnect', M.Find('command').AsString);
  AssertTrue(TJSONObject(M.Find('arguments')).Find('terminateDebuggee').AsBoolean);
  AssertTrue(FSession.State = dbsEnded);
end;

function BreakpointLines(M: TJSONObject): string;
var
  L: TJSONArray;
  I: Int;
begin
  Result := '';
  L := TJSONArray(TJSONObject(M.Find('arguments')).Find('breakpoints'));
  for I := 0 to L.Count - 1 do
    Result := Result + IntToStr(TJSONObject(L[I]).Find('line').AsInt64) + ';';
end;

procedure TDebugSessionTests.TestConditionsGoOnTheWire;
var
  Bp: TJSONObject;
begin
  NewSession(False);
  FBreakpoints.SetCondition('/w/app/src/main/pascal/App.pas', 11, 'N = 3');
  FSession.Start();
  Reply('initialize', '{}');
  Reply('launch', '{}');
  Event('initialized', '{}');
  Bp := TJSONObject(TJSONArray(TJSONObject(Sent(2).Find('arguments')).Find('breakpoints'))[0]);
  AssertEquals('N = 3', Bp.Find('condition').AsString);
end;

procedure TDebugSessionTests.TestExceptionFilters;
var
  F: TJSONArray;
begin
  NewSession(False);
  FSession.Start();
  Reply('initialize', '{}');
  Reply('launch', '{}');
  Event('initialized', '{}');
  F := TJSONArray(TJSONObject(Sent(3).Find('arguments')).Find('filters'));
  AssertEquals('stops on raised exceptions by default', 1, F.Count);
  AssertEquals('raised', F[0].AsString);
  FSession.CatchExceptions := False;
  AssertEquals('setExceptionBreakpoints', LastSent().Find('command').AsString);
  F := TJSONArray(TJSONObject(LastSent().Find('arguments')).Find('filters'));
  AssertEquals('a live session hears of the change', 0, F.Count);
end;

{ A stop in the runtime's raise hook (Blaise's _Raise, which has no
  source) selects the first frame with source: the raise statement. }
procedure TDebugSessionTests.TestExceptionStopSelectsTheRaisingFrame;
var
  A: TJSONObject;
begin
  NewSession(False);
  FSession.Start();
  Reply('initialize', '{}');
  Reply('launch', '{}');
  Event('initialized', '{}');
  Reply('setBreakpoints', '{"breakpoints": []}');
  Event('stopped', '{"reason": "exception", "text": "Exception: too big", "threadId": 1}');
  Reply('stackTrace', '{"stackFrames": [{"id": 0, "name": "<unknown>", "line": 0},' +
    '{"id": 1, "name": "Check", "line": 9, "source": {"path": "/w/R.pas"}},' +
    '{"id": 2, "name": "main", "line": 19, "source": {"path": "/w/R.pas"}}]}');
  AssertEquals('the raising routine', 1, FSession.SelectedFrame);
  A := TJSONObject(LastSent().Find('arguments'));
  AssertEquals('scopes', LastSent().Find('command').AsString);
  AssertEquals('its variables', 1, Int(A.Find('frameId').AsInt64));
end;

procedure TDebugSessionTests.TestWatches;
var
  Before: Int;
begin
  NewSession(False);
  FSession.AddWatch('N');
  FSession.AddWatch('Bad');
  FSession.Start();
  Reply('initialize', '{}');
  Reply('launch', '{}');
  Event('initialized', '{}');
  Reply('setBreakpoints', '{"breakpoints": []}');
  Event('stopped', '{"reason": "breakpoint", "threadId": 1}');
  Reply('stackTrace', '{"stackFrames": [{"id": 0, "name": "Work", "line": 12, "source": {"path": "App.pas"}},' +
    '{"id": 1, "name": "main", "line": 30, "source": {"path": "App.pas"}}]}');
  Reply('evaluate', '{"result": "3", "type": "Int32"}');
  ReplyFail('evaluate', 'cannot evaluate Bad');
  AssertEquals(2, FSession.WatchCount());
  AssertEquals('3', FSession.Watch(0).Value);
  AssertTrue(FSession.Watch(0).Ok);
  AssertFalse(FSession.Watch(1).Ok);
  AssertEquals('cannot evaluate Bad', FSession.Watch(1).Value);
  AssertEquals('watches are not console evaluations', '', FView.Evaluations);
  { Another frame: the watches are evaluated there. }
  FSession.SelectFrame(1);
  Reply('evaluate', '{"result": "4"}');
  AssertEquals('4', FSession.Watch(0).Value);
  FSession.RemoveWatch(1);
  AssertEquals(1, FSession.WatchCount());
  { Running: no values. }
  FSession.Resume();
  AssertEquals('', FSession.Watch(0).Value);
  Before := FSent.Count;
  FSession.AddWatch('M');
  AssertEquals('not evaluated while running', Before, FSent.Count);
end;

procedure TDebugSessionTests.TestRunToCursor;
var
  N: Int;
begin
  StartAndStop();
  N := FSent.Count;
  FSession.RunToCursor('/w/app/src/main/pascal/App.pas', 20);
  AssertEquals('setBreakpoints', Command(N));
  AssertEquals('a temporary breakpoint beside the real one', '12;21;', BreakpointLines(Sent(N)));
  AssertEquals('continue', Command(N + 1));
  Reply('setBreakpoints', '{"breakpoints": []}');
  Reply('continue', '{}');
  Event('stopped', '{"reason": "breakpoint", "threadId": 1}');
  AssertEquals('setBreakpoints', LastSent().Find('command').AsString);
  AssertEquals('gone once stopped', '12;', BreakpointLines(LastSent()));
  AssertFalse(FBreakpoints.Has('/w/app/src/main/pascal/App.pas', 20));
end;

procedure TDebugSessionTests.TestRunToCursorOnABreakpoint;
var
  N: Int;
begin
  StartAndStop();
  N := FSent.Count;
  FSession.RunToCursor('/w/app/src/main/pascal/App.pas', 11);
  AssertEquals('continue', Command(N));
  Event('stopped', '{"reason": "breakpoint", "threadId": 1}');
  AssertEquals('stackTrace', LastSent().Find('command').AsString);
end;

procedure TDebugSessionTests.TestPause;
var
  N: Int;
begin
  StartAndStop();
  N := FSent.Count;
  FSession.Pause();
  AssertEquals('paused already: nothing to send', N, FSent.Count);
  FSession.Resume();
  FSession.Pause();
  AssertEquals('pause', LastSent().Find('command').AsString);
  Event('stopped', '{"reason": "pause", "threadId": 1}');
  AssertTrue(FSession.State = dbsPaused);
  AssertEquals('pause', FSession.StopReason);
end;

initialization
  RegisterTest(TDebugSessionTests);
end.
