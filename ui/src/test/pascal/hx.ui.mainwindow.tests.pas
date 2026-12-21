{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The main window end to end, headless: the keymap drives the actions. }

unit hx.ui.mainwindow.tests;

interface

uses
  SysUtils, hx.ui.completion, hx.ui.insight, hx.ui.renamedialog, bui.widgets.dialogs, Generics.Collections, blaise.testing, hx.core.files,
  bui.core.geometry, bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  bui.widgets.codeedit, bui.widgets.containers,
  hx.core.memfs, hx.core.process, hx.project.model, hx.project.buildtool, hx.ui.mainwindow, hx.ui.chooser,
  hx.ui.commit, hx.ui.editors, hx.ui.findbar, hx.ui.findpanel, hx.ui.fakes, hx.core.localhistory, hx.ui.historydialog, hx.ui.keymapeditor, hx.core.keys,
  hx.core.debugsession, bui.widgets.dialogs, bui.widgets.menus, hx.ui.runconfigdialog,
  hx.core.settings, hx.core.keymap, hx.project.session, hx.ui.settingsdialog, bui.toolkit.theme, bui.toolkit.theme.highcontrast, bui.graphics.golden, bui.graphics.hvif, hx.ui.icons, hx.ui.icondata, hx.project.newfile, hx.ui.newelement, hx.ui.projecttree, bui.widgets.views, bui.core.colour, hx.vcs.status, hx.ui.vcs, hx.vcs.log, hx.ui.blame, hx.ui.gitlog, hx.ui.diffviewer, hx.ui.push, hx.ui.branches, bui.core.pixels, bui.core.bytes, bui.graphics.png, hx.index.code;

