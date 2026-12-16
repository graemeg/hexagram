{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ A Git working tree, read through the git command line (docs/plan.adoc,
  "Hexagonal structure": the git CLI, porcelain v2 with -z).  Git runs
  through IProcessRunner, so tests script its answers.

  Every command but Discover passes --no-optional-locks: the IDE reads
  status in the background, and must not take the index lock a commit in
  a terminal is waiting for. }

unit hx.vcs.git;

interface

uses
  SysUtils, Generics.Collections, hx.core.process, hx.vcs.status, hx.vcs.log, hx.vcs.blame;

type
  EVcsError = class(Exception);

  TGitRepository = class
  private
    FRunner: IProcessRunner;
    FGit: string;
    FRoot: string;
    function Git(const AArgs: array of string): TProcessResult;
  public
    { AGit: the git executable, a path or a name looked up on PATH. }
    constructor Create(ARunner: IProcessRunner; const AGit, ARoot: string);
    { The top level of the working tree holding ADirectory; '' when it is
      in none, or git cannot run. }
    static function Discover(ARunner: IProcessRunner; const AGit, ADirectory: string): string;
    { Raises EVcsError when git fails. }
    function Status(): TVcsStatus;
    { The text of the file at repository-relative ARelPath in HEAD; False
      (and '') when HEAD has no such file. }
    function HeadContent(const ARelPath: string; out AText: string): Boolean;
    { The text of the file at repository-relative ARelPath in revision ARev
      (a hash, a ref); False (and '') when ARev has no such file. }
    function FileAt(const ARev, ARelPath: string; out AText: string): Boolean;
    { Who last changed each line of the file at repository-relative
      ARelPath as HEAD has it.  Raises EVcsError when git fails (HEAD has
      no such file). }
    function Blame(const ARelPath: string): TBlame;
    { The newest AMaxCount commits of the branches, remote branches, tags
      and HEAD, children before parents, newest first otherwise. }
    function Log(AMaxCount: Int): TList<TCommit>;
    { The commits AHashes name, in that order. }
    function Commits(AHashes: TList<string>): TList<TCommit>;
    { The files commit AHash changed against its first parent AParent ('':
      a root commit, every file added). }
    function CommitFiles(const AHash, AParent: string): TList<TCommitFile>;
    { APath relative to the root, with '/' separators; '' when outside. }
    function RelativePath(const APath: string): string;
    function AbsolutePath(const ARelPath: string): string;
    property Root: string read FRoot;
  end;

implementation

uses
  StrUtils;

constructor TGitRepository.Create(ARunner: IProcessRunner; const AGit, ARoot: string);
begin
  FRunner := ARunner;
  FGit := AGit;
  FRoot := ARoot;
end;

function TGitRepository.Git(const AArgs: array of string): TProcessResult;
var
  A: TArgs;
  I: Int;
begin
  SetLength(A, Length(AArgs) + 3);
  A[0] := '--no-optional-locks';
  A[1] := '-C';
  A[2] := FRoot;
  for I := 0 to Length(AArgs) - 1 do
    A[I + 3] := AArgs[I];
  Result := FRunner.Run(FGit, A);
end;

{ The index of the last '/' in S; 0 when there is none. }
function LastSlash(const S: string): Int;
var
  I: Int;
begin
  Result := 0;
  for I := Length(S) - 1 downto 0 do
    if S[I] = Ord('/') then
      Exit(I);
end;

{ The top level is the directory less its place in the working tree
  (--show-prefix, as "src/main/"), not --show-toplevel: git resolves
  symbolic links there (macOS's /var is /private/var, FreeBSD's /home is
  /usr/home), and the IDE's paths, spelt as the user opened the project,
  would fall outside it. }
static function TGitRepository.Discover(ARunner: IProcessRunner; const AGit, ADirectory: string): string;
var
  R: TProcessResult;
  Dir, Prefix: string;
  I, Parts: Int;
