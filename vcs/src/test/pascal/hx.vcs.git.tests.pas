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
  SysUtils, Generics.Collections, blaise.testing, hx.core.process, hx.vcs.status, hx.vcs.log, hx.vcs.blame, hx.vcs.git;

type
  { Answers each command line (arguments joined by spaces) with a scripted
    result; an unscripted one exits 128, as git does for a bad request. }
  TScriptedRunner = class(IProcessRunner)
  public
    Answers: TDictionary<string, TProcessResult>;
    Log: TList<string>;
    constructor Create();
    procedure Answer(const AArgs: string; AExitCode: Int; const AOutput: string);
    function Run(const AExecutable: string; const AArgs: TArgs): TProcessResult;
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
    procedure TestCommits;
    procedure TestCommitFiles;
    procedure TestCommitFilesOfARootCommit;
  end;

implementation

constructor TScriptedRunner.Create();
begin
  Answers := TDictionary<string, TProcessResult>.Create();
  Log := TList<string>.Create();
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

initialization
  RegisterTest(TGitRepositoryTests);
end.
