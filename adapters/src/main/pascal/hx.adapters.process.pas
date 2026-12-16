{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ IProcessRunner and IProcessLauncher on the stdlib's IO.Process: separate
  stdout and stderr pipes, stdin, a working directory, and a real error
  when a program cannot be started.  Every child gets the environment
  hx.adapters.environment holds (the login shell's, for an IDE started
  from the Dock). }

unit hx.adapters.process;

interface

uses
  SysUtils, IO.Process, hx.core.process, hx.adapters.environment;

type
  TLocalProcessRunner = class(IProcessRunner)
  public
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
    function RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
    function RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
      const AEnv: TArgs): TProcessResult;
  end;

  TLocalRunningProcess = class(IRunningProcess)
  private
    FProcess: TSubprocess;
  public
    constructor Create(AProcess: TSubprocess);
    function Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
    function Write(const AData: string): Boolean;
    procedure CloseInput();
    function Running(): Boolean;
    function WaitForExit(): Int;
    procedure Terminate();
    procedure Kill();
  end;

  TLocalProcessLauncher = class(IProcessLauncher)
  public
    function Launch(const ASpec: TProcessSpec): IRunningProcess;
  end;

implementation

function TLocalProcessRunner.Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
begin
  Result := RunInput(AExecutable, AArgs, '');
end;

function TLocalProcessRunner.RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
begin
  Result := RunEnv(AExecutable, AArgs, AInput, nil);
end;

function TLocalProcessRunner.RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
  const AEnv: TArgs): TProcessResult;
var
  P: TSubprocess;
  I, Eq: Int;
  O, E: string;
begin
  P := TSubprocess.Create(AExecutable);
  for I := 0 to Length(AArgs) - 1 do
    P.Args.Add(AArgs[I]);
  ApplyEnvironment(P);
  for I := 0 to Length(AEnv) - 1 do
  begin
    Eq := Pos('=', AEnv[I]);
    if Eq > 0 then
      P.Environment[Copy(AEnv[I], 0, Eq)] := Copy(AEnv[I], Eq + 1, Length(AEnv[I]) - Eq - 1);
  end;
  try
    P.Start();
  except
    on X: EProcessStartError do
      raise EProcessError.Create(X.Message);
  end;
  if AInput <> '' then
    P.WriteInput(AInput);
  P.CloseInput();
  P.ReadToEnd(O, E);
  Result.Output := O;
  Result.Error := E;
  Result.ExitCode := P.WaitForExit();
end;

constructor TLocalRunningProcess.Create(AProcess: TSubprocess);
begin
  FProcess := AProcess;
end;

function TLocalRunningProcess.Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
begin
  Result := FProcess.Read(ATimeoutMs, AOutput, AError);
end;

function TLocalRunningProcess.Write(const AData: string): Boolean;
begin
  Result := FProcess.WriteInput(AData);
end;

procedure TLocalRunningProcess.CloseInput();
begin
  FProcess.CloseInput();
end;

function TLocalRunningProcess.Running(): Boolean;
begin
  Result := FProcess.Running();
end;

function TLocalRunningProcess.WaitForExit(): Int;
begin
  Result := FProcess.WaitForExit();
end;

procedure TLocalRunningProcess.Terminate();
begin
  FProcess.Terminate();
end;

procedure TLocalRunningProcess.Kill();
begin
  FProcess.Kill();
end;

function TLocalProcessLauncher.Launch(const ASpec: TProcessSpec): IRunningProcess;
var
  P: TSubprocess;
  I: Int;
begin
  P := TSubprocess.Create(ASpec.Executable);
  for I := 0 to Length(ASpec.Args) - 1 do
    P.Args.Add(ASpec.Args[I]);
  P.WorkingDirectory := ASpec.WorkingDirectory;
  ApplyEnvironment(P);
  try
    P.Start();
  except
    on X: EProcessStartError do
      raise EProcessError.Create(X.Message);
  end;
  Result := TLocalRunningProcess.Create(P);
end;

end.
