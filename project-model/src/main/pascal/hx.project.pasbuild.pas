{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ IBuildTool implemented with the PasBuild command line (docs/plan.adoc,
  "Project model and PasBuild"): `pasbuild resolve -f <project.xml>
  [-p a,b] [--compiler <blaise>]`, parsed by hx.project.resolve.  Installed
  artefacts are kept per compiler, so the Blaise compiler is always named
  when known; without it PasBuild resolves for FPC and silently omits the
  artefacts.  It needs only a process runner,
  so it is tested with a fake one. }

unit hx.project.pasbuild;

interface

uses
  SysUtils, hx.core.process, hx.project.model, hx.project.buildtool;

type
  TPasBuildTool = class(IBuildTool)
  private
    FRunner: IProcessRunner;
    FExecutable: string;
    FCompiler: string;
  public
    { AExecutable is a path, or a name looked up on PATH; ACompiler is the
      Blaise compiler to resolve for ('' leaves PasBuild's own choice, which
      honours $PASBUILD_COMPILER). }
    constructor Create(ARunner: IProcessRunner; const AExecutable: string = 'pasbuild';
      const ACompiler: string = '');
    function Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
    function RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
    property Executable: string read FExecutable;
    property Compiler: string read FCompiler;
  end;

implementation

uses
  hx.project.resolve;

constructor TPasBuildTool.Create(ARunner: IProcessRunner; const AExecutable: string = 'pasbuild';
  const ACompiler: string = '');
begin
  FRunner := ARunner;
  FExecutable := AExecutable;
  FCompiler := ACompiler;
end;

function TPasBuildTool.Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
var
  A: TArgs;
  R: TProcessResult;
  I, N: Int;
  Profiles: string;
begin
  N := 3;
  if Length(AProfiles) > 0 then
    N := N + 2;
  if FCompiler <> '' then
    N := N + 2;
  SetLength(A, N);
  A[0] := 'resolve';
  A[1] := '-f';
  A[2] := AProjectFile;
  if Length(AProfiles) > 0 then
  begin
    Profiles := '';
    for I := 0 to Length(AProfiles) - 1 do
    begin
      if I > 0 then
        Profiles := Profiles + ',';
      Profiles := Profiles + AProfiles[I];
    end;
    A[3] := '-p';
    A[4] := Profiles;
  end;
  if FCompiler <> '' then
  begin
    A[N - 2] := '--compiler';
    A[N - 1] := FCompiler;
  end;
  try
    R := FRunner.Run(FExecutable, A);
  except
    on E: EProcessError do
      raise EBuildToolError.Create('cannot run ' + FExecutable + ': ' + E.Message);
  end;
  if R.ExitCode <> 0 then
    raise EBuildToolError.Create(FExecutable + ' resolve failed (exit code ' +
      IntToStr(R.ExitCode) + '):' + #10 + AllOutput(R));
  try
    Result := ParseResolveOutput(R.Output, AProjectFile);
  except
    on E: EResolveError do
      raise EBuildToolError.Create(E.Message);
  end;
end;

procedure Append(var A: TArgs; const S: string);
begin
  SetLength(A, Length(A) + 1);
  A[Length(A) - 1] := S;
end;

function TPasBuildTool.RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
var
  A: TArgs;
  I: Int;
  Profiles: string;
begin
  SetLength(A, 0);
  Append(A, AGoal);
  Append(A, '-f');
  Append(A, AProjectFile);
  if AModule <> '' then
  begin
    Append(A, '-m');
    Append(A, AModule);
  end;
  if Length(AProfiles) > 0 then
  begin
    Profiles := '';
    for I := 0 to Length(AProfiles) - 1 do
    begin
      if I > 0 then
        Profiles := Profiles + ',';
      Profiles := Profiles + AProfiles[I];
    end;
    Append(A, '-p');
    Append(A, Profiles);
  end;
  if FCompiler <> '' then
  begin
    Append(A, '--compiler');
    Append(A, FCompiler);
  end;
  try
    Result := FRunner.Run(FExecutable, A);
  except
    on E: EProcessError do
      raise EBuildToolError.Create('cannot run ' + FExecutable + ': ' + E.Message);
  end;
end;

end.
