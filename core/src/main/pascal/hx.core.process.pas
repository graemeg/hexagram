{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The process port (docs/plan.adoc, "Hexagonal structure").  The domain
  runs external tools (PasBuild, the compiler, git) only through
  IProcessRunner; adapters implement it, tests fake it. }

unit hx.core.process;

interface

uses
  SysUtils;

type
  TArgs = array of string;

  TProcessResult = record
    ExitCode: Int;
    { stdout and stderr together: the stdlib's TProcess merges them
      (docs/upstream-gaps.adoc). }
    Output: string;
  end;

  EProcessError = class(Exception);

  IProcessRunner = interface
    { Runs AExecutable (a path, or a name looked up on PATH) with AArgs to
      completion.  Raises EProcessError when it cannot be started. }
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
  end;

function Args(const A: array of string): TArgs;
function JoinArgs(const AArgs: TArgs): string;

implementation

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
