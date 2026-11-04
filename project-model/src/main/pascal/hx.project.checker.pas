{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Checking a file as it is edited (docs/plan.adoc, Phase 2: semantic
  squiggles on save): `blaise --check --diagnostics=json` with the file's
  module's unit paths and defines, on what the build compiles -- the
  application's program, or the bootstrap program PasBuild writes for a
  library, which uses every unit -- so the file is analysed as it is
  built (a unit compiled on its own is analysed differently).  The
  compiler stops at the first error, so a check reports that error and
  the warnings before it. }

unit hx.project.checker;

interface

uses
  Generics.Collections, hx.core.process, hx.core.files, hx.project.model, hx.project.files,
  hx.project.diagnostics;

type
  ICodeChecker = interface
    { The problems the compiler finds in APath and the units it uses; none
      when APath is in no module. }
    function Check(AProject: TProject; AFiles: TList<TProjectFile>; const APath: string): TList<TDiagnostic>;
  end;

  TBlaiseChecker = class(ICodeChecker)
  private
    FRunner: IProcessRunner;
    FCompiler: string;
    FFs: IFileSystem;
  public
    constructor Create(ARunner: IProcessRunner; const ACompiler: string; AFs: IFileSystem);
    function Check(AProject: TProject; AFiles: TList<TProjectFile>; const APath: string): TList<TDiagnostic>;
  end;

function CheckArgs(AModule: TModule; const APath: string): TArgs;
{ The source to check for a change to APath in AModule. }
function CheckSource(AModule: TModule; const APath: string; AFs: IFileSystem): string;
{ The directories ACompiler finds units in on its own (its stdlib and RTL,
  from its blaise.cfg and defaults), from `blaise --print-unit-paths`; none
  when it cannot be run or is too old to say. }
function CompilerUnitPaths(ARunner: IProcessRunner; const ACompiler: string): TList<string>;

implementation

uses
  SysUtils, hx.core.paths, hx.core.text;

function CheckSource(AModule: TModule; const APath: string; AFs: IFileSystem): string;
var
  Boot: string;
begin
  Result := APath;
  if (AModule.TestRoot <> '') and StartsWith(APath, AModule.TestRoot + '/') then
    Exit;
  if (AModule.Kind = mkApplication) and (AModule.MainSource <> '') then
    Exit(JoinPath(AModule.SourceRoot, AModule.MainSource));
  Boot := JoinPath(AModule.ProjectDir, 'target/bootstrap_program.pas');
  if AFs.Exists(Boot) then
    Result := Boot;
end;

function CheckArgs(AModule: TModule; const APath: string): TArgs;
var
  N, I: Int;
  Paths: TList<string>;
begin
  Paths := AModule.UnitPaths;
  SetLength(Result, 4 + 2 * Paths.Count + 2 * AModule.Defines.Count);
  Result[0] := '--check';
  Result[1] := '--diagnostics=json';
  Result[2] := '--source';
  Result[3] := APath;
  N := 4;
  for I := 0 to Paths.Count - 1 do
  begin
    Result[N] := '--unit-path';
    Result[N + 1] := Paths[I];
    N := N + 2;
  end;
  for I := 0 to AModule.Defines.Count - 1 do
  begin
    Result[N] := '-d';
    Result[N + 1] := AModule.Defines[I];
    N := N + 2;
  end;
end;

function CompilerUnitPaths(ARunner: IProcessRunner; const ACompiler: string): TList<string>;
var
  R: TProcessResult;
  Args: TArgs;
  I, Start: Int;
  Line: string;
begin
  Result := TList<string>.Create();
  SetLength(Args, 1);
  Args[0] := '--print-unit-paths';
  try
    R := ARunner.Run(ACompiler, Args);
  except
    on E: EProcessError do
      Exit;
  end;
  if R.ExitCode <> 0 then
    Exit;
  Start := 0;
  for I := 0 to Length(R.Output) do
    if (I = Length(R.Output)) or (R.Output[I] = 10) then
    begin
      Line := Trim(Copy(R.Output, Start, I - Start));
      Start := I + 1;
      if Line <> '' then
        Result.Add(Line);
    end;
end;

constructor TBlaiseChecker.Create(ARunner: IProcessRunner; const ACompiler: string; AFs: IFileSystem);
begin
  FRunner := ARunner;
  FCompiler := ACompiler;
  FFs := AFs;
end;

function TBlaiseChecker.Check(AProject: TProject; AFiles: TList<TProjectFile>;
  const APath: string): TList<TDiagnostic>;
var
  M: TModule;
  R: TProcessResult;
begin
  M := AProject.FindModule(OwnerOf(AProject, APath));
  if M = nil then
    Exit(TList<TDiagnostic>.Create());
  R := FRunner.Run(FCompiler, CheckArgs(M, CheckSource(M, APath, FFs)));
  Result := ParseJsonDiagnostics(R.Output, AProject, AFiles);
end;

end.