begin
  Result := '';
  Dir := ADirectory;
  while (Length(Dir) > 1) and EndsStr('/', Dir) do
    Dir := Copy(Dir, 0, Length(Dir) - 1);
  try
    R := ARunner.Run(AGit, Args(['-C', Dir, 'rev-parse', '--show-prefix']));
  except
    on EProcessError do
      Exit;
  end;
  if R.ExitCode <> 0 then
    Exit;
  Prefix := Trim(R.Output);
  { One directory up for each part of the prefix. }
  Parts := 0;
  for I := 0 to Length(Prefix) - 1 do
    if Prefix[I] = Ord('/') then
      Parts := Parts + 1;
  if (Prefix <> '') and not EndsStr('/', Prefix) then
    Parts := Parts + 1;
  Result := Dir;
  for I := 1 to Parts do
    Result := Copy(Result, 0, LastSlash(Result));
  while (Length(Result) > 1) and EndsStr('/', Result) do
    Result := Copy(Result, 0, Length(Result) - 1);
end;

function TGitRepository.Status(): TVcsStatus;
var
  R: TProcessResult;
begin
  R := Git(['status', '--porcelain=v2', '-z', '--branch', '--untracked-files=all']);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git status failed: ' + Trim(AllOutput(R)));
  Result := ParseStatus(R.Output);
end;

function TGitRepository.HeadContent(const ARelPath: string; out AText: string): Boolean;
begin
  Result := FileAt('HEAD', ARelPath, AText);
end;

function TGitRepository.FileAt(const ARev, ARelPath: string; out AText: string): Boolean;
var
  R: TProcessResult;
begin
  AText := '';
  R := Git(['show', ARev + ':' + ARelPath]);
  Result := R.ExitCode = 0;
  if Result then
    AText := R.Output;
end;

function TGitRepository.Blame(const ARelPath: string): TBlame;
var
  R: TProcessResult;
begin
  R := Git(['blame', '--porcelain', 'HEAD', '--', ARelPath]);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git blame failed: ' + Trim(AllOutput(R)));
  Result := ParseBlame(R.Output);
end;

function TGitRepository.Log(AMaxCount: Int): TList<TCommit>;
var
  R: TProcessResult;
begin
  R := Git(['log', '--date-order', '--date=raw', '-n', IntToStr(AMaxCount), LogFormat,
    '--branches', '--remotes', '--tags', 'HEAD', '--']);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git log failed: ' + Trim(AllOutput(R)));
  Result := ParseLog(R.Output);
end;

function TGitRepository.Commits(AHashes: TList<string>): TList<TCommit>;
var
  A: TArgs;
  I: Int;
  R: TProcessResult;
begin
  if AHashes.Count = 0 then
    Exit(TList<TCommit>.Create());
  SetLength(A, AHashes.Count + 5);
  A[0] := 'log';
  A[1] := '--no-walk=unsorted';
  A[2] := '--date=raw';
  A[3] := LogFormat;
  for I := 0 to AHashes.Count - 1 do
    A[I + 4] := AHashes[I];
  A[AHashes.Count + 4] := '--';
  R := Git(A);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git log failed: ' + Trim(AllOutput(R)));
  Result := ParseLog(R.Output);
end;

function TGitRepository.CommitFiles(const AHash, AParent: string): TList<TCommitFile>;
var
  R: TProcessResult;
begin
  if AParent = '' then
    R := Git(['diff-tree', '--root', '-r', '--no-commit-id', '--name-status', '-z', '-M', AHash, '--'])
  else
    R := Git(['diff', '--name-status', '-z', '-M', AParent, AHash, '--']);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git diff failed: ' + Trim(AllOutput(R)));
  Result := ParseNameStatus(R.Output);
end;

function TGitRepository.RelativePath(const APath: string): string;
var
  Prefix: string;
begin
  Result := '';
  Prefix := FRoot;
  if not EndsStr('/', Prefix) then
    Prefix := Prefix + '/';
  if StartsStr(Prefix, APath) then
    Result := Copy(APath, Length(Prefix), Length(APath) - Length(Prefix));
end;

function TGitRepository.AbsolutePath(const ARelPath: string): string;
begin
  if EndsStr('/', FRoot) then
    Result := FRoot + ARelPath
  else
    Result := FRoot + '/' + ARelPath;
end;

end.
