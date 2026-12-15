{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.git.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  bui.core.geometry, bui.platform.headless, bui.toolkit.widget, bui.toolkit.testing, bui.toolkit.theme,
  bui.widgets.codeedit, bui.widgets.views, bui.graphics.golden,
  hx.vcs.log, hx.vcs.blame, hx.vcs.changes, hx.ui.blame, hx.ui.gitlog;

type
  TGitViewTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    function LogDriver(out APanel: TGitLogPanel): TTestDriver;
  published
    procedure TestAnnotationText;
    procedure TestAnnotationsFollowTheEditorsLines;
    procedure TestRefLabels;
    procedure TestLogRowsAndGraph;
    procedure TestLogFilter;
    procedure TestSelectCommitClearsAFilterHidingIt;
    procedure TestDetailsAndFiles;
    procedure TestGoldenGitLog;
  end;

implementation

uses
  StrUtils;

const
  ShaA = 'aaaaaaaa11111111111111111111111111111111';
  ShaB = 'bbbbbbbb22222222222222222222222222222222';

function Commit(const AHash, AParents, AAuthor, ASubject: string; ATime: Int64): TCommit;
var
  P: string;
begin
  Result := TCommit.Create();
  Result.Hash := AHash;
  for P in SplitChar(AParents, 32) do
    if P <> '' then
      Result.Parents.Add(P);
  Result.AuthorName := AAuthor;
  Result.AuthorMail := 'dev@example.com';
  Result.CommitterName := AAuthor;
  Result.AuthorTime := ATime;
  Result.CommitTime := ATime;
  Result.Subject := ASubject;
end;

{ Four commits: a merge of a side branch, tagged and on main. }
function History(): TList<TCommit>;
var
  M: TCommit;
begin
  Result := TList<TCommit>.Create();
  M := Commit('m0000000', 'c0000000 s0000000', 'Ann Author', 'Merge the side branch', 1765800000);
  M.Refs.Add('HEAD -> main');
  M.Refs.Add('origin/main');
  M.Body := 'It brings the parser fix.';
  Result.Add(M);
  Result.Add(Commit('s0000000', 'c0000000', 'Bob Builder', 'Fix the parser crash', 1765700000));
  Result.Add(Commit('c0000000', 'r0000000', 'Ann Author', 'Add the lexer', 1765600000));
  M := Commit('r0000000', '', 'Ann Author', 'Initial commit', 1765500000);
  M.Refs.Add('tag: v0.1');
  Result.Add(M);
end;

function TGitViewTests.LogDriver(out APanel: TGitLogPanel): TTestDriver;
var
  W: TWindow;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  W := TWindow.Create(FApp, 'Git', 900, 260);
  APanel := TGitLogPanel.Create(nil);
  W.SetRoot(APanel);
  Result := TTestDriver.Create(W, FPlatform);
  Result.Show();
end;

function Blamed(): TBlameResult;
var
  A, B: TBlameCommit;
begin
  A := TBlameCommit.Create();
  A.Hash := ShaA;
  A.Author := 'Ann Author';
  A.AuthorTime := 1765800000;
  A.AuthorTz := 0;
  B := TBlameCommit.Create();
  B.Hash := ShaB;
  B.Author := 'Bartholomew Montgomery-Smythe';
  B.AuthorTime := 1700000000;
  B.AuthorTz := 60;
  Result := TBlameResult.Create();
  Result.Blame := TBlame.Create();
  Result.Blame.Lines.Add(A);
  Result.Blame.Lines.Add(B);
  Result.Blame.Lines.Add(A);
end;

procedure TGitViewTests.TestAnnotationText;
var
  R: TBlameResult;
begin
  R := Blamed();
  AssertEquals('the date, then the author', '2025-12-15 Ann Author', AnnotationText(R.Blame.Lines[0]));
  AssertEquals('a long name''s first word', '2023-11-14 Bartholomew', AnnotationText(R.Blame.Lines[1]));
end;

procedure TGitViewTests.TestAnnotationsFollowTheEditorsLines;
var
  R: TBlameResult;
  A: TLineAnnotations;
  Base: string;
begin
  R := Blamed();
  Base := 'one' + #10 + 'two' + #10 + 'three' + #10;
  { A line added at the top, the second changed. }
  A := BlameAnnotations(R, BaseLines(LineChanges(Base, 'new' + #10 + 'one' + #10 + 'TWO' + #10 + 'three' + #10), 4));
  AssertEquals(2, Length(A));
  AssertEquals(1, A[0].Line);
  AssertEquals('2025-12-15 Ann Author', A[0].Text);
  AssertEquals('the changed line has none', 3, A[1].Line);
end;

procedure TGitViewTests.TestRefLabels;
begin
  AssertEquals('main', RefLabel('HEAD -> main'));
  AssertEquals('v1.0', RefLabel('tag: v1.0'));
  AssertEquals('origin/main', RefLabel('origin/main'));
end;

procedure TGitViewTests.TestLogRowsAndGraph;
var
  D: TTestDriver;
  P: TGitLogPanel;
begin
  D := LogDriver(P);
  AssertFalse(P.HasCommits);
  P.SetCommits(History());
  AssertTrue(P.HasCommits);
  AssertEquals(4, P.List.Count());
  AssertEquals('Merge the side branch', P.List.CommitAt(0).Subject);
  AssertTrue('a graph row', P.List.GraphAt(1) <> nil);
  AssertEquals('the side branch has its own lane', 1, P.List.GraphAt(1).Lane);
  AssertEquals('', P.Note());
  P.SetCommits(TList<TCommit>.Create());
  AssertEquals('No commits', P.Note());
end;

procedure TGitViewTests.TestLogFilter;
var
  D: TTestDriver;
  P: TGitLogPanel;
begin
  D := LogDriver(P);
  P.SetCommits(History());
  P.SetFilter('bob');
  AssertEquals(1, P.List.Count());
  AssertEquals('Fix the parser crash', P.List.CommitAt(0).Subject);
  AssertTrue('no graph while filtered', P.List.GraphAt(0) = nil);
  P.SetFilter('c000');
  AssertEquals('a hash prefix', 1, P.List.Count());
  P.SetFilter('');
  AssertEquals(4, P.List.Count());
end;

procedure TGitViewTests.TestSelectCommitClearsAFilterHidingIt;
var
  D: TTestDriver;
  P: TGitLogPanel;
  Selected: TCommit;
begin
  D := LogDriver(P);
  P.SetCommits(History());
  Selected := nil;
  P.CommitSelected.Connect(procedure (C: TCommit) begin Selected := C; end);
  P.SetFilter('bob');
  AssertTrue(P.SelectCommit('r000'));
  AssertEquals('the filter went', '', P.FilterEdit.Text);
  AssertEquals('Initial commit', P.Selected().Subject);
  AssertTrue('and said so', Selected = P.Selected());
  AssertFalse('a commit not loaded', P.SelectCommit('ffff'));
end;

procedure TGitViewTests.TestDetailsAndFiles;
var
  D: TTestDriver;
  P: TGitLogPanel;
  F: TList<TCommitFile>;
  E: TCommitFile;
  Opened: string;
begin
  D := LogDriver(P);
  P.SetCommits(History());
  P.SelectCommit('m000');
  AssertTrue(P.Details.Text, StartsStr('Merge the side branch' + #10 + #10 + 'It brings the parser fix.', P.Details.Text));
  AssertTrue(P.Details.Text, Pos('Ann Author <dev@example.com>, 2025-12-15 12:00', P.Details.Text) >= 0);
  F := TList<TCommitFile>.Create();
  E.Kind := cfModified;
  E.Path := 'src/a.pas';
  E.OldPath := '';
  F.Add(E);
  E.Kind := cfRenamed;
  E.Path := 'src/new.pas';
  E.OldPath := 'src/old.pas';
  F.Add(E);
  P.ShowFiles('s0000000', F);
  AssertEquals('another commit''s files are not shown', 0, P.Files.Count());
  P.ShowFiles('m0000000', F);
  AssertEquals(2, P.Files.Count());
  AssertEquals('src/new.pas (from src/old.pas)', P.Files.ItemAt(1).Text);
  Opened := '';
  P.FileActivated.Connect(procedure (APath: string) begin Opened := APath; end);
  P.Files.Activated.Emit(1);
  AssertEquals('src/new.pas', Opened);
  P.SelectCommit('s000');
  AssertEquals('the files go with the selection', 0, P.Files.Count());
end;

procedure TGitViewTests.TestGoldenGitLog;
var
  D: TTestDriver;
  P: TGitLogPanel;
  F: TList<TCommitFile>;
  E: TCommitFile;
  Msg: string;
  Ok: Boolean;
begin
  D := LogDriver(P);
  P.SetCommits(History());
  P.SelectCommit('s000');
  F := TList<TCommitFile>.Create();
  E.Kind := cfModified;
  E.Path := 'src/main/pascal/uparser.pas';
  E.OldPath := '';
  F.Add(E);
  P.ShowFiles('s0000000', F);
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'git-log', Msg);
  AssertTrue(Msg, Ok);
end;

initialization
  RegisterTest(TGitViewTests);

end.
