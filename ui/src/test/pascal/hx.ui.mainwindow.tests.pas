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
  SysUtils, blaise.testing,
  cui.platform, cui.platform.events, cui.platform.headless,
  cui.toolkit.types, cui.toolkit.widget, cui.toolkit.testing,
  cui.widgets.codeedit, cui.widgets.containers,
  hx.core.memfs, hx.core.process, hx.project.model, hx.project.buildtool, hx.ui.mainwindow, hx.ui.chooser,
  hx.ui.editors, hx.ui.findbar;

type
  { Answers every goal with a canned compiler error. }
  TFakeBuildTool = class(IBuildTool)
  public
    Goals: string;
    function Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
    function RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
  end;

  TMainWindowTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FFs: TMemoryFileSystem;
    FWin: THexagramWindow;
    FTool: TFakeBuildTool;
    function Project(): TProject;
    function Driver(): TTestDriver;
    function TopChooser(): TChooserPopup;
  published
    procedure TestShell;
    procedure TestGoToFileByShortcut;
    procedure TestDoubleShiftSearchesEverywhere;
    procedure TestFindActionRunsTheAction;
    procedure TestToolWindowShortcut;
    procedure TestFindInFiles;
    procedure TestFindInFile;
    procedure TestReplaceInFile;
    procedure TestBackReturns;
    procedure TestSessionRestores;
    procedure TestBuildShowsProblems;
  end;

implementation

function TFakeBuildTool.Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
begin
  raise EBuildToolError.Create('not in this test');
end;

function TFakeBuildTool.RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
begin
  Goals := Goals + AGoal + ';';
  Result.ExitCode := 1;
  Result.Output := '[ERROR]   Semantic error: Undeclared identifier ''Foo'' at line 3 col 5 in app.util';
end;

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
  Result.Modules.Add(M);
end;

function TMainWindowTests.Driver(): TTestDriver;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/w/app/project.xml', '<project/>');
  FFs.AddFile('/w/app/src/main/pascal/App.pas', 'program App;' + #10 + 'uses app.util;' + #10 + 'begin' + #10 + 'end.');
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.');
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FTool := TFakeBuildTool.Create();
  FWin := THexagramWindow.Create(FApp, Project(), FFs, FTool, 'hexagram-windows');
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
  W2 := THexagramWindow.Create(FApp, Project(), FFs, FTool, 'hexagram-windows');
  AssertEquals(2, W2.Editors.DocCount());
  AssertEquals('/w/app/src/main/pascal/app.util.pas', W2.Editors.Active().Path);
  AssertEquals(1, W2.Editors.Doc(0).Editor.Caret.Line);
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

initialization
  RegisterTest(TMainWindowTests);

end.
