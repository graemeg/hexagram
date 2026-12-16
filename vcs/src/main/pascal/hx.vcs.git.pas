{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ A Git working tree, read and written through the git command line
  (docs/plan.adoc, "Hexagonal structure": the git CLI, porcelain v2 with
  -z).  Git runs through IProcessRunner, so tests script its answers.

  Every command but Discover passes --no-optional-locks: the IDE reads
  status in the background, and must not take the index lock a commit in
  a terminal is waiting for. }

unit hx.vcs.git;

interface

uses
  SysUtils, Generics.Collections, hx.core.process, hx.core.files, hx.vcs.status, hx.vcs.log, hx.vcs.blame;

type
  EVcsError = class(Exception);

  { A branch: Name as git abbreviates it ('main', 'origin/main'). }
  TGitBranch = record
    Name: string;
    Remote: Boolean;
    { HEAD is on it. }
    Current: Boolean;
    { What a local branch tracks; '' for none. }
    Upstream: string;
  end;

  TGitRepository = class
  private
    FRunner: IProcessRunner;
    FGit: string;
    FRoot: string;
    FFiles: IFileSystem;
    function Git(const AArgs: array of string): TProcessResult;
    { git with AEnv ('NAME=value' each) and AInput on stdin; raises
      EVcsError, with what git said, when it fails. }
    function GitEnv(const AArgs: TArgs; const AEnv: TArgs; const AInput: string = ''): TProcessResult;
    procedure CommitPartly(const AMessage: string; APaths: TList<string>; AAmend, AHasHead: Boolean;
      APartial: TDictionary<string, string>);
    function GitArgs(const AArgs: array of string): TArgs;
    { git with APaths after the fixed AArgs (which end in '--'); raises
      EVcsError, naming AWhat, when it fails. }
    procedure GitPaths(const AWhat: string; const AArgs: array of string; APaths: TList<string>);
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
    { The newest AMaxCount commits from HEAD that changed ARelPath (a file
      or a folder), newest first; AFollow follows a file through renames. }
    function FileLog(const ARelPath: string; AFollow: Boolean; AMaxCount: Int): TList<TCommit>;
    { The commits AHashes name, in that order. }
    function Commits(AHashes: TList<string>): TList<TCommit>;
    { The files commit AHash changed against its first parent AParent ('':
      a root commit, every file added). }
    function CommitFiles(const AHash, AParent: string): TList<TCommitFile>;
    { Commit AMessage with the changes of APaths (repository-relative) as
      their files are now in the working tree, leaving whatever the index
      holds for other files (git commit --only, IntelliJ IDEA's way).  An
      untracked path is added first; a renamed file's original path goes
      along with it.  AAmend replaces HEAD's commit, and APaths may then be
      empty (the message alone).  The message goes in on stdin.  Raises
      EVcsError with what git and its hooks said.

      APartial commits some of a file's changes: for each of its paths
      (not in APaths) the text to commit, which need not be on disk.  Then
      the commit is made from a temporary index (HEAD, the whole files and
      those texts), the real index keeps what it held for other files, and
      the committed files' entries follow the new HEAD.  The temporary
      index is removed through Files when it is set. }
    procedure Commit(const AMessage: string; APaths: TList<string>; AAmend: Boolean;
      APartial: TDictionary<string, string> = nil);
    { HEAD's whole message, without trailing blank lines; '' before the
      first commit. }
    function HeadMessage(): string;
    { Give APaths (repository-relative) back as HEAD has them, in the index
      and the working tree.  A file HEAD does not have (added) leaves the
      index and stays on disk, unversioned; a renamed one's original comes
      back and the new one is left unversioned; an untracked one is left
      alone.  Raises EVcsError when git fails. }
    procedure Rollback(APaths: TList<string>);
    { The remotes' names, as git remote lists them. }
    function Remotes(): TList<string>;
    { git fetch --all --prune.  Fetch, Pull and Push run with
      GIT_TERMINAL_PROMPT=0: there is no terminal to ask for a password
      on, so git fails and says why.  Each raises EVcsError with git's
      words. }
    procedure Fetch();
    { git pull --ff-only: the branch moves to its upstream only when it has
      no commits of its own on top (merging comes with the merge tools). }
    procedure Pull();
    { Where pushing branch ABranch goes: its upstream's remote and branch;
      else, as a new branch of the same name, origin or the first remote.
      False when there is no remote. }
    function PushTarget(const ABranch: TVcsBranch; out ARemote, ARemoteBranch: string; out ANew: Boolean): Boolean;
    { The commits a push would send, newest first, at most AMax: those the
      upstream lacks, or with none, those on no remote branch. }
    function Outgoing(const ABranch: TVcsBranch; AMax: Int): TList<TCommit>;
    { Push HEAD to PushTarget, setting it as the upstream of a new branch;
      AForce with --force-with-lease (never over commits not fetched). }
    procedure Push(const ABranch: TVcsBranch; AForce: Boolean);
    { The local branches, then the remote ones (without a remote's HEAD),
      each as for-each-ref sorts them. }
    function Branches(): TList<TGitBranch>;
    { Switch to branch AName; ARemote: a remote branch, for which a local
      branch of its name is made to track it. }
    procedure Checkout(const AName: string; ARemote: Boolean);
    { Branch AName at AFrom (a branch, a revision), checked out or not. }
    procedure NewBranch(const AName, AFrom: string; ACheckout: Boolean);
    procedure RenameBranch(const AOld, ANew: string);
    { AForce deletes a branch not merged too. }
    procedure DeleteBranch(const AName: string; AForce: Boolean);
    { APath relative to the root, with '/' separators; '' when outside. }
    function RelativePath(const APath: string): string;
    function AbsolutePath(const ARelPath: string): string;
    property Root: string read FRoot;
    { The file system, to remove the temporary index of a partial commit. }
    property Files: IFileSystem read FFiles write FFiles;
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

function TGitRepository.GitArgs(const AArgs: array of string): TArgs;
var
  I: Int;
begin
  SetLength(Result, Length(AArgs) + 3);
  Result[0] := '--no-optional-locks';
  Result[1] := '-C';
  Result[2] := FRoot;
  for I := 0 to Length(AArgs) - 1 do
    Result[I + 3] := AArgs[I];
end;

function TGitRepository.Git(const AArgs: array of string): TProcessResult;
begin
  Result := FRunner.Run(FGit, GitArgs(AArgs));
end;

{ AArgs followed by APaths. }
function WithPaths(const AArgs: TArgs; APaths: TList<string>): TArgs;
var
  I, N: Int;
begin
  N := Length(AArgs);
  SetLength(Result, N + APaths.Count);
  for I := 0 to N - 1 do
    Result[I] := AArgs[I];
  for I := 0 to APaths.Count - 1 do
    Result[N + I] := APaths[I];
end;

procedure TGitRepository.GitPaths(const AWhat: string; const AArgs: array of string; APaths: TList<string>);
var
  R: TProcessResult;
begin
  if APaths.Count = 0 then
    Exit;
  R := FRunner.Run(FGit, WithPaths(GitArgs(AArgs), APaths));
  if R.ExitCode <> 0 then
    raise EVcsError.Create(AWhat + ' failed: ' + Trim(AllOutput(R)));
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

function TGitRepository.FileLog(const ARelPath: string; AFollow: Boolean; AMaxCount: Int): TList<TCommit>;
var
  R: TProcessResult;
begin
  if AFollow then
    R := Git(['log', '--date=raw', '-n', IntToStr(AMaxCount), LogFormat, '--follow', '--', ARelPath])
  else
    R := Git(['log', '--date=raw', '-n', IntToStr(AMaxCount), LogFormat, '--', ARelPath]);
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

function TGitRepository.GitEnv(const AArgs: TArgs; const AEnv: TArgs; const AInput: string = ''): TProcessResult;
begin
  if Length(AEnv) = 0 then
    Result := FRunner.RunInput(FGit, AArgs, AInput)
  else
    Result := FRunner.RunEnv(FGit, AArgs, AInput, AEnv);
  if Result.ExitCode <> 0 then
    raise EVcsError.Create(Trim(AllOutput(Result)));
end;

procedure TGitRepository.CommitPartly(const AMessage: string; APaths: TList<string>; AAmend, AHasHead: Boolean;
  APartial: TDictionary<string, string>);
var
  Index, P, Sha, Mode, Line: string;
  Env, None: TArgs;
  All: TList<string>;
  R: TProcessResult;
  Tab: Int;
begin
  None := nil;
  Index := Trim(GitEnv(GitArgs(['rev-parse', '--absolute-git-dir']), None).Output) + '/hexagram-commit-index';
  Env := Args(['GIT_INDEX_FILE=' + Index]);
  try
    if AHasHead then
      GitEnv(GitArgs(['read-tree', 'HEAD']), Env)
    else
      GitEnv(GitArgs(['read-tree', '--empty']), Env);
    if APaths.Count > 0 then
      GitEnv(WithPaths(GitArgs(['add', '-A', '--']), APaths), Env);
    for P in APartial.Keys() do
    begin
      Sha := Trim(GitEnv(GitArgs(['hash-object', '-w', '--stdin', '--path=' + P]), None, APartial[P]).Output);
      { The mode HEAD has (an executable stays one); a new file's is a
        plain file's. }
      Mode := '100644';
      Line := GitEnv(GitArgs(['ls-files', '-s', '--', P]), Env).Output;
      Tab := Pos(' ', Line);
      if Tab > 0 then
        Mode := Copy(Line, 0, Tab);
      GitEnv(GitArgs(['update-index', '--add', '--cacheinfo', Mode + ',' + Sha + ',' + P]), Env);
    end;
    if AAmend then
      GitEnv(GitArgs(['commit', '-F', '-', '--amend']), Env, AMessage)
    else
      GitEnv(GitArgs(['commit', '-F', '-']), Env, AMessage);
  finally
    if FFiles <> nil then
    begin
      try
        if FFiles.Exists(Index) then
          FFiles.RemoveFile(Index);
      except
        on E: EFileError do ;
      end;
    end;
  end;
  All := TList<string>.Create();
  All.AddRange(APaths);
  for P in APartial.Keys() do
    All.Add(P);
  R := FRunner.Run(FGit, WithPaths(GitArgs(['reset', '-q', '--']), All));
  if R.ExitCode <> 0 then
    raise EVcsError.Create('Committed, but git reset failed: ' + Trim(AllOutput(R)));
end;

procedure TGitRepository.Commit(const AMessage: string; APaths: TList<string>; AAmend: Boolean;
  APartial: TDictionary<string, string> = nil);
var
  S: TVcsStatus;
  Added, Paths: TList<string>;
  P, Original: string;
  A: TArgs;
  R: TProcessResult;
begin
  if (APaths.Count = 0) and not AAmend and ((APartial = nil) or (APartial.Count = 0)) then
    raise EVcsError.Create('No files chosen to commit');
  S := Status();
  Added := TList<string>.Create();
  Paths := TList<string>.Create();
  for P in APaths do
  begin
    if S.StateOf(P) = vfsUntracked then
      Added.Add(P);
    Paths.Add(P);
  end;
  for P in APaths do
  begin
    Original := S.OriginalPath(P);
    if (Original <> '') and (Paths.IndexOf(Original) < 0) then
      Paths.Add(Original);
  end;
  if (APartial <> nil) and (APartial.Count > 0) then
  begin
    for P in APartial.Keys() do
    begin
      Original := S.OriginalPath(P);
      if (Original <> '') and (Paths.IndexOf(Original) < 0) then
        Paths.Add(Original);
    end;
    CommitPartly(AMessage, Paths, AAmend, S.Branch.Oid <> '', APartial);
    Exit;
  end;
  GitPaths('git add', ['add', '--'], Added);
  if AAmend then
    A := GitArgs(['commit', '--only', '-F', '-', '--amend', '--'])
  else
    A := GitArgs(['commit', '--only', '-F', '-', '--']);
  R := FRunner.RunInput(FGit, WithPaths(A, Paths), AMessage);
  if R.ExitCode <> 0 then
    raise EVcsError.Create(Trim(AllOutput(R)));
end;

function TGitRepository.HeadMessage(): string;
var
  R: TProcessResult;
begin
  R := Git(['log', '-1', '--format=%B', 'HEAD', '--']);
  if R.ExitCode <> 0 then
    Exit('');
  Result := TrimRight(R.Output);
end;

procedure TGitRepository.Rollback(APaths: TList<string>);
var
  S: TVcsStatus;
  Restore, Unstage: TList<string>;
  P, Original: string;
begin
  S := Status();
  Restore := TList<string>.Create();
  Unstage := TList<string>.Create();
  for P in APaths do
    case S.StateOf(P) of
      vfsUntracked, vfsIgnored, vfsUnmodified: ;
      vfsAdded:
        Unstage.Add(P);
      vfsRenamed:
        begin
          Unstage.Add(P);
          Original := S.OriginalPath(P);
          if Original <> '' then
            Restore.Add(Original);
        end;
    else
      Restore.Add(P);
    end;
  GitPaths('git restore', ['restore', '--source=HEAD', '--staged', '--worktree', '--'], Restore);
  GitPaths('git rm', ['rm', '--cached', '--force', '--quiet', '--'], Unstage);
end;

function TGitRepository.Remotes(): TList<string>;
var
  R: TProcessResult;
  I, Start: Int;
  Line: string;
begin
  Result := TList<string>.Create();
  R := Git(['remote']);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git remote failed: ' + Trim(AllOutput(R)));
  Start := 0;
  for I := 0 to Length(R.Output) do
    if (I = Length(R.Output)) or (R.Output[I] = 10) then
    begin
      Line := Trim(Copy(R.Output, Start, I - Start));
      if Line <> '' then
        Result.Add(Line);
      Start := I + 1;
    end;
end;

const
  NetworkEnv: array[0..0] of string = ('GIT_TERMINAL_PROMPT=0');

procedure TGitRepository.Fetch();
begin
  GitEnv(GitArgs(['fetch', '--all', '--prune']), Args(NetworkEnv));
end;

procedure TGitRepository.Pull();
begin
  GitEnv(GitArgs(['pull', '--ff-only']), Args(NetworkEnv));
end;

function TGitRepository.PushTarget(const ABranch: TVcsBranch; out ARemote, ARemoteBranch: string;
  out ANew: Boolean): Boolean;
var
  L: TList<string>;
  I: Int;
begin
  ARemote := '';
  ARemoteBranch := '';
  ANew := False;
  L := Remotes();
  if ABranch.Upstream <> '' then
  begin
    { The longest remote name the upstream starts with (a remote's name
      may hold a '/'). }
    for I := 0 to L.Count - 1 do
      if StartsStr(L[I] + '/', ABranch.Upstream) and (Length(L[I]) > Length(ARemote)) then
        ARemote := L[I];
    if ARemote <> '' then
    begin
      ARemoteBranch := Copy(ABranch.Upstream, Length(ARemote) + 1, Length(ABranch.Upstream) - Length(ARemote) - 1);
      Exit(True);
    end;
  end;
  if L.Count = 0 then
    Exit(False);
  if L.IndexOf('origin') >= 0 then
    ARemote := 'origin'
  else
    ARemote := L[0];
  ARemoteBranch := ABranch.Head;
  ANew := True;
  Result := True;
end;

function TGitRepository.Outgoing(const ABranch: TVcsBranch; AMax: Int): TList<TCommit>;
var
  R: TProcessResult;
begin
  if ABranch.Upstream <> '' then
    R := Git(['log', '--date=raw', '-n', IntToStr(AMax), LogFormat, ABranch.Upstream + '..HEAD', '--'])
  else
    R := Git(['log', '--date=raw', '-n', IntToStr(AMax), LogFormat, 'HEAD', '--not', '--remotes', '--']);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git log failed: ' + Trim(AllOutput(R)));
  Result := ParseLog(R.Output);
end;

procedure TGitRepository.Push(const ABranch: TVcsBranch; AForce: Boolean);
var
  Remote, Target: string;
  New: Boolean;
  A: TList<string>;
begin
  if ABranch.Detached or (ABranch.Head = '') then
    raise EVcsError.Create('HEAD is detached: check out a branch to push it');
  if not PushTarget(ABranch, Remote, Target, New) then
    raise EVcsError.Create('No remote to push to');
  A := TList<string>.Create();
  A.Add('push');
  if AForce then
    A.Add('--force-with-lease');
  if New then
    A.Add('--set-upstream');
  A.Add(Remote);
  A.Add('HEAD:' + Target);
  GitEnv(WithPaths(GitArgs([]), A), Args(NetworkEnv));
end;

function TGitRepository.Branches(): TList<TGitBranch>;
var
  R: TProcessResult;
  I, Start: Int;
  Line, Ref: string;
  Parts: TList<string>;
  B: TGitBranch;
  Local, Remote: TList<TGitBranch>;

  function Fields(const S: string): TList<string>;
  var
    K, From: Int;
  begin
    Result := TList<string>.Create();
    From := 0;
    for K := 0 to Length(S) do
      if (K = Length(S)) or (S[K] = 9) then
      begin
        Result.Add(Copy(S, From, K - From));
        From := K + 1;
      end;
  end;

begin
  R := Git(['for-each-ref', '--format=%(HEAD)%09%(refname)%09%(upstream:short)', 'refs/heads', 'refs/remotes']);
  if R.ExitCode <> 0 then
    raise EVcsError.Create('git for-each-ref failed: ' + Trim(AllOutput(R)));
  Local := TList<TGitBranch>.Create();
  Remote := TList<TGitBranch>.Create();
  Start := 0;
  for I := 0 to Length(R.Output) do
    if (I = Length(R.Output)) or (R.Output[I] = 10) then
    begin
      Line := Copy(R.Output, Start, I - Start);
      Start := I + 1;
      Parts := Fields(Line);
      if Parts.Count < 3 then
        Continue;
      Ref := Parts[1];
      B.Current := Parts[0] = '*';
      B.Upstream := Parts[2];
      if StartsStr('refs/heads/', Ref) then
      begin
        B.Name := Copy(Ref, 11, Length(Ref) - 11);
        B.Remote := False;
        Local.Add(B);
      end
      else if StartsStr('refs/remotes/', Ref) and not EndsStr('/HEAD', Ref) then
      begin
        B.Name := Copy(Ref, 13, Length(Ref) - 13);
        B.Remote := True;
        B.Upstream := '';
        Remote.Add(B);
      end;
    end;
  Result := Local;
  Result.AddRange(Remote);
end;

procedure TGitRepository.Checkout(const AName: string; ARemote: Boolean);
begin
  if ARemote then
    GitEnv(GitArgs(['switch', '--track', AName]), nil)
  else
    GitEnv(GitArgs(['switch', AName]), nil);
end;

procedure TGitRepository.NewBranch(const AName, AFrom: string; ACheckout: Boolean);
begin
  if ACheckout then
    GitEnv(GitArgs(['switch', '--create', AName, AFrom]), nil)
  else
    GitEnv(GitArgs(['branch', AName, AFrom]), nil);
end;

procedure TGitRepository.RenameBranch(const AOld, ANew: string);
begin
  GitEnv(GitArgs(['branch', '--move', AOld, ANew]), nil);
end;

procedure TGitRepository.DeleteBranch(const AName: string; AForce: Boolean);
begin
  if AForce then
    GitEnv(GitArgs(['branch', '--delete', '--force', AName]), nil)
  else
    GitEnv(GitArgs(['branch', '--delete', AName]), nil);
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
