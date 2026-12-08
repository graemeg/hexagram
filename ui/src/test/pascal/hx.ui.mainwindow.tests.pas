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
  SysUtils, Generics.Collections, blaise.testing, hx.core.files,
  bui.core.geometry, bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  bui.widgets.codeedit, bui.widgets.containers,
  hx.core.memfs, hx.core.process, hx.project.model, hx.project.buildtool, hx.ui.mainwindow, hx.ui.chooser,
  hx.ui.editors, hx.ui.findbar, hx.ui.findpanel, hx.ui.fakes,
  hx.core.debugsession, bui.widgets.dialogs, bui.widgets.menus, hx.ui.runconfigdialog,
  hx.core.settings, hx.core.keymap, hx.project.session, hx.ui.settingsdialog, bui.toolkit.theme, bui.toolkit.theme.highcontrast, bui.graphics.hvif, hx.ui.icons, hx.ui.icondata, hx.project.newfile, hx.ui.newelement, hx.ui.projecttree, bui.widgets.views;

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
    function HasGlyph(AEditor: TCodeEditor; ALine: Int; AGlyph: TGutterGlyph): Boolean;
    function Driver(): TTestDriver;
    function TopChooser(): TChooserPopup;
  published
    procedure TestShell;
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
    procedure TestExtendAndShrinkSelection;
    procedure TestDeclarationAndImplementation;
    procedure TestGoToDeclaration;
    procedure TestGoToDeclarationInTheToolchain;
    procedure TestGoToDeclarationOutsideTheUses;
    procedure TestGoToDeclarationOutsideTheUsesChooses;
    procedure TestStopBackgroundWork;
    procedure TestIndexFollowsTheDisk;
    procedure TestGoToImplementation;
    procedure TestRecentLocations;
    procedure TestBreadcrumbs;
    procedure TestCallHierarchy;
    procedure TestGoToClassAndSymbol;
    procedure TestIndexIsPersisted;
    procedure TestFindUsages;
    procedure TestUsagesHighlightedAtTheCaret;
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
    procedure TestSessionRestoresDebuggerAndLayout;
    procedure TestBreakpointsAndWatchesSaveAtOnce;
    procedure TestSessionRestoresTheWindowFrame;
    procedure TestSessionRestoresTheBottomHeight;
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
    procedure TestDebugShowsExecutionPoint;
    procedure TestInlineValuesAndHover;
    procedure TestRunToCursor;
    procedure TestBreakpointCondition;
    procedure TestNewWatchAndStopOnExceptions;
    procedure TestSaveChecksTheFile;
    procedure TestRunAllTestsAndOpenOne;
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
  AssertEquals(2, W2.Editors.DocCount());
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
  for Tries := 1 to 1000 do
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

initialization
  RegisterTest(TMainWindowTests);

end.
