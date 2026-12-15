{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Where the external tools are: PasBuild as Settings > Build Tools names
  it, else $HEXAGRAM_PASBUILD, else 'pasbuild' on PATH, else beside the
  running executable; $HEXAGRAM_BLAISE,
  else $PASBUILD_COMPILER, else 'blaise' on PATH; $HEXAGRAM_DEBUG_ADAPTER,
  else pdr-dap on the PATH, else pdr-dap beside the running executable.
  A GUI started from the desktop may not have the shell's PATH, so the
  debug adapter is looked for in both places.  Variables are read through
  hx.adapters.environment, which holds the login shell's for an IDE
  started from the Dock. }

unit hx.adapters.toolchain;

interface

{ ASetting: the PasBuild the settings name ('' for none). }
function DefaultPasBuild(const ASetting: string = ''): string;
{ The PasBuild to run: ASetting (looked for when a bare name); else
  AEnvValue ($HEXAGRAM_PASBUILD); else AName on APath; else in ABesideDir;
  else AName itself. }
function PasBuildFrom(const ASetting, AEnvValue, APath, ABesideDir: string;
  const AName: string = 'pasbuild'): string;
function DefaultBlaiseCompiler(): string;
function DefaultDebugAdapter(): string;
{ The first directory in APath (':'-separated) holding an executable
  named AName; '' when none does, or when AName is a path. }
function FindOnPath(const AName, APath: string): string;
{ AName as given when it is a path; else found on APath; else in ABesideDir;
  else AName itself (left for the launcher to report). }
function FindTool(const AName, APath, ABesideDir: string): string;

implementation

uses
  SysUtils, hx.adapters.environment;

function DefaultPasBuild(const ASetting: string = ''): string;
begin
  Result := PasBuildFrom(ASetting, EnvVar('HEXAGRAM_PASBUILD'),
    EnvVar('PATH'), ExtractFilePath(ParamStr(0)));
end;

function DefaultBlaiseCompiler(): string;
begin
  Result := EnvVar('HEXAGRAM_BLAISE');
  if Result = '' then
    Result := EnvVar('PASBUILD_COMPILER');
  if Result = '' then
    Result := FindTool('blaise', EnvVar('PATH'), ExtractFilePath(ParamStr(0)));
end;

function IsExecutableFile(const APath: string): Boolean;
begin
  Result := FileExists(APath) and not DirectoryExists(APath);
end;

function FindOnPath(const AName, APath: string): string;
var
  I, Start: Int;
  Dir: string;
begin
  Result := '';
  if (AName = '') or (Pos('/', AName) >= 0) then
    Exit;
  Start := 0;
  for I := 0 to Length(APath) do
    if (I = Length(APath)) or (APath[I] = Ord(':')) then
    begin
      Dir := Copy(APath, Start, I - Start);
      Start := I + 1;
      if Dir = '' then
        Continue;
      if IsExecutableFile(IncludeTrailingPathDelimiter(Dir) + AName) then
        Exit(IncludeTrailingPathDelimiter(Dir) + AName);
    end;
end;

function FindTool(const AName, APath, ABesideDir: string): string;
begin
  if Pos('/', AName) >= 0 then
    Exit(AName);
  Result := FindOnPath(AName, APath);
  if (Result = '') and (ABesideDir <> '') and IsExecutableFile(IncludeTrailingPathDelimiter(ABesideDir) + AName) then
    Result := IncludeTrailingPathDelimiter(ABesideDir) + AName;
  if Result = '' then
    Result := AName;
end;

function PasBuildFrom(const ASetting, AEnvValue, APath, ABesideDir: string;
  const AName: string = 'pasbuild'): string;
begin
  if ASetting <> '' then
    Exit(FindTool(ASetting, APath, ABesideDir));
  if AEnvValue <> '' then
    Exit(AEnvValue);
  Result := FindTool(AName, APath, ABesideDir);
end;

function DefaultDebugAdapter(): string;
begin
  Result := EnvVar('HEXAGRAM_DEBUG_ADAPTER');
  if Result = '' then
    Result := FindTool('pdr-dap', EnvVar('PATH'), ExtractFilePath(ParamStr(0)));
end;

end.
