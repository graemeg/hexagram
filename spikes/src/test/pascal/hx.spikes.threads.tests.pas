{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Spike: can the indexer use worker threads?  (docs/plan.adoc, "Threading";
  docs/spikes.adoc.)  Workers share immutable data by reference and report
  to the UI thread with InvokeLater, so three things must hold: TThread
  starts and joins; reference counts stay exact when many threads copy and
  drop references to the same string, array and object; InvokeLater is safe
  from any thread. }

unit hx.spikes.threads.tests;

interface

uses
  SysUtils, Classes, blaise.testing, bui.platform, bui.platform.headless;

type
  TThreadSpikeTests = class(TTestCase)
  published
    procedure TestThreadsStartAndJoin;
    procedure TestSharedObjectReferenceCounting;
    procedure TestSharedStringReferenceCounting;
    procedure TestSharedArrayReferenceCounting;
    procedure TestInvokeLaterFromWorkerThreads;
  end;

implementation

const
  Workers = 8;
  Rounds = 200000;

var
  Destroyed: Int;

type
  TTracked = class
  public
    Value: Int;
    destructor Destroy; override;
  end;

  TIntArray = array of Int;

  TSumThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Upto: Int64;
    Sum: Int64;
    constructor Create(AUpto: Int64);
  end;

  { Copies and drops references to shared data many times. }
  TSharerThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Obj: TTracked;
    Str: string;
    Arr: TIntArray;
    Seen: Int64;
    constructor Create(AObj: TTracked; const AStr: string; const AArr: TIntArray);
  end;

  TPosterThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Platform: IPlatform;
    Counter: ^Int;
    constructor Create(APlatform: IPlatform; ACounter: Pointer);
  end;

destructor TTracked.Destroy;
begin
  Destroyed := Destroyed + 1;
  inherited Destroy();
end;

constructor TSumThread.Create(AUpto: Int64);
begin
  Upto := AUpto;
  inherited Create(False);
end;

procedure TSumThread.Execute;
var
  I: Int64;
begin
  Sum := 0;
  for I := 1 to Upto do
    Sum := Sum + I;
end;

constructor TSharerThread.Create(AObj: TTracked; const AStr: string; const AArr: TIntArray);
begin
  Obj := AObj;
  Str := AStr;
  Arr := AArr;
  inherited Create(False);
end;

procedure TSharerThread.Execute;
var
  I: Int;
  O: TTracked;
  S: string;
  A: TIntArray;
begin
  Seen := 0;
  for I := 1 to Rounds do
  begin
    O := Obj;
    S := Str;
    A := Arr;
    Seen := Seen + O.Value + Length(S) + A[0];
    O := nil;
    S := '';
    A := nil;
  end;
  { Drop the thread's own references too. }
  Obj := nil;
  Str := '';
  Arr := nil;
end;

constructor TPosterThread.Create(APlatform: IPlatform; ACounter: Pointer);
begin
  Platform := APlatform;
  Counter := ACounter;
  inherited Create(False);
end;

procedure TPosterThread.Execute;
var
  I: Int;
  C: ^Int;
begin
  C := Counter;
  for I := 1 to 1000 do
    Platform.InvokeLater(procedure() begin C^ := C^ + 1; end);
end;

procedure TThreadSpikeTests.TestThreadsStartAndJoin;
var
  T: array[0..Workers - 1] of TSumThread;
  I: Int;
begin
  for I := 0 to Workers - 1 do
    T[I] := TSumThread.Create(1000000 + I);
  for I := 0 to Workers - 1 do
  begin
    T[I].WaitFor();
    AssertEquals(Int64(1000000 + I) * (1000001 + I) div 2, T[I].Sum);
  end;
end;

procedure TThreadSpikeTests.TestSharedObjectReferenceCounting;
var
  T: array[0..Workers - 1] of TSharerThread;
  Shared: TTracked;
  Arr: TIntArray;
  I: Int;
begin
  Destroyed := 0;
  Shared := TTracked.Create();
  Shared.Value := 1;
  SetLength(Arr, 1);
  Arr[0] := 1;
  for I := 0 to Workers - 1 do
    T[I] := TSharerThread.Create(Shared, 'x', Arr);
  for I := 0 to Workers - 1 do
  begin
    T[I].WaitFor();
    AssertEquals(Int64(Rounds) * 3, T[I].Seen);
  end;
  AssertEquals('still alive while referenced', 0, Destroyed);
  Shared := nil;
  AssertEquals('freed exactly once', 1, Destroyed);
end;

procedure TThreadSpikeTests.TestSharedStringReferenceCounting;
var
  T: array[0..Workers - 1] of TSharerThread;
  Holder: TTracked;
  S: string;
  Arr: TIntArray;
  I: Int;
begin
  Holder := TTracked.Create();
  { Built at run time so that it is a counted heap string, not a literal. }
  S := '';
  for I := 1 to 64 do
    S := S + 'a';
  S := S + IntToStr(Workers);
  SetLength(Arr, 1);
  for I := 0 to Workers - 1 do
    T[I] := TSharerThread.Create(Holder, S, Arr);
  for I := 0 to Workers - 1 do
    T[I].WaitFor();
  { A lost increment frees the buffer early; reading and growing it then
    fails or corrupts memory. }
  AssertEquals(65, Length(S));
  S := S + 'b';
  AssertEquals(66, Length(S));
end;

procedure TThreadSpikeTests.TestSharedArrayReferenceCounting;
var
  T: array[0..Workers - 1] of TSharerThread;
  Holder: TTracked;
  Arr: TIntArray;
  I: Int;
begin
  Holder := TTracked.Create();
  SetLength(Arr, 1000);
  for I := 0 to Length(Arr) - 1 do
    Arr[I] := I;
  for I := 0 to Workers - 1 do
    T[I] := TSharerThread.Create(Holder, 'x', Arr);
  for I := 0 to Workers - 1 do
    T[I].WaitFor();
  AssertEquals(999, Arr[999]);
  SetLength(Arr, 2000);
  AssertEquals(2000, Length(Arr));
end;

procedure TThreadSpikeTests.TestInvokeLaterFromWorkerThreads;
var
  P: THeadlessPlatform;
  T: array[0..Workers - 1] of TPosterThread;
  Count: Int;
  I: Int;
begin
  P := THeadlessPlatform.Create();
  Count := 0;
  for I := 0 to Workers - 1 do
    T[I] := TPosterThread.Create(P, @Count);
  for I := 0 to Workers - 1 do
    T[I].WaitFor();
  AssertEquals('nothing runs off the UI thread', 0, Count);
  P.ProcessPending();
  AssertEquals(Workers * 1000, Count);
end;

initialization
  RegisterTest(TThreadSpikeTests);

end.
