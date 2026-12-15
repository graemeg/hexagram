{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.adapters.environment.tests;

interface

uses
  SysUtils, Generics.Collections, async.fibers, blaise.testing,
  hx.core.process, hx.adapters.process, hx.adapters.files, hx.adapters.environment;

type
  TEnvironmentTests = class(TTestCase)
  private
    function FakeShell(const ABody: string): string;
  protected
    procedure TearDown; override;
  published
    procedure TestParseSkipsTheShellsNoise;
    procedure TestParseKeepsEqualsAndLineBreaksInValues;
    procedure TestParseLeavesOutTheShellsOwnVariables;
    procedure TestParseWithoutTheMarkersIsEmpty;
    procedure TestLoadReadsTheShellsEnvironment;
    procedure TestLoadGivesUpOnAShellThatHangs;
    procedure TestLoadReportsAShellThatCannotStart;
    procedure TestEnvVarPrefersTheOverlay;
    procedure TestChildrenGetTheOverlay;
    procedure TestStartedFromAppBundle;
  end;

implementation

const
  Nul = #0;

function Dump(const AEntries: string): string;
begin
  Result := ShellEnvironmentBegin + AEntries + ShellEnvironmentEnd;
end;

function TEnvironmentTests.FakeShell(const ABody: string): string;
var
  Fs: TLocalFileSystem;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir()) + 'hx-fake-shell-' + IntToStr(GetProcessID());
  Fs := TLocalFileSystem.Create();
  Fs.WriteText(Result, '#!/bin/sh' + #10 + ABody + #10);
  AssertEquals(0, TLocalProcessRunner.Create().Run('/bin/chmod', Args(['755', Result])).ExitCode);
end;

procedure TEnvironmentTests.TearDown;
begin
  UseEnvironment(nil);
end;

procedure TEnvironmentTests.TestParseSkipsTheShellsNoise;
var
  E: TDictionary<string, string>;
begin
  E := ParseShellEnvironment('Last login: today' + #10 + 'zsh: no job control' + #10 +
    Dump('PATH=/opt/bin:/usr/bin' + Nul + 'HOME=/Users/me' + Nul) + 'bye' + #10);
  AssertEquals(2, E.Count);
  AssertEquals('/opt/bin:/usr/bin', E['PATH']);
  AssertEquals('/Users/me', E['HOME']);
end;

procedure TEnvironmentTests.TestParseKeepsEqualsAndLineBreaksInValues;
var
  E: TDictionary<string, string>;
begin
  E := ParseShellEnvironment(Dump('OPTS=a=1 b=2' + Nul + 'MULTI=one' + #10 + 'two' + Nul + 'EMPTY=' + Nul));
  AssertEquals('a=1 b=2', E['OPTS']);
  AssertEquals('one' + #10 + 'two', E['MULTI']);
  AssertTrue(E.ContainsKey('EMPTY'));
  AssertEquals('', E['EMPTY']);
end;

procedure TEnvironmentTests.TestParseLeavesOutTheShellsOwnVariables;
var
  E: TDictionary<string, string>;
begin
  E := ParseShellEnvironment(Dump('PWD=/' + Nul + 'OLDPWD=/tmp' + Nul + 'SHLVL=2' + Nul + '_=/usr/bin/env' + Nul +
    'KEEP=yes' + Nul));
  AssertEquals(1, E.Count);
  AssertEquals('yes', E['KEEP']);
end;

procedure TEnvironmentTests.TestParseWithoutTheMarkersIsEmpty;
begin
  AssertEquals(0, ParseShellEnvironment('').Count);
  AssertEquals('no end marker', 0, ParseShellEnvironment(ShellEnvironmentBegin + 'A=1' + Nul).Count);
  AssertEquals(0, ParseShellEnvironment('PATH=/bin' + Nul).Count);
end;

procedure TEnvironmentTests.TestLoadReadsTheShellsEnvironment;
var
  E: TDictionary<string, string>;
  Problem: string;
begin
  { A stand-in for a login shell: it prints a greeting, sets a variable as
    a profile would, then runs the command it is given (after -l -i -c). }
  E := LoadShellEnvironment(FakeShell('echo welcome' + #10 + 'export HX_FROM_PROFILE="set by profile"' + #10 +
    'exec /bin/sh -c "$4"'), 10000, Problem);
  AssertEquals('', Problem);
  AssertEquals('set by profile', E['HX_FROM_PROFILE']);
  AssertTrue('PATH', E.ContainsKey('PATH'));
end;

procedure TEnvironmentTests.TestLoadGivesUpOnAShellThatHangs;
var
  E: TDictionary<string, string>;
  Problem: string;
  T0: Int64;
begin
  T0 := MonotonicNowNs();
  E := LoadShellEnvironment(FakeShell('exec sleep 30'), 300, Problem);
  AssertEquals(0, E.Count);
  AssertTrue('says why: ' + Problem, Pos('did not finish', Problem) >= 0);
  AssertTrue('did not wait for the shell', MonotonicNowNs() - T0 < 5000000000);
end;

procedure TEnvironmentTests.TestLoadReportsAShellThatCannotStart;
var
  E: TDictionary<string, string>;
  Problem: string;
begin
  E := LoadShellEnvironment('/no/such/shell', 1000, Problem);
  AssertEquals(0, E.Count);
  AssertTrue(Problem <> '');
end;

procedure TEnvironmentTests.TestEnvVarPrefersTheOverlay;
var
  E: TDictionary<string, string>;
begin
  AssertEquals('no overlay: the process environment', GetEnvironmentVariable('HOME'), EnvVar('HOME'));
  E := TDictionary<string, string>.Create();
  E['HX_ONLY_IN_OVERLAY'] := 'here';
  E['HOME'] := '/overlay/home';
  UseEnvironment(E);
  AssertEquals('here', EnvVar('HX_ONLY_IN_OVERLAY'));
  AssertEquals('/overlay/home', EnvVar('HOME'));
  AssertEquals('not in the overlay', GetEnvironmentVariable('USER'), EnvVar('USER'));
end;

procedure TEnvironmentTests.TestChildrenGetTheOverlay;
var
  E: TDictionary<string, string>;
  R: TProcessResult;
  P: IRunningProcess;
  Spec: TProcessSpec;
  O, Err, All: string;
begin
  E := TDictionary<string, string>.Create();
  E['HX_OVERLAY_VAR'] := 'from the shell';
  UseEnvironment(E);
  R := TLocalProcessRunner.Create().Run('/bin/sh', Args(['-c', 'printf "%s|%s" "$HX_OVERLAY_VAR" "$HOME"']));
  AssertEquals('runner', 'from the shell|' + GetEnvironmentVariable('HOME'), R.Output);
  Spec.Executable := '/bin/sh';
  Spec.Args := Args(['-c', 'printf "%s" "$HX_OVERLAY_VAR"']);
  Spec.WorkingDirectory := '';
  P := TLocalProcessLauncher.Create().Launch(Spec);
  All := '';
  while P.Read(5000, O, Err) do
    All := All + O;
  P.WaitForExit();
  AssertEquals('launcher', 'from the shell', All);
end;

procedure TEnvironmentTests.TestStartedFromAppBundle;
begin
  AssertTrue(StartedFromAppBundle('/Applications/Hexagram.app/Contents/MacOS/hexagram'));
  AssertFalse(StartedFromAppBundle('/Users/me/hexagram/app/target/hexagram'));
  AssertFalse(StartedFromAppBundle(''));
end;

initialization
  RegisterTest(TEnvironmentTests);

end.
