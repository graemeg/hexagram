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
    procedure TestMergesStandardError;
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

procedure TProcessRunnerTests.TestMergesStandardError;
var
  R: TProcessResult;
begin
  R := TLocalProcessRunner.Create().Run('/bin/sh', Args(['-c', 'echo err 1>&2']));
  AssertEquals('err' + #10, R.Output);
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

initialization
  RegisterTest(TProcessRunnerTests);

end.
