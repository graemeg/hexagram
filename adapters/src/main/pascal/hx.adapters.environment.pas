{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The environment the IDE gives the tools it runs.  Started from a
  terminal, that is the IDE's own.  Started from the Dock or Finder (an
  .app bundle), macOS gives a program only a minimal environment: a PATH
  of /usr/bin:/bin:/usr/sbin:/sbin and none of the variables a shell
  profile sets, so pasbuild, blaise and PASBUILD_COMPILER are not found.
  As IntelliJ and VS Code do, the IDE then asks the user's login shell for
  its environment once at start-up (LoadShellEnvironment) and keeps it as
  an overlay (UseEnvironment): EnvVar reads a variable through it, and the
  process adapters give every child the start-up environment with the
  overlay applied (ApplyEnvironment).

  The overlay is used in place of changing the process's own environment:
  Blaise has no setenv, and setenv is not safe while other threads read
  the environment.  It is set once, before any background work starts,
  and only read after that. }

unit hx.adapters.environment;

interface

uses
  SysUtils, Generics.Collections, IO.Process;

const
  { The markers around the environment the shell prints, so that what its
    profile prints (a greeting, warnings) is told apart from it. }
  ShellEnvironmentBegin = '_HX_ENV_BEGIN_';
  ShellEnvironmentEnd = '_HX_ENV_END_';

{ The variables between the markers in AOutput, the NUL-separated
  NAME=VALUE entries 'env -0' prints; empty when either marker is
  missing.  The shell's own bookkeeping (PWD, OLDPWD, SHLVL, _) is left
  out. }
function ParseShellEnvironment(const AOutput: string): TDictionary<string, string>;
{ The environment AShell (a login, interactive shell, as a terminal
  starts) sets up, read within ATimeoutMs.  Empty, with AProblem saying
  why, when the shell cannot be started, does not finish in time (it is
  killed), or prints no environment. }
function LoadShellEnvironment(const AShell: string; ATimeoutMs: Int32;
  out AProblem: string): TDictionary<string, string>;
{ Use AVars over the process's environment (nil: none). }
procedure UseEnvironment(AVars: TDictionary<string, string>);
{ Variable AName: the overlay's when it has one, else the process's. }
function EnvVar(const AName: string): string;
{ Give AProcess, not yet started, the overlay's variables over the
  start-up environment; it inherits the process's as it is when there is
  no overlay. }
procedure ApplyEnvironment(AProcess: TSubprocess);
{ AExecutable runs from inside a macOS application bundle. }
function StartedFromAppBundle(const AExecutable: string): Boolean;

implementation

uses
  async.fibers;

var
  GOverlay: TDictionary<string, string>;

function IsShellBookkeeping(const AName: string): Boolean;
begin
  Result := (AName = 'PWD') or (AName = 'OLDPWD') or (AName = 'SHLVL') or (AName = '_');
end;

function ParseShellEnvironment(const AOutput: string): TDictionary<string, string>;
var
  B, E, I, Start, Eq: Int;
  Body, Entry, Name: string;
begin
  Result := TDictionary<string, string>.Create();
  B := Pos(ShellEnvironmentBegin, AOutput);
  if B < 0 then
    Exit;
  Body := Copy(AOutput, B + Length(ShellEnvironmentBegin), Length(AOutput));
  E := Pos(ShellEnvironmentEnd, Body);
  if E < 0 then
    Exit;
  Body := Copy(Body, 0, E);
  Start := 0;
  for I := 0 to Length(Body) - 1 do
    if Body[I] = 0 then
    begin
      Entry := Copy(Body, Start, I - Start);
      Start := I + 1;
      Eq := Pos('=', Entry);
      if Eq <= 0 then
        Continue;
      Name := Copy(Entry, 0, Eq);
      if not IsShellBookkeeping(Name) then
        Result[Name] := Copy(Entry, Eq + 1, Length(Entry));
    end;
end;

function LoadShellEnvironment(const AShell: string; ATimeoutMs: Int32;
  out AProblem: string): TDictionary<string, string>;
var
  P: TSubprocess;
  O, E, All: string;
  Deadline, Left: Int64;
  TimedOut: Boolean;
begin
  AProblem := '';
  P := TSubprocess.Create(AShell);
  P.Args.Add('-l');
  P.Args.Add('-i');
  P.Args.Add('-c');
  P.Args.Add('printf ''%s'' ' + ShellEnvironmentBegin + '; /usr/bin/env -0; printf ''%s'' ' + ShellEnvironmentEnd);
  try
    P.Start();
  except
    on X: EProcessStartError do
    begin
      AProblem := 'cannot start the login shell ' + AShell + ': ' + X.Message;
      Exit(TDictionary<string, string>.Create());
    end;
  end;
  P.CloseInput();
  All := '';
  TimedOut := False;
  Deadline := MonotonicNowNs() + Int64(ATimeoutMs) * 1000000;
  while True do
  begin
    Left := (Deadline - MonotonicNowNs()) div 1000000;
    if Left <= 0 then
    begin
      TimedOut := True;
      Break;
    end;
    if not P.Read(Int32(Left), O, E) then
      Break;
    All := All + O;
  end;
  if TimedOut then
  begin
    P.Kill();
    P.WaitForExit();
    AProblem := 'the login shell ' + AShell + ' did not finish within ' + IntToStr(ATimeoutMs) + ' ms';
    Exit(TDictionary<string, string>.Create());
  end;
  P.WaitForExit();
  Result := ParseShellEnvironment(All);
  if Result.Count = 0 then
    AProblem := 'the login shell ' + AShell + ' printed no environment';
end;

procedure UseEnvironment(AVars: TDictionary<string, string>);
begin
  GOverlay := AVars;
end;

function EnvVar(const AName: string): string;
begin
  if (GOverlay <> nil) and GOverlay.TryGetValue(AName, Result) then
    Exit;
  Result := GetEnvironmentVariable(AName);
end;

procedure ApplyEnvironment(AProcess: TSubprocess);
var
  K: string;
begin
  if (GOverlay = nil) or (GOverlay.Count = 0) then
    Exit;
  for K in GOverlay.Keys() do
    AProcess.Environment[K] := GOverlay[K];
end;

function StartedFromAppBundle(const AExecutable: string): Boolean;
begin
  Result := Pos('.app/Contents/MacOS/', AExecutable) >= 0;
end;

end.
