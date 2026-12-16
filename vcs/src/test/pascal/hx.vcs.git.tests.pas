{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.git.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.process, hx.core.memfs, hx.vcs.status, hx.vcs.log, hx.vcs.blame, hx.vcs.git;

type
  { Answers each command line (arguments joined by spaces) with a scripted
    result; an unscripted one exits 128, as git does for a bad request. }
  TScriptedRunner = class(IProcessRunner)
  public
    Answers: TDictionary<string, TProcessResult>;
    Log: TList<string>;
    { What each RunInput was given, in order. }
    Inputs: TList<string>;
    constructor Create();
    procedure Answer(const AArgs: string; AExitCode: Int; const AOutput: string);
    procedure AnswerError(const AArgs: string; AExitCode: Int; const AOutput, AError: string);
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
    function RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
    { Logged with the variables first, as a shell would show them. }
    function RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
      const AEnv: TArgs): TProcessResult;
  end;

  TGitRepositoryTests = class(TTestCase)
  published
    procedure TestDiscoverFindsTheTopLevel;
    procedure TestDiscoverKeepsTheCallersSpelling;
    procedure TestDiscoverOutsideARepository;
    procedure TestStatus;
    procedure TestStatusFailureRaises;
    procedure TestHeadContent;
    procedure TestHeadContentOfANewFile;
    { A file's text in any revision (a commit's, its parent's). }
    procedure TestFileAt;
    procedure TestRelativePath;
    procedure TestBlame;
    procedure TestBlameFailureRaises;
    procedure TestLog;
    { A file's history follows it through renames; a folder's cannot. }
    procedure TestFileLog;
    procedure TestCommits;
    procedure TestCommitFiles;
    procedure TestCommitFilesOfARootCommit;
    { Only the chosen files are committed, as they are on disk, whatever
      the index holds (--only); an untracked one is added first, a renamed
      one takes its original path along; the message goes in on stdin. }
    procedure TestCommitTheChosenFiles;
    procedure TestAmendTheMessageAlone;
    procedure TestNothingToCommitRaises;
    { A hook's refusal, a missing identity: git's own words. }
    procedure TestCommitFailureSaysWhatGitSaid;
    procedure TestHeadMessage;
    { Files go back to HEAD in the index and on disk; an added file leaves
      the index and stays on disk; an untracked one is left alone. }
    procedure TestRollback;
    procedure TestRollbackFailureRaises;
    { Some of a file's changes: its text to commit goes into a temporary
      index made from HEAD, with the whole files; that index is committed,
      the real one keeps whatever else it held (the committed files reset
      to the new HEAD), and the temporary one is removed. }
    procedure TestCommitPartOfAFile;
    procedure TestPartialCommitFailureLeavesTheIndex;
    { Fetch, pull and push never ask for a password (no terminal to ask
      on): git fails and says why. }
    procedure TestFetch;
    { Pull moves the branch to its upstream only when it fast-forwards. }
    procedure TestPull;
    procedure TestNetworkFailureSaysWhatGitSaid;
    { A branch pushes to its upstream; one with none to the same name on
      origin (else the first remote), which becomes its upstream. }
    procedure TestPushTarget;
    procedure TestPush;
    procedure TestPushANewBranch;
    procedure TestPushNeedsARemoteAndABranch;
    { The commits a push would send: those the upstream lacks, or with no
      upstream, those on no remote branch. }
    procedure TestOutgoing;
    { The local branches (the current one marked, each with its upstream)
      and the remote ones, without a remote's HEAD. }
    procedure TestBranches;
    { A local branch is switched to; a remote one gets a local branch
      tracking it, as IntelliJ IDEA's Checkout does. }
    procedure TestCheckout;
    procedure TestNewRenameAndDeleteBranch;
    procedure TestBranchFailureSaysWhatGitSaid;
  end;

implementation

constructor TScriptedRunner.Create();
begin
  Answers := TDictionary<string, TProcessResult>.Create();
  Log := TList<string>.Create();
  Inputs := TList<string>.Create();
end;

procedure TScriptedRunner.AnswerError(const AArgs: string; AExitCode: Int; const AOutput, AError: string);
var
  R: TProcessResult;
begin
  R.ExitCode := AExitCode;
  R.Output := AOutput;
  R.Error := AError;
  Answers[AArgs] := R;
end;

function TScriptedRunner.RunInput(const AExecutable: string; const AArgs: TArgs; const AInput: string): TProcessResult;
begin
  Inputs.Add(AInput);
  Result := Run(AExecutable, AArgs);
end;

function TScriptedRunner.RunEnv(const AExecutable: string; const AArgs: TArgs; const AInput: string;
  const AEnv: TArgs): TProcessResult;
begin
  Inputs.Add(AInput);
  Result := Run(AExecutable, AArgs);
  Log[Log.Count - 1] := JoinArgs(AEnv) + ' ' + Log[Log.Count - 1];
end;

procedure TScriptedRunner.Answer(const AArgs: string; AExitCode: Int; const AOutput: string);
var
  R: TProcessResult;
begin
  R.ExitCode := AExitCode;
  R.Output := AOutput;
  R.Error := '';
  Answers[AArgs] := R;
end;

function TScriptedRunner.Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
var
  Line: string;
begin
  Line := JoinArgs(AArgs);
  Log.Add(AExecutable + ' ' + Line);
  if Answers.ContainsKey(Line) then
    Result := Answers[Line]
  else
  begin
    Result.ExitCode := 128;
    Result.Output := '';
    Result.Error := 'fatal: unscripted';
  end;
end;

procedure TGitRepositoryTests.TestDiscoverFindsTheTopLevel;
var
  R: TScriptedRunner;
begin
  R := TScriptedRunner.Create();
  R.Answer('-C /w/proj/src/main rev-parse --show-prefix', 0, 'src/main/' + #10);
  R.Answer('-C /w/proj rev-parse --show-prefix', 0, #10);
  AssertEquals('/w/proj', TGitRepository.Discover(R, 'git', '/w/proj/src/main'));
  AssertEquals('git -C /w/proj/src/main rev-parse --show-prefix', R.Log[0]);
  AssertEquals('the top level itself', '/w/proj', TGitRepository.Discover(R, 'git', '/w/proj'));
  AssertEquals('a trailing separator', '/w/proj', TGitRepository.Discover(R, 'git', '/w/proj/'));
end;

{ git resolves symbolic links in --show-toplevel (macOS's /var is
  /private/var, FreeBSD's /home is /usr/home): the root keeps the
  caller's spelling, so the IDE's paths fall inside it. }
procedure TGitRepositoryTests.TestDiscoverKeepsTheCallersSpelling;
var
  R: TScriptedRunner;
begin
  R := TScriptedRunner.Create();
  R.Answer('-C /home/me/proj/src rev-parse --show-toplevel', 0, '/usr/home/me/proj' + #10);
  R.Answer('-C /home/me/proj/src rev-parse --show-prefix', 0, 'src/' + #10);
  AssertEquals('/home/me/proj', TGitRepository.Discover(R, 'git', '/home/me/proj/src'));
end;

procedure TGitRepositoryTests.TestDiscoverOutsideARepository;
var
  R: TScriptedRunner;
begin
  R := TScriptedRunner.Create();
  AssertEquals('', TGitRepository.Discover(R, 'git', '/tmp/x'));
end;

procedure TGitRepositoryTests.TestStatus;
var
  R: TScriptedRunner;
  G: TGitRepository;
  S: TVcsStatus;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj status --porcelain=v2 -z --branch --untracked-files=all', 0,
    '# branch.head main' + #0 + '1 .M N... 100644 100644 100644 a a src/a.pas' + #0);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  S := G.Status();
  AssertEquals('main', S.Branch.Head);
  AssertTrue(vfsModified = S.StateOf('src/a.pas'));
end;

procedure TGitRepositoryTests.TestStatusFailureRaises;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Raised: Boolean;
begin
  R := TScriptedRunner.Create();
  G := TGitRepository.Create(R, 'git', '/w/proj');
  Raised := False;
  try
    G.Status();
  except
    on E: EVcsError do
      Raised := Pos('unscripted', E.Message) >= 0;
  end;
  AssertTrue(Raised);
end;

procedure TGitRepositoryTests.TestHeadContent;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Text: string;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj show HEAD:src/a b.pas', 0, 'old text' + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  AssertTrue(G.HeadContent('src/a b.pas', Text));
  AssertEquals('old text' + #10, Text);
end;

procedure TGitRepositoryTests.TestHeadContentOfANewFile;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Text: string;
begin
  R := TScriptedRunner.Create();
  G := TGitRepository.Create(R, 'git', '/w/proj');
  Text := 'stale';
  AssertFalse(G.HeadContent('src/new.pas', Text));
  AssertEquals('', Text);
end;

procedure TGitRepositoryTests.TestFileAt;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Text: string;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj show 3f2a9c1:src/a.pas', 0, 'then' + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  AssertTrue(G.FileAt('3f2a9c1', 'src/a.pas', Text));
  AssertEquals('then' + #10, Text);
  Text := 'stale';
  AssertFalse('not in that revision', G.FileAt('3f2a9c1', 'src/b.pas', Text));
  AssertEquals('', Text);
end;

procedure TGitRepositoryTests.TestRelativePath;
var
  G: TGitRepository;
begin
  G := TGitRepository.Create(TScriptedRunner.Create(), 'git', '/w/proj');
  AssertEquals('src/a.pas', G.RelativePath('/w/proj/src/a.pas'));
  AssertEquals('', G.RelativePath('/w/other/a.pas'));
  AssertEquals('', G.RelativePath('/w/project/a.pas'));
  AssertEquals('/w/proj/src/a.pas', G.AbsolutePath('src/a.pas'));
end;

const
  Sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  Rec = 'aaaa' + #31 + 'bbbb' + #31 + 'Ann' + #31 + 'a@x' + #31 + '100 +0000' + #31 + 'C' + #31 + 'c@x' + #31 +
    '100 +0000' + #31 + 'HEAD -> main' + #31 + 'Subject' + #31 + 'Body' + #10 + #30 + #10;

{ The file as HEAD has it: the editor's lines are mapped onto it. }
procedure TGitRepositoryTests.TestBlame;
var
  R: TScriptedRunner;
  B: TBlame;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj blame --porcelain HEAD -- src/a b.pas', 0,
    Sha + ' 1 1 1' + #10 + 'author Ann' + #10 + 'summary First' + #10 + 'filename src/a b.pas' + #10 + #9 + 'x' + #10);
  B := TGitRepository.Create(R, 'git', '/w/proj').Blame('src/a b.pas');
  AssertEquals(1, B.Lines.Count);
  AssertEquals('Ann', B.Lines[0].Author);
end;

procedure TGitRepositoryTests.TestBlameFailureRaises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TGitRepository.Create(TScriptedRunner.Create(), 'git', '/w/proj').Blame('new.pas');
  except
    on E: EVcsError do
      Raised := True;
  end;
  AssertTrue('a file HEAD does not have', Raised);
end;

{ The branches, remote branches and tags, and HEAD (detached or not): not
  the stash's refs. }
procedure TGitRepositoryTests.TestLog;
var
  R: TScriptedRunner;
  L: TList<TCommit>;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj log --date-order --date=raw -n 500 ' + LogFormat +
    ' --branches --remotes --tags HEAD --', 0, Rec);
  L := TGitRepository.Create(R, 'git', '/w/proj').Log(500);
  AssertEquals(1, L.Count);
  AssertEquals('Body', L[0].Body);
end;

procedure TGitRepositoryTests.TestFileLog;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj log --date=raw -n 500 ' + LogFormat +
    ' --follow -- src/App.pas', 0, Rec);
  R.Answer('--no-optional-locks -C /w/proj log --date=raw -n 500 ' + LogFormat + ' -- src', 0, Rec);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  AssertEquals('a file', 1, G.FileLog('src/App.pas', True, 500).Count);
  AssertEquals('a folder', 1, G.FileLog('src', False, 500).Count);
  AssertEquals(2, R.Log.Count);
end;

procedure TGitRepositoryTests.TestCommits;
var
  R: TScriptedRunner;
  L: TList<TCommit>;
  H: TList<string>;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj log --no-walk=unsorted --date=raw ' + LogFormat + ' aaaa cccc --', 0, Rec);
  H := TList<string>.Create();
  H.Add('aaaa');
  H.Add('cccc');
  L := TGitRepository.Create(R, 'git', '/w/proj').Commits(H);
  AssertEquals(1, L.Count);
  AssertEquals('none asked for, none run', 0,
    TGitRepository.Create(R, 'git', '/w/proj').Commits(TList<string>.Create()).Count);
  AssertEquals(1, R.Log.Count);
end;

procedure TGitRepositoryTests.TestCommitFiles;
var
  R: TScriptedRunner;
  F: TList<TCommitFile>;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj diff --name-status -z -M bbbb aaaa --', 0,
    'M' + #0 + 'a.pas' + #0);
  F := TGitRepository.Create(R, 'git', '/w/proj').CommitFiles('aaaa', 'bbbb');
  AssertEquals(1, F.Count);
  AssertEquals('a.pas', F[0].Path);
end;

procedure TGitRepositoryTests.TestCommitFilesOfARootCommit;
var
  R: TScriptedRunner;
  F: TList<TCommitFile>;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj diff-tree --root -r --no-commit-id --name-status -z -M aaaa --', 0,
    'A' + #0 + 'a.pas' + #0);
  F := TGitRepository.Create(R, 'git', '/w/proj').CommitFiles('aaaa', '');
  AssertEquals(1, F.Count);
  AssertTrue(F[0].Kind = cfAdded);
end;

const
  GitStatusArgs = '--no-optional-locks -C /w/proj status --porcelain=v2 -z --branch --untracked-files=all';
  Changed =
    '# branch.head main' + #0 +
    '1 .M N... 100644 100644 100644 aaa aaa src/a.pas' + #0 +
    '1 .D N... 100644 100644 000000 aaa aaa src/e.pas' + #0 +
    '1 A. N... 000000 100644 100644 000 bbb src/c.pas' + #0 +
    '2 R. N... 100644 100644 100644 aaa aaa R100 src/new name.pas' + #0 + 'src/old.pas' + #0 +
    '? notes/n.txt' + #0;

function PathList(const A: array of string): TList<string>;
var
  S: string;
begin
  Result := TList<string>.Create();
  for S in A do
    Result.Add(S);
end;

procedure TGitRepositoryTests.TestCommitTheChosenFiles;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer(GitStatusArgs, 0, Changed);
  R.Answer('--no-optional-locks -C /w/proj add -- notes/n.txt', 0, '');
  R.Answer('--no-optional-locks -C /w/proj commit --only -F - -- src/a.pas notes/n.txt src/new name.pas src/old.pas',
    0, '[main 1a2b3c4] Fix it' + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Commit('Fix it' + #10 + #10 + 'Because.' + #10, PathList(['src/a.pas', 'notes/n.txt', 'src/new name.pas']), False);
  AssertEquals(3, R.Log.Count);
  AssertEquals('git ' + GitStatusArgs, R.Log[0]);
  AssertEquals('git --no-optional-locks -C /w/proj add -- notes/n.txt', R.Log[1]);
  AssertEquals(1, R.Inputs.Count);
  AssertEquals('the message on stdin', 'Fix it' + #10 + #10 + 'Because.' + #10, R.Inputs[0]);
end;

procedure TGitRepositoryTests.TestAmendTheMessageAlone;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer(GitStatusArgs, 0, Changed);
  R.Answer('--no-optional-locks -C /w/proj commit --only -F - --amend --', 0, '');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Commit('Better words', TList<string>.Create(), True);
  AssertEquals('git --no-optional-locks -C /w/proj commit --only -F - --amend --', R.Log[R.Log.Count - 1]);
  AssertEquals('Better words', R.Inputs[0]);
end;

procedure TGitRepositoryTests.TestNothingToCommitRaises;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Raised: Boolean;
begin
  R := TScriptedRunner.Create();
  G := TGitRepository.Create(R, 'git', '/w/proj');
  Raised := False;
  try
    G.Commit('Nothing', TList<string>.Create(), False);
  except
    on EVcsError do
      Raised := True;
  end;
  AssertTrue(Raised);
  AssertEquals('git is not asked', 0, R.Inputs.Count);
end;

procedure TGitRepositoryTests.TestCommitFailureSaysWhatGitSaid;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Msg: string;
begin
  R := TScriptedRunner.Create();
  R.Answer(GitStatusArgs, 0, Changed);
  R.AnswerError('--no-optional-locks -C /w/proj commit --only -F - -- src/a.pas', 1,
    'Checking style...' + #10, 'pre-commit: trailing whitespace in src/a.pas' + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  Msg := '';
  try
    G.Commit('Fix it', PathList(['src/a.pas']), False);
  except
    on E: EVcsError do
      Msg := E.Message;
  end;
  AssertTrue(Msg, Pos('pre-commit: trailing whitespace in src/a.pas', Msg) >= 0);
  AssertTrue(Msg, Pos('Checking style...', Msg) >= 0);
end;

procedure TGitRepositoryTests.TestHeadMessage;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj log -1 --format=%B HEAD --', 0, 'Fix it' + #10 + #10 + 'Because.' + #10 + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  AssertEquals('Fix it' + #10 + #10 + 'Because.', G.HeadMessage());
  AssertEquals('none before the first commit', '', TGitRepository.Create(TScriptedRunner.Create(), 'git', '/w/proj').HeadMessage());
end;

procedure TGitRepositoryTests.TestRollback;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer(GitStatusArgs, 0, Changed);
  R.Answer('--no-optional-locks -C /w/proj restore --source=HEAD --staged --worktree -- src/a.pas src/e.pas src/old.pas', 0, '');
  R.Answer('--no-optional-locks -C /w/proj rm --cached --force --quiet -- src/c.pas src/new name.pas', 0, '');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Rollback(PathList(['src/a.pas', 'src/e.pas', 'src/c.pas', 'src/new name.pas', 'notes/n.txt']));
  AssertEquals(3, R.Log.Count);
  AssertEquals('git --no-optional-locks -C /w/proj restore --source=HEAD --staged --worktree -- src/a.pas src/e.pas src/old.pas', R.Log[1]);
  AssertEquals('git --no-optional-locks -C /w/proj rm --cached --force --quiet -- src/c.pas src/new name.pas', R.Log[2]);
end;

procedure TGitRepositoryTests.TestRollbackFailureRaises;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Msg: string;
begin
  R := TScriptedRunner.Create();
  R.Answer(GitStatusArgs, 0, Changed);
  R.AnswerError('--no-optional-locks -C /w/proj restore --source=HEAD --staged --worktree -- src/a.pas', 128, '',
    'fatal: Unable to create index.lock: File exists' + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  Msg := '';
  try
    G.Rollback(PathList(['src/a.pas']));
  except
    on E: EVcsError do
      Msg := E.Message;
  end;
  AssertTrue(Msg, Pos('index.lock', Msg) >= 0);
end;

const
  Idx = '/w/proj/.git/hexagram-commit-index';
  InIdx = 'GIT_INDEX_FILE=' + Idx + ' git --no-optional-locks -C /w/proj ';

function PartialRunner(): TScriptedRunner;
begin
  Result := TScriptedRunner.Create();
  Result.Answer(GitStatusArgs, 0, '# branch.oid ' + Sha + #0 + Changed);
  Result.Answer('--no-optional-locks -C /w/proj rev-parse --absolute-git-dir', 0, '/w/proj/.git' + #10);
  Result.Answer('--no-optional-locks -C /w/proj read-tree HEAD', 0, '');
  Result.Answer('--no-optional-locks -C /w/proj add -A -- notes/n.txt src/new name.pas src/old.pas', 0, '');
  Result.Answer('--no-optional-locks -C /w/proj hash-object -w --stdin --path=src/a.pas', 0, 'cccc' + #10);
  Result.Answer('--no-optional-locks -C /w/proj ls-files -s -- src/a.pas', 0, '100755 aaa 0' + #9 + 'src/a.pas' + #10);
  Result.Answer('--no-optional-locks -C /w/proj update-index --add --cacheinfo 100755,cccc,src/a.pas', 0, '');
  Result.Answer('--no-optional-locks -C /w/proj reset -q -- notes/n.txt src/new name.pas src/old.pas src/a.pas', 0, '');
end;

procedure TGitRepositoryTests.TestCommitPartOfAFile;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Fs: TMemoryFileSystem;
  Partial: TDictionary<string, string>;
begin
  R := PartialRunner();
  R.Answer('--no-optional-locks -C /w/proj commit -F -', 0, '');
  Fs := TMemoryFileSystem.Create();
  Fs.AddFile(Idx, 'index');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Files := Fs;
  Partial := TDictionary<string, string>.Create();
  Partial['src/a.pas'] := 'part of it';
  G.Commit('Part', PathList(['notes/n.txt', 'src/new name.pas']), False, Partial);
  AssertTrue('HEAD in a temporary index', R.Log.IndexOf(InIdx + 'read-tree HEAD') >= 0);
  AssertTrue('the whole files', R.Log.IndexOf(InIdx + 'add -A -- notes/n.txt src/new name.pas src/old.pas') >= 0);
  AssertTrue('the text to commit',
    R.Log.IndexOf('git --no-optional-locks -C /w/proj hash-object -w --stdin --path=src/a.pas') >= 0);
  AssertTrue('on stdin', R.Inputs.IndexOf('part of it') >= 0);
  AssertTrue('with its mode', R.Log.IndexOf(InIdx + 'update-index --add --cacheinfo 100755,cccc,src/a.pas') >= 0);
  AssertTrue('committed', R.Log.IndexOf(InIdx + 'commit -F -') >= 0);
  AssertEquals('the message', 'Part', R.Inputs[R.Inputs.Count - 1]);
  AssertEquals('the real index follows', 'git --no-optional-locks -C /w/proj reset -q -- notes/n.txt src/new name.pas src/old.pas src/a.pas',
    R.Log[R.Log.Count - 1]);
  AssertFalse('the temporary index removed', Fs.Exists(Idx));
end;

procedure TGitRepositoryTests.TestPartialCommitFailureLeavesTheIndex;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Fs: TMemoryFileSystem;
  Partial: TDictionary<string, string>;
  Raised: string;
begin
  R := PartialRunner();
  R.AnswerError('--no-optional-locks -C /w/proj commit -F -', 1, '', 'pre-commit hook said no' + #10);
  Fs := TMemoryFileSystem.Create();
  Fs.AddFile(Idx, 'index');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Files := Fs;
  Partial := TDictionary<string, string>.Create();
  Partial['src/a.pas'] := 'part of it';
  Raised := '';
  try
    G.Commit('Part', PathList(['notes/n.txt', 'src/new name.pas']), False, Partial);
  except
    on E: EVcsError do
      Raised := E.Message;
  end;
  AssertEquals('git''s words', 'pre-commit hook said no', Raised);
  AssertTrue('the real index untouched', Pos('reset', R.Log[R.Log.Count - 1]) < 0);
  AssertFalse('the temporary index removed', Fs.Exists(Idx));
end;

const
  Net = 'GIT_TERMINAL_PROMPT=0 git --no-optional-locks -C /w/proj ';

function Branch(const AHead, AUpstream: string): TVcsBranch;
begin
  Result.Head := AHead;
  Result.Detached := AHead = '';
  Result.Oid := Sha;
  Result.Upstream := AUpstream;
  Result.Ahead := 0;
  Result.Behind := 0;
end;

procedure TGitRepositoryTests.TestFetch;
var
  R: TScriptedRunner;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj fetch --all --prune', 0, '');
  TGitRepository.Create(R, 'git', '/w/proj').Fetch();
  AssertEquals(Net + 'fetch --all --prune', R.Log[0]);
end;

procedure TGitRepositoryTests.TestPull;
var
  R: TScriptedRunner;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj pull --ff-only', 0, 'Fast-forward' + #10);
  TGitRepository.Create(R, 'git', '/w/proj').Pull();
  AssertEquals(Net + 'pull --ff-only', R.Log[0]);
end;

procedure TGitRepositoryTests.TestNetworkFailureSaysWhatGitSaid;
var
  R: TScriptedRunner;
  Raised: string;
begin
  R := TScriptedRunner.Create();
  R.AnswerError('--no-optional-locks -C /w/proj pull --ff-only', 128, '',
    'fatal: Not possible to fast-forward, aborting.' + #10);
  Raised := '';
  try
    TGitRepository.Create(R, 'git', '/w/proj').Pull();
  except
    on E: EVcsError do
      Raised := E.Message;
  end;
  AssertEquals('fatal: Not possible to fast-forward, aborting.', Raised);
end;

procedure TGitRepositoryTests.TestPushTarget;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Remote, Target: string;
  New: Boolean;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj remote', 0, 'github' + #10 + 'origin' + #10);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  AssertTrue(G.PushTarget(Branch('main', 'github/trunk'), Remote, Target, New));
  AssertEquals('the upstream''s remote', 'github', Remote);
  AssertEquals('and branch', 'trunk', Target);
  AssertFalse(New);
  AssertTrue(G.PushTarget(Branch('topic', ''), Remote, Target, New));
  AssertEquals('origin first', 'origin', Remote);
  AssertEquals('the same name', 'topic', Target);
  AssertTrue('a new branch there', New);
  R.Answer('--no-optional-locks -C /w/proj remote', 0, 'github' + #10);
  AssertTrue(G.PushTarget(Branch('topic', ''), Remote, Target, New));
  AssertEquals('else the first', 'github', Remote);
end;

procedure TGitRepositoryTests.TestPush;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj remote', 0, 'origin' + #10);
  R.Answer('--no-optional-locks -C /w/proj push origin HEAD:main', 0, '');
  R.Answer('--no-optional-locks -C /w/proj push --force-with-lease origin HEAD:main', 0, '');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Push(Branch('main', 'origin/main'), False);
  AssertEquals(Net + 'push origin HEAD:main', R.Log[R.Log.Count - 1]);
  G.Push(Branch('main', 'origin/main'), True);
  AssertEquals('forced, but not over work it has not seen', Net + 'push --force-with-lease origin HEAD:main',
    R.Log[R.Log.Count - 1]);
end;

procedure TGitRepositoryTests.TestPushANewBranch;
var
  R: TScriptedRunner;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj remote', 0, 'origin' + #10);
  R.Answer('--no-optional-locks -C /w/proj push --set-upstream origin HEAD:topic', 0, '');
  TGitRepository.Create(R, 'git', '/w/proj').Push(Branch('topic', ''), False);
  AssertEquals(Net + 'push --set-upstream origin HEAD:topic', R.Log[R.Log.Count - 1]);
end;

procedure TGitRepositoryTests.TestPushNeedsARemoteAndABranch;
var
  R: TScriptedRunner;
  G: TGitRepository;
  Raised: string;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj remote', 0, '');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  Raised := '';
  try
    G.Push(Branch('main', ''), False);
  except
    on E: EVcsError do
      Raised := E.Message;
  end;
  AssertEquals('No remote to push to', Raised);
  Raised := '';
  try
    G.Push(Branch('', ''), False);
  except
    on E: EVcsError do
      Raised := E.Message;
  end;
  AssertEquals('HEAD is detached: check out a branch to push it', Raised);
end;

procedure TGitRepositoryTests.TestOutgoing;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj log --date=raw -n 100 ' + LogFormat + ' origin/main..HEAD --', 0, Rec);
  R.Answer('--no-optional-locks -C /w/proj log --date=raw -n 100 ' + LogFormat + ' HEAD --not --remotes --', 0,
    Rec + Rec);
  G := TGitRepository.Create(R, 'git', '/w/proj');
  AssertEquals(1, G.Outgoing(Branch('main', 'origin/main'), 100).Count);
  AssertEquals('Subject', G.Outgoing(Branch('main', 'origin/main'), 100)[0].Subject);
  AssertEquals('no upstream: on no remote', 2, G.Outgoing(Branch('topic', ''), 100).Count);
end;

const
  ForEachRef = '--no-optional-locks -C /w/proj for-each-ref --format=%(HEAD)%09%(refname)%09%(upstream:short) refs/heads refs/remotes';

procedure TGitRepositoryTests.TestBranches;
var
  R: TScriptedRunner;
  L: TList<TGitBranch>;
begin
  R := TScriptedRunner.Create();
  R.Answer(ForEachRef, 0,
    '*' + #9 + 'refs/heads/main' + #9 + 'origin/main' + #10 +
    ' ' + #9 + 'refs/heads/topic/x' + #9 + '' + #10 +
    ' ' + #9 + 'refs/remotes/origin/HEAD' + #9 + '' + #10 +
    ' ' + #9 + 'refs/remotes/origin/main' + #9 + '' + #10 +
    ' ' + #9 + 'refs/remotes/origin/fix' + #9 + '' + #10);
  L := TGitRepository.Create(R, 'git', '/w/proj').Branches();
  AssertEquals(4, L.Count);
  AssertEquals('main', L[0].Name);
  AssertTrue('the current one', L[0].Current);
  AssertEquals('origin/main', L[0].Upstream);
  AssertFalse(L[0].Remote);
  AssertEquals('a name with a slash', 'topic/x', L[1].Name);
  AssertFalse(L[1].Current);
  AssertEquals('origin/main', L[2].Name);
  AssertTrue(L[2].Remote);
  AssertEquals('origin/fix', L[3].Name);
end;

procedure TGitRepositoryTests.TestCheckout;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj switch topic', 0, '');
  R.Answer('--no-optional-locks -C /w/proj switch --track origin/fix', 0, '');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.Checkout('topic', False);
  AssertEquals('git --no-optional-locks -C /w/proj switch topic', R.Log[0]);
  G.Checkout('origin/fix', True);
  AssertEquals('git --no-optional-locks -C /w/proj switch --track origin/fix', R.Log[1]);
end;

procedure TGitRepositoryTests.TestNewRenameAndDeleteBranch;
var
  R: TScriptedRunner;
  G: TGitRepository;
begin
  R := TScriptedRunner.Create();
  R.Answer('--no-optional-locks -C /w/proj switch --create feature HEAD', 0, '');
  R.Answer('--no-optional-locks -C /w/proj branch feature origin/fix', 0, '');
  R.Answer('--no-optional-locks -C /w/proj branch --move topic topic2', 0, '');
  R.Answer('--no-optional-locks -C /w/proj branch --delete topic2', 0, '');
  R.Answer('--no-optional-locks -C /w/proj branch --delete --force topic2', 0, '');
  G := TGitRepository.Create(R, 'git', '/w/proj');
  G.NewBranch('feature', 'HEAD', True);
  AssertEquals('made and checked out', 'git --no-optional-locks -C /w/proj switch --create feature HEAD', R.Log[0]);
  G.NewBranch('feature', 'origin/fix', False);
  AssertEquals('made alone', 'git --no-optional-locks -C /w/proj branch feature origin/fix', R.Log[1]);
  G.RenameBranch('topic', 'topic2');
  AssertEquals('git --no-optional-locks -C /w/proj branch --move topic topic2', R.Log[2]);
  G.DeleteBranch('topic2', False);
  AssertEquals('git --no-optional-locks -C /w/proj branch --delete topic2', R.Log[3]);
  G.DeleteBranch('topic2', True);
  AssertEquals('git --no-optional-locks -C /w/proj branch --delete --force topic2', R.Log[4]);
end;

procedure TGitRepositoryTests.TestBranchFailureSaysWhatGitSaid;
var
  R: TScriptedRunner;
  Raised: string;
begin
  R := TScriptedRunner.Create();
  R.AnswerError('--no-optional-locks -C /w/proj switch topic', 1, '',
    'error: Your local changes to the following files would be overwritten by checkout:' + #10 + #9 + 'a.pas' + #10);
  Raised := '';
  try
    TGitRepository.Create(R, 'git', '/w/proj').Checkout('topic', False);
  except
    on E: EVcsError do
      Raised := E.Message;
  end;
  AssertEquals('error: Your local changes to the following files would be overwritten by checkout:' + #10 + #9 +
    'a.pas', Raised);
end;

initialization
  RegisterTest(TGitRepositoryTests);
end.
