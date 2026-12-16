{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ In-memory adapters for the project model's tests. }

unit hx.project.fakes;

interface

uses
  hx.core.process;

type
  { Returns a canned result and records the last command line. }
  TFakeProcessRunner = class(IProcessRunner)
  public
    Result: TProcessResult;
    LastExecutable: string;
    LastArgs: string;
    Calls: Int;
    constructor Create(AExitCode: Int; const AOutput: string);
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
    function RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
    function RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
      const AEnv: TArgs): TProcessResult;
  end;

implementation

constructor TFakeProcessRunner.Create(AExitCode: Int; const AOutput: string);
begin
  Result.ExitCode := AExitCode;
  Result.Output := AOutput;
end;

function TFakeProcessRunner.Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
begin
  LastExecutable := AExecutable;
  LastArgs := JoinArgs(AArgs);
  Calls := Calls + 1;
  Result := Self.Result;
end;

function TFakeProcessRunner.RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
begin
  Result := Run(AExecutable, AArgs);
end;

function TFakeProcessRunner.RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
  const AEnv: TArgs): TProcessResult;
begin
  Result := Run(AExecutable, AArgs);
end;

end.
