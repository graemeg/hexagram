{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ IProcessRunner on the stdlib's TProcess.  TProcess merges stdout and
  stderr and has no working directory, environment or stdin; those gaps
  are tracked in docs/upstream-gaps.adoc and fixed in the stdlib before
  Phase 2 needs them (the DAP client writes to the debugger's stdin). }

unit hx.adapters.process;

interface

uses
  SysUtils, hx.core.process;

type
  TLocalProcessRunner = class(IProcessRunner)
  public
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
  end;

implementation

uses
  Process;

const
  ExecFailedCode = 127;

function TLocalProcessRunner.Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
var
  P: TProcess;
  I: Int;
  Chunk: string;
begin
  P := TProcess.Create(nil);
  P.Executable := AExecutable;
  for I := 0 to Length(AArgs) - 1 do
    P.Parameters.Add(AArgs[I]);
  P.Execute();
  Result.Output := '';
  repeat
    Chunk := P.ReadOutput();
    Result.Output := Result.Output + Chunk;
  until (Chunk = '') and not P.Running;
  P.WaitOnExit();
  Result.ExitCode := P.ExitCode;
  { The RTL's child calls _exit(127) silently when execvp fails, so that is
    the only sign that the program could not be started
    (docs/upstream-gaps.adoc). }
  if (Result.ExitCode = ExecFailedCode) and (Result.Output = '') then
    raise EProcessError.Create('cannot start ' + AExecutable);
end;

end.
