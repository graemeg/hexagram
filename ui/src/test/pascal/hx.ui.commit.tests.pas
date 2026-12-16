{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.commit.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, bui.core.geometry,
  bui.platform.events, bui.platform.headless, bui.toolkit.widget, bui.toolkit.testing, bui.toolkit.theme,
  bui.toolkit.types, bui.graphics.golden,
  bui.widgets.views, bui.widgets.checklist, bui.widgets.menus, hx.vcs.status, hx.ui.vcs, hx.ui.commit;

type
  TCommitPanelTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FCommits: Int;
    FDiffs: string;
    function PanelDriver(out APanel: TCommitPanel): TTestDriver;
  published
    { Changed files first, then unversioned ones, each sorted; changed
      ones ticked, unversioned ones not, ignored ones left out. }
    procedure TestChangesAndTheirBoxes;
    { A refresh keeps each file's box and the selection. }
    procedure TestBoxesSurviveARefresh;
    procedure TestCommitNeedsAMessageAndFiles;
    { Amend shows HEAD's message; off again, the message typed before. }
    procedure TestAmendTakesHeadsMessage;
    { Enter and a double click show the diff; Space ticks; Ctrl+Enter in
      the message commits. }
    procedure TestKeys;
    procedure TestGoldenCommitPanel;
    { A divider over the message: dragged, the message grows; it keeps its
      height when the window does not. }
    procedure TestMessageHeightByDragging;
    { Commit Message History: a menu of the messages kept, by subject;
      one chosen becomes the message.  Off, there is no button and no
      menu. }
    procedure TestMessageHistory;
    { Some of a file's changes left out: the file stays ticked and says
      so; a refresh keeps them out; ticking or clearing its box puts the
      whole file in or out again. }
    procedure TestChangesLeftOut;
  end;

implementation

const
  Nul = #0;

function Changes(): TVcsStatus;
begin
  Result := ParseStatus(
    '# branch.head main' + Nul +
    '1 .M N... 100644 100644 100644 aaa aaa src/main/pascal/app.pas' + Nul +
    '1 A. N... 000000 100644 100644 000 bbb src/main/pascal/app.util.pas' + Nul +
    '2 R. N... 100644 100644 100644 aaa aaa R100 docs/guide.adoc' + Nul + 'docs/old guide.adoc' + Nul +
    '1 .D N... 100644 100644 000000 aaa aaa README.md' + Nul +
    '? notes.txt' + Nul +
    '? src/scratch.pas' + Nul +
    '! target/app.o' + Nul);
end;

function TCommitPanelTests.PanelDriver(out APanel: TCommitPanel): TTestDriver;
var
  W: TWindow;
  Self_: TCommitPanelTests;
begin
  Self_ := Self;
  FCommits := 0;
  FDiffs := '';
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  W := TWindow.Create(FApp, 'Commit', 360, 520);
  APanel := TCommitPanel.Create(nil);
  APanel.CommitRequested.Connect(procedure () begin Self_.FCommits := Self_.FCommits + 1; end);
  APanel.DiffRequested.Connect(procedure (APath: string) begin Self_.FDiffs := Self_.FDiffs + APath + ' '; end);
  W.SetRoot(APanel);
  Result := TTestDriver.Create(W, FPlatform);
  Result.Show();
end;

function Joined(AList: TList<string>): string;
var
  S: string;
begin
  Result := '';
  for S in AList do
    Result := Result + S + '|';
end;

procedure TCommitPanelTests.TestChangesAndTheirBoxes;
var
  P: TCommitPanel;
begin
  PanelDriver(P);
  P.SetStatus(Changes());
  AssertEquals('README.md|docs/guide.adoc|src/main/pascal/app.pas|src/main/pascal/app.util.pas|notes.txt|src/scratch.pas|',
    Joined(P.Paths()));
  AssertEquals('changed files are ticked',
    'README.md|docs/guide.adoc|src/main/pascal/app.pas|src/main/pascal/app.util.pas|', Joined(P.CheckedPaths()));
  AssertEquals('the name', 'guide.adoc', P.List.ItemName(1));
  AssertEquals('the directory, and where it was renamed from', 'docs (from docs/old guide.adoc)', P.List.Detail(1));
  AssertEquals('a file at the top has no directory', '', P.List.Detail(0));
  AssertEquals('src/main/pascal', P.List.Detail(2));
end;

procedure TCommitPanelTests.TestBoxesSurviveARefresh;
var
  P: TCommitPanel;
begin
  PanelDriver(P);
  P.SetStatus(Changes());
  P.SetChecked('src/main/pascal/app.pas', False);
  P.SetChecked('notes.txt', True);
  P.List.SelectRow(4);
  P.SetStatus(Changes());
  AssertFalse(P.IsChecked('src/main/pascal/app.pas'));
  AssertTrue(P.IsChecked('notes.txt'));
  AssertTrue(P.IsChecked('README.md'));
  AssertEquals('the selection too', 'notes.txt', P.SelectedPath());
  P.SetStatus(nil);
  AssertEquals(0, P.Paths().Count);
end;

procedure TCommitPanelTests.TestCommitNeedsAMessageAndFiles;
var
  P: TCommitPanel;
  D: TTestDriver;
  F: string;
begin
  D := PanelDriver(P);
  P.SetStatus(Changes());
  AssertFalse('no message', P.CanCommit());
  AssertFalse(P.CommitButton.Enabled);
  P.SetMessage('Fix the parser');
  AssertTrue(P.CanCommit());
  AssertTrue(P.CommitButton.Enabled);
  for F in P.Paths() do
    P.SetChecked(F, False);
  AssertFalse('no files', P.CanCommit());
  D.Perform(srButton, 'Commit', saPress);
  AssertEquals('Commit is not asked for', 0, FCommits);
  P.SetChecked('README.md', True);
  D.Perform(srButton, 'Commit', saPress);
  AssertEquals(1, FCommits);
  P.SetBusy(True);
  AssertFalse('a commit is running', P.CanCommit());
  P.SetBusy(False);
  P.Committed();
  AssertEquals('the message is cleared', '', P.Message());
end;

procedure TCommitPanelTests.TestAmendTakesHeadsMessage;
var
  P: TCommitPanel;
  D: TTestDriver;
  F: string;
begin
  D := PanelDriver(P);
  P.AmendMessage := function (): string begin Result := 'Fix the lexer' + #10 + #10 + 'Details.'; end;
  P.SetStatus(Changes());
  for F in P.Paths() do
    P.SetChecked(F, False);
  P.SetMessage('draft');
  D.Perform(srCheckBox, 'Amend', saPress);
  AssertTrue(P.Amend());
  AssertEquals('Fix the lexer' + #10 + #10 + 'Details.', P.Message());
  AssertTrue('an amend needs no files', P.CanCommit());
  AssertTrue(D.Exists(srButton, 'Amend Commit'));
  D.Perform(srCheckBox, 'Amend', saPress);
  AssertEquals('draft', P.Message());
  AssertTrue(D.Exists(srButton, 'Commit'));
  P.SetAmend(True);
  P.Committed();
  AssertFalse('Amend is off after a commit', P.Amend());
  AssertEquals('', P.Message());
end;

procedure TCommitPanelTests.TestKeys;
var
  P: TCommitPanel;
  D: TTestDriver;
  Primary: TModifiers;
begin
  D := PanelDriver(P);
  P.SetStatus(Changes());
  P.List.SelectRow(4);
  D.Focus(srList, 'Changes');
  D.PressKey(kcEnter, []);
  AssertEquals('Enter shows the diff', 'notes.txt ', FDiffs);
  AssertFalse('and leaves the box', P.IsChecked('notes.txt'));
  D.PressKey(kcSpace, []);
  AssertTrue('Space ticks', P.IsChecked('notes.txt'));
  D.Perform(srCheckBox, 'scratch.pas', saToggle);
  AssertTrue('so does the box', P.IsChecked('src/scratch.pas'));
  D.Focus(srMultiLineText, 'Commit message');
  D.TypeText('Fix it');
  D.PressKey(kcEnter, []);
  AssertEquals('Enter is a new line', 0, FCommits);
  AssertEquals('Fix it' + #10, P.Message());
  if P.Window().IsMacStyle() then
    Primary := [mdSuper]
  else
    Primary := [mdControl];
  D.PressKey(kcEnter, Primary);
  AssertEquals('Ctrl+Enter commits', 1, FCommits);
end;

procedure TCommitPanelTests.TestGoldenCommitPanel;
var
  P: TCommitPanel;
  D: TTestDriver;
  Msg: string;
  Ok: Boolean;
begin
  D := PanelDriver(P);
  P.SetStatus(Changes());
  P.List.SelectRow(2);
  P.SetMessage('Fix the parser crash' + #10 + #10 + 'A nil node no longer reaches the resolver.');
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'commit-panel', Msg);
  AssertTrue(Msg, Ok);
end;

procedure TCommitPanelTests.TestMessageHeightByDragging;
var
  P: TCommitPanel;
  D: TTestDriver;
  H: TPointF;
  Before: Float32;
begin
  D := PanelDriver(P);
  P.SetStatus(Changes());
  D.RunFrames(1);
  AssertTrue('a divider', D.Exists(srSeparator, 'Commit message divider'));
  Before := P.MessageEdit.Bounds.Height;
  AssertEquals(Float64(Before), Float64(P.MessageHeight), 0);
  { The divider is just above the message. }
  H := PointF(P.MessageEdit.WindowBounds().Center().X, P.MessageEdit.WindowBounds().Top - 2);
  D.Drag(H, PointF(H.X, H.Y - 80));
  D.RunFrames(1);
  AssertEquals('dragged up, the message grows', Float64(Before + 80), Float64(P.MessageEdit.Bounds.Height), 1);
  D.Resize(360, 700);
  D.RunFrames(1);
  AssertEquals('the window grows; the message keeps its height', Float64(Before + 80),
    Float64(P.MessageEdit.Bounds.Height), 1);
  P.MessageHeight := 150;
  D.RunFrames(1);
  AssertEquals(Float64(150), Float64(P.MessageEdit.Bounds.Height), 1);
end;

procedure TCommitPanelTests.TestMessageHistory;
var
  P: TCommitPanel;
  M: TList<string>;
  Popup: TMenuPopup;
begin
  PanelDriver(P);
  AssertFalse('off until messages are given', P.HistoryButton.Visible);
  AssertTrue('no menu when off', P.ShowMessageHistory() = nil);
  M := TList<string>.Create();
  P.SetMessageHistory(M);
  AssertTrue('on', P.HistoryButton.Visible);
  AssertTrue('no menu with nothing kept', P.ShowMessageHistory() = nil);
  AssertEquals('says so', 'No commit messages yet', P.Note());
  M.Add('Fix the build'#10#10'The body.');
  M.Add('Add a test');
  P.SetMessageHistory(M);
  Popup := P.ShowMessageHistory();
  AssertTrue(Popup <> nil);
  AssertEquals('by subject, the latest first', 2, Popup.Menu.Count());
  AssertEquals('Fix the build', Popup.Menu.Item(0).Text());
  AssertEquals('Add a test', Popup.Menu.Item(1).Text());
  Popup.Menu.Item(0).Activate();
  AssertEquals('the whole message', 'Fix the build'#10#10'The body.', P.Message());
  P.SetMessageHistory(nil);
  AssertFalse('off again', P.HistoryButton.Visible);
end;

procedure TCommitPanelTests.TestChangesLeftOut;
var
  P: TCommitPanel;
  K: TList<string>;
const
  App = 'src/main/pascal/app.pas';
begin
  PanelDriver(P);
  P.SetStatus(Changes());
  AssertEquals('none at first', 0, P.Excluded(App).Count);
  K := TList<string>.Create();
  K.Add('b'#0'B');
  P.SetExcluded(App, K);
  AssertEquals(1, P.Excluded(App).Count);
  AssertTrue('still ticked', P.IsChecked(App));
  AssertEquals('says so', 'src/main/pascal · some changes', P.List.Detail(2));
  P.SetStatus(Changes());
  AssertEquals('kept by a refresh', 1, P.Excluded(App).Count);
  AssertEquals('src/main/pascal · some changes', P.List.Detail(2));
  P.List.SelectRow(2);
  P.List.Toggle(2);
  AssertFalse(P.IsChecked(App));
  AssertEquals('the box: all out', 0, P.Excluded(App).Count);
  AssertEquals('src/main/pascal', P.List.Detail(2));
  P.SetExcluded(App, K);
  P.SetStatus(nil);
  AssertEquals('gone with the file', 0, P.Excluded(App).Count);
end;

initialization
  RegisterTest(TCommitPanelTests);
end.
