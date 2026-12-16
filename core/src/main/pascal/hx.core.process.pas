{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The process ports (docs/plan.adoc, "Hexagonal structure").  The domain
  runs external tools (PasBuild, the compiler, git) to completion through
  IProcessRunner, and talks to long-running ones (the program being run,
  a debug adapter) through IProcessLauncher; adapters implement them,
  tests fake them. }

unit hx.core.process;

interface

uses
  SysUtils;

type
  TArgs = array of string;

  TProcessResult = record
    ExitCode: Int;
    { stdout. }
    Output: string;
    { stderr. }
    Error: string;
  end;

  EProcessError = class(Exception);

  IProcessRunner = interface
    { Runs AExecutable (a path, or a name looked up on PATH) with AArgs to
      completion.  Raises EProcessError when it cannot be started. }
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
    { As Run, with AInput written to its stdin, which is then closed (a
      commit message for git commit -F -).  Meant for small inputs: all
      of it is written before any output is read. }
    function RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
    { As RunInput, with AEnv ('NAME=value' each) added to its environment
      (git's GIT_INDEX_FILE, GIT_TERMINAL_PROMPT). }
    function RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
      const AEnv: TArgs): TProcessResult;
  end;

  TProcessSpec = record
    Executable: string;
    Args: TArgs;
    { '' = the IDE's own. }
    WorkingDirectory: string;
  end;

  { A started process: its stdin, stdout and stderr. }
  IRunningProcess = interface
    { Wait up to ATimeoutMs (-1: no limit) for output and return what is
      there; False once stdout and stderr are both closed. }
    function Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
    { False once the process no longer reads its input. }
    function Write(const AData: string): Boolean;
    procedure CloseInput();
    function Running(): Boolean;
    function WaitForExit(): Int;
    procedure Terminate();
    procedure Kill();
  end;

  IProcessLauncher = interface
    { Raises EProcessError when the process cannot be started. }
    function Launch(const ASpec: TProcessSpec): IRunningProcess;
  end;

function Args(const A: array of string): TArgs;
function JoinArgs(const AArgs: TArgs): string;
{ stdout, then stderr: everything a tool printed, for logs and diagnostics. }
function AllOutput(const R: TProcessResult): string;

implementation

function AllOutput(const R: TProcessResult): string;
begin
  Result := R.Output;
  if (R.Error <> '') and (Result <> '') and (Result[Length(Result) - 1] <> 10) then
    Result := Result + #10;
  Result := Result + R.Error;
end;

function Args(const A: array of string): TArgs;
var
  I: Int;
begin
  SetLength(Result, Length(A));
  for I := 0 to Length(A) - 1 do
    Result[I] := A[I];
end;

function JoinArgs(const AArgs: TArgs): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to Length(AArgs) - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + AArgs[I];
  end;
end;

end.