type
  TMainWindowTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FFs: TMemoryFileSystem;
    FWin: THexagramWindow;
    FTool: TFakeBuildTool;
    FLauncher: TFakeLauncher;
    function Project(): TProject;
    procedure WaitForRun();
    procedure WaitForPause(ALine: Int);
    procedure WaitForVcs();
    function GitRunner(): TScriptedRunner;
    function HasGlyph(AEditor: TCodeEditor; ALine: Int; AGlyph: TGutterGlyph): Boolean;
    function Driver(): TTestDriver;
    function TopChooser(): TChooserPopup;
    function Completion(): TCompletionPopup;
  published
    procedure TestShell;
    { The whole window, with a file open, in the light and dark themes. }
    procedure TestGoldenShell;
    procedure TestGoToFileByShortcut;
    procedure TestFileStructure;
    procedure TestOpenFileOutsideTheProject;
    procedure TestOpenProject;
    procedure TestOpenProjectThatFails;
    procedure TestProjectSwitcher;
    procedure TestMainToolbar;
    procedure TestRunConfigurationMenu;
    procedure TestSettingsDialog;
    procedure TestStartupSettingIsSaved;
    procedure TestAppearance;
    procedure TestHighContrastAppearance;
    procedure TestAppearanceFollowsTheSystem;
    procedure TestAccentColour;
    procedure TestSyntaxErrorsAsYouType;
    procedure TestLineActions;
    procedure TestMoveStatement;
    procedure TestNextAndPreviousError;
    procedure TestLastEditLocation;
    procedure TestProblemsToolWindow;
    procedure TestAddUnitToUses;
    procedure TestCompletion;
    procedure TestCompletionAfterADot;
    procedure TestParameterInfo;
    procedure TestQuickDocumentation;
    procedure TestQuickDefinition;
    procedure TestAltInsertIsGenerateInTheEditor;
    procedure TestAltInsertIsNewInTheProjectTree;
    procedure TestOverrideMethods;
    procedure TestImplementMethods;
    procedure TestClassCompletion;
    procedure TestLiveTemplateByTab;
    procedure TestInsertLiveTemplate;
    procedure TestSurroundWith;
    { File > Local History: the text as opened and as saved; Show History
      compares a revision with the editor's text and reverts to it (one
      undo step); Recent Changes (Alt+Shift+C) lists every file's. }
    procedure TestLocalHistory;
    { Ctrl+Shift+Space: only the names whose type fits where the caret is;
      the status bar says when none does. }
    procedure TestSmartCompletion;
    { Settings > Keymap: a shortcut added (taken from the action that had
      it), kept beside the settings, used at once, and reset. }
    procedure TestKeymapEditor;
    procedure TestGoldenKeymapSettings;
    procedure TestGoldenBuildToolsSettings;
    procedure TestRecentChanges;
    procedure TestGoldenCodeInsight;
    procedure TestGoldenParameterHints;
    procedure TestRename;
    procedure TestRenameWithPreview;
    procedure TestRenameRefusedOutsideTheProject;
    procedure TestExtendAndShrinkSelection;
    procedure TestDeclarationAndImplementation;
    procedure TestGoToDeclaration;
    procedure TestGoToDeclarationInTheToolchain;
    procedure TestGoToDeclarationOutsideTheUses;
    procedure TestGoToDeclarationOutsideTheUsesChooses;
    procedure TestStopBackgroundWork;
    { An index job its owner lets go of while it runs stops, and installs
      no index: its cancel check does not keep it alive. }
    procedure TestIndexJobReleasedWhileRunningStops;
    procedure TestIndexFollowsTheDisk;
    procedure TestGoToImplementation;
    procedure TestRecentLocations;
    procedure TestBreadcrumbs;
    procedure TestCallHierarchy;
    procedure TestGoToClassAndSymbol;
    procedure TestIndexIsPersisted;
    procedure TestFindUsages;
    procedure TestUsagesHighlightedAtTheCaret;
    procedure TestParameterHints;
    procedure TestMultipleCarets;
    procedure TestLockKeysAreNotModifiers;
    procedure TestPasBuildSettingApplies;
    procedure TestShowUsages;
    procedure TestGoToSuperMethod;
    procedure TestTypeHierarchy;
    procedure TestStructureToolWindow;
    procedure TestMatchingBeginEnd;
    procedure TestTypingReparsesIncrementally;
    procedure TestTypingDefersTheTreeUntilAPause;
    procedure TestCommentWithLineComment;
    procedure TestCommentWithBlockComment;
    procedure TestFolding;
    procedure TestEditConfigurations;
    procedure TestDoubleShiftSearchesEverywhere;
    procedure TestFindActionRunsTheAction;
    procedure TestToolWindowShortcut;
    procedure TestQuitShortcutClosesTheWindow;
    { Quitting, or the window's close button, saves the modified editors
      first, as IntelliJ IDEA does (PasBuild#49): nothing typed is lost. }
    procedure TestQuitSavesModifiedEditors;
    procedure TestCloseButtonSavesModifiedEditors;
    { Right-click in the Project tree: New, with the kinds offered there; the
      name is checked before the dialog closes, and the new file is
      opened and selected. }
    procedure TestNewUnitFromTheProjectTree;
    procedure TestNewDirectoryAtTheProjectRoot;
    procedure TestNewInThisDirectory;
    procedure TestFindInFiles;
    procedure TestFindInFile;
    procedure TestReplaceInFile;
    procedure TestBackReturns;
    procedure TestSessionRestores;
    procedure TestAnImageOpensFromTheProjectTree;
    procedure TestSessionRestoresAnImageTab;
    procedure TestSessionRestoresDebuggerAndLayout;
    procedure TestBreakpointsAndWatchesSaveAtOnce;
    procedure TestSessionRestoresTheWindowFrame;
    procedure TestSessionRestoresTheBottomHeight;
    procedure TestSessionRestoresTheCommitMessageHeight;
    { A closed window is freed, with its project, index and editors:
      Open Project in this window opens a new window and closes this one,
      and the old project stayed in memory. }
    procedure TestClosedWindow_IsFreed;
    procedure TestBuildShowsProblems;
    procedure TestRunBuildsAndRuns;
    procedure TestRunAfterFailedBuildShowsProblems;
    procedure TestChooseRunConfiguration;
    procedure TestToggleBreakpoint;
    procedure TestGutterClickTogglesBreakpoint;
    { A program's header has a run glyph; clicking it offers Run and Debug. }
    procedure TestRunGlyphOnTheProgram;
    { A test class and its tests have run glyphs; a test's runs it alone. }
    procedure TestRunGlyphOnATest;
    procedure TestDebugShowsExecutionPoint;
    procedure TestInlineValuesAndHover;
    procedure TestRunToCursor;
    procedure TestBreakpointCondition;
    procedure TestNewWatchAndStopOnExceptions;
    procedure TestExceptionStopShowsTheRaise;
    procedure TestSaveChecksTheFile;
    procedure TestRunAllTestsAndOpenOne;
    { Rerun Tests before any run (the tool window just opened) runs every
      module's tests; Rerun Failed with none failed says so. }
    procedure TestRerunTestsBeforeAnyRun;
    { Git: the branch in the toolbar, status colours in the tree and the
      tabs, changed lines in the gutter (docs/plan.adoc, "Git"). }
    procedure TestGitStatus;
    procedure TestNotAGitRepository;
    { A change mark's popup: HEAD's lines, Rollback, Previous and Next
      Change; and Git > Rollback Lines, Next and Previous Change. }
    procedure TestChangePopupRollsBack;
    procedure TestNextChangeAndRollbackLines;
    procedure TestAnnotateWithGitBlame;
    { Alt+Shift+B annotates and types nothing, although macOS sends the key
      press's text (a dotless i on the British PC layout). }
    procedure TestAnnotateKeyTypesNothing;
    procedure TestBlamePopupOpensTheCommitInTheLog;
    procedure TestAnnotateAFileGitCannotBlame;
    procedure TestGitToolWindow;
    { Show History: the log of the active file, or of the folder chosen in
      the Project tree; Show All goes back to the whole log. }
    procedure TestShowHistory;
    { Git > Show Diff (Ctrl+D outside the editor): HEAD's text beside the
      editor's, in a tab of its own; a file HEAD does not have says so. }
    procedure TestShowDiff;
    procedure TestShowDiffOfAFileNotInHead;
    { Commit (Ctrl+K): the Commit tool window lists the changes; Commit
      saves the editors, then commits the ticked files with the message. }
    procedure TestCommitToolWindow;
    { A message committed is remembered in the session and offered by
      Commit Message History (Ctrl+M); with the setting off it is not, and
      those kept are forgotten. }
    procedure TestCommitMessageHistory;
    { The diff opened from the Commit tool window has a box for each
      change: one cleared leaves it out, and the commit takes the file's
      other changes alone (from a temporary index). }
    procedure TestCommitPartOfAFile;
    { After a commit, an open diff from the Commit tool window compares
      the new HEAD: the change committed is gone, those left are ticked
      again, and the tab in front stays in front. }
    procedure TestCommitDiffFollowsTheCommit;
    { The status refresh can see the new HEAD before the commit's own
      result arrives: the diff is ticked again all the same. }
    procedure TestCommitDiffTicksAgainWhenHeadMovesFirst;
    { Push… (Ctrl+Shift+K): the commits the upstream lacks, then git push
      on a worker thread; what was pushed in the status bar. }
    procedure TestPush;
    { git's words in a dialog, when a push fails. }
    procedure TestPushFailure;
    { The Push dialog: where the branch goes (its arrow from a fallback
      face) and the commits going. }
    procedure TestGoldenPushDialog;
    { Update Project (Ctrl+T): the editors saved, git pull --ff-only, and
      the editors show what it wrote. }
    procedure TestUpdateProject;
    procedure TestFetch;
    { Commit and Push…: the commit, then the Push dialog. }
    procedure TestCommitAndPush;
    { The branch on the toolbar (and Branches…) opens the branches popup:
      Update, Commit and Push; New Branch…; each local branch, the current
      one ticked; the remote ones.  Checkout switches on a worker thread;
      a remote branch gets a local one tracking it, unless there is one. }
    procedure TestBranchesPopup;
    procedure TestNewBranch;
    { Rename… and Delete; a branch not merged is deleted only when asked
      again. }
    procedure TestRenameAndDeleteBranch;
    { git's refusal (a hook, no identity) shows in the window; the message
      stays. }
    procedure TestCommitFailureKeepsTheMessage;
    { Amend: HEAD's message to edit, and git commit --amend. }
    procedure TestAmendCommit;
    { Rollback… asks, then gives the ticked files back as HEAD has them,
      their editors too. }
    procedure TestRollbackFromTheCommitWindow;
    { A double click on a change shows its diff; HEAD's side is empty for
      a new file. }
    procedure TestDiffFromTheCommitWindow;
    { Ctrl+D duplicates the line in the editor and shows the diff of the
      file chosen in the Project tree. }
    procedure TestCtrlDByFocus;
    { F7 and Shift+F7 in a diff go to its next and previous difference. }
    procedure TestF7InADiff;
  end;

implementation

function TMainWindowTests.Project(): TProject;
var
  M: TModule;
begin
  Result := TProject.Create();
  Result.Name := 'app';
  Result.ProjectDir := '/w/app';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := '/w/app/src/main/pascal';
  M.Kind := mkApplication;
  M.Executable := '/w/app/target/app';
  M.MainSource := 'App.pas';
  M.TestRoot := '/w/app/src/test/pascal';
  Result.Modules.Add(M);
  Result.AvailableProfiles.Add('debug');
  Result.AvailableProfiles.Add('release');
end;

function TMainWindowTests.Driver(): TTestDriver;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/w/app/project.xml', '<project/>');
  FFs.AddFile('/w/app/src/main/pascal/App.pas', 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.');
  FFs.AddFile('/w/app/src/test/pascal/app.tests.pas', 'unit app.tests;' + #10 + '{ the tests }' + #10 +
    'procedure TAppTests.TestOne;' + #10 + 'begin' + #10 + 'end;' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.');
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FTool := TFakeBuildTool.Create();
  FLauncher := TFakeLauncher.Create();
  FWin := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

function TMainWindowTests.TopChooser(): TChooserPopup;
begin
  if (FWin.PopupCount() > 0) and (FWin.TopPopup() is TChooserPopup) then
    Result := TChooserPopup(FWin.TopPopup())
  else
    Result := nil;
end;

procedure TMainWindowTests.TestShell;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue('project tree', D.Exists(srTree, 'Project'));
  AssertTrue('stripe button', ssChecked in D.Find(srButton, 'Project').States);
  AssertFalse('find closed', ssChecked in D.Find(srButton, 'Find').States);
  AssertTrue('menu', D.Exists(srMenuItem, 'Navigate'));
end;

procedure TMainWindowTests.TestGoldenShell;
var
  D: TTestDriver;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 1, 4);
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'shell', Msg);
  AssertTrue(Msg, Ok);
  CurrentTheme().Dark := True;
  UseDarkIcons(True);
  try
    FWin.InvalidateAll();
    D.RunFrames(2);
    Ok := D.MatchesGolden(ModuleTestResource('golden'), 'shell-dark', Msg);
    AssertTrue(Msg, Ok);
  finally
    SetCurrentTheme(TTheme.Create());
    UseDarkIcons(False);
  end;
end;

procedure TMainWindowTests.TestGoToFileByShortcut;
var
  D: TTestDriver;
begin
  D := Driver();
  D.PressChar('n', [mdControl, mdShift]);
  AssertTrue('Go to File open', TopChooser() <> nil);
  D.TypeText('util');
  AssertEquals('app.util.pas', TopChooser().Item(0).Text);
  D.PressKey(kcEnter, []);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
end;

procedure TMainWindowTests.TestOpenFileOutsideTheProject;
var
  D: TTestDriver;
  Dlg: TFileDialog;
begin
  D := Driver();
  FFs.AddFile('/elsewhere/notes.txt', 'hello');
  D.Click(srMenuItem, 'File');
  AssertTrue('in the File menu', D.Exists(srMenuItem, 'Open File…'));
  D.PressKey(kcEscape, []);
  AssertTrue('the action exists', FWin.RunAction('file.openFile'));
  AssertTrue('asks for the file', FWin.PopupCount() > 0);
  Dlg := FWin.ChooseFile();
  AssertEquals('with no file open, starts in the project', '/w/app', Dlg.Directory);
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 0, 0);
  Dlg := FWin.ChooseFile();
  AssertEquals('starts beside the active file', '/w/app/src/main/pascal', Dlg.Directory);
  FWin.OpenFile('/elsewhere/notes.txt');
  AssertEquals('a file outside the project opens in a tab', '/elsewhere/notes.txt',
    FWin.Editors.Active().Path);
  AssertEquals('hello', FWin.Editors.Active().Editor.Text);
end;

procedure TMainWindowTests.TestFileStructure;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', 'unit shapes;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TShape = class' + #10 + '    function Area(): Float64;' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'function TShape.Area(): Float64;' + #10 + 'begin' + #10 + 'end;' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 0, 0);
  D.PressKey(kcF12, [mdControl]);
  AssertTrue('File Structure open', TopChooser() <> nil);
  AssertEquals('in file order', 'TShape', TopChooser().Item(0).Text);
  AssertEquals('Area', TopChooser().Item(1).Text);
  AssertEquals('TShape.Area', TopChooser().Item(2).Text);
  D.TypeText('tshape.a');
  AssertEquals('TShape.Area', TopChooser().Item(0).Text);
  D.PressKey(kcEnter, []);
  AssertEquals('at the implementation', 7, FWin.Editors.Active().Editor.Caret.Line);
  AssertEquals(9, FWin.Editors.Active().Editor.Caret.Col);
end;

procedure TMainWindowTests.TestOpenProject;
var
  D: TTestDriver;
  Opened: string;
  Dlg: TDialog;
begin
  D := Driver();
  Opened := '';
  FWin.OnOpenProject := function (const AProjectFile: string): Boolean
    begin
      Opened := AProjectFile;
      Result := True;
    end;
  FWin.Settings.OpenProject := opNewWindow;
  AssertTrue('the action exists', FWin.RunAction('file.openProject'));
  AssertTrue('asks for the project file', FWin.PopupCount() > 0);
  AssertTrue('nothing to ask', FWin.OpenProject('/w/other/project.xml') = nil);
  AssertEquals('/w/other/project.xml', Opened);
  AssertFalse('a new window leaves this one open', FWin.IsClosed);
  FWin.OpenProject('/w/other');
  AssertEquals('a directory means its project.xml', '/w/other/project.xml', Opened);
  Opened := '';
  FWin.OpenProject('/w/app');
  AssertEquals('this window''s own project is already open', '', Opened);

  FWin.Settings.OpenProject := opAsk;
  Dlg := FWin.OpenProject('/w/third/project.xml');
  AssertTrue('asks where', Dlg <> nil);
  AssertEquals('not yet', '', Opened);
  AssertTrue(D.Exists(srButton, 'This Window'));
  AssertTrue(D.Exists(srButton, 'New Window'));
  Dlg.Done(drNo);
  AssertEquals('/w/third/project.xml', Opened);
  AssertFalse(FWin.IsClosed);
  Dlg := FWin.OpenProject('/w/third/project.xml');
  Dlg.Done(drCancel);
  AssertTrue('still asks', FWin.Settings.OpenProject = opAsk);
  Dlg := FWin.OpenProject('/w/third/project.xml');
  D.Perform(srCheckBox, 'Remember my choice', saToggle);
  Dlg.Done(drNo);
  AssertTrue('remembered', FWin.Settings.OpenProject = opNewWindow);
  Opened := '';
  FWin.Settings.OpenProject := opSameWindow;
  FWin.OpenProject('/w/other/project.xml');
  AssertEquals('/w/other/project.xml', Opened);
  AssertTrue('the new project replaces this one', FWin.IsClosed);
end;

procedure TMainWindowTests.TestOpenProjectThatFails;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.OnOpenProject := function (const AProjectFile: string): Boolean begin Result := False; end;
  FWin.OpenProject('/w/broken/project.xml');
  AssertFalse('kept when the other project did not open', FWin.IsClosed);
end;

procedure TMainWindowTests.TestProjectSwitcher;
var
  D: TTestDriver;
  Opened: string;
  P: TMenuPopup;
begin
  D := Driver();
  Opened := '';
  FWin.OnOpenProject := function (const AProjectFile: string): Boolean
    begin
      Opened := AProjectFile;
      Result := True;
    end;
  FWin.Settings.OpenProject := opNewWindow;
  FWin.Settings.AddRecentProject('/w/other/project.xml');
  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  AssertEquals('this project is now the most recent', '/w/app/project.xml', FWin.Settings.RecentProjects[0]);
  AssertTrue('and saved', FFs.Exists('/home/u/.config/hexagram/settings.json'));
  AssertEquals('app', FWin.ProjectSwitcher.Text);
  AssertTrue(FWin.ProjectSwitcher.DropDown);
  P := FWin.ShowProjectMenu();
  AssertEquals('the others, not this one', 'other — /w/other', P.Menu.Item(0).Text());
  AssertEquals('Open Project…', P.Menu.Item(P.Menu.Count() - 1).Text());
  AssertTrue(P.PerformItem('other — /w/other'));
  AssertEquals('/w/other/project.xml', Opened);
end;

procedure TMainWindowTests.TestMainToolbar;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue(D.Exists(srToolBar, 'Main toolbar'));
  AssertEquals('Build Project (Ctrl+F9)', D.Find(srButton, 'Build Project').Description);
  AssertEquals('Run ''app'' (Shift+F10)', D.Find(srButton, 'Run ''app''').Description);
  AssertEquals('Debug ''app'' (Shift+F9)', D.Find(srButton, 'Debug ''app''').Description);
  AssertTrue(D.Exists(srButton, 'Stop'));
  AssertTrue(saShowMenu in D.Find(srButton, 'IDE and Project Settings').Actions);
end;

procedure TMainWindowTests.TestRunConfigurationMenu;
var
  D: TTestDriver;
  Dlg: TRunConfigDialog;
  P: TMenuPopup;
begin
  D := Driver();
  AssertEquals('the only one, selected', 'app', FWin.RunConfigButton.Text);
  Dlg := FWin.EditRunConfigs();
  Dlg.CopyConfig();
  Dlg.Done(drOK);
  P := FWin.ShowRunConfigMenu();
  AssertEquals('under the build tool''s heading', 'PasBuild', P.Menu.Item(0).Text());
  AssertFalse(P.Menu.Item(0).Enabled);
  AssertEquals('app', P.Menu.Item(1).Text());
  AssertTrue('the selected one is ticked', P.Menu.Item(1).Checked);
  AssertEquals('app (copy)', P.Menu.Item(2).Text());
  AssertFalse(P.Menu.Item(2).Checked);
  AssertEquals('Edit Configurations…', P.Menu.Item(P.Menu.Count() - 1).Text());
  AssertTrue(P.PerformItem('app (copy)'));
  AssertEquals('app (copy)', FWin.RunConfigButton.Text);
  AssertTrue('Run runs it', D.Exists(srButton, 'Run ''app (copy)'''));
  FWin.StoreSession();
  AssertTrue('kept with the session', Pos('"app (copy)"', FFs.ReadText(SessionPath('/w/app'))) >= 0);
end;

procedure TMainWindowTests.TestSettingsDialog;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  P: TMenuPopup;
begin
  D := Driver();
  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  P := FWin.ShowSettingsMenu();
  AssertEquals('Settings…', P.Menu.Item(0).Text());
  AssertTrue('Keymap submenu', P.Menu.Item(1).SubMenu <> nil);
  P.Close();
  AssertTrue(FWin.RunAction('file.settings'));
  AssertTrue('open', FWin.TopPopup() is TSettingsDialog);
  Dlg := TSettingsDialog(FWin.TopPopup());
  Dlg.NewWindow.Checked := True;
  Dlg.KeymapList.ItemIndex := Dlg.KeymapIndexOf('intellij-windows');
  Dlg.Done(drOK);
  AssertTrue('applied', FWin.Settings.OpenProject = opNewWindow);
  AssertTrue('saved', Pos('"newWindow"', FFs.ReadText('/home/u/.config/hexagram/settings.json')) >= 0);
  AssertEquals('keymap switched', BundledKeymap('intellij-windows').Name, FWin.StatusText(2));
end;

{ The startup choice reaches the settings file, and the dialog shows it
  when opened again. }
procedure TMainWindowTests.TestStartupSettingIsSaved;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
begin
  D := Driver();
  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  Dlg := FWin.ShowSettings();
  Dlg.ShowRecentProjects.Checked := True;
  Dlg.Done(drOK);
  AssertTrue('applied', FWin.Settings.Startup = suShowProjects);
  AssertTrue('saved', Pos('"showProjects"', FFs.ReadText('/home/u/.config/hexagram/settings.json')) >= 0);
  Dlg := FWin.ShowSettings();
  AssertTrue('shown when opened again', Dlg.ShowRecentProjects.Checked);
  Dlg.Done(drCancel);
end;

{ A PasBuild chosen in Settings builds from then on: the window asks the
  composition root for a build tool made with the settings applied. }
procedure TMainWindowTests.TestPasBuildSettingApplies;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  Second: TFakeBuildTool;
  MadeWith: string;
  Tries: Int;
begin
  D := Driver();
  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  Second := TFakeBuildTool.Create();
  MadeWith := '';
  FWin.NewBuildTool := function (ASettings: TIdeSettings): IBuildTool
    begin
      MadeWith := ASettings.PasBuild;
      Result := Second;
    end;
  Dlg := FWin.ShowSettings();
  Dlg.PasBuild.Text := '/opt/pasbuild/bin/pasbuild';
  Dlg.Done(drOK);
  AssertEquals('made with the setting', '/opt/pasbuild/bin/pasbuild', MadeWith);
  AssertTrue('saved', Pos('/opt/pasbuild/bin/pasbuild', FFs.ReadText('/home/u/.config/hexagram/settings.json')) >= 0);
  D.PressKey(kcF9, [mdControl]);
  Tries := 0;
  while FWin.BuildRunning() and (Tries < 100000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertEquals('the new tool builds', 'compile;', Second.Goals);
  AssertEquals('not the old one', '', FTool.Goals);
end;

procedure TMainWindowTests.TestAppearance;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  S: TIdeSettings;
begin
  D := Driver();
  try
    S := TIdeSettings.Create();
    S.Appearance := apDark;
    FWin.UseSettings(S, '/home/u/.config/hexagram/settings.json');
    AssertTrue('the saved theme is used from the start', CurrentTheme().Dark);
    AssertEquals('with the dark icons', THvifIcon.Parse(IconData('add', True)).Style(0).Color.ToHex(),
      Icon('add').Style(0).Color.ToHex());
    Dlg := FWin.ShowSettings();
    Dlg.LightTheme.Checked := True;
    Dlg.Apply();
    AssertFalse('Apply switches the theme', CurrentTheme().Dark);
    AssertTrue('and saves it', Pos('"light"', FFs.ReadText('/home/u/.config/hexagram/settings.json')) >= 0);
    Dlg.DarkTheme.Checked := True;
    Dlg.Done(drOK);
    AssertTrue(CurrentTheme().Dark);
    AssertFalse('not high contrast', CurrentTheme() is THighContrastTheme);
  finally
    { The theme and icons are the application's; leave them as the other
      tests expect. }
    SetCurrentTheme(TTheme.Create());
    UseDarkIcons(False);
  end;
end;

procedure TMainWindowTests.TestHighContrastAppearance;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  S: TIdeSettings;
begin
  D := Driver();
  try
    S := TIdeSettings.Create();
    S.Appearance := apHighContrastDark;
    FWin.UseSettings(S, '/home/u/.config/hexagram/settings.json');
    AssertTrue('the high-contrast theme', CurrentTheme() is THighContrastTheme);
    AssertTrue('dark', CurrentTheme().Dark);
    Dlg := FWin.ShowSettings();
    AssertTrue('its choice is shown', Dlg.HighContrastDarkTheme.Checked);
    Dlg.HighContrastLightTheme.Checked := True;
    Dlg.Done(drOK);
    AssertTrue(CurrentTheme() is THighContrastTheme);
    AssertFalse('light', CurrentTheme().Dark);
    AssertTrue('saved', Pos('"highContrastLight"', FFs.ReadText('/home/u/.config/hexagram/settings.json')) >= 0);
    Dlg := FWin.ShowSettings();
    Dlg.LightTheme.Checked := True;
    Dlg.Done(drOK);
    AssertFalse('back to the standard theme', CurrentTheme() is THighContrastTheme);
  finally
    SetCurrentTheme(TTheme.Create());
    UseDarkIcons(False);
  end;
end;

{ Following the system: its dark mode and increased contrast, also when
  they change while the IDE runs. }
{ A custom accent colours the theme's accent and what follows it (focus
  ring, selection, links), in light and dark, and stays when the theme
  changes; Restore Default brings the theme's own colours back. }
procedure TMainWindowTests.TestAccentColour;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  S: TIdeSettings;
  Own, OwnSelection: string;
begin
  D := Driver();
  try
    S := TIdeSettings.Create();
    S.AccentColour := '#c75450';
    Own := TTheme.Create().Color(crAccent).ToHex();
    OwnSelection := TTheme.Create().Color(crSelection).ToHex();
    FWin.UseSettings(S, '/home/u/.config/hexagram/settings.json');
    AssertEquals('the saved accent from the start', '#c75450ff', CurrentTheme().Color(crAccent).ToHex());
    AssertTrue('the selection follows', CurrentTheme().Color(crSelection).ToHex() <> OwnSelection);
    Dlg := FWin.ShowSettings();
    Dlg.DarkTheme.Checked := True;
    Dlg.Apply();
    AssertTrue(CurrentTheme().Dark);
    AssertEquals('kept in another theme', '#c75450ff', CurrentTheme().Color(crAccent).ToHex());
    Dlg.LightTheme.Checked := True;
    Dlg.UseDefaultAccent();
    Dlg.Done(drOK);
    AssertEquals('the theme''s own again', Own, CurrentTheme().Color(crAccent).ToHex());
    AssertEquals(OwnSelection, CurrentTheme().Color(crSelection).ToHex());
    AssertTrue('saved', Pos('accentColour', FFs.ReadText('/home/u/.config/hexagram/settings.json')) < 0);
  finally
    SetCurrentTheme(TTheme.Create());
    UseDarkIcons(False);
  end;
end;

procedure TMainWindowTests.TestAppearanceFollowsTheSystem;
var
  D: TTestDriver;
  S: TIdeSettings;
  Sys: TSystemSettings;
begin
  D := Driver();
  try
    S := TIdeSettings.Create();
    AssertTrue(S.Appearance = apSystem);
    FWin.UseSettings(S, '/home/u/.config/hexagram/settings.json');
    AssertFalse(CurrentTheme().Dark);
    Sys := FPlatform.Settings();
    Sys.DarkMode := True;
    FPlatform.SetSettings(Sys);
    FApp.SettingsChanged.Emit(Sys);
    AssertTrue('dark mode switched on', CurrentTheme().Dark);
    AssertFalse(CurrentTheme() is THighContrastTheme);
    Sys.HighContrast := True;
    FPlatform.SetSettings(Sys);
    FApp.SettingsChanged.Emit(Sys);
    AssertTrue('increased contrast', CurrentTheme() is THighContrastTheme);
    AssertTrue(CurrentTheme().Dark);
    AssertTrue('with the dark icons', THvifIcon.Parse(IconData('add', True)).Style(0).Color.ToHex() =
      Icon('add').Style(0).Color.ToHex());
    S.Appearance := apLight;
    FApp.SettingsChanged.Emit(Sys);
    AssertFalse('a chosen theme stays', CurrentTheme().Dark);
  finally
    SetCurrentTheme(TTheme.Create());
    UseDarkIcons(False);
  end;
end;

const
  ShapesUnit = 'unit shapes;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TShape = class' + #10 + '    function Area(): Float64;' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'function TShape.Area(): Float64;' + #10 + 'begin' + #10 +
    '  Result := Width * (Height + 1);' + #10 + 'end;' + #10 + 'end.';

procedure TMainWindowTests.TestSyntaxErrorsAsYouType;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 0);
  E := FWin.Editors.Active().Editor;
  D.AdvanceTime(500);
  AssertEquals('a clean file has none', 0, E.ProblemCount());
  E.SetCaret(9, 2);
  D.TypeText('if X ');
  AssertEquals('not while typing', 0, E.ProblemCount());
  D.AdvanceTime(500);
  AssertTrue('after a pause', E.ProblemCount() > 0);
  AssertEquals('Expected ''then''', E.Problem(0).Message);
  AssertEquals(9, E.Problem(0).Line);
  E.Undo();
  D.AdvanceTime(500);
  AssertEquals('gone when fixed', 0, E.ProblemCount());
end;

{ Duplicate, Delete and Move Line: each one edit, undone in one step. }
procedure TMainWindowTests.TestLineActions;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 1, 2);
  E := FWin.Editors.Active().Editor;
  D.PressChar('d', [mdControl]);
  AssertEquals('program App;' + #10 + 'uses app.util;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.', E.Text);
  AssertTrue('on the copy', E.Caret = CodePos(2, 2));
  E.Undo();
  AssertEquals('one undo', 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.', E.Text);
  E.SetCaret(1, 2);
  FWin.RunAction('code.moveLineDown');
  AssertEquals('program App;' + #10 + 'begin' + #10 + 'uses app.util;' + #10 + 'end.', E.Text);
  AssertTrue('the caret moves with it', E.Caret = CodePos(2, 2));
  FWin.RunAction('code.moveLineUp');
  AssertEquals('program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.', E.Text);
  D.PressChar('y', [mdControl]);
  AssertEquals('program App;' + #10 + 'begin' + #10 + 'end.', E.Text);
  AssertTrue(E.Caret = CodePos(1, 2));
end;

procedure TMainWindowTests.TestMoveStatement;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/steps.pas', 'unit steps;' + #10 + 'interface' + #10 + 'implementation' + #10 +
    'procedure P;' + #10 + 'begin' + #10 + '  A := 1;' + #10 + '  if A > 0 then' + #10 + '    B();' + #10 +
    '  C()' + #10 + 'end;' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/steps.pas', 5, 4);
  E := FWin.Editors.Active().Editor;
  FWin.RunAction('code.moveStatementDown');
  AssertEquals('past the whole if', 'unit steps;' + #10 + 'interface' + #10 + 'implementation' + #10 +
    'procedure P;' + #10 + 'begin' + #10 + '  if A > 0 then' + #10 + '    B();' + #10 + '  A := 1;' + #10 +
    '  C()' + #10 + 'end;' + #10 + 'end.', E.Text);
  AssertTrue(E.Caret = CodePos(7, 4));
  FWin.RunAction('code.moveStatementDown');
  AssertEquals('the semicolon stays at the end', 'unit steps;' + #10 + 'interface' + #10 + 'implementation' + #10 +
    'procedure P;' + #10 + 'begin' + #10 + '  if A > 0 then' + #10 + '    B();' + #10 + '  C();' + #10 +
    '  A := 1' + #10 + 'end;' + #10 + 'end.', E.Text);
  FWin.RunAction('code.moveStatementDown');
  AssertTrue('the last stays', E.Caret = CodePos(8, 4));
end;

{ F2 and Shift+F2 go to the next and previous problem in the file. }
procedure TMainWindowTests.TestNextAndPreviousError;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 0);
  E := FWin.Editors.Active().Editor;
  E.SetCaret(9, 2);
  D.TypeText('if X ');
  D.AdvanceTime(500);
  E.SetCaret(0, 0);
  D.PressKey(kcF2, []);
  AssertEquals('at the problem', E.Problem(0).Line, E.Caret.Line);
  AssertEquals(E.Problem(0).Col, E.Caret.Col);
  AssertEquals('its message in the status bar', 'Expected ''then''', FWin.StatusText(0));
  E.SetCaret(11, 0);
  D.PressKey(kcF2, [mdShift]);
  AssertEquals('back to it', E.Problem(0).Line, E.Caret.Line);
end;

{ Ctrl+Shift+Backspace: back to where the text was last changed. }
procedure TMainWindowTests.TestLastEditLocation;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 2, 5);
  E := FWin.Editors.Active().Editor;
  D.TypeText(' ');
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 0, 0);
  D.PressKey(kcBackspace, [mdControl, mdShift]);
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
  AssertEquals(2, FWin.Editors.Active().Editor.Caret.Line);
end;

{ Alt+6: the active file's problems; activating one goes there. }
procedure TMainWindowTests.TestProblemsToolWindow;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 0);
  E := FWin.Editors.Active().Editor;
  E.SetCaret(9, 2);
  D.TypeText('if X ');
  D.AdvanceTime(500);
  D.PressChar('6', [mdAlt]);
  AssertTrue('Problems tool window shown', ssChecked in D.Find(srButton, 'Problems').States);
  AssertEquals(1, FWin.ProblemsPanel.ProblemCount());
  AssertEquals('shapes.pas: 1 problem', FWin.ProblemsPanel.Summary.Text);
  E.SetCaret(0, 0);
  FWin.ProblemsPanel.Problems.Activated.Emit(0);
  AssertEquals(E.Problem(0).Line, E.Caret.Line);
  E.Undo();
  D.AdvanceTime(500);
  AssertEquals('follows the file', 0, FWin.ProblemsPanel.ProblemCount());
end;

{ Alt+Enter on a name declared in a unit the file does not use: Add the
  unit to the uses clause. }
procedure TMainWindowTests.TestAddUnitToUses;
var
  D: TTestDriver;
  Dirs: TList<string>;
  E: TCodeEditor;
begin
  D := Driver();
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FWin.ToolchainDirs := Dirs;
  FFs.AddFile('/opt/blaise/stdlib/numerics.money.pas', 'unit numerics.money;' + #10 + 'interface' + #10 +
    'type' + #10 + '  TMoney = record' + #10 + '    Amount: Int;' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/main7.pas', 'program main7;' + #10 + 'uses app.util;' + #10 + 'var' + #10 +
    '  M: TMoney;' + #10 + 'begin' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/main7.pas', 3, 6);
  E := FWin.Editors.Active().Editor;
  D.PressKey(kcEnter, [mdAlt]);
  AssertTrue('intentions', TopChooser() <> nil);
  AssertEquals('Add ''numerics.money'' to uses clause', TopChooser().Item(0).Text);
  D.PressKey(kcEnter, []);
  AssertEquals('program main7;' + #10 + 'uses app.util, numerics.money;' + #10 + 'var' + #10 + '  M: TMoney;' + #10 +
    'begin' + #10 + 'end.', E.Text);
  AssertEquals('the caret stays on the name', 3, E.Caret.Line);
  E.Undo();
  AssertEquals('one undo', 'program main7;' + #10 + 'uses app.util;' + #10 + 'var' + #10 + '  M: TMoney;' + #10 +
    'begin' + #10 + 'end.', E.Text);
  E.SetCaret(1, 6);
  D.PressKey(kcEnter, [mdAlt]);
  AssertTrue('nothing to offer', TopChooser() = nil);
  AssertEquals('No intentions here', FWin.StatusText(0));
end;

const
  CompletionProgram = '''
    program main8;
    type
      TBox = class
        Width, Height: Int;
        function Area(): Int;
        procedure Grow(ABy: Int);
      end;
    var
      Counter, Count2: Int;
      Box: TBox;
    function TBox.Area(): Int; begin Result := Width * Height; end;
    procedure TBox.Grow(ABy: Int); begin Width := Width + ABy; end;
    procedure Work(AValue: Int);
    begin
    end;
    begin

    end.
    ''';

{ AText typed a character at a time, as a person types. }
procedure TypeEach(D: TTestDriver; const AText: string);
var
  I: Int;
begin
  for I := 0 to Length(AText) - 1 do
    D.TypeText(Copy(AText, I, 1));
end;

function TMainWindowTests.Completion(): TCompletionPopup;
begin
  Result := nil;
  if (FWin.PopupCount() > 0) and (FWin.TopPopup() is TCompletionPopup) then
    Result := TCompletionPopup(FWin.TopPopup());
end;

{ Typing a name opens the completion list under it, narrowed as it is
  typed; Enter writes the chosen name, a routine with its parentheses;
  Escape closes it; Ctrl+Space with one name that fits writes it. }
procedure TMainWindowTests.TestCompletion;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main8.pas', CompletionProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/main8.pas', 16, 0);
  E := FWin.Editors.Active().Editor;
  TypeEach(D, '  Cou');
  AssertTrue('the list', Completion() <> nil);
  AssertEquals('the names starting so, then a word start', 3, Completion().ItemCount());
  AssertEquals('Counter', Completion().Item(0).Text);
  AssertEquals('Count2', Completion().Item(1).Text);
  AssertEquals('ParamCount', Completion().Item(2).Text);
  AssertEquals(': Int', Completion().Item(0).Detail);
  D.PressKey(kcDown, []);
  D.PressKey(kcEnter, []);
  AssertTrue('closed', Completion() = nil);
  AssertEquals('  Count2', E.Line(16));
  AssertEquals(8, E.Caret.Col);
  TypeEach(D, ' := 1;');
  AssertTrue('no list for punctuation', Completion() = nil);
  AssertEquals('  Count2 := 1;', E.Line(16));
  E.SetCaret(16, Length(E.Line(16)));
  TypeEach(D, ' Wo');
  AssertEquals('Work', Completion().Item(0).Text);
  D.PressKey(kcEnter, []);
  AssertEquals('a routine: its parentheses, the caret between', '  Count2 := 1; Work()', E.Line(16));
  AssertEquals(20, E.Caret.Col);
  TypeEach(D, 'Coun');
  AssertTrue(Completion() <> nil);
  D.PressKey(kcEscape, []);
  AssertTrue('Escape closes', Completion() = nil);
  AssertEquals('  Count2 := 1; Work(Coun)', E.Line(16));
  TypeEach(D, 'te');
  D.PressKey(kcSpace, [mdControl]);
  AssertTrue('one fits: written at once', Completion() = nil);
  AssertEquals('  Count2 := 1; Work(Counter)', E.Line(16));
end;

procedure TMainWindowTests.TestSmartCompletion;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main8.pas', CompletionProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/main8.pas', 16, 0);
  E := FWin.Editors.Active().Editor;
  D.TypeText('  Box := ');
  D.PressKey(kcSpace, [mdControl, mdShift]);
  AssertTrue('the list', Completion() <> nil);
  AssertEquals('the variable and nil', 2, Completion().ItemCount());
  AssertEquals('Box', Completion().Item(0).Text);
  AssertEquals('nil', Completion().Item(1).Text);
  D.PressKey(kcEscape, []);
  E.SetCaret(16, 0);
  D.PressKey(kcSpace, [mdControl, mdShift]);
  AssertTrue('nothing expected', Completion() = nil);
  AssertEquals('No type is expected here', FWin.StatusText(0));
end;

procedure TMainWindowTests.TestKeymapEditor;
const
  Saved = '/home/u/.config/hexagram/keymaps/hexagram-windows.keymap';
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  Ed: TKeymapEditor;
  Sd: TShortcutDialog;
  B: TKeyBinding;
begin
  D := Driver();
  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  Dlg := FWin.ShowSettings();
  Ed := Dlg.KeymapEditor;
  AssertTrue('the editor', Ed <> nil);
  Ed.Filter('find usages');
  AssertEquals(1, Ed.RowCount());
  AssertEquals('find.usages', Ed.RowAction(0));
  AssertEquals('Alt+F7', Ed.RowShortcuts(0));
  Ed.Filter('Ctrl+F12');
  AssertEquals('by shortcut', 'navigate.fileStructure', Ed.RowAction(0));
  Ed.Filter('');
  Ed.SelectAction('find.usages');
  Sd := Ed.ShowAddShortcut();
  AssertTrue('asks for the keys', Sd <> nil);
  Sd.Press(Stroke('F12', [kmCtrl]));
  AssertEquals('Assigned to File Structure, which will lose it.', Sd.ConflictText());
  Sd.Done(drOK);
  AssertEquals('Alt+F7, Ctrl+F12', Ed.ShortcutsText('find.usages'));
  AssertEquals('taken from the other', '', Ed.ShortcutsText('navigate.fileStructure'));
  Dlg.Done(drOK);
  AssertEquals('used at once', 'find.usages', FWin.Keymap.ActionFor(Stroke('F12', [kmCtrl])));
  AssertTrue('kept', Pos('find.usages = Alt+F7 | Ctrl+F12', FFs.ReadText(Saved)) >= 0);
  { A chord, from a fresh window reading the saved changes. }
  Dlg := FWin.ShowSettings();
  Ed := Dlg.KeymapEditor;
  AssertEquals('read back', 'Alt+F7, Ctrl+F12', Ed.ShortcutsText('find.usages'));
  Ed.SelectAction('code.commentLine');
  Sd := Ed.ShowAddShortcut();
  Sd.SecondStroke.Checked := True;
  Sd.Press(Stroke('K', [kmCtrl]));
  Sd.Press(Stroke('C', [kmCtrl]));
  AssertTrue(Sd.Binding(B));
  AssertEquals('Ctrl+K Ctrl+C', B.ToText());
  Sd.Done(drOK);
  Ed.ResetAll();
  AssertEquals('Alt+F7', Ed.ShortcutsText('find.usages'));
  Dlg.Done(drOK);
  AssertEquals('navigate.fileStructure', FWin.Keymap.ActionFor(Stroke('F12', [kmCtrl])));
  AssertFalse('nothing to keep', FFs.Exists(Saved));
end;

procedure TMainWindowTests.TestGoldenKeymapSettings;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  Msg: string;
begin
  D := Driver();
  Dlg := FWin.ShowSettings();
  Dlg.ShowPage(2);
  Dlg.KeymapEditor.Filter('usages');
  Dlg.KeymapEditor.SelectAction('find.usages');
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'settings-keymap', Msg));
end;

procedure TMainWindowTests.TestGoldenBuildToolsSettings;
var
  D: TTestDriver;
  Dlg: TSettingsDialog;
  Msg: string;
begin
  D := Driver();
  Dlg := FWin.ShowSettings();
  Dlg.ShowPage(4);
  Dlg.PasBuild.Text := '/opt/pasbuild/bin/pasbuild';
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'settings-build-tools', Msg));
end;

procedure TMainWindowTests.TestCompletionAfterADot;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main8.pas', CompletionProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/main8.pas', 16, 0);
  E := FWin.Editors.Active().Editor;
  TypeEach(D, '  Box.');
  AssertTrue('the members', Completion() <> nil);
  AssertEquals(4, Completion().ItemCount());
  TypeEach(D, 'g');
  AssertEquals(1, Completion().ItemCount());
  D.PressKey(kcTab, []);
  AssertEquals('  Box.Grow()', E.Line(16));
  AssertEquals('in the parentheses', 11, E.Caret.Col);
end;

{ Parameter Info: as a call's parentheses open (or completion writes a
  call), the signature above it, the argument the caret is in marked;
  Ctrl+P shows it, Escape or leaving the parentheses closes it. }
procedure TMainWindowTests.TestParameterInfo;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main8.pas', CompletionProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/main8.pas', 16, 0);
  E := FWin.Editors.Active().Editor;
  TypeEach(D, '  Box.Grow(');
  AssertTrue('shown', FWin.ParameterInfo() <> nil);
  AssertEquals('ABy: Int', FWin.ParameterInfo().LineText(0));
  D.PressKey(kcEscape, []);
  AssertTrue('Escape closes it', FWin.ParameterInfo() = nil);
  D.PressChar('p', [mdControl]);
  AssertTrue('Ctrl+P', FWin.ParameterInfo() <> nil);
  TypeEach(D, '1);');
  AssertTrue('the caret left the parentheses', FWin.ParameterInfo() = nil);
  TypeEach(D, ' Wo');
  D.PressKey(kcEnter, []);
  AssertTrue('completion wrote a call', FWin.ParameterInfo() <> nil);
  AssertEquals('AValue: Int', FWin.ParameterInfo().LineText(0));
  E.SetCaret(16, 0);
  AssertTrue('the caret moved away', FWin.ParameterInfo() = nil);
end;

{ F1 (Hexagram's keymap; Ctrl+Q in IntelliJ IDEA's): the declaration of
  the name at the caret, where it is, and its comment. }
procedure TMainWindowTests.TestQuickDocumentation;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main9.pas', 'program main9;' + #10 + '{ Doubles AValue. }' + #10 +
    'function Twice(AValue: Int): Int; begin Result := AValue * 2; end;' + #10 + 'begin' + #10 +
    '  WriteLn(Twice(2));' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/main9.pas', 4, 11);
  D.PressKey(kcF1, []);
  AssertTrue('shown', FWin.QuickDocumentation() <> nil);
  AssertEquals('function Twice(AValue: Int): Int;', FWin.QuickDocumentation().Declaration.Text);
  AssertEquals('main9', FWin.QuickDocumentation().Location.Text);
  AssertEquals('Doubles AValue.', FWin.QuickDocumentation().Comment.Text);
  D.PressKey(kcEscape, []);
  AssertTrue('Escape closes it', FWin.QuickDocumentation() = nil);
end;

{ Ctrl+Shift+I: the definition of the name at the caret, its own lines
  numbered as in its file, read-only. }
procedure TMainWindowTests.TestQuickDefinition;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main10.pas', 'program main10;' + #10 + '{ Doubles AValue. }' + #10 +
    'function Twice(AValue: Int): Int; begin Result := AValue * 2; end;' + #10 + 'begin' + #10 +
    '  WriteLn(Twice(2));' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/main10.pas', 4, 11);
  D.PressChar('I', [mdControl, mdShift]);
  AssertTrue('shown', FWin.QuickDefinition() <> nil);
  AssertEquals('main10.pas', FWin.QuickDefinition().Caption.Text);
  AssertEquals('function Twice(AValue: Int): Int; begin Result := AValue * 2; end;',
    FWin.QuickDefinition().Code.Text);
  AssertEquals('its line', '3', FWin.QuickDefinition().Code.LineNumberText(0));
  AssertTrue('read-only', FWin.QuickDefinition().Code.ReadOnly);
  D.PressKey(kcEscape, []);
  AssertTrue('Escape closes it', FWin.QuickDefinition() = nil);
end;

const
  GenUnit = '''
    unit app.shapes;
    interface
    type
      IDrawable = interface
        procedure Draw();
      end;
      TBase = class
        procedure Paint(); virtual;
        procedure Reset(); virtual;
      end;
      TShape = class(TBase, IDrawable)
      public
        procedure Grow();
      end;
    implementation
    procedure TBase.Paint();
    begin
    end;
    procedure TBase.Reset();
    begin
    end;
    end.
    ''';

{ The file opened with the caret on TShape's Grow, the editor focused. }
function OpenGenUnit(AFs: TMemoryFileSystem; AWin: THexagramWindow): TCodeEditor;
begin
  AFs.AddFile('/w/app/src/main/pascal/app.shapes.pas', GenUnit);
  AWin.Editors.Open('/w/app/src/main/pascal/app.shapes.pas', 12, 16);
  Result := AWin.Editors.Active().Editor;
  Result.SetFocus();
end;

{ Alt+Insert in a Pascal editor: Generate, as IntelliJ IDEA. }
procedure TMainWindowTests.TestAltInsertIsGenerateInTheEditor;
var
  D: TTestDriver;
  E: TCodeEditor;
  P: TMenuPopup;
  Choose: TProc;
begin
  D := Driver();
  E := OpenGenUnit(FFs, FWin);
  D.PressKey(kcInsert, [mdAlt]);
  AssertTrue('a menu', FWin.TopPopup() is TMenuPopup);
  P := TMenuPopup(FWin.TopPopup());
  AssertEquals('Constructor', P.Menu.Item(0).Text());
  AssertEquals('Destructor', P.Menu.Item(1).Text());
  AssertEquals('Override Methods…', P.Menu.Item(2).Text());
  AssertEquals('Implement Methods…', P.Menu.Item(3).Text());
  Choose := P.Menu.Item(0).Action;
  FWin.ClosePopup(P);
  Choose();
  AssertTrue('declared', Pos('    procedure Grow();' + #10 + '    constructor Create();' + #10 + '  end;', E.Text) >= 0);
  AssertTrue('its body', Pos('constructor TShape.Create();' + #10 + 'begin' + #10 + '  inherited Create();', E.Text) >= 0);
  E.Undo();
  AssertEquals('one undo step', GenUnit, E.Text);
end;

{ ... and New in the Project tool window. }
procedure TMainWindowTests.TestAltInsertIsNewInTheProjectTree;
var
  D: TTestDriver;
begin
  D := Driver();
  OpenGenUnit(FFs, FWin);
  AssertTrue(FWin.Tree.Reveal('/w/app/src/main/pascal/app.shapes.pas'));
  FWin.Tree.SetFocus();
  D.PressKey(kcInsert, [mdAlt]);
  AssertTrue('a menu', FWin.TopPopup() is TMenuPopup);
  AssertEquals('Pascal Unit', TMenuPopup(FWin.TopPopup()).Menu.Item(0).Text());
end;

{ Ctrl+O: the methods to override, one chosen. }
procedure TMainWindowTests.TestOverrideMethods;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  E := OpenGenUnit(FFs, FWin);
  D.PressChar('o', [mdControl]);
  AssertTrue('offered', TopChooser() <> nil);
  AssertEquals('every one, first', 'All methods', TopChooser().Item(0).Text);
  AssertEquals('Paint()', TopChooser().Item(1).Text);
  AssertEquals('TBase', TopChooser().Item(1).Detail);
  AssertEquals('Reset()', TopChooser().Item(2).Text);
  TopChooser().Choose(2);
  AssertTrue('declared', Pos('    procedure Grow();' + #10 + '    procedure Reset(); override;', E.Text) >= 0);
  AssertTrue('its body', Pos('procedure TShape.Reset();' + #10 + 'begin' + #10 + '  inherited Reset();' + #10 + 'end;',
    E.Text) >= 0);
  AssertEquals('Overrode Reset', FWin.StatusText(0));
end;

{ Ctrl+I: every method of the class's interfaces it lacks. }
procedure TMainWindowTests.TestImplementMethods;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  E := OpenGenUnit(FFs, FWin);
  D.PressChar('i', [mdControl]);
  AssertTrue(Pos('    procedure Grow();' + #10 + '    procedure Draw();', E.Text) >= 0);
  AssertTrue(Pos('procedure TShape.Draw();' + #10 + 'begin' + #10 + 'end;', E.Text) >= 0);
  AssertEquals('Implemented 1 method', FWin.StatusText(0));
  D.PressChar('i', [mdControl]);
  AssertEquals('No methods to implement', FWin.StatusText(0));
end;

{ Ctrl+Shift+C: the missing bodies, one undo step. }
procedure TMainWindowTests.TestClassCompletion;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  E := OpenGenUnit(FFs, FWin);
  D.PressChar('c', [mdControl, mdShift]);
  AssertTrue(Pos('procedure TShape.Grow();' + #10 + 'begin' + #10 + 'end;', E.Text) >= 0);
  AssertEquals('Completed TShape', FWin.StatusText(0));
  E.Undo();
  AssertEquals(GenUnit, E.Text);
  { Undo leaves the caret where the edit was: back into the class. }
  E.SetCaret(12, 16);
  D.PressChar('c', [mdControl, mdShift]);
  D.PressChar('c', [mdControl, mdShift]);
  AssertEquals('Nothing to complete in TShape', FWin.StatusText(0));
end;

const
  TemplateProgram = '''
    program main11;
    var
      Total: Int;
    begin
      Total := 0;
      Total := Total + 1;
    end.
    ''';

function OpenTemplateProgram(AFs: TMemoryFileSystem; AWin: THexagramWindow; ALine, ACol: Int): TCodeEditor;
begin
  AFs.AddFile('/w/app/src/main/pascal/main11.pas', TemplateProgram);
  AWin.Editors.Open('/w/app/src/main/pascal/main11.pas', ALine, ACol);
  Result := AWin.Editors.Active().Editor;
  Result.SetFocus();
end;

{ An abbreviation then Tab: the template, its variables selected in turn
  as Tab moves on, the caret at its end last. }
procedure TMainWindowTests.TestLiveTemplateByTab;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  E := OpenTemplateProgram(FFs, FWin, 5, 21);
  D.PressKey(kcEnter, []);
  TypeEach(D, 'fori');
  D.PressKey(kcTab, []);
  AssertTrue('expanded', Pos('  for I := 0 to Count - 1 do' + #10 + '  begin' + #10 + '    ' + #10 + '  end;', E.Text) >= 0);
  AssertEquals('the first variable', 'I', E.SelectedText());
  D.TypeText('K');
  D.PressKey(kcTab, []);
  AssertEquals('the next', 'Count - 1', E.SelectedText());
  D.TypeText('9');
  D.PressKey(kcTab, []);
  AssertEquals('then its end', '', E.SelectedText());
  AssertTrue(Pos('  for K := 0 to 9 do' + #10 + '  begin' + #10 + '    ' + #10 + '  end;', E.Text) >= 0);
  AssertTrue('in the body', E.Caret = CodePos(8, 4));
end;

{ Ctrl+J: the templates in a list; the one chosen at the caret. }
procedure TMainWindowTests.TestInsertLiveTemplate;
var
  D: TTestDriver;
  E: TCodeEditor;
  I: Int;
begin
  D := Driver();
  E := OpenTemplateProgram(FFs, FWin, 4, 2);
  D.PressChar('j', [mdControl]);
  AssertTrue('offered', TopChooser() <> nil);
  for I := 0 to TopChooser().ItemCount() - 1 do
    if TopChooser().Item(I).Text = 'wl' then
    begin
      AssertEquals('WriteLn', TopChooser().Item(I).Detail);
      TopChooser().Choose(I);
      Break;
    end;
  AssertTrue(Pos('  WriteLn();Total := 0;', E.Text) >= 0);
  AssertTrue('between the parentheses', E.Caret = CodePos(4, 10));
end;

{ Ctrl+Alt+T on lines: they are wrapped in the template chosen. }
procedure TMainWindowTests.TestLocalHistory;
var
  D: TTestDriver;
  E: TCodeEditor;
  Path: string;
  R: TList<TRevision>;
begin
  D := Driver();
  Path := '/w/app/src/main/pascal/App.pas';
  FWin.Editors.Open(Path, 3, 0);
  E := FWin.Editors.Active().Editor;
  D.TypeText('  WriteLn();' + #10);
  D.PressChar('s', [mdControl]);
  R := FWin.LocalHistory.Revisions(Path);
  AssertEquals(2, R.Count);
  AssertEquals('Saved', R[0].Caption);
  AssertEquals('Opened', R[1].Caption);
  AssertTrue(FWin.RunAction('localHistory.showHistory'));
  AssertTrue('dialog open', FWin.HistoryDialog() <> nil);
  AssertEquals(2, FWin.HistoryDialog().RevisionCount());
  AssertTrue('newest shown first', Pos('Saved', FWin.HistoryDialog().RevisionText(0)) > 0);
  AssertEquals('The same as the current text.', FWin.HistoryDialog().DiffText());
  FWin.HistoryDialog().Choose(1);
  AssertTrue('the line added', Pos(#10 + '+  WriteLn();', FWin.HistoryDialog().DiffText()) > 0);
  FWin.HistoryDialog().Revert();
  AssertTrue('closed', FWin.HistoryDialog() = nil);
  AssertEquals('program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.', E.Text);
  AssertTrue('modified', FWin.Editors.Active().Modified);
  { The text replaced was the saved one, already kept. }
  AssertEquals(2, FWin.LocalHistory.Revisions(Path).Count);
  E.Undo();
  AssertTrue('one undo step', Pos('WriteLn', E.Text) > 0);
end;

procedure TMainWindowTests.TestRecentChanges;
var
  D: TTestDriver;
  Tick: Int64;
begin
  D := Driver();
  Tick := 1000;
  FWin.Clock := function (): Int64
    begin
      Tick := Tick + 1000;
      Result := Tick;
    end;
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 0, 0);
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 0, 0);
  D.TypeText('{ x }');
  D.PressChar('s', [mdControl]);
  D.PressChar('c', [mdAlt, mdShift]);
  AssertTrue('offered', TopChooser() <> nil);
  AssertEquals(3, TopChooser().ItemCount());
  AssertEquals('App.pas', TopChooser().Item(0).Text);
  AssertTrue(Pos('Saved', TopChooser().Item(0).Detail) > 0);
  TopChooser().Choose(1);
  AssertTrue('history open', FWin.HistoryDialog() <> nil);
  AssertEquals(1, FWin.HistoryDialog().Chosen());
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
end;

procedure TMainWindowTests.TestSurroundWith;
var
  D: TTestDriver;
  E: TCodeEditor;
  I: Int;
begin
  D := Driver();
  E := OpenTemplateProgram(FFs, FWin, 4, 0);
  E.SetSelection(CodePos(4, 0), CodePos(5, 21));
  D.PressChar('t', [mdControl, mdAlt]);
  AssertTrue('offered', TopChooser() <> nil);
  for I := 0 to TopChooser().ItemCount() - 1 do
    AssertTrue('only what surrounds', TopChooser().Item(I).Text <> 'case');
  for I := 0 to TopChooser().ItemCount() - 1 do
    if TopChooser().Item(I).Text = 'tryf' then
    begin
      TopChooser().Choose(I);
      Break;
    end;
  AssertEquals('''
    program main11;
    var
      Total: Int;
    begin
      try
        Total := 0;
        Total := Total + 1;
      finally
      end;
    end.
    ''', E.Text);
  E.Undo();
  AssertEquals('one undo step', TemplateProgram, E.Text);
end;

{ The completion list, Parameter Info and Quick Documentation as drawn. }
procedure TMainWindowTests.TestGoldenCodeInsight;
var
  D: TTestDriver;
  Msg: string;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main8.pas', CompletionProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/main8.pas', 16, 0);
  TypeEach(D, '  Box.');
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'completion', Msg));
  TypeEach(D, 'Gr');
  D.PressKey(kcEnter, []);
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'parameter-info', Msg));
  D.PressKey(kcEscape, []);
  FWin.Editors.Active().Editor.SetCaret(12, 11);
  D.PressKey(kcF1, []);
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'quick-documentation', Msg));
  D.PressKey(kcEscape, []);
  D.PressChar('i', [mdControl, mdShift]);
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'quick-definition', Msg));
end;

const
  HintsProgram = '''
    program Hints;

    procedure Paint(const ACaption: string; AX, AY: Int; AFilled: Boolean);
    begin
    end;

    function Clamp(AValue, ALow, AHigh: Int): Int;
    begin
      Result := AValue;
    end;

    var
      N: Int;
    begin
      Paint('Title', 10, -4, True);
      N := Clamp(N, 0, 100);
      Paint('Footer', N, 0, False);
    end.
    ''';

procedure TMainWindowTests.TestGoldenParameterHints;
var
  D: TTestDriver;
  Msg: string;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/hints.pas', HintsProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/hints.pas', 13, 0);
  D.AdvanceTime(300);
  D.RunFrames(2);
  AssertEquals(9, FWin.Editors.Active().Editor.InlayCount());
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'parameter-hints', Msg));
end;

const
  RenameUtil = '''
    unit app.util;
    interface
    function Helper(): Int;
    implementation
    function Helper(): Int; begin Result := 1; end;
    end.
    ''';
  RenameApp = '''
    program App;
    uses app.util;
    begin
      WriteLn(Helper());
      WriteLn(Helper() + 1)
    end.
    ''';

{ Shift+F6 on a name: the dialog, the new name, Refactor.  The open file
  changes as one undo step; a file that is not open is written. }
procedure TMainWindowTests.TestRename;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', RenameUtil);
  FFs.AddFile('/w/app/src/main/pascal/App.pas', RenameApp);
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 3, 12);
  E := FWin.Editors.Active().Editor;
  D.PressKey(kcF6, [mdShift]);
  AssertTrue('the dialog', FWin.RenameDialog() <> nil);
  AssertEquals('the old name, to type over', 'Helper', FWin.RenameDialog().Edit.Text);
  FWin.RenameDialog().Edit.Text := 'Assist';
  FWin.RenameDialog().Done(drOK);
  AssertTrue('the open file', Pos('WriteLn(Assist());', E.Text) >= 0);
  AssertTrue(Pos('WriteLn(Assist() + 1)', E.Text) >= 0);
  AssertTrue('the file that is not open', Pos('function Assist(): Int;' + #10 + 'implementation',
    FFs.ReadText('/w/app/src/main/pascal/app.util.pas')) >= 0);
  AssertTrue(Pos('function Assist(): Int; begin', FFs.ReadText('/w/app/src/main/pascal/app.util.pas')) >= 0);
  AssertEquals('Renamed Helper to Assist: 4 places in 2 files', FWin.StatusText(0));
  E.Undo();
  AssertEquals('one undo step', RenameApp, E.Text);
end;

{ Preview lists every place in the Find tool window; Do Refactor renames. }
procedure TMainWindowTests.TestRenameWithPreview;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', RenameUtil);
  FFs.AddFile('/w/app/src/main/pascal/App.pas', RenameApp);
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 3, 12);
  E := FWin.Editors.Active().Editor;
  FWin.Actions.Execute('refactor.rename');
  FWin.RenameDialog().Edit.Text := 'Assist';
  FWin.RenameDialog().Done(drYes);
  AssertEquals('nothing renamed yet', RenameApp, E.Text);
  AssertTrue('the Find tool window', FWin.FindPanel.Visible and (FWin.FindPanel.Window() <> nil));
  AssertEquals(4, FWin.FindPanel.HitCount());
  AssertEquals('Rename Helper to Assist: 4 places in 2 files', FWin.FindPanel.Summary());
  AssertTrue('Do Refactor', FWin.FindPanel.ActionButton().Visible);
  AssertEquals('Do Refactor', FWin.FindPanel.ActionButton().Text);
  FWin.FindPanel.ActionButton().Clicked.Emit();
  AssertTrue(Pos('WriteLn(Assist());', E.Text) >= 0);
  AssertFalse('done once', FWin.FindPanel.ActionButton().Visible);
end;

procedure TMainWindowTests.TestRenameRefusedOutsideTheProject;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/App.pas', RenameApp);
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 3, 4);
  D.PressKey(kcF6, [mdShift]);
  AssertTrue('no dialog', FWin.RenameDialog() = nil);
  AssertEquals('Cannot find the declaration of WriteLn', FWin.StatusText(0));
end;

procedure TMainWindowTests.TestExtendAndShrinkSelection;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 23);
  E := FWin.Editors.Active().Editor;
  D.PressChar('w', [mdControl]);
  AssertEquals('Height', E.SelectedText());
  D.PressChar('w', [mdControl]);
  AssertEquals('Height + 1', E.SelectedText());
  D.PressChar('w', [mdControl]);
  AssertEquals('(Height + 1)', E.SelectedText());
  D.PressChar('w', [mdControl, mdShift]);
  AssertEquals('shrinks back', 'Height + 1', E.SelectedText());
  D.PressChar('w', [mdControl, mdShift]);
  D.PressChar('w', [mdControl, mdShift]);
  AssertEquals('to the caret', '', E.SelectedText());
end;

procedure TMainWindowTests.TestDeclarationAndImplementation;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 4);
  E := FWin.Editors.Active().Editor;
  D.PressChar('b', [mdControl, mdAlt]);
  AssertEquals('to the declaration', 4, E.Caret.Line);
  AssertEquals(13, E.Caret.Col);
  D.PressChar('b', [mdControl, mdAlt]);
  AssertEquals('and back', 7, E.Caret.Line);
end;

procedure TMainWindowTests.TestGoToDeclaration;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 +
    'function Helper(): Int;' + #10 + 'implementation' + #10 + 'function Helper(): Int; begin Result := 1; end;' +
    #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/main2.pas', 'program main2;' + #10 + 'uses app.util;' + #10 +
    'var' + #10 + '  N: Int;' + #10 + 'begin' + #10 + '  N := Helper();' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/main2.pas', 5, 8);
  D.PressChar('b', [mdControl]);
  AssertEquals('into the used unit', '/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
  E := FWin.Editors.Active().Editor;
  AssertEquals(2, E.Caret.Line);
  AssertEquals(9, E.Caret.Col);
  FWin.Editors.Open('/w/app/src/main/pascal/main2.pas', 5, 3);
  D.PressChar('b', [mdControl]);
  AssertEquals('a local variable', 3, FWin.Editors.Active().Editor.Caret.Line);
end;

{ Into a unit of the compiler's stdlib or RTL: read-only, with a banner. }
procedure TMainWindowTests.TestGoToDeclarationInTheToolchain;
var
  D: TTestDriver;
  Dirs: TList<string>;
begin
  D := Driver();
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FWin.ToolchainDirs := Dirs;
  FFs.AddFile('/opt/blaise/stdlib/strutils.pas', 'unit strutils;' + #10 + 'interface' + #10 +
    'function Reversed(const S: string): string;' + #10 + 'implementation' + #10 +
    'function Reversed(const S: string): string; begin Result := S; end;' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/main3.pas', 'program main3;' + #10 + 'uses strutils;' + #10 +
    'begin' + #10 + '  WriteLn(Reversed(''ab''));' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/main3.pas', 3, 12);
  D.PressChar('b', [mdControl]);
  AssertEquals('into the stdlib', '/opt/blaise/stdlib/strutils.pas', FWin.Editors.Active().Path);
  AssertEquals(2, FWin.Editors.Active().Editor.Caret.Line);
  AssertTrue('read-only', FWin.Editors.Active().ReadOnly);
  D.RunFrames(1);
  AssertTrue('banner', D.Exists(srLabel,
    'Library source (read-only). Blaise toolchain  /opt/blaise/stdlib/strutils.pas'));
end;

{ A name the file cannot see (its unit is not in the uses clause) still
  goes to the declaration the index knows, and says why it is not visible. }
procedure TMainWindowTests.TestGoToDeclarationOutsideTheUses;
var
  D: TTestDriver;
  Dirs: TList<string>;
begin
  D := Driver();
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FWin.ToolchainDirs := Dirs;
  FFs.AddFile('/opt/blaise/stdlib/numerics.money.pas', 'unit numerics.money;' + #10 + 'interface' + #10 +
    'type' + #10 + '  TMoney = record' + #10 + '    Amount: Int;' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/main4.pas', 'program main4;' + #10 + 'var' + #10 +
    '  M: TMoney;' + #10 + '  N: TNowhere;' + #10 + 'begin' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/main4.pas', 2, 6);
  D.PressChar('b', [mdControl]);
  AssertEquals('into the unit that declares it', '/opt/blaise/stdlib/numerics.money.pas',
    FWin.Editors.Active().Path);
  AssertEquals(3, FWin.Editors.Active().Editor.Caret.Line);
  AssertEquals(2, FWin.Editors.Active().Editor.Caret.Col);
  AssertEquals('TMoney is declared in numerics.money, which is not in the uses clause',
    FWin.StatusText(0));
  FWin.Editors.Open('/w/app/src/main/pascal/main4.pas', 3, 6);
  D.PressChar('b', [mdControl]);
  AssertEquals('nowhere to go', '/w/app/src/main/pascal/main4.pas', FWin.Editors.Active().Path);
  AssertEquals('Cannot find the declaration', FWin.StatusText(0));
end;

{ Declared in more than one unit: the choice is offered. }
procedure TMainWindowTests.TestGoToDeclarationOutsideTheUsesChooses;
var
  D: TTestDriver;
  Dirs: TList<string>;
begin
  D := Driver();
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  Dirs.Add('/opt/blaise/rtl');
  FWin.ToolchainDirs := Dirs;
  FFs.AddFile('/opt/blaise/stdlib/numerics.money.pas', 'unit numerics.money;' + #10 + 'interface' + #10 +
    'type' + #10 + '  TMoney = class' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  FFs.AddFile('/opt/blaise/rtl/rtl.cash.pas', 'unit rtl.cash;' + #10 + 'interface' + #10 +
    'type' + #10 + '  TMoney = record' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/main5.pas', 'program main5;' + #10 + 'var' + #10 +
    '  M: TMoney;' + #10 + 'begin' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/main5.pas', 2, 6);
  D.PressChar('b', [mdControl]);
  AssertTrue('a chooser', TopChooser() <> nil);
  AssertEquals(2, TopChooser().ItemCount());
  AssertEquals('TMoney', TopChooser().Item(0).Text);
  AssertEquals('main5.pas still active', '/w/app/src/main/pascal/main5.pas', FWin.Editors.Active().Path);
end;

{ Before the program ends (its units are finalised under any thread still
  running), the window stops its background work: indexing ends between
  files and a partial index is not installed. }
procedure TMainWindowTests.TestStopBackgroundWork;
var
  D: TTestDriver;
  I: Int;
begin
  D := Driver();
  for I := 0 to 199 do
    FFs.AddFile('/w/app/src/main/pascal/gen' + IntToStr(I) + '.pas', 'unit gen' + IntToStr(I) + ';' + #10 +
      'interface' + #10 + 'type' + #10 + '  TGen' + IntToStr(I) + ' = class' + #10 + '  end;' + #10 +
      'implementation' + #10 + 'end.');
  FWin.IndexCacheDir := '/cache/index';
  FWin.StartIndexing(True);
  AssertTrue('indexing', FWin.Indexing());
  FWin.StopBackgroundWork();
  AssertFalse('stopped', FWin.Indexing());
  D.RunFrames(2);
  AssertTrue('no partial index', FWin.CodeIndex = nil);
  FWin.StopBackgroundWork();
end;

procedure TMainWindowTests.TestIndexJobReleasedWhileRunningStops;
var
  Fs: TMemoryFileSystem;
  Paths: TList<string>;
  P: THeadlessPlatform;
  J: TIndexJob;
  Done: Boolean;
  I: Int;
begin
  Fs := TMemoryFileSystem.Create();
  Paths := TList<string>.Create();
  for I := 0 to 4999 do
  begin
    Paths.Add('/w/gen' + IntToStr(I) + '.pas');
    Fs.AddFile(Paths[I], 'unit gen' + IntToStr(I) + ';' + #10 + 'interface' + #10 + 'type' + #10 +
      '  TGen' + IntToStr(I) + ' = class' + #10 + '    procedure Go(A: Int);' + #10 + '  end;' + #10 +
      'implementation' + #10 + 'procedure TGen' + IntToStr(I) + '.Go(A: Int); begin end;' + #10 + 'end.');
  end;
  P := THeadlessPlatform.Create(1);
  Done := False;
  J := TIndexJob.Create(Paths, Fs, '/w', '', P,
    procedure (AIndex: TCodeIndex)
    begin
      Done := True;
    end);
  { inside Execute, where its cancel check is made }
  Sleep(20);
  J := nil;
  for I := 1 to 400 do
  begin
    Sleep(5);
    P.ProcessPending();
  end;
  AssertFalse('no index delivered', Done);
end;

{ Files created, changed and deleted outside the IDE reach the index
  and the project's file list (Go to File, Find in Files). }
procedure TMainWindowTests.TestIndexFollowsTheDisk;
var
  D: TTestDriver;
  W: TFakeWatcher;
  Dir: string;

  function Watched(const APath: string): Boolean;
  var
    I: Int;
  begin
    for I := 1 to 2000 do
    begin
      if W.IsWatched(APath) then
        Exit(True);
      Sleep(1);
    end;
    Result := False;
  end;

  function Soon(const AName: string; ACount: Int): Boolean;
  var
    I: Int;
  begin
    for I := 1 to 2000 do
    begin
      if (FWin.CodeIndex <> nil) and (FWin.CodeIndex.TopLevelNamed(AName).Count = ACount) then
        Exit(True);
      D.RunFrames(1);
      Sleep(1);
    end;
    Result := False;
  end;

begin
  D := Driver();
  Dir := '/w/app/src/main/pascal';
  W := TFakeWatcher.Create();
  FWin.Watcher := W;
  FWin.StartIndexing(False);
  AssertTrue('the source directory is watched', Watched(Dir));
  FFs.AddFile(Dir + '/fresh.pas', 'unit fresh;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TFresh = class' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  W.Push(Dir, False);
  AssertTrue('a new file is indexed', Soon('TFresh', 1));
  AssertTrue('and listed', FWin.FilePaths().IndexOf(Dir + '/fresh.pas') >= 0);
  AssertFalse('files are not watched one by one', W.IsWatched(Dir + '/fresh.pas'));
  FFs.AddFile(Dir + '/fresh.pas', 'unit fresh;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TFresher = class' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  W.Push(Dir, False);
  AssertTrue('a changed file is indexed again', Soon('TFresher', 1));
  FFs.Remove(Dir + '/fresh.pas');
  W.Push(Dir, False);
  AssertTrue('a deleted file leaves the index', Soon('TFresher', 0));
  AssertTrue('and the list', FWin.FilePaths().IndexOf(Dir + '/fresh.pas') < 0);
  FWin.StopBackgroundWork();
end;

{ Ctrl+Alt+B (IntelliJ): from a method to the body of its override, from
  a class to its descendants (a choice when there are several), and from
  a routine with none to its declaration's counterpart, as before. }
procedure TMainWindowTests.TestGoToImplementation;
var
  D: TTestDriver;
  Dirs: TList<string>;
begin
  D := Driver();
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FWin.ToolchainDirs := Dirs;
  FFs.AddFile('/opt/blaise/stdlib/shapes.pas', 'unit shapes;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TShape = class' + #10 + '    function Area(): Float64; virtual;' + #10 + '  end;' + #10 +
    '  TBox = class(TShape)' + #10 + '    function Area(): Float64; override;' + #10 + '  end;' + #10 +
    '  TDisc = class(TShape)' + #10 + '  end;' + #10 +
    'procedure Plain();' + #10 +
    'implementation' + #10 +
    'function TShape.Area(): Float64; begin Result := 0; end;' + #10 +
    'function TBox.Area(): Float64;' + #10 + 'begin' + #10 + '  Result := 1;' + #10 + 'end;' + #10 +
    'procedure Plain(); begin end;' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/main6.pas', 'program main6;' + #10 + 'uses shapes;' + #10 +
    'var' + #10 + '  S: TShape;' + #10 + 'begin' + #10 + '  S.Area();' + #10 + '  Plain();' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/main6.pas', 5, 5);
  AssertTrue(FWin.RunAction('navigate.implementation'));
  AssertEquals('the override''s file', '/opt/blaise/stdlib/shapes.pas', FWin.Editors.Active().Path);
  AssertEquals('its body', 14, FWin.Editors.Active().Editor.Caret.Line);
  FWin.Editors.Open('/w/app/src/main/pascal/main6.pas', 3, 5);
  FWin.RunAction('navigate.implementation');
  AssertTrue('a choice of descendants', TopChooser() <> nil);
  AssertEquals(2, TopChooser().ItemCount());
  D.PressKey(kcEscape, []);
  FWin.Editors.Open('/w/app/src/main/pascal/main6.pas', 6, 3);
  FWin.RunAction('navigate.implementation');
  AssertEquals('a plain routine: its body', 18, FWin.Editors.Active().Editor.Caret.Line);
end;

{ Ctrl+Shift+E: the places visited and edited, the latest first, each with
  its line of code; the caret's own line is not offered. }
procedure TMainWindowTests.TestRecentLocations;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', '''
    unit app.util;
    interface
    function Helper(): Int;
    implementation
    function Helper(): Int; begin Result := 1; end;
    end.
    ''');
  FFs.AddFile('/w/app/src/main/pascal/main2.pas', '''
    program main2;
    uses app.util;
    var
      N: Int;
    begin
      N := Helper();
    end.
    ''');
  FWin.Editors.Open('/w/app/src/main/pascal/main2.pas', 5, 8);
  D.PressChar('b', [mdControl]);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
  D.TypeText('x');
  FWin.Editors.Open('/w/app/src/main/pascal/main2.pas', 5, 8);
  AssertTrue(FWin.RunAction('navigate.recentLocations'));
  AssertTrue('a popup', TopChooser() <> nil);
  AssertEquals('not the caret''s own line', 1, TopChooser().ItemCount());
  AssertEquals('function xHelper(): Int;', TopChooser().Item(0).Text);
  AssertTrue(TopChooser().Item(0).Detail, Pos('app.util.pas:3', TopChooser().Item(0).Detail) >= 0);
  AssertTrue('edited there', Pos('changed', TopChooser().Item(0).Detail) >= 0);
  D.PressKey(kcEnter, []);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
  AssertEquals(2, FWin.Editors.Active().Editor.Caret.Line);
end;

{ The status bar shows where the caret is (module, unit, type, routine);
  Alt+Home offers the same path, and choosing a step goes there. }
procedure TMainWindowTests.TestBreadcrumbs;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', '''
    unit shapes;
    interface
    type
      TShape = class
        function Area(): Float64;
      end;
    implementation
    function TShape.Area(): Float64;
    begin
      Result := 1;
    end;
    end.
    ''');
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 4);
  AssertEquals('app › shapes › TShape › Area', FWin.StatusText(0));
  FWin.Editors.Active().Editor.SetCaret(1, 2);
  D.RunFrames(1);
  AssertEquals('app › shapes', FWin.StatusText(0));
  FWin.Editors.Active().Editor.SetCaret(9, 4);
  D.RunFrames(1);
  AssertTrue(FWin.RunAction('navigate.navigationBar'));
  AssertTrue('a popup', TopChooser() <> nil);
  AssertEquals(4, TopChooser().ItemCount());
  AssertEquals('TShape', TopChooser().Item(2).Text);
  D.PressKey(kcDown, []);
  D.PressKey(kcDown, []);
  D.PressKey(kcEnter, []);
  AssertEquals('to the type''s declaration', 3, FWin.Editors.Active().Editor.Caret.Line);
end;

{ Ctrl+Alt+H: the callers of the routine at the caret in the Hierarchy
  tool window, theirs when expanded; a caller goes to its first call. }
procedure TMainWindowTests.TestCallHierarchy;
const
  Lib = '''
    unit lib;
    interface
    function Helper(): Int;
    procedure Log();
    implementation
    function Helper(): Int;
    begin
      Result := 1;
    end;
    function Twice(): Int;
    begin
      Result := Helper() * 2;
    end;
    procedure Log();
    begin
      WriteLn(Helper(), Twice());
    end;
    end.
    ''';
  Main = '''
    program main7;
    uses lib;
    begin
      Log();
      WriteLn(Helper());
    end.
    ''';
var
  D: TTestDriver;
  Dirs: TList<string>;
  Rows: TList<string>;
begin
  D := Driver();
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FWin.ToolchainDirs := Dirs;
  FFs.AddFile('/opt/blaise/stdlib/lib.pas', Lib);
  FFs.AddFile('/w/app/src/main/pascal/main7.pas', Main);
  FWin.StartIndexing(False);
  FWin.CodeIndex.Update('/w/app/src/main/pascal/main7.pas', Main);
  FWin.Editors.Open('/opt/blaise/stdlib/lib.pas', 2, 10);
  AssertTrue(FWin.RunAction('navigate.callHierarchy'));
  AssertEquals('Callers of Helper', FWin.Hierarchy.Title());
  Rows := FWin.Hierarchy.Rows();
  AssertEquals('Helper; Twice, Log, the program', 4, Rows.Count);
  AssertEquals('Helper', Rows[0]);
  AssertEquals('  Twice', Rows[1]);
  AssertEquals('  Log', Rows[2]);
  AssertEquals('  main7', Rows[3]);
  FWin.Hierarchy.Tree.SetExpanded(FWin.Hierarchy.Tree.ItemAt(1), True);
  Rows := FWin.Hierarchy.Rows();
  AssertEquals('Twice''s caller below it', '    Log', Rows[2]);
  FWin.Hierarchy.Tree.Activated.Emit(3);
  AssertEquals('/opt/blaise/stdlib/lib.pas', FWin.Editors.Active().Path);
  AssertEquals('Log''s call', 15, FWin.Editors.Active().Editor.Caret.Line);
end;

{ The index is kept between sessions: the project's files in its .ide
  directory, the toolchain's in the shared cache; the next window takes
  them from there. }
procedure TMainWindowTests.TestIndexIsPersisted;
var
  Dirs: TList<string>;
  Cached: TList<TDirEntry>;
begin
  Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TWidgetBox = class' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.');
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FFs.AddFile('/opt/blaise/stdlib/strutils.pas', 'unit strutils;' + #10 + 'interface' + #10 +
    'function Reversed(const S: string): string;' + #10 + 'implementation' + #10 +
    'function Reversed(const S: string): string; begin Result := S; end;' + #10 + 'end.');
  FWin.ToolchainDirs := Dirs;
  FWin.IndexCacheDir := '/cache/index';
  FWin.StartIndexing(False);
  AssertTrue('the project''s store', FFs.Exists('/w/app/.ide/index/files.idx'));
  AssertTrue('holds its unit', Pos('app.util', FFs.ReadText('/w/app/.ide/index/files.idx')) >= 0);
  AssertTrue('not the toolchain''s', Pos('strutils', FFs.ReadText('/w/app/.ide/index/files.idx')) < 0);
  Cached := FFs.List('/cache/index');
  AssertEquals('one shared store for the stdlib directory', 1, Cached.Count);
  AssertTrue('holds its unit', Pos('strutils', FFs.ReadText('/cache/index/' + Cached[0].Name)) >= 0);
  AssertEquals('TWidgetBox', FWin.CodeIndex.FindSymbols('TWidgetBox', True, 5)[0].Name);
end;

{ Go to Class (Ctrl+N) and Go to Symbol (Ctrl+Alt+Shift+N) over the
  index of the project, its libraries and the compiler's own units. }
procedure TMainWindowTests.TestGoToClassAndSymbol;
var
  D: TTestDriver;
  Dirs: TList<string>;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TWidgetBox = class' + #10 + '    procedure Pack();' + #10 + '  end;' + #10 + 'implementation' + #10 +
    'procedure TWidgetBox.Pack();' + #10 + 'begin' + #10 + 'end;' + #10 + 'end.');
  Dirs := TList<string>.Create();
  Dirs.Add('/opt/blaise/stdlib');
  FFs.AddFile('/opt/blaise/stdlib/strutils.pas', 'unit strutils;' + #10 + 'interface' + #10 +
    'function Reversed(const S: string): string;' + #10 + 'implementation' + #10 +
    'function Reversed(const S: string): string; begin Result := S; end;' + #10 + 'end.');
  FWin.ToolchainDirs := Dirs;
  FWin.StartIndexing(False);
  D.PressChar('n', [mdControl]);
  AssertTrue('Go to Class open', TopChooser() <> nil);
  D.TypeText('twb');
  AssertEquals('TWidgetBox', TopChooser().Item(0).Text);
  AssertEquals('a class', 1, TopChooser().ItemCount());
  D.PressKey(kcEnter, []);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
  AssertEquals('at its name', 3, FWin.Editors.Active().Editor.Caret.Line);
  AssertEquals(2, FWin.Editors.Active().Editor.Caret.Col);
  D.PressChar('n', [mdControl, mdAlt, mdShift]);
  D.TypeText('revers');
  AssertEquals('Reversed', TopChooser().Item(0).Text);
  AssertTrue('its signature and unit: ' + TopChooser().Item(0).Detail,
    Pos('strutils', TopChooser().Item(0).Detail) >= 0);
  D.PressKey(kcEnter, []);
  AssertEquals('into the stdlib', '/opt/blaise/stdlib/strutils.pas', FWin.Editors.Active().Path);
  AssertTrue('read-only', FWin.Editors.Active().ReadOnly);
  { Members, by Type.member too. }
  D.PressChar('n', [mdControl, mdAlt, mdShift]);
  D.TypeText('twidgetbox.p');
  AssertEquals('Pack', TopChooser().Item(0).Text);
  D.PressKey(kcEscape, []);
end;

{ Alt+F7: the uses of the declaration at the caret, in the Find tool
  window; one activated opens it there. }
procedure TMainWindowTests.TestFindUsages;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 +
    'function Helper(): Int;' + #10 + 'implementation' + #10 + 'function Helper(): Int; begin Result := 1; end;' +
    #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/App.pas', 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 +
    '  WriteLn(Helper());' + #10 + '  WriteLn(Helper() + 1)' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 2, 10);
  D.PressKey(kcF7, [mdAlt]);
  AssertTrue('the Find tool window', FWin.FindPanel.Visible and (FWin.FindPanel.Window() <> nil));
  AssertEquals('the implementation and two calls', 3, FWin.FindPanel.HitCount());
  AssertEquals('Usages of Helper: 3 in 2 files', FWin.FindPanel.Summary());
  FWin.FindPanel.Results.Activated.Emit(0);
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
  AssertEquals(3, FWin.Editors.Active().Editor.Caret.Line);
end;

{ Inlay hints: a moment after a Pascal file is shown, each literal
  argument has its parameter's name before it; for the lines in view (and
  some either side), so scrolling far brings more.  Settings > Editor >
  Inlay Hints turns them off. }
procedure TMainWindowTests.TestParameterHints;
var
  D: TTestDriver;
  E: TCodeEditor;
  Src: string;
  I: Int;
  Dlg: TSettingsDialog;
begin
  D := Driver();
  Src := 'unit app.util;' + #10 + 'interface' + #10 +
    'procedure Show(const AText: string; ACount: Int);' + #10 + 'implementation' + #10 +
    'procedure Show(const AText: string; ACount: Int); begin end;' + #10 +
    'procedure Run(); begin Show(''hi'', 3); end;' + #10;
  for I := 1 to 600 do
    Src := Src + '{ filler }' + #10;
  Src := Src + 'procedure Last(); begin Show(''end'', 9); end;' + #10 + 'end.';
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', Src);
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 0, 0);
  E := FWin.Editors.Active().Editor;
  D.AdvanceTime(300);
  D.RunFrames(1);
  AssertEquals('the call in view; not the one far below', 2, E.InlayCount());
  AssertEquals('AText:', E.Inlay(0).Text);
  AssertEquals(5, E.Inlay(0).Line);
  AssertEquals(28, E.Inlay(0).Col);
  AssertEquals('ACount:', E.Inlay(1).Text);
  AssertEquals(34, E.Inlay(1).Col);
  D.Scroll(PointF(400, 300), 1.0e9);
  D.AdvanceTime(300);
  D.RunFrames(1);
  AssertEquals('scrolled to the end', 2, E.InlayCount());
  AssertEquals(606, E.Inlay(0).Line);
  Dlg := FWin.ShowSettings();
  Dlg.ParameterHints.Checked := False;
  Dlg.Done(drOK);
  AssertEquals('turned off', 0, E.InlayCount());
  Dlg := FWin.ShowSettings();
  Dlg.ParameterHints.Checked := True;
  Dlg.Done(drOK);
  AssertEquals('on again', 2, E.InlayCount());
end;

{ Multiple carets (Hexagram's keymap, IntelliJ IDEA's keys): Alt+J
  selects the word at the caret, then each next occurrence; Alt+Shift+J
  lets the last go; Ctrl+Alt+Shift+J selects them all; Alt+Shift+G puts
  a caret at the end of each selected line; Clone Caret Below adds one on
  the next line; Escape leaves one caret, before it would leave the
  editor. }
procedure TMainWindowTests.TestMultipleCarets;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/carets.pas', 'program Carets;' + #10 + 'var' + #10 + '  N, M: Int;' + #10 +
    'begin' + #10 + '  N := N + 1;' + #10 + '  M := N;' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/carets.pas', 4, 3);
  E := FWin.Editors.Active().Editor;
  D.PressChar('j', [mdAlt]);
  AssertEquals('the word', 1, E.CaretCount());
  AssertEquals('N', E.SelectedText());
  D.PressChar('j', [mdAlt]);
  AssertEquals('the next N', 2, E.CaretCount());
  D.PressChar('j', [mdAlt, mdShift]);
  AssertEquals('let go', 1, E.CaretCount());
  D.PressChar('j', [mdControl, mdAlt, mdShift]);
  AssertEquals('every N', 4, E.CaretCount());
  D.TypeText('Count');
  AssertEquals('  Count, M: Int;', E.Line(2));
  AssertEquals('  Count := Count + 1;', E.Line(4));
  AssertEquals('  M := Count;', E.Line(5));
  D.PressKey(kcEscape, []);
  AssertEquals('one caret', 1, E.CaretCount());
  AssertTrue('the editor keeps the focus', E.HasFocus());
  E.SetSelection(CodePos(4, 0), CodePos(5, 2));
  FWin.Actions.Execute('code.addCaretsToLineEnds');
  AssertEquals(2, E.CaretCount());
  AssertEquals(Length(E.Line(4)), E.CaretPos(0).Col);
  AssertEquals(Length(E.Line(5)), E.CaretPos(1).Col);
  E.SetCaret(4, 2);
  FWin.Actions.Execute('editor.cloneCaretBelow');
  FWin.Actions.Execute('editor.cloneCaretBelow');
  AssertEquals(3, E.CaretCount());
  AssertEquals(6, E.CaretPos(2).Line);
  AssertEquals(2, E.CaretPos(2).Col);
  FWin.Actions.Execute('editor.cloneCaretAbove');
  AssertEquals(4, E.CaretCount());
  AssertEquals(3, E.CaretPos(0).Line);
end;

{ Num Lock and Caps Lock are states, not modifiers: X11 reports Num Lock
  with every key while it is on, and the keys still work as without it
  (the completion list, a template's Tab, Escape with several carets and
  in the shortcut field). }
procedure TMainWindowTests.TestLockKeysAreNotModifiers;
var
  D: TTestDriver;
  E: TCodeEditor;
  Dlg: TSettingsDialog;
  Sd: TShortcutDialog;
  B: TKeyBinding;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/main8.pas', CompletionProgram);
  FWin.Editors.Open('/w/app/src/main/pascal/main8.pas', 16, 0);
  E := FWin.Editors.Active().Editor;
  TypeEach(D, '  Cou');
  AssertTrue('the list', Completion() <> nil);
  D.PressKey(kcDown, [mdNumLock]);
  AssertTrue('Down with Num Lock on keeps the list', Completion() <> nil);
  AssertEquals('Down with Num Lock on', 1, Completion().Selected());
  D.PressKey(kcUp, [mdCapsLock]);
  AssertTrue('Up with Caps Lock on keeps the list', Completion() <> nil);
  AssertEquals('Up with Caps Lock on', 0, Completion().Selected());
  D.PressKey(kcDown, [mdNumLock]);
  D.PressKey(kcEnter, [mdNumLock]);
  AssertTrue('Enter with Num Lock on chooses', Completion() = nil);
  AssertEquals('  Count2', E.Line(16));
  TypeEach(D, ' Coun');
  AssertTrue(Completion() <> nil);
  D.PressKey(kcEscape, [mdNumLock]);
  AssertTrue('Escape with Num Lock on closes', Completion() = nil);

  E := OpenTemplateProgram(FFs, FWin, 5, 21);
  D.PressKey(kcEnter, []);
  TypeEach(D, 'fori');
  D.PressKey(kcTab, [mdNumLock]);
  AssertEquals('Tab with Num Lock on expands', 'I', E.SelectedText());
  D.TypeText('K');
  D.PressKey(kcTab, [mdNumLock]);
  AssertEquals('and moves on', 'Count - 1', E.SelectedText());

  E.SetCaret(0, 0);
  E.AddCaret(CodePos(1, 0), CodePos(1, 0));
  D.PressKey(kcEscape, [mdNumLock]);
  AssertEquals('Escape with Num Lock on: one caret', 1, E.CaretCount());
  AssertTrue('the editor keeps the focus', E.HasFocus());

  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  Dlg := FWin.ShowSettings();
  Dlg.KeymapEditor.SelectAction('find.usages');
  Sd := Dlg.KeymapEditor.ShowAddShortcut();
  D.PressKey(kcEscape, [mdNumLock]);
  AssertFalse('Escape with Num Lock on is not taken as the shortcut', Sd.Binding(B));
  Dlg.Done(drCancel);
end;

{ A moment after the caret rests on a name, its declaration's uses in the
  file are marked (the declaration and its implementation too); a name
  that only shares the spelling is not. }
procedure TMainWindowTests.TestUsagesHighlightedAtTheCaret;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 +
    'function Helper(): Int;' + #10 + 'implementation' + #10 +
    'function Helper(): Int; begin Result := 1; end;' + #10 +
    'function Twice(): Int; begin Result := Helper() * 2; end;' + #10 +
    'type TX = class Helper: Int; end;' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 5, 40);
  E := FWin.Editors.Active().Editor;
  D.AdvanceTime(300);
  D.RunFrames(1);
  AssertEquals('the declaration, its implementation and the call', 3, E.UsageMarkCount());
  AssertEquals(2, E.UsageMark(0).Line);
  AssertEquals(9, E.UsageMark(0).Col);
  AssertEquals(6, E.UsageMark(0).Length);
  AssertEquals(5, E.UsageMark(2).Line);
  { Off the name: gone. }
  E.SetCaret(5, 0);
  AssertEquals(0, E.UsageMarkCount());
  D.AdvanceTime(300);
  D.RunFrames(1);
  AssertEquals('a keyword has none', 0, E.UsageMarkCount());
end;

{ Ctrl+Alt+F7: the usages in a popup; choosing one goes there. }
procedure TMainWindowTests.TestShowUsages;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 +
    'function Helper(): Int;' + #10 + 'implementation' + #10 + 'function Helper(): Int; begin Result := 1; end;' +
    #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/App.pas', 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 +
    '  WriteLn(Helper());' + #10 + '  WriteLn(Helper() + 1)' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 2, 10);
  D.PressKey(kcF7, [mdControl, mdAlt]);
  AssertTrue('a popup', TopChooser() <> nil);
  AssertEquals(3, TopChooser().ItemCount());
  AssertEquals('WriteLn(Helper());', TopChooser().Item(0).Text);
  AssertEquals('App.pas:4', TopChooser().Item(0).Detail);
  D.TypeText('+ 1');
  AssertEquals('filtered as typed', 1, TopChooser().ItemCount());
  D.PressKey(kcEnter, []);
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
  AssertEquals(4, FWin.Editors.Active().Editor.Caret.Line);
  AssertEquals(10, FWin.Editors.Active().Editor.Caret.Col);
end;

{ Ctrl+U: from an override to the method it overrides. }
procedure TMainWindowTests.TestGoToSuperMethod;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TBase = class' + #10 + '    procedure Draw(); virtual;' + #10 + '  end;' + #10 +
    '  TLeaf = class(TBase)' + #10 + '    procedure Draw(); override;' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'procedure TBase.Draw(); begin end;' + #10 +
    'procedure TLeaf.Draw(); begin end;' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 11, 23);
  D.PressChar('u', [mdControl]);
  AssertEquals('the virtual method', 4, FWin.Editors.Active().Editor.Caret.Line);
  AssertEquals(14, FWin.Editors.Active().Editor.Caret.Col);
end;

{ Ctrl+H: the type's ancestors (root first), the type, and its subtypes
  indented below it; choosing one goes there. }
procedure TMainWindowTests.TestTypeHierarchy;
var
  D: TTestDriver;
  I: Int;
  Texts: string;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TBase = class(TObject)' + #10 + '  end;' + #10 +
    '  TMid = class(TBase)' + #10 + '  end;' + #10 +
    '  TLeaf = class(TMid)' + #10 + '  end;' + #10 +
    '  TOther = class(TBase)' + #10 + '  end;' + #10 +
    'implementation' + #10 + 'end.');
  FWin.StartIndexing(False);
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas', 5, 4);
  D.PressChar('h', [mdControl]);
  AssertTrue('a popup', TopChooser() <> nil);
  Texts := '';
  for I := 0 to TopChooser().ItemCount() - 1 do
    Texts := Texts + TopChooser().Item(I).Text + '|';
  AssertEquals('TObject|TBase|TMid|  TLeaf|', Texts);
  D.PressKey(kcDown, []);
  D.PressKey(kcDown, []);
  D.PressKey(kcDown, []);
  D.PressKey(kcEnter, []);
  AssertEquals('to the subtype', 7, FWin.Editors.Active().Editor.Caret.Line);
end;

procedure TMainWindowTests.TestStructureToolWindow;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 0, 0);
  D.PressChar('7', [mdAlt]);
  AssertTrue('shown', FWin.StructureVisible());
  AssertEquals('TShape' + #10 + '  Area(): Float64' + #10 + 'TShape.Area(): Float64' + #10, FWin.StructureText());
  AssertTrue('a class''s icon', FWin.Structure.Root(0).Icon = Icon('class'));
  AssertTrue('a method''s', FWin.Structure.Root(0).Child(0).Icon = Icon('method'));
  AssertTrue('a routine''s', FWin.Structure.Root(1).Icon = Icon('function'));
  AssertEquals('the signature is the detail', '(): Float64', FWin.Structure.Root(0).Child(0).Detail);
  FWin.Structure.Activated.Emit(1);
  AssertEquals('goes to the member', 4, FWin.Editors.Active().Editor.Caret.Line);
  { A collapsed type stays collapsed when the outline is refreshed. }
  FWin.Structure.SetExpanded(FWin.Structure.Root(0), False);
  D.TypeText(' ');
  D.RunFrames(1);
  AssertEquals('TShape' + #10 + 'TShape.Area(): Float64' + #10, FWin.StructureText());
  D.PressChar('7', [mdAlt]);
  AssertFalse('hidden again', FWin.StructureVisible());
end;

procedure TMainWindowTests.TestMatchingBeginEnd;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 8, 1);
  E := FWin.Editors.Active().Editor;
  AssertEquals('begin and its end', 2, E.PairMarkCount());
  AssertEquals(8, E.PairMark(0).Line);
  AssertEquals(5, E.PairMark(0).Length);
  AssertEquals(10, E.PairMark(1).Line);
  E.SetCaret(9, 4);
  AssertEquals('none elsewhere', 0, E.PairMarkCount());
  { '  Result := Width * (Height + 1);': a bracket before a name. }
  E.SetCaret(9, 20);
  AssertEquals('a bracket and its partner', 2, E.PairMarkCount());
  AssertEquals(20, E.PairMark(0).Col);
  AssertEquals('only the bracket, not the name after it', 1, E.PairMark(0).Length);
  AssertEquals(1, E.PairMark(1).Length);
end;

{ Typing re-parses only the block or declaration around the caret; the
  tree is still the one a full parse gives (the pair marks and the
  syntax errors are read from it). }
{ The breadcrumbs and pair marks need the file's tree: while typing they
  wait for a pause, as the syntax check does, instead of re-parsing on
  every key.  Typing in a comment outside any routine needs a full parse,
  which took most of each keystroke in a large file. }
procedure TMainWindowTests.TestTypingDefersTheTreeUntilAPause;
var
  D: TTestDriver;
  Before: Int;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 11, 0);
  D.AdvanceTime(500);
  Before := FWin.TreeBuildCount;
  D.TypeText('(* a note *) ');
  AssertEquals('no parse while typing', Before, FWin.TreeBuildCount);
  AssertEquals('the caret position is shown at once', '12:14', FWin.StatusText(1));
  D.AdvanceTime(500);
  AssertEquals('one parse after the pause', Before + 1, FWin.TreeBuildCount);
  AssertEquals('app › shapes', FWin.StatusText(0));
end;

procedure TMainWindowTests.TestTypingReparsesIncrementally;
var
  D: TTestDriver;
  E: TCodeEditor;
  Before: Int;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 2);
  E := FWin.Editors.Active().Editor;
  Before := FWin.FullParseCount;
  AssertTrue('the file was parsed once', Before >= 1);
  D.TypeText('X := 1; ');
  E.SetCaret(8, 1);
  AssertEquals('begin and its end, from the re-parsed tree', 2, E.PairMarkCount());
  AssertEquals(10, E.PairMark(1).Line);
  AssertEquals('no full parse while typing in a body', Before, FWin.FullParseCount);
  E.SetCaret(9, 2);
  D.TypeText('if then ');
  D.AdvanceTime(500);
  AssertTrue('the error, from the re-parsed tree', E.ProblemCount() >= 1);
  AssertEquals(Before, FWin.FullParseCount);
  E.Text := 'unit other;' + #10 + 'end.';
  E.SetCaret(0, 0);
  AssertEquals('new text: a full parse', Before + 1, FWin.FullParseCount);
end;

procedure TMainWindowTests.TestCommentWithLineComment;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 4);
  E := FWin.Editors.Active().Editor;
  D.Click(srMenuItem, 'Code');
  AssertTrue('in the Code menu', D.Exists(srMenuItem, 'Comment with Line Comment'));
  D.PressKey(kcEscape, []);
  AssertTrue(FWin.RunAction('code.commentLine'));
  AssertEquals('//  Result := Width * (Height + 1);', E.Line(9));
  AssertEquals('the caret moves down a line', 10, E.Caret.Line);
  E.SetCaret(9, 0);
  FWin.RunAction('code.commentLine');
  AssertEquals('and back', '  Result := Width * (Height + 1);', E.Line(9));
  { A selection: its lines, as one undoable edit, still selected. }
  E.SetSelection(CodePos(8, 2), CodePos(10, 1));
  FWin.RunAction('code.commentLine');
  AssertEquals('//begin', E.Line(8));
  AssertEquals('//end;', E.Line(10));
  AssertEquals('the lines stay selected', 8, E.Anchor.Line);
  AssertEquals(10, E.Caret.Line);
  E.Undo();
  AssertEquals('one undo', 'begin', E.Line(8));
  AssertEquals('end;', E.Line(10));
  { A selection ending at the start of a line leaves that line alone. }
  E.SetSelection(CodePos(8, 0), CodePos(9, 0));
  FWin.RunAction('code.commentLine');
  AssertEquals('//begin', E.Line(8));
  AssertEquals('  Result := Width * (Height + 1);', E.Line(9));
end;

procedure TMainWindowTests.TestCommentWithBlockComment;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 2);
  E := FWin.Editors.Active().Editor;
  E.SetSelection(CodePos(9, 12), CodePos(9, 17));
  AssertTrue(FWin.RunAction('code.commentBlock'));
  AssertEquals('  Result := {Width} * (Height + 1);', E.Line(9));
  AssertEquals('the comment is selected', '{Width}', E.SelectedText());
  FWin.RunAction('code.commentBlock');
  AssertEquals('and back', '  Result := Width * (Height + 1);', E.Line(9));
  AssertEquals('Width', E.SelectedText());
  E.SetCaret(9, 2);
  FWin.RunAction('code.commentBlock');
  AssertEquals('no selection: an empty comment', '  {}Result := Width * (Height + 1);', E.Line(9));
  AssertEquals('the caret inside it', 3, E.Caret.Col);
end;

procedure TMainWindowTests.TestFolding;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/shapes.pas', ShapesUnit);
  FWin.Editors.Open('/w/app/src/main/pascal/shapes.pas', 9, 2);
  E := FWin.Editors.Active().Editor;
  AssertEquals('the class, the routine and its body', 3, E.FoldRegionCount());
  AssertTrue(FWin.RunAction('code.fold'));
  AssertTrue('the innermost: begin ... end', E.IsFolded(8));
  FWin.RunAction('code.fold');
  AssertTrue('then the routine around it', E.IsFolded(7));
  FWin.RunAction('code.unfold');
  AssertFalse('unfold the one at the caret', E.IsFolded(7));
  FWin.RunAction('code.foldAll');
  AssertTrue(E.IsFolded(3));
  AssertTrue(E.IsFolded(7));
  FWin.RunAction('code.unfoldAll');
  AssertFalse(E.IsFolded(3));
  AssertFalse(E.IsFolded(7));
  AssertFalse(E.IsFolded(8));
  { Typing refreshes the regions, after the syntax check's pause. }
  E.SetCaret(6, 14);
  E.InsertText(#10 + 'procedure Extra();' + #10 + 'begin' + #10 + '  X;' + #10 + 'end;');
  D.AdvanceTime(500);
  AssertEquals('the new routine and its body too', 5, E.FoldRegionCount());
end;

procedure TMainWindowTests.TestEditConfigurations;
var
  D: TTestDriver;
  Dlg: TRunConfigDialog;
  Tries: Int;
begin
  D := Driver();
  Dlg := FWin.EditRunConfigs();
  AssertEquals('app', Dlg.NameEdit.Text);
  AssertEquals(2, Dlg.ProfileCount());
  Dlg.Profile(1).Checked := True;
  Dlg.Done(drOK);
  AssertTrue('saved', FFs.Exists('/w/app/.ide/run.json'));
  AssertTrue(Pos('"release"', FFs.ReadText('/w/app/.ide/run.json')) >= 0);
  FTool.ExitCode := 1;
  FWin.RunAction('run.run');
  Tries := 0;
  while (FTool.Goals = '') and (Tries < 2000) do
  begin
    FPlatform.ProcessPending();
    Sleep(1);
    Tries := Tries + 1;
  end;
  AssertEquals('Run builds with it', 'release', FTool.LastProfiles);
  while FWin.RunPanel.Running() and (Tries < 4000) do
  begin
    FPlatform.ProcessPending();
    Sleep(1);
    Tries := Tries + 1;
  end;
end;

procedure TMainWindowTests.TestDoubleShiftSearchesEverywhere;
var
  D: TTestDriver;
begin
  D := Driver();
  D.PressKey(kcShift, [mdShift]);
  D.PressKey(kcShift, [mdShift]);
  AssertTrue('Search Everywhere open', TopChooser() <> nil);
  D.TypeText('find');
  AssertTrue('actions are listed too', TopChooser().ItemCount() > 0);
end;

procedure TMainWindowTests.TestFindActionRunsTheAction;
var
  D: TTestDriver;
begin
  D := Driver();
  D.PressChar('a', [mdControl, mdShift]);
  D.TypeText('Hide All Tool');
  D.PressKey(kcEnter, []);
  AssertFalse('project hidden', ssChecked in D.Find(srButton, 'Project').States);
end;

procedure TMainWindowTests.TestToolWindowShortcut;
var
  D: TTestDriver;
begin
  D := Driver();
  D.PressChar('1', [mdAlt]);
  AssertFalse('Alt+1 hides', ssChecked in D.Find(srButton, 'Project').States);
  D.PressChar('1', [mdAlt]);
  AssertTrue('and shows', ssChecked in D.Find(srButton, 'Project').States);
end;

procedure TMainWindowTests.TestQuitShortcutClosesTheWindow;
var
  D: TTestDriver;
  Closed: Boolean;
begin
  D := Driver();
  Closed := False;
  FWin.Closed.Connect(procedure () begin Closed := True; end);
  D.PressChar('q', [mdControl]);
  FPlatform.ProcessPending();
  AssertTrue('Ctrl+Q closes it', Closed);
end;

procedure TMainWindowTests.TestQuitSavesModifiedEditors;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.Editors.Active().Editor.SetCaret(0, 0);
  D.TypeText('{ x }');
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas');
  FWin.Editors.Active().Editor.SetCaret(0, 0);
  D.TypeText('{ y }');
  D.PressChar('q', [mdControl]);
  FPlatform.ProcessPending();
  AssertTrue('closed', FWin.IsClosed);
  AssertEquals('the inactive tab is saved', '{ x }program App;', Copy(FFs.ReadText('/w/app/src/main/pascal/App.pas'), 0, 17));
  AssertEquals('the active tab is saved', '{ y }unit app.util;', Copy(FFs.ReadText('/w/app/src/main/pascal/app.util.pas'), 0, 19));
end;

procedure TMainWindowTests.TestCloseButtonSavesModifiedEditors;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.Editors.Active().Editor.SetCaret(0, 0);
  D.TypeText('{ x }');
  FPlatform.Window(0).InjectCloseRequest();
  FPlatform.ProcessPending();
  AssertTrue('closed', FWin.IsClosed);
  AssertEquals('{ x }program App;', Copy(FFs.ReadText('/w/app/src/main/pascal/App.pas'), 0, 17));
end;

procedure TMainWindowTests.TestNewUnitFromTheProjectTree;
var
  D: TTestDriver;
  P: TMenuPopup;
  Sub: TMenu;
  Dlg: TNewElementDialog;
  Choose: TProc;
  Src: string;
begin
  D := Driver();
  Src := '/w/app/src/main/pascal';
  AssertTrue(FWin.Tree.Reveal(Src + '/App.pas'));
  P := FWin.ShowTreeMenu(FWin.Tree.CurrentRow());
  AssertEquals('New', P.Menu.Item(0).Text());
  Sub := P.Menu.Item(0).SubMenu;
  AssertEquals('a file: in its directory, the source root', 'Pascal Unit', Sub.Item(0).Text());
  AssertEquals('Pascal Program', Sub.Item(1).Text());
  FWin.ClosePopup(P);
  Choose := Sub.Item(0).Action;
  Choose();
  AssertTrue('asks for the name', FWin.TopPopup() is TNewElementDialog);
  Dlg := TNewElementDialog(FWin.TopPopup());
  AssertEquals('New Pascal Unit', Dlg.Title);
  Dlg.Edit.Text := 'app.util';
  Dlg.Done(drOK);
  AssertTrue('kept open', FWin.TopPopup() = Dlg);
  AssertEquals('''app.util.pas'' already exists', Dlg.Error.Text);
  Dlg.Edit.Text := 'app.extra';
  Dlg.Done(drOK);
  AssertTrue('closed', FWin.TopPopup() <> Dlg);
  AssertEquals('unit app.extra;', Copy(FFs.ReadText(Src + '/app.extra.pas'), 0, 15));
  AssertEquals('opened', Src + '/app.extra.pas', FWin.Editors.Active().Path);
  AssertEquals('caret in the interface', 4, FWin.Editors.Active().Editor.Caret.Line);
  AssertEquals('selected in the tree', Src + '/app.extra.pas', FWin.Tree.PathOfRow(FWin.Tree.CurrentRow()));
end;

procedure TMainWindowTests.TestNewDirectoryAtTheProjectRoot;
var
  D: TTestDriver;
  P: TMenuPopup;
  Dlg: TNewElementDialog;
begin
  D := Driver();
  P := FWin.ShowTreeMenu(0);
  AssertEquals('no Pascal at the module''s root', 'AsciiDoc Document', P.Menu.Item(0).SubMenu.Item(0).Text());
  FWin.ClosePopup(P);
  Dlg := FWin.NewElement(nkDirectory, '/w/app');
  Dlg.Edit.Text := 'docs/guide';
  Dlg.Done(drOK);
  AssertTrue(FFs.IsDirectory('/w/app/docs/guide'));
  AssertEquals('shown', '/w/app/docs/guide', FWin.Tree.PathOfRow(FWin.Tree.CurrentRow()));
  AssertTrue('no editor for a directory', FWin.Editors.Active() = nil);
end;

procedure TMainWindowTests.TestNewInThisDirectory;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/test/pascal/app.tests.pas');
  AssertTrue(FWin.RunAction('project.newInThisDirectory'));
  AssertTrue('a menu', FWin.TopPopup() is TMenuPopup);
  AssertEquals('the file''s directory: tests', 'Pascal Test Unit', TMenuPopup(FWin.TopPopup()).Menu.Item(0).Text());
  FWin.ClosePopup(FWin.TopPopup());
  D.Click(srMenuItem, 'File');
  AssertTrue('in the File menu', D.Exists(srMenuItem, 'New…'));
end;

procedure TMainWindowTests.TestFindInFiles;
var
  D: TTestDriver;
begin
  D := Driver();
  D.PressChar('f', [mdControl, mdShift]);
  AssertTrue('find open', ssChecked in D.Find(srButton, 'Find').States);
  D.TypeText('implementation');
  D.PressKey(kcEnter, []);
  AssertEquals(1, FWin.FindPanel.HitCount());
  FWin.FindPanel.Results.Activated.Emit(0);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
  AssertEquals('implementation', FWin.Editors.Active().Editor.SelectedText());
end;

procedure TMainWindowTests.TestFindInFile;
var
  D: TTestDriver;
  Doc: TEditorDoc;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas');
  Doc := FWin.Editors.Active();
  D.PressChar('f', [mdControl]);
  AssertTrue('find bar shown', Doc.FindBar.Visible);
  D.TypeText('nt');
  AssertEquals('"interface", "implementation"', 2, Doc.FindBar.HitCount());
  AssertEquals('1/2', Doc.FindBar.Status());
  D.PressKey(kcF3, []);
  AssertEquals('2/2', Doc.FindBar.Status());
  D.PressKey(kcF3, [mdShift]);
  AssertEquals('1/2', Doc.FindBar.Status());
  D.PressKey(kcEscape, []);
  AssertFalse('closed', Doc.FindBar.Visible);
  AssertTrue('editor focused', FWin.Focus = Doc.Editor);
  { The selection seeds the pattern. }
  Doc.Editor.SetSelection(CodePos(2, 0), CodePos(2, 4));
  D.PressChar('f', [mdControl]);
  AssertEquals('impl', Doc.FindBar.Pattern.Text);
  AssertEquals(1, Doc.FindBar.HitCount());
end;

procedure TMainWindowTests.TestReplaceInFile;
var
  D: TTestDriver;
  Doc: TEditorDoc;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas');
  Doc := FWin.Editors.Active();
  D.PressChar('r', [mdControl]);
  AssertTrue(Doc.FindBar.ReplaceVisible());
  D.TypeText('unit');
  Doc.FindBar.Replacement.Text := 'library';
  Doc.FindBar.ReplaceAll();
  AssertEquals('library app.util;', Doc.Editor.Line(0));
  AssertTrue('modified', Doc.Modified);
end;

procedure TMainWindowTests.TestBackReturns;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 2, 0);
  D.PressChar('n', [mdControl, mdShift]);
  D.TypeText('util');
  D.PressKey(kcEnter, []);
  D.PressKey(kcLeft, [mdControl, mdAlt]);
  E := FWin.Editors.Active().Editor;
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
  AssertEquals(2, E.Caret.Line);
end;

{ A 32 by 24 picture: four colour bands. }
function LogoPng(): string;
var
  P: TPixelBuffer;
  X, Y: Int32;
begin
  P := TPixelBuffer.Create(32, 24);
  for Y := 0 to 23 do
    for X := 0 to 31 do
      P.SetPixel(X, Y, PremultiplyColor(TColor.Create(UInt8((X div 8) * 80), 120, UInt8(255 - Y * 10))));
  Result := StringOfBytes(EncodePng(P));
end;

procedure TMainWindowTests.TestAnImageOpensFromTheProjectTree;
const
  TextActions: array[0..45] of string = ('find.highlightUsages', 'navigate.typeHierarchy', 'navigate.superMethod',
    'find.showUsages', 'find.usages', 'code.commentLine', 'code.commentBlock', 'code.duplicateLine',
    'code.deleteLine', 'code.moveLineUp', 'code.moveLineDown', 'code.moveStatementUp', 'code.moveStatementDown',
    'navigate.nextError', 'navigate.prevError', 'vcs.rollback', 'vcs.nextChange', 'vcs.prevChange', 'vcs.annotate',
    'code.completion', 'code.smartCompletion', 'code.parameterInfo', 'code.quickDocumentation',
    'code.quickDefinition', 'code.generate', 'pascal.classCompletion', 'code.showIntentions', 'refactor.rename',
    'code.fold', 'code.unfold', 'code.foldAll', 'code.unfoldAll', 'code.extendSelection', 'code.shrinkSelection',
    'code.addCaretNextOccurrence', 'code.selectAllOccurrences', 'editor.cloneCaretAbove',
    'pascal.declarationImplementation', 'navigate.declaration', 'navigate.implementation', 'navigate.fileStructure',
    'navigate.callHierarchy', 'navigate.gotoLine', 'file.save', 'find.inFile', 'debug.toggleBreakpoint');
var
  D: TTestDriver;
  Msg, A: string;
  Ok: Boolean;
begin
  D := Driver();
  FFs.AddFile('/w/app/res/logo.png', LogoPng());
  FWin.Tree.FileActivated.Emit('/w/app/res/logo.png');
  D.RunFrames(2);
  AssertTrue(D.Exists(srTab, 'logo.png'));
  AssertTrue('no text editor', FWin.Editors.Active() = nil);
  AssertTrue(FWin.Editors.ActiveImage() <> nil);
  AssertEquals('32x24 PNG (32-bit color) ' + IntToStr(Length(LogoPng())) + ' B', FWin.Editors.ActiveImage().Info.Text);
  AssertTrue(D.Exists(srButton, 'Fit Zoom to Window'));
  { Every action on the text at the caret passes an image tab by. }
  for A in TextActions do
    AssertTrue(A, FWin.RunAction(A));
  D.PressKey(kcEscape, []);
  D.PressKey(kcEscape, []);
  D.RunFrames(2);
  AssertTrue('still shown', FWin.Editors.ActiveImage() <> nil);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'image-tab', Msg);
  AssertTrue(Msg, Ok);
end;

procedure TMainWindowTests.TestSessionRestoresAnImageTab;
var
  D: TTestDriver;
  W2: THexagramWindow;
begin
  D := Driver();
  FFs.AddFile('/w/app/res/logo.png', LogoPng());
  FWin.Editors.Open('/w/app/res/logo.png');
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 1, 2);
  FWin.StoreSession();
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  AssertEquals(2, W2.Editors.TabCount());
  AssertEquals('/w/app/res/logo.png', W2.Editors.TabPath(0));
  AssertTrue(W2.Editors.Doc(0) = nil);
  AssertEquals('the editor after it', 1, W2.Editors.Doc(1).Editor.Caret.Line);
  AssertEquals('/w/app/src/main/pascal/App.pas', W2.Editors.Active().Path);
end;

procedure TMainWindowTests.TestSessionRestores;
var
  D: TTestDriver;
  W2: THexagramWindow;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 1, 2);
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas');
  FWin.StoreSession();
  AssertTrue(FFs.Exists('/w/app/.ide/session.json'));
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  AssertEquals(2, W2.Editors.TabCount());
  AssertEquals('/w/app/src/main/pascal/app.util.pas', W2.Editors.Active().Path);
  AssertEquals(1, W2.Editors.Doc(0).Editor.Caret.Line);
end;

{ Breakpoints (with conditions), watches, Stop on Exceptions, the side
  pane's width and the bottom tool window come back with the project. }
procedure TMainWindowTests.TestSessionRestoresDebuggerAndLayout;
var
  D: TTestDriver;
  W2: THexagramWindow;
begin
  D := Driver();
  FWin.Breakpoints.Toggle('/w/app/src/main/pascal/App.pas', 3);
  FWin.Breakpoints.SetCondition('/w/app/src/main/pascal/App.pas', 5, 'N > 1');
  FWin.DebugPanel.AddWatch('Total');
  FWin.RunAction('debug.stopOnExceptions');
  FWin.RunAction('debug.evaluate');
  FWin.StoreSession();
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  AssertTrue(W2.Breakpoints.Has('/w/app/src/main/pascal/App.pas', 3));
  AssertEquals('N > 1', W2.Breakpoints.Condition('/w/app/src/main/pascal/App.pas', 5));
  AssertEquals('Total' + #10, W2.DebugPanel.WatchesText());
  AssertFalse(W2.DebugPanel.CatchExceptions);
  AssertEquals('the Debug tool window is shown', 3, W2.BottomToolWindow());
end;

{ A quit that skips closing the window keeps them: they are saved as they
  change. }
procedure TMainWindowTests.TestBreakpointsAndWatchesSaveAtOnce;
var
  D: TTestDriver;
  R: TSession;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.Editors.Active().Editor.SetCaret(2, 0);
  FWin.RunAction('debug.toggleBreakpoint');
  R := LoadSession(FFs, '/w/app');
  AssertEquals(1, R.Breakpoints.Count);
  AssertEquals(2, R.Breakpoints[0].Line);
  FWin.DebugPanel.AddWatch('N');
  AssertEquals('N', LoadSession(FFs, '/w/app').Watches[0]);
  FWin.DebugPanel.RemoveWatch(0);
  AssertEquals(0, LoadSession(FFs, '/w/app').Watches.Count);
end;

{ The window comes back where it was, at its size; maximised when it was,
  keeping the size it had before for when it is restored. }
procedure TMainWindowTests.TestSessionRestoresTheWindowFrame;
var
  D: TTestDriver;
  W2, W3: THexagramWindow;
begin
  D := Driver();
  FWin.PlatformWindow.SetPosition(PointF(40, 30));
  FWin.PlatformWindow.SetSize(SizeF(1100, 760));
  FWin.StoreSession();
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  FPlatform.ProcessPending();
  AssertEquals(40, Round(W2.PlatformWindow.Position().X));
  AssertEquals(30, Round(W2.PlatformWindow.Position().Y));
  AssertEquals(1100, Round(W2.Size.Width));
  AssertEquals(760, Round(W2.Size.Height));
  AssertTrue('not maximised', W2.PlatformWindow.State() = wsNormal);
  FWin.PlatformWindow.SetState(wsMaximised);
  FWin.StoreSession();
  W3 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  FPlatform.ProcessPending();
  AssertTrue('maximised', W3.PlatformWindow.State() = wsMaximised);
  AssertEquals('the normal size kept', 1100, Round(W3.Size.Width));
end;

{ The bottom tool windows' height comes back too. }
procedure TMainWindowTests.TestSessionRestoresTheBottomHeight;
var
  D: TTestDriver;
  W2: THexagramWindow;
  D2: TTestDriver;
begin
  D := Driver();
  FWin.RunAction('debug.evaluate');
  D.RunFrames(1);
  FWin.BottomHeight := 333;
  D.RunFrames(1);
  FWin.StoreSession();
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  D2 := TTestDriver.Create(W2, FPlatform);
  D2.Show();
  D2.RunFrames(1);
  AssertEquals(333, Round(W2.BottomHeight));
end;

procedure TMainWindowTests.TestSessionRestoresTheCommitMessageHeight;
var
  D: TTestDriver;
  W2: THexagramWindow;
  D2: TTestDriver;
begin
  D := Driver();
  FWin.RunAction('toolwindow.commit');
  D.RunFrames(1);
  FWin.CommitPanel.MessageHeight := 220;
  D.RunFrames(1);
  FWin.StoreSession();
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  D2 := TTestDriver.Create(W2, FPlatform);
  D2.Show();
  W2.RunAction('toolwindow.commit');
  D2.RunFrames(1);
  AssertEquals(220, Round(W2.CommitPanel.MessageHeight));
end;

procedure TMainWindowTests.TestClosedWindow_IsFreed;
var
  D: TTestDriver;
  W2: THexagramWindow;
  [Weak] Watch: THexagramWindow;
begin
  D := Driver();
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  W2.Show();
  W2.Editors.Open('/w/app/src/main/pascal/App.pas');
  FPlatform.ProcessPending();
  Watch := W2;
  W2.Close();
  W2 := nil;
  FPlatform.ProcessPending();
  AssertTrue('window freed', Watch = nil);
end;

procedure TMainWindowTests.TestBuildShowsProblems;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  D.PressKey(kcF9, [mdControl]);
  AssertTrue('Build tool window shown', ssChecked in D.Find(srButton, 'Build').States);
  Tries := 0;
  while FWin.BuildRunning() and (Tries < 100000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertFalse('finished', FWin.BuildRunning());
  AssertEquals('compile;', FTool.Goals);
  AssertEquals(1, FWin.BuildPanel.ProblemCount());
  FWin.BuildPanel.Problems.Activated.Emit(0);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', FWin.Editors.Active().Path);
  AssertEquals(2, FWin.Editors.Active().Editor.Caret.Line);
end;

procedure TMainWindowTests.WaitForRun();
var
  Tries: Int;
begin
  Tries := 0;
  while FWin.RunPanel.Running() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertFalse('run finished', FWin.RunPanel.Running());
end;

procedure TMainWindowTests.TestRunBuildsAndRuns;
var
  D: TTestDriver;
begin
  D := Driver();
  FTool.ExitCode := 0;
  D.PressKey(kcF10, [mdShift]);
  AssertTrue('Run tool window shown', ssChecked in D.Find(srButton, 'Run').States);
  WaitForRun();
  AssertEquals('compile -m app;', FTool.Goals);
  AssertEquals(1, FLauncher.Launched.Count);
  AssertEquals('/w/app/target/app', FLauncher.Launched[0].Executable);
  AssertEquals('hello' + #10, FWin.RunPanel.ConsoleText());
end;

procedure TMainWindowTests.TestRunAfterFailedBuildShowsProblems;
var
  D: TTestDriver;
begin
  D := Driver();
  D.PressKey(kcF10, [mdShift]);
  WaitForRun();
  FPlatform.ProcessPending();
  AssertEquals(0, FLauncher.Launched.Count);
  AssertTrue('Build tool window shown', ssChecked in D.Find(srButton, 'Build').States);
  AssertEquals(1, FWin.BuildPanel.ProblemCount());
end;

procedure TMainWindowTests.TestChooseRunConfiguration;
var
  D: TTestDriver;
begin
  D := Driver();
  FFs.AddFile('/w/app/.ide/run.json',
    '{"configurations": [{"name": "app on data", "module": "app", "args": ["data.txt"]}]}');
  FTool.ExitCode := 0;
  D.PressKey(kcF10, [mdShift, mdAlt]);
  AssertTrue('chooser', TopChooser() <> nil);
  AssertEquals(2, TopChooser().List.Count());
  D.TypeText('data');
  D.PressKey(kcEnter, []);
  WaitForRun();
  AssertEquals('data.txt', FLauncher.Launched[0].Args[0]);
  { Shift+F10 now reruns the chosen configuration. }
  D.PressKey(kcF10, [mdShift]);
  WaitForRun();
  AssertEquals(2, FLauncher.Launched.Count);
  AssertEquals('data.txt', FLauncher.Launched[1].Args[0]);
end;

function TMainWindowTests.HasGlyph(AEditor: TCodeEditor; ALine: Int; AGlyph: TGutterGlyph): Boolean;
var
  I: Int;
begin
  for I := 0 to AEditor.DecorationCount() - 1 do
    if (AEditor.Decoration(I).Line = ALine) and (AEditor.Decoration(I).Glyph = AGlyph) then
      Exit(True);
  Result := False;
end;

procedure TMainWindowTests.WaitForPause(ALine: Int);
var
  Tries: Int;
  S: TDebugSession;
begin
  Tries := 0;
  repeat
    FPlatform.ProcessPending();
    Tries := Tries + 1;
    S := FWin.DebugPanel.Session();
  until ((S <> nil) and (S.State = dbsPaused) and (S.Frames.Count > 0) and (S.Frames[0].Line = ALine)) or
    (Tries > 200000);
  { The variables and watches that follow the stop. }
  Tries := 0;
  while (S <> nil) and S.Waiting() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  for Tries := 1 to 100 do
    FPlatform.ProcessPending();
  AssertTrue('paused at line ' + IntToStr(ALine), (S <> nil) and (S.State = dbsPaused));
end;

procedure TMainWindowTests.TestToggleBreakpoint;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 2, 0);
  E := FWin.Editors.Active().Editor;
  D.PressKey(kcF8, [mdControl]);
  AssertTrue(FWin.Breakpoints.Has('/w/app/src/main/pascal/App.pas', 2));
  AssertTrue('a dot in the gutter', HasGlyph(E, 2, ggDot));
  D.PressKey(kcF8, [mdControl]);
  AssertEquals(0, FWin.Breakpoints.Count());
  AssertFalse(HasGlyph(E, 2, ggDot));
end;

procedure TMainWindowTests.TestGutterClickTogglesBreakpoint;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.Editors.Active().Editor.GutterClicked.Emit(1);
  AssertTrue(FWin.Breakpoints.Has('/w/app/src/main/pascal/App.pas', 1));
end;

procedure TMainWindowTests.TestRunGlyphOnTheProgram;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FTool.ExitCode := 0;
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  E := FWin.Editors.Active().Editor;
  AssertTrue('on the program line', HasGlyph(E, 0, ggRun));
  AssertFalse(HasGlyph(E, 1, ggRun));
  E.GutterClicked.Emit(0);
  AssertFalse('no breakpoint on the header', FWin.Breakpoints.Has('/w/app/src/main/pascal/App.pas', 0));
  AssertTrue('a choice', TopChooser() <> nil);
  AssertEquals('Run ''app''', TopChooser().Item(0).Text);
  AssertEquals('Debug ''app''', TopChooser().Item(1).Text);
  D.PressKey(kcEnter, []);
  WaitForRun();
  AssertEquals('compile -m app;', FTool.Goals);
  AssertEquals('/w/app/target/app', FLauncher.Launched[0].Executable);
end;

procedure TMainWindowTests.TestRunGlyphOnATest;
var
  D: TTestDriver;
  E: TCodeEditor;
  Tries: Int;
  A: string;
  I: Int;
begin
  D := Driver();
  FTool.ExitCode := 0;
  FFs.AddFile('/w/app/src/test/pascal/app.more.tests.pas', 'unit app.more.tests;' + #10 + 'interface' + #10 +
    'type' + #10 + '  TMoreTests = class(TTestCase)' + #10 + '  published' + #10 + '    procedure TestOne;' + #10 +
    '  end;' + #10 + 'implementation' + #10 + 'end.');
  FWin.Editors.Open('/w/app/src/test/pascal/app.more.tests.pas');
  E := FWin.Editors.Active().Editor;
  AssertTrue('the class', HasGlyph(E, 3, ggRun));
  AssertTrue('its test', HasGlyph(E, 5, ggRun));
  E.GutterClicked.Emit(5);
  AssertTrue('a choice', TopChooser() <> nil);
  AssertEquals('Run ''TMoreTests.TestOne''', TopChooser().Item(0).Text);
  FLauncher.Next := TFakeProcess.Create([
    '{"suite":"TMoreTests","test":"TestOne","outcome":"pass"}' + #10], 0, False);
  D.PressKey(kcEnter, []);
  Tries := 0;
  while FWin.TestPanel.Running() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertEquals('test-compile -m app;', FTool.Goals);
  A := '';
  for I := 0 to Length(FLauncher.Launched[0].Args) - 1 do
    A := A + FLauncher.Launched[0].Args[I] + ' ';
  AssertEquals('--format=json --suite TMoreTests.TestOne ', A);
  AssertEquals(1, FWin.TestPanel.OutcomeCount());
end;

{ An exception stop shows the raise, not the runtime's hook: the arrow at
  the raising line, in red, with the exception after it. }
procedure TMainWindowTests.TestExceptionStopShowsTheRaise;
var
  D: TTestDriver;
  E: TCodeEditor;
  A: TFakeAdapter;
  Tries, I: Int;
  S: TDebugSession;
  Found: Boolean;
begin
  D := Driver();
  FTool.ExitCode := 0;
  A := TFakeAdapter.Create();
  A.RaiseAt := 3;
  FLauncher.NextAdapter := A;
  D.PressKey(kcF9, [mdShift]);
  Tries := 0;
  repeat
    FPlatform.ProcessPending();
    Tries := Tries + 1;
    S := FWin.DebugPanel.Session();
  until ((S <> nil) and (S.State = dbsPaused) and (S.Frames.Count > 0) and not S.Waiting()) or (Tries > 200000);
  for I := 1 to 100 do
    FPlatform.ProcessPending();
  AssertTrue('paused', (S <> nil) and (S.State = dbsPaused));
  AssertEquals('the raising frame', 1, S.SelectedFrame);
  AssertTrue('its file is open', FWin.Editors.Active() <> nil);
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
  E := FWin.Editors.Active().Editor;
  AssertEquals('at the raise', 2, E.Caret.Line);
  Found := False;
  for I := 0 to E.DecorationCount() - 1 do
    if (E.Decoration(I).Line = 2) and (E.Decoration(I).Glyph = ggArrow) then
    begin
      Found := True;
      AssertEquals('red for an exception', '#db3b4bff', E.Decoration(I).Color.ToHex());
    end;
  AssertTrue('execution arrow', Found);
  AssertTrue(E.LineNote(2), Pos('Exception: too big', E.LineNote(2)) = 0);
  E.SetCaret(0, 0);
  D.PressKey(kcF10, [mdAlt]);
  AssertEquals('Show Execution Point', 2, E.Caret.Line);
end;

procedure TMainWindowTests.TestDebugShowsExecutionPoint;
var
  D: TTestDriver;
  E: TCodeEditor;
  Tries: Int;
begin
  D := Driver();
  FTool.ExitCode := 0;
  FLauncher.NextAdapter := TFakeAdapter.Create();
  FWin.Breakpoints.Toggle('/w/app/src/main/pascal/App.pas', 1);
  D.PressKey(kcF9, [mdShift]);
  AssertTrue('Debug tool window shown', ssChecked in D.Find(srButton, 'Debug').States);
  WaitForPause(1);
  AssertEquals('built with the debug profile', 'debug', FTool.LastProfiles);
  { The frame's relative path is found among the project's files. }
  AssertEquals('/w/app/src/main/pascal/App.pas', FWin.Editors.Active().Path);
  E := FWin.Editors.Active().Editor;
  AssertEquals(1, E.Caret.Line);
  AssertTrue('execution arrow', HasGlyph(E, 1, ggArrow));
  D.PressKey(kcF8, []);
  WaitForPause(2);
  AssertTrue('arrow moved', HasGlyph(E, 2, ggArrow) and not HasGlyph(E, 1, ggArrow));
  D.PressKey(kcF9, []);
  Tries := 0;
  while (FWin.DebugPanel.Session().State <> dbsEnded) and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertFalse('no arrow once it ends', HasGlyph(E, 2, ggArrow));
  AssertTrue('the breakpoint stays', HasGlyph(E, 1, ggDot));
  FWin.DebugPanel.Stop();
end;

{ Paused, the values of the names used so far in the routine show after
  their lines, and hovering a name or a member shows its value. }
procedure TMainWindowTests.TestInlineValuesAndHover;
var
  D: TTestDriver;
  E: TCodeEditor;
  F, T, Tries: Int;
  Hover: string;
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/App.pas',
    'program App;' + #10 +
    'procedure Work(N: Int);' + #10 +
    'begin' + #10 +
    '  WriteLn(N + Cfg.Size);' + #10 +
    '  WriteLn(N);' + #10 +
    'end;' + #10 +
    'begin' + #10 +
    '  Work(3);' + #10 +
    'end.');
  FTool.ExitCode := 0;
  FLauncher.NextAdapter := TFakeAdapter.Create();
  FWin.Breakpoints.Toggle('/w/app/src/main/pascal/App.pas', 3);
  D.PressKey(kcF9, [mdShift]);
  WaitForPause(3);
  E := FWin.Editors.Active().Editor;
  { The values come with the variables, which can follow the stop. }
  Tries := 0;
  while (E.LineNote(1) = '') and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertEquals('the parameter''s line', 'N = 4', E.LineNote(1));
  AssertEquals('the stop line', 'N = 4', E.LineNote(3));
  AssertEquals('not past it', '', E.LineNote(4));
  { A name the variables hold (the fake adapter's N is the 1-based stop
    line): answered at once. }
  Hover := E.HoverText(CodePos(3, 10), F, T);
  AssertEquals('N = 4', Hover);
  AssertEquals(10, F);
  AssertEquals(11, T);
  { A member: the adapter evaluates it, and the answer comes later. }
  Hover := E.HoverText(CodePos(3, 19), F, T);
  AssertEquals('not yet', '', Hover);
  AssertEquals('over Cfg.Size', 14, F);
  AssertEquals(22, T);
  Tries := 0;
  repeat
    FPlatform.ProcessPending();
    Hover := E.HoverText(CodePos(3, 19), F, T);
    Tries := Tries + 1;
  until (Hover <> '') or (Tries > 200000);
  AssertEquals('Cfg.Size = 42', Hover);
  AssertEquals('nothing over a routine called', '', E.HoverText(CodePos(3, 4), F, T));
  D.PressKey(kcF9, []);
  Tries := 0;
  while (FWin.DebugPanel.Session().State <> dbsEnded) and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertEquals('gone once it runs on', 0, E.LineNoteCount());
  AssertEquals('and no hover values', '', E.HoverText(CodePos(3, 10), F, T));
  FWin.DebugPanel.Stop();
end;

procedure TMainWindowTests.TestRunToCursor;
var
  D: TTestDriver;
  A: TFakeAdapter;
begin
  D := Driver();
  FTool.ExitCode := 0;
  A := TFakeAdapter.Create();
  A.ContinueStops := True;
  FLauncher.NextAdapter := A;
  FWin.Breakpoints.Toggle('/w/app/src/main/pascal/App.pas', 1);
  D.PressKey(kcF9, [mdShift]);
  WaitForPause(1);
  FWin.Editors.Active().Editor.SetCaret(3, 0);
  D.PressKey(kcF9, [mdAlt]);
  WaitForPause(3);
  AssertTrue('arrow at the cursor', HasGlyph(FWin.Editors.Active().Editor, 3, ggArrow));
  AssertEquals('the temporary breakpoint is gone', '2;', A.LastBreakpoints);
  AssertFalse(FWin.Breakpoints.Has('/w/app/src/main/pascal/App.pas', 3));
  FWin.DebugPanel.Stop();
end;

procedure TMainWindowTests.TestBreakpointCondition;
var
  D: TTestDriver;
  Dlg: TInputDialog;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas', 2, 0);
  Dlg := FWin.EditBreakpointCondition();
  AssertTrue('asks for the condition', Dlg <> nil);
  Dlg.Edit.Text := 'N > 1';
  Dlg.Done(drOK);
  AssertEquals('N > 1', FWin.Breakpoints.Condition('/w/app/src/main/pascal/App.pas', 2));
  Dlg := FWin.EditBreakpointCondition();
  AssertEquals('shows the current condition', 'N > 1', Dlg.Edit.Text);
  Dlg.Done(drCancel);
  AssertEquals('N > 1', FWin.Breakpoints.Condition('/w/app/src/main/pascal/App.pas', 2));
end;

procedure TMainWindowTests.TestNewWatchAndStopOnExceptions;
var
  D: TTestDriver;
  Dlg: TInputDialog;
begin
  D := Driver();
  Dlg := FWin.NewWatch();
  Dlg.Edit.Text := 'Total';
  Dlg.Done(drOK);
  AssertEquals('Total' + #10, FWin.DebugPanel.WatchesText());
  AssertTrue(FWin.DebugPanel.CatchExceptions);
  AssertTrue(FWin.RunAction('debug.stopOnExceptions'));
  AssertFalse(FWin.DebugPanel.CatchExceptions);
end;

procedure TMainWindowTests.TestSaveChecksTheFile;
var
  D: TTestDriver;
  C: TFakeChecker;
  E: TCodeEditor;
  Tries: Int;
begin
  D := Driver();
  C := TFakeChecker.Create();
  FWin.Checker := C;
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  E := FWin.Editors.Active().Editor;
  E.SetCaret(0, 0);
  D.TypeText('{ x }');
  D.PressChar('s', [mdControl]);
  Tries := 0;
  while (E.ProblemCount() = 0) and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  AssertEquals('/w/app/src/main/pascal/App.pas;', C.Checked);
  AssertEquals('a squiggle', 1, E.ProblemCount());
  AssertEquals(1, E.Problem(0).Line);
  { The caret on the problem shows its message. }
  E.SetCaret(1, 1);
  AssertTrue(FWin.StatusText(0), Pos('Undeclared variable', FWin.StatusText(0)) >= 0);
end;

procedure TMainWindowTests.TestRunAllTestsAndOpenOne;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  FTool.ExitCode := 0;
  FLauncher.Next := TFakeProcess.Create([
    '{"suite":"TAppTests","test":"TestOne","outcome":"fail","message":"no"}' + #10], 1, False);
  FWin.RunAction('hexagram.runTests');
  AssertTrue('Tests tool window shown', ssChecked in D.Find(srButton, 'Tests').States);
  Tries := 0;
  while FWin.TestPanel.Running() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FPlatform.ProcessPending();
  AssertEquals('test-compile -m app;', FTool.Goals);
  AssertEquals('/w/app/target/TestRunner', FLauncher.Launched[0].Executable);
  AssertEquals(1, FWin.TestPanel.OutcomeCount());
  FWin.TestPanel.Results.Activated.Emit(0);
  AssertEquals('/w/app/src/test/pascal/app.tests.pas', FWin.Editors.Active().Path);
  AssertEquals('the test method', 2, FWin.Editors.Active().Editor.Caret.Line);
end;

procedure TMainWindowTests.TestRerunTestsBeforeAnyRun;
var
  D: TTestDriver;
  Tries: Int;
begin
  D := Driver();
  FTool.ExitCode := 0;
  FWin.TestPanel.RerunFailed();
  AssertEquals('No failed tests to rerun', FWin.TestPanel.Status());
  AssertFalse('nothing started', FWin.TestPanel.Running());
  FLauncher.Next := TFakeProcess.Create([
    '{"suite":"TAppTests","test":"TestOne","outcome":"pass"}' + #10], 0, False);
  FWin.TestPanel.Rerun();
  Tries := 0;
  while FWin.TestPanel.Running() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FPlatform.ProcessPending();
  AssertEquals('test-compile -m app;', FTool.Goals);
  AssertEquals(1, FWin.TestPanel.OutcomeCount());
end;

const
  GitShaA = 'a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1';
  GitShaB = 'b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2';

function LogRecordA(): string;
begin
  Result := GitShaA + #31 + GitShaB + #31 + 'Ann Author' + #31 + 'ann@example.com' + #31 + '1765800000 +0000' + #31 +
    'Ann Author' + #31 + 'ann@example.com' + #31 + '1765800000 +0000' + #31 + 'HEAD -> main' + #31 +
    'Start the app' + #31 + 'It prints nothing yet,' + #10 + 'but it builds.' + #10 + #30 + #10;
end;

function LogRecordB(): string;
begin
  Result := GitShaB + #31 + '' + #31 + 'Bob Builder' + #31 + 'bob@example.com' + #31 + '1765000000 +0100' + #31 +
    'Bob Builder' + #31 + 'bob@example.com' + #31 + '1765000000 +0100' + #31 + '' + #31 +
    'Use SysUtils' + #31 + '' + #30 + #10;
end;

{ git for /w/app on branch main: App.pas modified (HEAD has a different
  second line), notes.txt new and untracked. }
function TMainWindowTests.GitRunner(): TScriptedRunner;
begin
  Result := TScriptedRunner.Create();
  Result.Answer('-C /w/app rev-parse --show-prefix', 0, #10);
  Result.Answer('--no-optional-locks -C /w/app status --porcelain=v2 -z --branch --untracked-files=all', 0,
    '# branch.oid 5d23372aa9' + #0 + '# branch.head main' + #0 + '# branch.upstream github/main' + #0 +
    '# branch.ab +1 -0' + #0 +
    '1 .M N... 100644 100644 100644 a a src/main/pascal/App.pas' + #0 +
    '? notes.txt' + #0);
  Result.Answer('--no-optional-locks -C /w/app show HEAD:src/main/pascal/App.pas', 0,
    'program App;' + #10 + 'uses SysUtils;' + #10 + 'begin' + #10 + 'end.');
  Result.Answer('--no-optional-locks -C /w/app show HEAD:src/main/pascal/app.util.pas', 0,
    'unit app.util;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.');
  { Ann wrote App.pas; Bob its second line. }
  Result.Answer('--no-optional-locks -C /w/app blame --porcelain HEAD -- src/main/pascal/App.pas', 0,
    GitShaA + ' 1 1 1' + #10 + 'author Ann Author' + #10 + 'author-mail <ann@example.com>' + #10 +
    'author-time 1765800000' + #10 + 'author-tz +0000' + #10 + 'summary Start the app' + #10 +
    'filename src/main/pascal/App.pas' + #10 + #9 + 'program App;' + #10 +
    GitShaB + ' 2 2 1' + #10 + 'author Bob Builder' + #10 + 'author-mail <bob@example.com>' + #10 +
    'author-time 1765000000' + #10 + 'author-tz +0100' + #10 + 'summary Use SysUtils' + #10 +
    'filename src/main/pascal/App.pas' + #10 + #9 + 'uses SysUtils;' + #10 +
    GitShaA + ' 3 3 2' + #10 + 'filename src/main/pascal/App.pas' + #10 + #9 + 'begin' + #10 +
    GitShaA + ' 4 4' + #10 + 'filename src/main/pascal/App.pas' + #10 + #9 + 'end.' + #10);
  Result.Answer('--no-optional-locks -C /w/app log --no-walk=unsorted --date=raw ' + LogFormat + ' ' +
    GitShaA + ' ' + GitShaB + ' --', 0, LogRecordA() + LogRecordB());
  Result.Answer('--no-optional-locks -C /w/app log --date-order --date=raw -n 2000 ' + LogFormat +
    ' --branches --remotes --tags HEAD --', 0, LogRecordA() + LogRecordB());
  Result.Answer('--no-optional-locks -C /w/app show ' + GitShaB + ':src/main/pascal/App.pas', 0,
    'program App;' + #10 + 'begin' + #10 + 'end.');
  Result.Answer('--no-optional-locks -C /w/app show ' + GitShaA + ':src/main/pascal/App.pas', 0,
    'program App;' + #10 + 'uses SysUtils;' + #10 + 'begin' + #10 + 'end.');
  Result.Answer('--no-optional-locks -C /w/app diff --name-status -z -M ' + GitShaB + ' ' + GitShaA + ' --', 0,
    'M' + #0 + 'src/main/pascal/App.pas' + #0);
  Result.Answer('--no-optional-locks -C /w/app diff-tree --root -r --no-commit-id --name-status -z -M ' + GitShaB +
    ' --', 0, 'A' + #0 + 'src/main/pascal/App.pas' + #0 + 'A' + #0 + 'gone.pas' + #0);
end;

{ Until the window has applied a git status it asked for. }
procedure TMainWindowTests.WaitForVcs();
var
  Tries: Int;
begin
  Tries := 0;
  while FWin.VcsBusy() and (Tries < 200000) do
  begin
    FPlatform.ProcessPending();
    Tries := Tries + 1;
  end;
  FPlatform.ProcessPending();
end;

procedure TMainWindowTests.TestGitStatus;
var
  D: TTestDriver;
  E: TCodeEditor;
  Tab: Int;
begin
  D := Driver();
  FFs.AddFile('/w/app/notes.txt', 'x');
  FWin.Tree.RefreshDir('/w/app');
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  { The branch in the main toolbar. }
  AssertTrue('the branch widget', D.Exists(srButton, 'main'));
  AssertTrue(D.Find(srButton, 'main').Description, Pos('github/main', D.Find(srButton, 'main').Description) >= 0);
  AssertTrue('its arrow says it opens a popup', TToolButton(D.Find(srButton, 'main').Source).DropDown);
  { Status colours: the tree and the tabs. }
  AssertTrue('App.pas in the tree', FWin.Tree.Reveal('/w/app/src/main/pascal/App.pas'));
  AssertTrue('a modified file is blue in the tree',
    FWin.Tree.ItemAt(FWin.Tree.CurrentRow()).TextColor = VcsStateColor(vfsModified, False));
  AssertTrue('notes.txt in the tree', FWin.Tree.Reveal('/w/app/notes.txt'));
  AssertTrue('an untracked one in its colour',
    FWin.Tree.ItemAt(FWin.Tree.CurrentRow()).TextColor = VcsStateColor(vfsUntracked, False));
  { App.pas opened first: the first tab. }
  Tab := 0;
  AssertTrue('and its tab', FWin.Editors.Tabs.TabColor(Tab) = VcsStateColor(vfsModified, False));
  AssertEquals('an unchanged file''s tab keeps the theme''s', 0, Int(FWin.Editors.Tabs.TabColor(1 - Tab).A));
  { The changed line in the gutter, against HEAD. }
  E := FWin.Editors.DocOf('/w/app/src/main/pascal/App.pas').Editor;
  AssertEquals(1, E.ChangeMarkCount());
  AssertEquals(1, E.ChangeMark(0).Line);
  AssertEquals(0, FWin.Editors.DocOf('/w/app/src/main/pascal/app.util.pas').Editor.ChangeMarkCount());
  { Typing changes the marks at once. }
  E.SetCaret(3, 4);
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  D.PressKey(kcEnter, []);
  D.TypeText('x');
  AssertEquals('the new line is marked too', 2, E.ChangeMarkCount());
end;

procedure TMainWindowTests.TestNotAGitRepository;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(TScriptedRunner.Create(), 'git');
  WaitForVcs();
  AssertFalse('no branch widget', FWin.VcsActive());
  AssertEquals(0, FWin.Editors.Active().Editor.ChangeMarkCount());
end;

procedure TMainWindowTests.TestChangePopupRollsBack;
var
  D: TTestDriver;
  E: TCodeEditor;
  P: TChangePopup;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  E := FWin.Editors.Active().Editor;
  AssertEquals(1, E.ChangeMarkCount());
  { A press on the mark's bar. }
  E.ChangeMarkClicked.Emit(0);
  P := FWin.ChangePopup();
  AssertTrue('the popup shows', P <> nil);
  AssertEquals('HEAD''s line', 'uses SysUtils;', P.BaseCode.Text);
  AssertEquals('numbered as HEAD numbers it', 2, P.BaseCode.FirstLineNumber);
  AssertTrue(D.Exists(srButton, 'Rollback'));
  AssertTrue(D.Exists(srButton, 'Previous Change'));
  AssertTrue(D.Exists(srButton, 'Next Change'));
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'change-popup', Msg);
  AssertTrue(Msg, Ok);
  D.Perform(srButton, 'Rollback', saPress);
  AssertEquals('the line as HEAD has it', 'uses SysUtils;', E.Line(1));
  AssertEquals('no change left', 0, E.ChangeMarkCount());
  AssertTrue('the popup closes', FWin.ChangePopup() = nil);
  { One undo step brings the change back. }
  E.Undo();
  AssertEquals('uses app.util;', E.Line(1));
  AssertEquals(1, E.ChangeMarkCount());
end;

procedure TMainWindowTests.TestNextChangeAndRollbackLines;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  E := FWin.Editors.Active().Editor;
  { A second change: a line added at the end. }
  E.SetCaret(3, 4);
  D.PressKey(kcEnter, []);
  D.TypeText('// added');
  AssertEquals(2, E.ChangeMarkCount());
  E.SetCaret(0, 0);
  FWin.RunAction('vcs.nextChange');
  AssertEquals('the first change', 1, E.Caret.Line);
  AssertTrue('its popup', FWin.ChangePopup() <> nil);
  FWin.RunAction('vcs.nextChange');
  AssertEquals('the next', 4, E.Caret.Line);
  AssertEquals('an addition has no HEAD lines', '', FWin.ChangePopup().BaseCode.Text);
  FWin.RunAction('vcs.nextChange');
  AssertEquals('round to the first', 1, E.Caret.Line);
  FWin.RunAction('vcs.prevChange');
  AssertEquals('back round to the last', 4, E.Caret.Line);
  { Rollback Lines: the change at the caret. }
  FWin.RunAction('vcs.rollback');
  AssertEquals(4, E.LineCount());
  AssertEquals(1, E.ChangeMarkCount());
  AssertEquals('the other stays', 1, E.ChangeMark(0).Line);
  { On a line no change marks, nothing happens. }
  E.SetCaret(0, 0);
  FWin.RunAction('vcs.rollback');
  AssertEquals(1, E.ChangeMarkCount());
  AssertTrue('the Git menu', D.Exists(srMenuItem, 'Git'));
end;

procedure TMainWindowTests.TestAnnotateWithGitBlame;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  E := FWin.Editors.Active().Editor;
  AssertFalse(E.AnnotationsShown());
  FWin.RunAction('vcs.annotate');
  WaitForVcs();
  AssertTrue('annotated', E.AnnotationsShown());
  AssertTrue(FWin.Annotated('/w/app/src/main/pascal/App.pas'));
  AssertEquals('the date and author', '2025-12-15 Ann Author', E.AnnotationText(0));
  AssertEquals('a line changed since HEAD has none', '', E.AnnotationText(1));
  AssertEquals('2025-12-15 Ann Author', E.AnnotationText(3));
  { They follow the lines as they are edited. }
  E.SetCaret(0, 0);
  D.PressKey(kcEnter, []);
  AssertEquals('a new line has none', '', E.AnnotationText(0));
  AssertEquals('the line it pushed down keeps its own', '2025-12-15 Ann Author', E.AnnotationText(1));
  E.Undo();
  AssertEquals('2025-12-15 Ann Author', E.AnnotationText(0));
  { Again: off. }
  FWin.RunAction('vcs.annotate');
  AssertFalse(E.AnnotationsShown());
  AssertFalse(FWin.Annotated('/w/app/src/main/pascal/App.pas'));
end;

procedure TMainWindowTests.TestBlamePopupOpensTheCommitInTheLog;
var
  D: TTestDriver;
  E: TCodeEditor;
  B, A: TRectF;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  E := FWin.Editors.Active().Editor;
  FWin.RunAction('vcs.annotate');
  WaitForVcs();
  D.RunFrames(1);
  B := E.WindowBounds();
  A := E.AnnotationRect(3);
  D.MoveTo(PointF(B.Left + A.Left + 20, B.Top + A.Top + A.Height / 2));
  AssertTrue('not at once', FWin.BlamePopup() = nil);
  D.AdvanceTime(500);
  AssertTrue('a moment later, the popup', FWin.BlamePopup() <> nil);
  AssertEquals(GitShaA, FWin.BlamePopup().Hash);
  AssertTrue('the hash is a link', D.Exists(srLink, 'a1a1a1a1'));
  AssertTrue('the whole message', D.Exists(srLabel, 'Start the app' + #10 + #10 + 'It prints nothing yet,' + #10 + 'but it builds.'));
  AssertTrue(D.Exists(srLabel, 'Ann Author <ann@example.com>'));
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'blame-popup', Msg);
  AssertTrue(Msg, Ok);
  { Onto the popup: it stays. }
  D.MoveTo(PointF(FWin.BlamePopup().WindowBounds().Left + 20, FWin.BlamePopup().WindowBounds().Top + 10));
  D.AdvanceTime(400);
  AssertTrue('over the popup it stays', FWin.BlamePopup() <> nil);
  { The hash opens the commit in the Git tool window. }
  AssertTrue(D.Perform(srLink, 'a1a1a1a1', saPress));
  AssertTrue('the popup closes', FWin.BlamePopup() = nil);
  WaitForVcs();
  AssertTrue('the Git tool window', ssChecked in D.Find(srButton, 'Git').States);
  AssertEquals('with the commit selected', GitShaA, FWin.GitLog.Selected().Hash);
  { Another line's popup, then off the annotations: it goes. }
  A := E.AnnotationRect(0);
  D.MoveTo(PointF(B.Left + A.Left + 20, B.Top + A.Top + A.Height / 2));
  D.AdvanceTime(500);
  AssertTrue(FWin.BlamePopup() <> nil);
  D.MoveTo(PointF(B.Left + E.AnnotationWidth() + 200, B.Top + A.Top + A.Height / 2));
  D.AdvanceTime(400);
  AssertTrue('off it, it goes', FWin.BlamePopup() = nil);
  { A click on an annotation opens its commit too, the log read already. }
  FWin.GitLog.List.SelectRow(1);
  E.AnnotationClicked.Emit(3);
  AssertEquals(GitShaA, FWin.GitLog.Selected().Hash);
end;

procedure TMainWindowTests.TestAnnotateKeyTypesNothing;
var
  D: TTestDriver;
  E: TCodeEditor;
  Before: string;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  E := FWin.Editors.Active().Editor;
  E.SetCaret(0, 0);
  Before := E.Text;
  D.PressCharTyping('b', [mdAlt, mdShift], 'ı');
  WaitForVcs();
  AssertTrue('annotated', E.AnnotationsShown());
  AssertEquals('nothing typed', Before, E.Text);
  D.TypeText('x');
  AssertEquals('the editor has the keys', 'x' + Before, E.Text);
end;

procedure TMainWindowTests.TestAnnotateAFileGitCannotBlame;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/app.util.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  FWin.RunAction('vcs.annotate');
  WaitForVcs();
  AssertFalse(FWin.Editors.Active().Editor.AnnotationsShown());
  AssertFalse(FWin.Annotated('/w/app/src/main/pascal/app.util.pas'));
  AssertEquals('Cannot annotate app.util.pas', Copy(FWin.StatusText(0), 0, 28));
end;

procedure TMainWindowTests.TestGitToolWindow;
var
  D: TTestDriver;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  FWin.RunAction('toolwindow.git');
  WaitForVcs();
  AssertTrue('shown', ssChecked in D.Find(srButton, 'Git').States);
  AssertEquals('the log read', 2, FWin.GitLog.List.Count());
  AssertEquals('Start the app', FWin.GitLog.List.CommitAt(0).Subject);
  { A root commit's files. }
  FWin.GitLog.List.SelectRow(1);
  WaitForVcs();
  AssertEquals(2, FWin.GitLog.Files.Count());
  { A file activated shows what the commit changed in it: a root commit's
    against nothing. }
  FWin.GitLog.Files.Activated.Emit(0);
  AssertTrue('a diff', FWin.Editors.ActiveDiff() <> nil);
  AssertEquals('App.pas (b2b2b2b2)', FWin.Editors.Tabs.Title(FWin.Editors.ActiveIndex()));
  AssertEquals('nothing before a root commit', '', FWin.Editors.ActiveDiff().View.Left.Text);
  AssertEquals('program App;' + #10 + 'begin' + #10 + 'end.', FWin.Editors.ActiveDiff().View.Right.Text);
  AssertEquals('b2b2b2b2', FWin.Editors.ActiveDiff().View.RightTitle);
  { A commit with a parent: the parent's text beside the commit's. }
  FWin.GitLog.List.SelectRow(0);
  WaitForVcs();
  FWin.GitLog.Files.Activated.Emit(0);
  AssertEquals('b2b2b2b2', FWin.Editors.ActiveDiff().View.LeftTitle);
  AssertEquals('a1a1a1a1', FWin.Editors.ActiveDiff().View.RightTitle);
  AssertEquals('program App;' + #10 + 'begin' + #10 + 'end.', FWin.Editors.ActiveDiff().View.Left.Text);
  AssertEquals(1, FWin.Editors.ActiveDiff().View.BlockCount());
  AssertEquals('a tab a commit', 2, FWin.Editors.TabCount());
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'git-tool-window', Msg);
  AssertTrue(Msg, Ok);
  { Again: hidden. }
  FWin.RunAction('toolwindow.git');
  AssertFalse(ssChecked in D.Find(srButton, 'Git').States);
end;

procedure TMainWindowTests.TestShowHistory;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TMenuPopup;
  Item: TMenuItem;
  Choose: TProc;
  I: Int;
begin
  D := Driver();
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app log --date=raw -n 2000 ' + LogFormat +
    ' --follow -- src/main/pascal/App.pas', 0, LogRecordB());
  R.Answer('--no-optional-locks -C /w/app log --date=raw -n 2000 ' + LogFormat + ' -- src/main/pascal', 0,
    LogRecordA());
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.OpenFile('/w/app/src/main/pascal/App.pas');
  AssertTrue(FWin.RunAction('vcs.showHistory'));
  WaitForVcs();
  AssertTrue('the Git tool window', ssChecked in D.Find(srButton, 'Git').States);
  AssertEquals('src/main/pascal/App.pas', FWin.GitLog.Path());
  AssertTrue('says whose history', D.Exists(srLabel, 'History of src/main/pascal/App.pas'));
  AssertEquals('its commits only', 1, FWin.GitLog.List.Count());
  AssertEquals('Use SysUtils', FWin.GitLog.List.CommitAt(0).Subject);
  AssertTrue('no graph', FWin.GitLog.List.GraphAt(0) = nil);
  D.Click(srButton, 'Show All');
  WaitForVcs();
  AssertEquals('the whole log', '', FWin.GitLog.Path());
  AssertEquals(2, FWin.GitLog.List.Count());
  AssertFalse('the bar hidden', D.Exists(srLabel, 'History of src/main/pascal/App.pas'));
  AssertTrue('the graph again', FWin.GitLog.List.GraphAt(0) <> nil);
  { A folder, from the Project tree. }
  AssertTrue(FWin.Tree.Reveal('/w/app/src/main/pascal'));
  P := FWin.ShowTreeMenu(FWin.Tree.CurrentRow());
  Item := nil;
  for I := 0 to P.Menu.Count() - 1 do
    if P.Menu.Item(I).Text() = 'Show History' then
      Item := P.Menu.Item(I);
  AssertTrue('in the tree''s menu', Item <> nil);
  FWin.ClosePopup(P);
  Choose := Item.Action;
  Choose();
  WaitForVcs();
  AssertEquals('src/main/pascal', FWin.GitLog.Path());
  AssertEquals('Start the app', FWin.GitLog.List.CommitAt(0).Subject);
end;

procedure TMainWindowTests.TestShowDiff;
var
  D: TTestDriver;
  V: TDiffViewer;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  FWin.Editors.Active().Editor.SetCaret(3, 4);
  FWin.Editors.Active().Editor.InsertText(' { done }');
  FWin.RunAction('vcs.showDiff');
  V := FWin.Editors.ActiveDiff();
  AssertTrue('a diff', V <> nil);
  AssertEquals('App.pas (HEAD)', FWin.Editors.Tabs.Title(FWin.Editors.ActiveIndex()));
  AssertEquals('HEAD', V.View.LeftTitle);
  AssertEquals('Your version', V.View.RightTitle);
  AssertEquals('program App;' + #10 + 'uses SysUtils;' + #10 + 'begin' + #10 + 'end.', V.View.Left.Text);
  AssertEquals('the editor''s text, unsaved', 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 +
    'end. { done }', V.View.Right.Text);
  AssertEquals('2 differences', V.Summary());
end;

procedure TMainWindowTests.TestShowDiffOfAFileNotInHead;
var
  D: TTestDriver;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/test/pascal/app.tests.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  FWin.RunAction('vcs.showDiff');
  AssertTrue('no diff', FWin.Editors.ActiveDiff() = nil);
  AssertTrue(FWin.StatusText(0), Pos('app.tests.pas is not in HEAD', FWin.StatusText(0)) >= 0);
end;

const
  CommitApp = '--no-optional-locks -C /w/app commit --only -F - -- src/main/pascal/App.pas';

procedure TMainWindowTests.TestCommitToolWindow;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  R := GitRunner();
  R.Answer(CommitApp, 0, '[main 1a2b3c4] Use app.util' + #10);
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  AssertFalse(FWin.CommitVisible());
  { Alt+0 shows it (the golden without the message's focus ring, which
    meets the divider). }
  FWin.RunAction('toolwindow.commit');
  P := FWin.CommitPanel;
  AssertTrue('the Commit tool window shows', FWin.CommitVisible());
  AssertEquals(2, P.Paths().Count);
  AssertEquals('src/main/pascal/App.pas', P.Paths()[0]);
  AssertEquals('notes.txt', P.Paths()[1]);
  AssertTrue(P.IsChecked('src/main/pascal/App.pas'));
  AssertFalse('an unversioned file is not ticked', P.IsChecked('notes.txt'));
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'commit-tool-window', Msg);
  AssertTrue(Msg, Ok);
  { Commit… focuses the message. }
  AssertTrue(FWin.RunAction('vcs.commit'));
  AssertTrue('still shown', FWin.CommitVisible());
  AssertTrue('its message has the focus', P.MessageEdit.HasFocus());
  { An unsaved change goes in: the editors are saved first. }
  FWin.Editors.Active().Editor.SetCaret(3, 4);
  FWin.Editors.Active().Editor.InsertText(' { done }');
  D.TypeText('Use app.util');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertTrue('git commit ran', R.Ran(CommitApp));
  AssertEquals('the message', 'Use app.util', R.LastInput());
  AssertFalse('the editor was saved', FWin.Editors.Active().Modified);
  AssertEquals('program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end. { done }',
    FFs.ReadText('/w/app/src/main/pascal/App.pas'));
  AssertEquals('the message is cleared', '', P.Message());
  AssertTrue(FWin.StatusText(0), Pos('1 file committed: Use app.util', FWin.StatusText(0)) >= 0);
  { Alt+0 hides it again. }
  FWin.RunAction('toolwindow.commit');
  AssertFalse(FWin.CommitVisible());
  FWin.RunAction('toolwindow.commit');
  AssertTrue(FWin.CommitVisible());
end;

procedure TMainWindowTests.TestCommitMessageHistory;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  Popup: TMenuPopup;
  Dlg: TSettingsDialog;
  W2: THexagramWindow;
begin
  D := Driver();
  FWin.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  R := GitRunner();
  R.Answer(CommitApp, 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.commit');
  P := FWin.CommitPanel;
  AssertTrue('on by default', P.HistoryButton.Visible);
  P.SetMessage('Use app.util'#10#10'The body.');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertEquals('', P.Message());
  AssertTrue('kept in the session',
    Pos('Use app.util', FFs.ReadText('/w/app/.ide/session.json')) >= 0);
  AssertTrue(FWin.RunAction('vcs.showMessageHistory'));
  Popup := TMenuPopup(FWin.TopPopup());
  AssertTrue('the menu', Popup <> nil);
  AssertEquals('Use app.util', Popup.Menu.Item(0).Text());
  Popup.Menu.Item(0).Activate();
  AssertEquals('Use app.util'#10#10'The body.', P.Message());
  { Another window on the project has them from the session. }
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, FLauncher, 'pdr-dap', 'hexagram-windows');
  W2.UseSettings(FWin.Settings, '/home/u/.config/hexagram/settings.json');
  AssertTrue(W2.CommitPanel.ShowMessageHistory() <> nil);
  W2.Close();
  { Off: no button, and the session forgets them. }
  Dlg := FWin.ShowSettings();
  Dlg.CommitMessageHistory.Checked := False;
  Dlg.Done(drOK);
  AssertFalse(P.HistoryButton.Visible);
  AssertFalse('forgotten', Pos('Use app.util', FFs.ReadText('/w/app/.ide/session.json')) >= 0);
  P.SetMessage('Another');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertFalse('not kept', Pos('Another', FFs.ReadText('/w/app/.ide/session.json')) >= 0);
end;

procedure TMainWindowTests.TestCommitPartOfAFile;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  V: TDiffViewer;
const
  App = 'src/main/pascal/App.pas';
  InIdx = 'GIT_INDEX_FILE=/w/app/.git/hexagram-commit-index --no-optional-locks -C /w/app ';
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/App.pas',
    'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + '  Run();' + #10 + 'end.');
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app rev-parse --absolute-git-dir', 0, '/w/app/.git' + #10);
  R.Answer('--no-optional-locks -C /w/app read-tree HEAD', 0, '');
  R.Answer('--no-optional-locks -C /w/app hash-object -w --stdin --path=' + App, 0, 'cccc' + #10);
  R.Answer('--no-optional-locks -C /w/app ls-files -s -- ' + App, 0, '100644 a 0' + #9 + App + #10);
  R.Answer('--no-optional-locks -C /w/app update-index --add --cacheinfo 100644,cccc,' + App, 0, '');
  R.Answer('--no-optional-locks -C /w/app commit -F -', 0, '');
  R.Answer('--no-optional-locks -C /w/app reset -q -- ' + App, 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('toolwindow.commit');
  P := FWin.CommitPanel;
  P.List.Activated.Emit(0);
  V := FWin.Editors.ActiveDiff();
  AssertTrue(V <> nil);
  AssertTrue('boxes in the commit''s diff', V.View.IncludeBoxes);
  AssertEquals('two changes', 2, V.View.BlockCount());
  V.View.ToggleBlock(1);
  AssertEquals('one left out', 1, P.Excluded(App).Count);
  AssertTrue('the file still goes in', P.IsChecked(App));
  { Opened again, the diff shows what is left out. }
  P.List.Activated.Emit(0);
  AssertFalse(FWin.Editors.ActiveDiff().View.BlockIncluded(1));
  AssertTrue(FWin.Editors.ActiveDiff().View.BlockIncluded(0));
  P.SetMessage('Use app.util');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertTrue(P.Note(), R.Ran(InIdx + 'commit -F -'));
  AssertTrue('the changes chosen', R.Ran(InIdx + 'update-index --add --cacheinfo 100644,cccc,' + App));
  AssertTrue('the real index follows', R.Ran('--no-optional-locks -C /w/app reset -q -- ' + App));
  AssertFalse('not the whole file', R.Ran(CommitApp));
  AssertEquals('', P.Message());
  { Clearing every box leaves the file out. }
  P.List.Activated.Emit(0);
  V := FWin.Editors.ActiveDiff();
  V.View.ToggleBlock(0);
  V.View.ToggleBlock(1);
  AssertFalse('none chosen: the file is out', P.IsChecked(App));
  AssertEquals(0, P.Excluded(App).Count);
  V.View.ToggleBlock(1);
  AssertTrue('one chosen in a file left out: that one alone', P.IsChecked(App));
  AssertEquals(1, P.Excluded(App).Count);
  AssertFalse(V.View.BlockIncluded(0));
end;

procedure TMainWindowTests.TestCommitDiffFollowsTheCommit;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  V: TDiffViewer;
  I: Int;
const
  App = 'src/main/pascal/App.pas';
  Committed = 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.';
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/App.pas',
    'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + '  Run();' + #10 + 'end.');
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app rev-parse --absolute-git-dir', 0, '/w/app/.git' + #10);
  R.Answer('--no-optional-locks -C /w/app read-tree HEAD', 0, '');
  R.Answer('--no-optional-locks -C /w/app hash-object -w --stdin --path=' + App, 0, 'cccc' + #10);
  R.Answer('--no-optional-locks -C /w/app ls-files -s -- ' + App, 0, '100644 a 0' + #9 + App + #10);
  R.Answer('--no-optional-locks -C /w/app update-index --add --cacheinfo 100644,cccc,' + App, 0, '');
  R.Answer('--no-optional-locks -C /w/app commit -F -', 0, '');
  R.Answer('--no-optional-locks -C /w/app reset -q -- ' + App, 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('toolwindow.commit');
  P := FWin.CommitPanel;
  P.List.Activated.Emit(0);
  V := FWin.Editors.ActiveDiff();
  AssertEquals('two changes', 2, V.View.BlockCount());
  V.View.ToggleBlock(1);
  { The editor in front, the diff behind it. }
  FWin.OpenFile('/w/app/src/main/pascal/App.pas');
  AssertTrue(FWin.Editors.ActiveDiff() = nil);
  P.SetMessage('Use app.util');
  P.CommitButton.PerformAction(saPress);
  { HEAD moved, and now has the change committed. }
  R.Answer('--no-optional-locks -C /w/app show HEAD:' + App, 0, Committed);
  R.Answer('--no-optional-locks -C /w/app status --porcelain=v2 -z --branch --untracked-files=all', 0,
    '# branch.oid 6e34483bb0' + #0 + '# branch.head main' + #0 + '# branch.upstream github/main' + #0 +
    '# branch.ab +2 -0' + #0 + '1 .M N... 100644 100644 100644 a a ' + App + #0);
  WaitForVcs();
  AssertTrue(P.Note(), R.Ran('GIT_INDEX_FILE=/w/app/.git/hexagram-commit-index --no-optional-locks -C /w/app commit -F -'));
  AssertTrue('the editor stays in front', FWin.Editors.ActiveDiff() = nil);
  V := nil;
  for I := 0 to FWin.Editors.TabCount() - 1 do
    if FWin.Editors.DiffAt(I) <> nil then
      V := FWin.Editors.DiffAt(I);
  AssertTrue('the diff is still open', V <> nil);
  AssertEquals('the new HEAD', Committed, V.View.Left.Text);
  AssertEquals('the change left', 1, V.View.BlockCount());
  AssertTrue('ticked again', V.View.BlockIncluded(0));
  AssertTrue('the file goes in again', P.IsChecked(App));
end;

procedure TMainWindowTests.TestCommitDiffTicksAgainWhenHeadMovesFirst;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  V: TDiffViewer;
const
  App = 'src/main/pascal/App.pas';
  Committed = 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.';
begin
  D := Driver();
  FFs.AddFile('/w/app/src/main/pascal/App.pas',
    'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + '  Run();' + #10 + 'end.');
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app rev-parse --absolute-git-dir', 0, '/w/app/.git' + #10);
  R.Answer('--no-optional-locks -C /w/app read-tree HEAD', 0, '');
  R.Answer('--no-optional-locks -C /w/app hash-object -w --stdin --path=' + App, 0, 'cccc' + #10);
  R.Answer('--no-optional-locks -C /w/app ls-files -s -- ' + App, 0, '100644 a 0' + #9 + App + #10);
  R.Answer('--no-optional-locks -C /w/app update-index --add --cacheinfo 100644,cccc,' + App, 0, '');
  R.Answer('--no-optional-locks -C /w/app commit -F -', 0, '');
  R.Answer('--no-optional-locks -C /w/app reset -q -- ' + App, 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('toolwindow.commit');
  P := FWin.CommitPanel;
  P.List.Activated.Emit(0);
  V := FWin.Editors.ActiveDiff();
  V.View.ToggleBlock(1);
  { A refresh reads the new HEAD while the commit has yet to report. }
  R.Answer('--no-optional-locks -C /w/app show HEAD:' + App, 0, Committed);
  R.Answer('--no-optional-locks -C /w/app status --porcelain=v2 -z --branch --untracked-files=all', 0,
    '# branch.oid 6e34483bb0' + #0 + '# branch.head main' + #0 + '# branch.upstream github/main' + #0 +
    '# branch.ab +2 -0' + #0 + '1 .M N... 100644 100644 100644 a a ' + App + #0);
  FWin.CommitPanel.RefreshRequested.Emit();
  WaitForVcs();
  AssertEquals('the new HEAD', Committed, V.View.Left.Text);
  P.SetMessage('Use app.util');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertTrue(P.Note(), R.Ran('GIT_INDEX_FILE=/w/app/.git/hexagram-commit-index --no-optional-locks -C /w/app commit -F -'));
  AssertEquals('the change left', 1, V.View.BlockCount());
  AssertTrue('ticked again', V.View.BlockIncluded(0));
end;

const
  OneCommit = 'cccc' + #31 + 'aaaa' + #31 + 'Ann' + #31 + 'a@x' + #31 + '100 +0000' + #31 + 'Ann' + #31 + 'a@x' + #31 +
    '100 +0000' + #31 + 'HEAD -> main' + #31 + 'Use app.util' + #31 + '' + #30 + #10;
  Outgoing = '--no-optional-locks -C /w/app log --date=raw -n 100 ' + LogFormat + ' github/main..HEAD --';
  PushArgs = 'GIT_TERMINAL_PROMPT=0 --no-optional-locks -C /w/app push github HEAD:main';

function PushRunner(R: TScriptedRunner): TScriptedRunner;
begin
  R.Answer('--no-optional-locks -C /w/app remote', 0, 'github' + #10);
  R.Answer(Outgoing, 0, OneCommit);
  R.Answer('--no-optional-locks -C /w/app push github HEAD:main', 0, '');
  Result := R;
end;

procedure TMainWindowTests.TestPush;
var
  D: TTestDriver;
  R: TScriptedRunner;
  Dlg: TPushDialog;
begin
  D := Driver();
  R := PushRunner(GitRunner());
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  AssertTrue(FWin.RunAction('vcs.push'));
  Dlg := TPushDialog(FWin.TopPopup());
  AssertTrue('the Push dialog', Dlg <> nil);
  AssertEquals('main → github : main', Dlg.TargetText());
  AssertEquals(1, Dlg.CommitCount());
  AssertEquals('Use app.util  —  Ann, cccc', Dlg.CommitText(0));
  D.Click(srButton, 'Push');
  WaitForVcs();
  AssertTrue('git push ran', R.Ran(PushArgs));
  AssertEquals('Pushed 1 commit to github/main', FWin.StatusText(0));
end;

procedure TMainWindowTests.TestGoldenPushDialog;
var
  D: TTestDriver;
  Msg: string;
begin
  D := Driver();
  FWin.StartVcs(PushRunner(GitRunner()), 'git');
  WaitForVcs();
  AssertTrue(FWin.RunAction('vcs.push'));
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'push-dialog', Msg));
end;

procedure TMainWindowTests.TestPushFailure;
var
  D: TTestDriver;
  R: TScriptedRunner;
begin
  D := Driver();
  R := PushRunner(GitRunner());
  R.AnswerError('--no-optional-locks -C /w/app push github HEAD:main', 1,
    ' ! [rejected]        main -> main (fetch first)' + #10);
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.push');
  D.Click(srButton, 'Push');
  WaitForVcs();
  AssertEquals('Push failed', FWin.StatusText(0));
  AssertEquals('a dialog says why', 1, FWin.PopupCount());
  AssertTrue(D.Find(srLabel, '! [rejected]        main -> main (fetch first)') <> nil);
  D.Click(srButton, 'OK');
  AssertEquals(0, FWin.PopupCount());
end;

procedure TMainWindowTests.TestUpdateProject;
var
  D: TTestDriver;
  R: TScriptedRunner;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app pull --ff-only', 0, 'Fast-forward' + #10);
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  { What git pull will have written. }
  FFs.WriteText('/w/app/src/main/pascal/App.pas', 'program App;' + #10 + 'begin' + #10 + 'end.');
  AssertTrue(FWin.RunAction('vcs.update'));
  WaitForVcs();
  AssertTrue(R.Ran('GIT_TERMINAL_PROMPT=0 --no-optional-locks -C /w/app pull --ff-only'));
  AssertEquals('Project updated', FWin.StatusText(0));
  AssertEquals('the editor shows it', 'program App;' + #10 + 'begin' + #10 + 'end.', FWin.Editors.Active().Editor.Text);
end;

procedure TMainWindowTests.TestFetch;
var
  D: TTestDriver;
  R: TScriptedRunner;
begin
  D := Driver();
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app fetch --all --prune', 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  AssertTrue(FWin.RunAction('vcs.fetch'));
  WaitForVcs();
  AssertTrue(R.Ran('GIT_TERMINAL_PROMPT=0 --no-optional-locks -C /w/app fetch --all --prune'));
  AssertEquals('Fetched from the remotes', FWin.StatusText(0));
end;

procedure TMainWindowTests.TestCommitAndPush;
var
  D: TTestDriver;
  R: TScriptedRunner;
begin
  D := Driver();
  R := PushRunner(GitRunner());
  R.Answer(CommitApp, 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.commit');
  FWin.CommitPanel.SetMessage('Use app.util');
  AssertTrue(FWin.RunAction('vcs.commitAndPush'));
  WaitForVcs();
  AssertTrue(R.Ran(CommitApp));
  AssertTrue('then the Push dialog', FWin.TopPopup() is TPushDialog);
end;

const
  Refs = '--no-optional-locks -C /w/app for-each-ref --format=%(HEAD)%09%(refname)%09%(upstream:short) refs/heads refs/remotes';

function BranchRunner(R: TScriptedRunner): TScriptedRunner;
begin
  R.Answer(Refs, 0,
    '*' + #9 + 'refs/heads/main' + #9 + 'github/main' + #10 +
    ' ' + #9 + 'refs/heads/topic' + #9 + '' + #10 +
    ' ' + #9 + 'refs/remotes/github/main' + #9 + '' + #10 +
    ' ' + #9 + 'refs/remotes/github/fix' + #9 + '' + #10);
  Result := R;
end;

function ItemNamed(AMenu: TMenu; const AText: string): TMenuItem;
var
  I: Int;
begin
  Result := nil;
  for I := 0 to AMenu.Count() - 1 do
    if AMenu.Item(I).Text() = AText then
      Exit(AMenu.Item(I));
end;

function TopMenu(W: THexagramWindow): TMenu;
begin
  Result := TMenuPopup(W.TopPopup()).Menu;
end;

procedure TMainWindowTests.TestBranchesPopup;
var
  D: TTestDriver;
  R: TScriptedRunner;
  M: TMenu;
begin
  D := Driver();
  R := BranchRunner(GitRunner());
  R.Answer('--no-optional-locks -C /w/app switch topic', 0, '');
  R.Answer('--no-optional-locks -C /w/app switch --track github/fix', 0, '');
  R.Answer('--no-optional-locks -C /w/app switch main', 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  D.Click(srButton, 'main');
  AssertTrue('the popup', FWin.TopPopup() is TMenuPopup);
  M := TopMenu(FWin);
  AssertTrue(ItemNamed(M, 'Update Project') <> nil);
  AssertTrue(ItemNamed(M, 'Push…') <> nil);
  AssertTrue(ItemNamed(M, 'New Branch…') <> nil);
  AssertTrue('the current branch ticked', ItemNamed(M, 'main').Checked);
  AssertFalse(ItemNamed(M, 'topic').Checked);
  AssertTrue('no checkout of the current one', ItemNamed(ItemNamed(M, 'main').SubMenu, 'Checkout') = nil);
  AssertTrue(ItemNamed(ItemNamed(M, 'Remote Branches').SubMenu, 'github/fix') <> nil);
  ItemNamed(ItemNamed(M, 'topic').SubMenu, 'Checkout').Activate();
  WaitForVcs();
  AssertTrue(R.Ran('--no-optional-locks -C /w/app switch topic'));
  AssertEquals('Checked out topic', FWin.StatusText(0));
  AssertTrue(FWin.RunAction('vcs.branches'));
  M := ItemNamed(TopMenu(FWin), 'Remote Branches').SubMenu;
  ItemNamed(ItemNamed(M, 'github/fix').SubMenu, 'Checkout').Activate();
  WaitForVcs();
  AssertTrue('a local branch tracking it', R.Ran('--no-optional-locks -C /w/app switch --track github/fix'));
  FWin.RunAction('vcs.branches');
  M := ItemNamed(TopMenu(FWin), 'Remote Branches').SubMenu;
  ItemNamed(ItemNamed(M, 'github/main').SubMenu, 'Checkout').Activate();
  WaitForVcs();
  AssertTrue('the local one there is', R.Ran('--no-optional-locks -C /w/app switch main'));
end;

procedure TMainWindowTests.TestNewBranch;
var
  D: TTestDriver;
  R: TScriptedRunner;
  Dlg: TBranchNameDialog;
begin
  D := Driver();
  R := BranchRunner(GitRunner());
  R.Answer('--no-optional-locks -C /w/app switch --create feature HEAD', 0, '');
  R.Answer('--no-optional-locks -C /w/app branch fix2 github/fix', 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.branches');
  ItemNamed(TopMenu(FWin), 'New Branch…').Activate();
  Dlg := TBranchNameDialog(FWin.TopPopup());
  AssertTrue('checked out by default', Dlg.Checkout.Checked);
  Dlg.NameEdit.Text := 'feature';
  Dlg.Done(drOK);
  WaitForVcs();
  AssertTrue(R.Ran('--no-optional-locks -C /w/app switch --create feature HEAD'));
  AssertEquals('Checked out new branch feature', FWin.StatusText(0));
  FWin.RunAction('vcs.branches');
  ItemNamed(ItemNamed(ItemNamed(TopMenu(FWin), 'Remote Branches').SubMenu, 'github/fix').SubMenu,
    'New Branch from ''github/fix''…').Activate();
  Dlg := TBranchNameDialog(FWin.TopPopup());
  Dlg.NameEdit.Text := 'fix2';
  Dlg.Checkout.Checked := False;
  Dlg.Done(drOK);
  WaitForVcs();
  AssertTrue(R.Ran('--no-optional-locks -C /w/app branch fix2 github/fix'));
end;

procedure TMainWindowTests.TestRenameAndDeleteBranch;
var
  D: TTestDriver;
  R: TScriptedRunner;
  Dlg: TBranchNameDialog;
begin
  D := Driver();
  R := BranchRunner(GitRunner());
  R.Answer('--no-optional-locks -C /w/app branch --move topic topic2', 0, '');
  R.AnswerError('--no-optional-locks -C /w/app branch --delete topic', 1,
    'error: the branch ''topic'' is not fully merged.' + #10);
  R.Answer('--no-optional-locks -C /w/app branch --delete --force topic', 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.branches');
  ItemNamed(ItemNamed(TopMenu(FWin), 'topic').SubMenu, 'Rename…').Activate();
  Dlg := TBranchNameDialog(FWin.TopPopup());
  AssertEquals('the name to edit', 'topic', Dlg.NameEdit.Text);
  Dlg.NameEdit.Text := 'topic2';
  Dlg.Done(drOK);
  AssertTrue(R.Ran('--no-optional-locks -C /w/app branch --move topic topic2'));
  FWin.RunAction('vcs.branches');
  ItemNamed(ItemNamed(TopMenu(FWin), 'topic').SubMenu, 'Delete').Activate();
  AssertTrue(R.Ran('--no-optional-locks -C /w/app branch --delete topic'));
  AssertFalse('not forced yet', R.Ran('--no-optional-locks -C /w/app branch --delete --force topic'));
  D.Click(srButton, 'Delete Anyway');
  AssertTrue(R.Ran('--no-optional-locks -C /w/app branch --delete --force topic'));
  AssertEquals('Deleted branch topic', FWin.StatusText(0));
end;

procedure TMainWindowTests.TestCommitFailureKeepsTheMessage;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
begin
  D := Driver();
  R := GitRunner();
  R.AnswerError(CommitApp, 128, 'Author identity unknown' + #10 + '*** Please tell me who you are.' + #10);
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.commit');
  P := FWin.CommitPanel;
  P.SetMessage('Use app.util');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertTrue(R.Ran(CommitApp));
  AssertTrue(P.Note(), Pos('Author identity unknown', P.Note()) >= 0);
  AssertEquals('the message stays', 'Use app.util', P.Message());
  AssertTrue('Commit can be pressed again', P.CanCommit());
end;

procedure TMainWindowTests.TestAmendCommit;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  F: string;
begin
  D := Driver();
  R := GitRunner();
  R.Answer('--no-optional-locks -C /w/app log -1 --format=%B HEAD --', 0, 'Use SysUtils' + #10 + #10);
  R.Answer('--no-optional-locks -C /w/app commit --only -F - --amend --', 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('vcs.commit');
  P := FWin.CommitPanel;
  for F in P.Paths() do
    P.SetChecked(F, False);
  P.SetAmend(True);
  AssertEquals('HEAD''s message', 'Use SysUtils', P.Message());
  P.SetMessage('Use SysUtils and app.util');
  P.CommitButton.PerformAction(saPress);
  WaitForVcs();
  AssertTrue(R.Ran('--no-optional-locks -C /w/app commit --only -F - --amend --'));
  AssertEquals('Use SysUtils and app.util', R.LastInput());
  AssertFalse('Amend is off again', P.Amend());
end;

procedure TMainWindowTests.TestRollbackFromTheCommitWindow;
var
  D: TTestDriver;
  R: TScriptedRunner;
  P: TCommitPanel;
  E: TCodeEditor;
const
  Restore = '--no-optional-locks -C /w/app restore --source=HEAD --staged --worktree -- src/main/pascal/App.pas';
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  R := GitRunner();
  R.Answer(Restore, 0, '');
  FWin.StartVcs(R, 'git');
  WaitForVcs();
  FWin.RunAction('toolwindow.commit');
  P := FWin.CommitPanel;
  E := FWin.Editors.Active().Editor;
  E.SetCaret(3, 4);
  E.InsertText(' { unsaved }');
  D.Click(srButton, 'Rollback…');
  AssertEquals('asked first', 1, FWin.PopupCount());
  D.Click(srButton, 'Cancel');
  AssertFalse('nothing rolled back', R.Ran(Restore));
  D.Click(srButton, 'Rollback…');
  D.Click(srButton, 'Rollback');
  WaitForVcs();
  AssertTrue('git restore ran', R.Ran(Restore));
  { git wrote the file (here it is unchanged): the editor shows the disk's
    text, its unsaved change gone. }
  AssertEquals('end.', E.Line(3));
  AssertFalse(FWin.Editors.Active().Modified);
end;

procedure TMainWindowTests.TestDiffFromTheCommitWindow;
var
  D: TTestDriver;
  P: TCommitPanel;
  V: TDiffViewer;
begin
  D := Driver();
  FFs.AddFile('/w/app/notes.txt', 'remember' + #10);
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  FWin.RunAction('toolwindow.commit');
  P := FWin.CommitPanel;
  P.List.Activated.Emit(0);
  V := FWin.Editors.ActiveDiff();
  AssertTrue('a diff', V <> nil);
  AssertEquals('program App;' + #10 + 'uses SysUtils;' + #10 + 'begin' + #10 + 'end.', V.View.Left.Text);
  AssertEquals('program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.', V.View.Right.Text);
  P.List.Activated.Emit(1);
  V := FWin.Editors.ActiveDiff();
  AssertTrue('a new file''s diff', V <> nil);
  AssertEquals('', V.View.Left.Text);
  AssertEquals('remember' + #10, V.View.Right.Text);
end;

procedure TMainWindowTests.TestCtrlDByFocus;
var
  D: TTestDriver;
  E: TCodeEditor;
begin
  D := Driver();
  FWin.Editors.Open('/w/app/src/main/pascal/App.pas');
  FWin.StartVcs(GitRunner(), 'git');
  WaitForVcs();
  E := FWin.Editors.Active().Editor;
  E.SetCaret(0, 0);
  D.PressChar('d', [mdControl]);
  AssertEquals('duplicated in the editor', 5, E.LineCount());
  AssertTrue('no diff', FWin.Editors.ActiveDiff() = nil);
  E.Undo();
  AssertTrue(FWin.Tree.Reveal('/w/app/src/main/pascal/app.util.pas'));
  FWin.Tree.SetFocus();
  D.PressChar('d', [mdControl]);
  AssertTrue('a diff', FWin.Editors.ActiveDiff() <> nil);
  AssertEquals('of the file chosen in the tree', '/w/app/src/main/pascal/app.util.pas', FWin.Editors.ActiveDiff().Path);
  AssertEquals('App.pas untouched', 4, E.LineCount());
end;

procedure TMainWindowTests.TestF7InADiff;
var
  D: TTestDriver;
  V: TDiffViewer;
begin
  D := Driver();
  FWin.Editors.OpenDiff('k', 'App.pas (HEAD)', '/w/app/src/main/pascal/App.pas', 'HEAD',
    'a' + #10 + 'b' + #10 + 'c' + #10 + 'd' + #10 + 'e' + #10, 'Your version',
    'a' + #10 + 'B' + #10 + 'c' + #10 + 'd' + #10 + 'E' + #10);
  V := FWin.Editors.ActiveDiff();
  D.RunFrames(1);
  AssertTrue('the right side has the focus', V.View.Right.HasFocus());
  D.PressKey(kcF7, []);
  AssertEquals('F7', 1, V.View.Right.Caret.Line);
  D.PressKey(kcF7, []);
  AssertEquals('F7 again', 4, V.View.Right.Caret.Line);
  D.PressKey(kcF7, [mdShift]);
  AssertEquals('Shift+F7', 1, V.View.Right.Caret.Line);
end;

initialization
  RegisterTest(TMainWindowTests);

end.
