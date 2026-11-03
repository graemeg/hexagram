{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ hexagram-cli: the headless driving adapter (docs/plan.adoc, "Hexagonal
  structure").  It wires the real adapters into the domain and prints
  results as JSON, for end-to-end tests and benchmarks.

    hexagram-cli project <project.xml | directory> [-p profile[,profile]]
                         [--pasbuild <path>] [--compiler <blaise>]
    hexagram-cli build <project.xml | directory> [goal]
      Runs a PasBuild goal (compile by default) and prints each problem as
      "<severity> <file>:<line>:<col>: <message>"; exit code 1 on failure.

  Exit codes: 0 success, 1 the command failed, 2 usage error. }

program HexagramCli;

uses
  SysUtils, Generics.Collections, hx.core.paths, hx.core.process, hx.project.model, hx.project.buildtool,
  hx.project.pasbuild, hx.project.json, hx.project.files, hx.project.diagnostics,
  hx.adapters.process, hx.adapters.toolchain, hx.adapters.files;

const
  Version = '0.1.0-SNAPSHOT';

procedure Usage();
begin
  WriteLn(StdErr, 'usage: hexagram-cli project <project.xml | directory> [-p profile[,profile]] [--pasbuild <path>] [--compiler <blaise>]');
  WriteLn(StdErr, '       hexagram-cli build <project.xml | directory> [goal]');
  WriteLn(StdErr, '       hexagram-cli --version');
end;

{ The project file for AArg: a project.xml, or a directory holding one. }
function ProjectFileOf(const AArg: string): string;
begin
  Result := AArg;
  if not IsAbsolutePath(Result) then
    Result := JoinPath(GetCurrentDir(), Result);
  Result := NormalisePath(Result);
  if DirectoryExists(Result) then
    Result := JoinPath(Result, 'project.xml');
end;

function SplitProfiles(const AText: string): TArgs;
var
  I, Start, N: Int;
begin
  SetLength(Result, 0);
  N := 0;
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 44) then  // comma
    begin
      if I > Start then
      begin
        SetLength(Result, N + 1);
        Result[N] := Copy(AText, Start, I - Start);
        N := N + 1;
      end;
      Start := I + 1;
    end;
end;

function RunProject(): Int;
var
  I: Int;
  FileArg, PasBuild, Compiler: string;
  Profiles: TArgs;
  Tool: IBuildTool;
  P: TProject;
begin
  FileArg := '';
  PasBuild := DefaultPasBuild();
  Compiler := DefaultBlaiseCompiler();
  SetLength(Profiles, 0);
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '-p') and (I < ParamCount()) then
    begin
      Profiles := SplitProfiles(ParamStr(I + 1));
      I := I + 2;
    end
    else if (ParamStr(I) = '--pasbuild') and (I < ParamCount()) then
    begin
      PasBuild := ParamStr(I + 1);
      I := I + 2;
    end
    else if (ParamStr(I) = '--compiler') and (I < ParamCount()) then
    begin
      Compiler := ParamStr(I + 1);
      I := I + 2;
    end
    else if FileArg = '' then
    begin
      FileArg := ParamStr(I);
      I := I + 1;
    end
    else
    begin
      Usage();
      Exit(2);
    end;
  end;
  if FileArg = '' then
  begin
    Usage();
    Exit(2);
  end;
  FileArg := ProjectFileOf(FileArg);
  if not FileExists(FileArg) then
  begin
    WriteLn(StdErr, 'hexagram-cli: no project file: ', FileArg);
    Exit(1);
  end;
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), PasBuild, Compiler);
  try
    P := Tool.Resolve(FileArg, Profiles);
  except
    on E: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  WriteLn(ProjectToJson(P));
  Result := 0;
end;

function RunBuild(): Int;
var
  F, Goal: string;
  Tool: IBuildTool;
  P: TProject;
  R: TProcessResult;
  D: TList<TDiagnostic>;
  I: Int;
  Sev: string;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  F := ProjectFileOf(ParamStr(2));
  Goal := 'compile';
  if ParamCount() >= 3 then
    Goal := ParamStr(3);
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), DefaultPasBuild(), DefaultBlaiseCompiler());
  try
    P := Tool.Resolve(F, Args([]));
    R := Tool.RunGoal(F, Goal, '', Args([]));
  except
    on E: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  D := ParseDiagnostics(AllOutput(R), P, CollectProjectFiles(P, TLocalFileSystem.Create()));
  for I := 0 to D.Count - 1 do
  begin
    if D[I].Severity = dsError then Sev := 'error' else Sev := 'warning';
    if D[I].Path <> '' then
      WriteLn(Sev, ' ', D[I].Path, ':', D[I].Line + 1, ':', D[I].Col + 1, ': ', D[I].Message)
    else
      WriteLn(Sev, ' ', D[I].Unit_, ':', D[I].Line + 1, ':', D[I].Col + 1, ': ', D[I].Message);
  end;
  if R.ExitCode = 0 then
    WriteLn(Goal, ' succeeded')
  else
    WriteLn(Goal, ' failed');
  Result := Ord(R.ExitCode <> 0);
end;

begin
  if ParamCount() < 1 then
  begin
    Usage();
    Halt(2);
  end;
  if ParamStr(1) = '--version' then
  begin
    WriteLn('hexagram-cli ', Version);
    Halt(0);
  end;
  if ParamStr(1) = 'project' then
    Halt(RunProject());
  if ParamStr(1) = 'build' then
    Halt(RunBuild());
  Usage();
  Halt(2);
end.
