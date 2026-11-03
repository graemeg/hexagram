{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.adapters.process.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.process, hx.adapters.process;

type
  TProcessRunnerTests = class(TTestCase)
  published
    procedure TestCapturesOutput;
    procedure TestReportsExitCode;
    procedure TestPassesArgumentsVerbatim;
    procedure TestSeparatesStandardError;
    procedure TestMissingExecutableRaises;
  end;

  TProcessLauncherTests = class(TTestCase)
  published
    procedure TestConversation;
    procedure TestWorkingDirectory;
    procedure TestTerminate;
    procedure TestMissingExecutableRaises;
  end;

implementation

procedure TProcessRunnerTests.TestCapturesOutput;
var
  R: TProcessResult;
begin
  R := TLocalProcessRunner.Create().Run('echo', Args(['hello', 'world']));
  AssertEquals(0, R.ExitCode);
  AssertEquals('hello world' + #10, R.Output);
end;

procedure TProcessRunnerTests.TestReportsExitCode;
var
  R: TProcessResult;
begin
  R := TLocalProcessRunner.Create().Run('/bin/sh', Args(['-c', 'exit 3']));
  AssertEquals(3, R.ExitCode);
end;

procedure TProcessRunnerTests.TestPassesArgumentsVerbatim;
var
  R: TProcessResult;
begin
  R := TLocalProcessRunner.Create().Run('/bin/sh', Args(['-c', 'printf "%s|" "$@"', 'x', 'a b', '$HOME']));
  AssertEquals('a b|$HOME|', R.Output);
end;

procedure TProcessRunnerTests.TestSeparatesStandardError;
var
  R: TProcessResult;
begin
  R := TLocalProcessRunner.Create().Run('/bin/sh', Args(['-c', 'echo out; echo err 1>&2']));
  AssertEquals('out' + #10, R.Output);
  AssertEquals('err' + #10, R.Error);
  AssertEquals('both, output first', 'out' + #10 + 'err' + #10, AllOutput(R));
end;

procedure TProcessRunnerTests.TestMissingExecutableRaises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TLocalProcessRunner.Create().Run('/nonexistent/hexagram-no-such-tool', Args([]));
  except
    on E: EProcessError do
      Raised := True;
  end;
  AssertTrue('EProcessError', Raised);
end;

function Spec(const AExe: string; const AArgs: array of string; const ADir: string): TProcessSpec;
begin
  Result.Executable := AExe;
  Result.Args := Args(AArgs);
  Result.WorkingDirectory := ADir;
end;

{ Everything the process writes to stdout until it ends. }
function Drain(P: IRunningProcess): string;
var
  O, E: string;
begin
  Result := '';
  while P.Read(-1, O, E) do
    Result := Result + O;
end;

procedure TProcessLauncherTests.TestConversation;
var
  P: IRunningProcess;
  O, E, Got: string;
begin
  P := TLocalProcessLauncher.Create().Launch(Spec('/bin/sh', ['-c', 'read L; echo "got $L"; read L; echo "got $L"'], ''));
  AssertTrue(P.Write('one' + #10));
  Got := '';
  while Pos(#10, Got) < 0 do
  begin
    AssertTrue(P.Read(2000, O, E));
    Got := Got + O;
  end;
  AssertEquals('a reply before the second request', 'got one' + #10, Got);
  P.Write('two' + #10);
  AssertEquals('got two' + #10, Drain(P));
  AssertEquals(0, P.WaitForExit());
end;

procedure TProcessLauncherTests.TestWorkingDirectory;
var
  P: IRunningProcess;
begin
  P := TLocalProcessLauncher.Create().Launch(Spec('pwd', [], '/'));
  AssertEquals('/' + #10, Drain(P));
end;

procedure TProcessLauncherTests.TestTerminate;
var
  P: IRunningProcess;
begin
  P := TLocalProcessLauncher.Create().Launch(Spec('sleep', ['30'], ''));
  AssertTrue(P.Running());
  P.Terminate();
  AssertEquals(143, P.WaitForExit());
  AssertFalse(P.Running());
end;

procedure TProcessLauncherTests.TestMissingExecutableRaises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TLocalProcessLauncher.Create().Launch(Spec('/nonexistent/hexagram-no-such-tool', [], ''));
  except
    on E: EProcessError do
      Raised := True;
  end;
  AssertTrue('EProcessError', Raised);
end;

initialization
  RegisterTest(TProcessRunnerTests);
  RegisterTest(TProcessLauncherTests);

end.
