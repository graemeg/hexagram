{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Changes made outside the IDE, delivered on the UI thread.

  A worker thread owns the IFileWatcher (which is used from one thread):
  it applies the Watch and Unwatch requests queued from the UI thread,
  waits for changes, and posts each one through IPlatform.InvokeLater,
  where Changed is emitted.

  Several parties watch through one TDiskWatch (the editors, the index
  refresh): a path is watched while anyone wants it.  A path reported
  deleted loses its watch; it is watched again here, before Changed, so
  a file renamed over it (an atomic save) is still followed. }

unit hx.ui.diskwatch;

interface

uses
  SysUtils, Classes, Generics.Collections,
  bui.core.signals, bui.platform,
  hx.core.files;

type
  TDiskWatch = class;

  TDiskEventProc = reference to procedure(const AEvent: TFileEvent);

  TWatchRequest = record
    Path: string;
    Add: Boolean;
  end;

  TWatchThread = class(TThread)
  private
    FWatcher: IFileWatcher;
    FPlatform: IPlatform;
    FDeliver: TDiskEventProc;
    FLock: TCriticalSection;
    FRequests: TList<TWatchRequest>;
    procedure Post(const AEvent: TFileEvent);
  protected
    procedure Execute; override;
  public
    constructor Create(AWatcher: IFileWatcher; APlatform: IPlatform; ADeliver: TDiskEventProc);
    procedure Request(const APath: string; AAdd: Boolean);
  end;

  TDiskWatch = class
  private
    FThread: TWatchThread;
    { How many parties want each path. }
    FCounts: TDictionary<string, Int>;
    procedure Deliver(const AEvent: TFileEvent);
  public
    { A watched path changed or went away (on the UI thread). }
    Changed: TSignal<TFileEvent>;
    constructor Create(AWatcher: IFileWatcher; APlatform: IPlatform);
    { Wants APath watched; each Watch is matched by an Unwatch. }
    procedure Watch(const APath: string);
    procedure Unwatch(const APath: string);
    { Watches a wanted path again (it was deleted, and is back); no new
      want. }
    procedure Rewatch(const APath: string);
    { End the worker; no events are delivered after. }
    procedure Stop();
  end;

implementation

const
  WaitMs = 100;

constructor TWatchThread.Create(AWatcher: IFileWatcher; APlatform: IPlatform; ADeliver: TDiskEventProc);
begin
  FWatcher := AWatcher;
  FPlatform := APlatform;
  FDeliver := ADeliver;
  FLock := TCriticalSection.Create();
  FRequests := TList<TWatchRequest>.Create();
  inherited Create(False);
end;

procedure TWatchThread.Request(const APath: string; AAdd: Boolean);
var
  R: TWatchRequest;
begin
  R.Path := APath;
  R.Add := AAdd;
  FLock.Enter();
  try
    FRequests.Add(R);
  finally
    FLock.Leave();
  end;
end;

procedure TWatchThread.Post(const AEvent: TFileEvent);
var
  Deliver: TDiskEventProc;
  E: TFileEvent;
begin
  Deliver := FDeliver;
  E := AEvent;
  FPlatform.InvokeLater(procedure () begin Deliver(E); end);
end;

procedure TWatchThread.Execute;
var
  Pending: TList<TWatchRequest>;
  Events: TList<TFileEvent>;
  I: Int;
begin
  while not Terminated do
  begin
    FLock.Enter();
    try
      Pending := TList<TWatchRequest>.Create();
      Pending.AddRange(FRequests);
      FRequests.Clear();
    finally
      FLock.Leave();
    end;
    for I := 0 to Pending.Count - 1 do
      if Pending[I].Add then
        FWatcher.Watch(Pending[I].Path)
      else
        FWatcher.Unwatch(Pending[I].Path);
    Events := FWatcher.Wait(WaitMs);
    if Terminated then
      Break;
    for I := 0 to Events.Count - 1 do
      Post(Events[I]);
  end;
end;

constructor TDiskWatch.Create(AWatcher: IFileWatcher; APlatform: IPlatform);
begin
  Changed := TSignal<TFileEvent>.Create();
  FCounts := TDictionary<string, Int>.Create();
  FThread := TWatchThread.Create(AWatcher, APlatform,
    procedure [Weak Self] (const AEvent: TFileEvent)
    begin
      if (Self <> nil) and (Self.FThread <> nil) then
        Self.Deliver(AEvent);
    end);
end;

procedure TDiskWatch.Deliver(const AEvent: TFileEvent);
begin
  if AEvent.Deleted and FCounts.ContainsKey(AEvent.Path) then
    FThread.Request(AEvent.Path, True);
  Changed.Emit(AEvent);
end;

procedure TDiskWatch.Watch(const APath: string);
var
  N: Int;
begin
  if FThread = nil then
    Exit;
  if not FCounts.TryGetValue(APath, N) then
    N := 0;
  FCounts[APath] := N + 1;
  if N = 0 then
    FThread.Request(APath, True);
end;

procedure TDiskWatch.Rewatch(const APath: string);
begin
  if (FThread <> nil) and FCounts.ContainsKey(APath) then
    FThread.Request(APath, True);
end;

procedure TDiskWatch.Unwatch(const APath: string);
var
  N: Int;
begin
  if (FThread = nil) or not FCounts.TryGetValue(APath, N) then
    Exit;
  if N > 1 then
  begin
    FCounts[APath] := N - 1;
    Exit;
  end;
  FCounts.Remove(APath);
  FThread.Request(APath, False);
end;

procedure TDiskWatch.Stop();
var
  T: TWatchThread;
begin
  T := FThread;
  FThread := nil;
  if T <> nil then
  begin
    T.Terminate();
    T.WaitFor();
  end;
end;

end.
