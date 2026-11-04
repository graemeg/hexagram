{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.checker.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  hx.core.process, hx.project.model, hx.project.files, hx.project.diagnostics, hx.project.checker,
  hx.core.memfs, hx.project.fakes;

type
  TCheckerTests = class(TTestCase)
  private
    function Project(): TProject;
    function Files(): TList<TProjectFile>;
  published
    procedure TestArguments;
    procedure TestDiagnostics;
    procedure TestFileOutsideModules;
    procedure TestChecksWhatTheBuildCompiles;
    procedure TestCompilerUnitPaths;
  end;

implementation

function TCheckerTests.Project(): TProject;
var
  M: TModule;
begin
  Result := TProject.Create();
  Result.ProjectDir := '/w';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := '/w/app/src/main/pascal';
  M.TestRoot := '/w/app/src/test/pascal';
  M.UnitPaths.Add('/w/app/src/main/pascal');
  M.UnitPaths.Add('/w/lib/target/units');
  M.Defines.Add('DEBUG');
  Result.Modules.Add(M);
end;

function TCheckerTests.Files(): TList<TProjectFile>;
var
  F: TProjectFile;
begin
  Result := TList<TProjectFile>.Create();
  F.Path := '/w/app/src/main/pascal/app.util.pas';
  F.RelativePath := 'src/main/pascal/app.util.pas';
  F.Owner := 'app';
  F.ReadOnly := False;
  Result.Add(F);
end;

procedure TCheckerTests.TestArguments;
begin
  AssertEquals('--check --diagnostics=json --source /w/app/src/main/pascal/app.util.pas ' +
    '--unit-path /w/app/src/main/pascal --unit-path /w/lib/target/units -d DEBUG',
    JoinArgs(CheckArgs(Project().Modules[0], '/w/app/src/main/pascal/app.util.pas')));
end;

procedure TCheckerTests.TestDiagnostics;
var
  R: TFakeProcessRunner;
  C: ICodeChecker;
  D: TList<TDiagnostic>;
begin
  R := TFakeProcessRunner.Create(1,
    '{"severity":"error","kind":"semantic","message":"Undeclared variable ''Frob''","line":3,"col":3,"unit":"app.util"}');
  C := TBlaiseChecker.Create(R, '/opt/blaise', TMemoryFileSystem.Create());
  D := C.Check(Project(), Files(), '/w/app/src/main/pascal/app.util.pas');
  AssertEquals('/opt/blaise', R.LastExecutable);
  AssertEquals(1, D.Count);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', D[0].Path);
  AssertEquals(2, D[0].Line);
end;

procedure TCheckerTests.TestFileOutsideModules;
var
  R: TFakeProcessRunner;
  C: ICodeChecker;
begin
  R := TFakeProcessRunner.Create(0, '');
  C := TBlaiseChecker.Create(R, '/opt/blaise', TMemoryFileSystem.Create());
  AssertEquals(0, C.Check(Project(), Files(), '/elsewhere/x.pas').Count);
  AssertEquals('not run', 0, R.Calls);
end;

procedure TCheckerTests.TestChecksWhatTheBuildCompiles;
var
  P: TProject;
  M: TModule;
  Fs: TMemoryFileSystem;
begin
  P := Project();
  M := P.Modules[0];
  Fs := TMemoryFileSystem.Create();
  AssertEquals('a library without a bootstrap: the file', '/w/app/src/main/pascal/app.util.pas',
    CheckSource(M, '/w/app/src/main/pascal/app.util.pas', Fs));
  Fs.AddFile('/w/app/target/bootstrap_program.pas', 'program b; uses app.util; begin end.');
  AssertEquals('a library: its bootstrap program', '/w/app/target/bootstrap_program.pas',
    CheckSource(M, '/w/app/src/main/pascal/app.util.pas', Fs));
  M.Kind := mkApplication;
  M.MainSource := 'App.pas';
  AssertEquals('an application: its program', '/w/app/src/main/pascal/App.pas',
    CheckSource(M, '/w/app/src/main/pascal/app.util.pas', Fs));
  AssertEquals('a test file: itself', '/w/app/src/test/pascal/t.pas',
    CheckSource(M, '/w/app/src/test/pascal/t.pas', Fs));
end;

{ Where the compiler finds units (its stdlib and RTL), as it reports them. }
procedure TCheckerTests.TestCompilerUnitPaths;
var
  R: TFakeProcessRunner;
  L: TList<string>;
begin
  R := TFakeProcessRunner.Create(0, '/opt/blaise/stdlib' + #10 + '/opt/blaise/rtl' + #10);
  L := CompilerUnitPaths(R, '/opt/blaise/blaise');
  AssertEquals('/opt/blaise/blaise', R.LastExecutable);
  AssertEquals('--print-unit-paths', R.LastArgs);
  AssertEquals(2, L.Count);
  AssertEquals('/opt/blaise/stdlib', L[0]);
  AssertEquals('/opt/blaise/rtl', L[1]);
  { A compiler without the flag: none. }
  R := TFakeProcessRunner.Create(1, 'Error: --source is required');
  AssertEquals(0, CompilerUnitPaths(R, 'blaise').Count);
end;

initialization
  RegisterTest(TCheckerTests);
end.
