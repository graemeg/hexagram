{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.settingsdialog.tests;

interface

uses
  SysUtils, blaise.testing,
  bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  bui.widgets.dialogs, bui.widgets.controls, bui.widgets.basic, bui.widgets.edit,
  hx.core.settings, hx.ui.settingsdialog;

type
  TSettingsDialogTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FApplied: TIdeSettings;
    FKeymap: string;
    function Driver(ASettings: TIdeSettings): TSettingsDialog;
  published
    procedure TestPages;
    procedure TestAppearanceChoice;
    procedure TestOpenProjectChoice;
    procedure TestStartupChoice;
    procedure TestAccentColour;
    procedure TestKeymap;
    procedure TestCancelChangesNothing;
    procedure TestParameterHints;
    procedure TestPasBuild;
    procedure TestCommitMessageHistory;
  end;

implementation

function TSettingsDialogTests.Driver(ASettings: TIdeSettings): TSettingsDialog;
var
  D: TTestDriver;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Main', 1000, 700);
  FWin.SetRoot(TWidget.Create(nil));
  D := TTestDriver.Create(FWin, FPlatform);
  D.Show();
  FApplied := nil;
  FKeymap := '';
  Result := ShowSettingsDialog(FWin, ASettings, 'hexagram-windows',
    procedure (S: TIdeSettings; const AKeymapId: string)
    begin
      FApplied := S;
      FKeymap := AKeymapId;
    end);
end;

procedure TSettingsDialogTests.TestPages;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertEquals(6, Dlg.PageCount());
  AssertEquals('Appearance', Dlg.PageTitle(0));
  AssertEquals('System Settings', Dlg.PageTitle(1));
  AssertEquals('Keymap', Dlg.PageTitle(2));
  AssertEquals('Editor', Dlg.PageTitle(3));
  AssertEquals('Build Tools', Dlg.PageTitle(4));
  AssertEquals('Version Control', Dlg.PageTitle(5));
  AssertTrue('the first page shown', Dlg.LightTheme.IsEffectivelyVisible());
  AssertFalse('the others hidden', Dlg.SameWindow.IsEffectivelyVisible());
end;

procedure TSettingsDialogTests.TestAppearanceChoice;
var
  Dlg: TSettingsDialog;
  S: TIdeSettings;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertTrue('the system''s theme by default', Dlg.SystemTheme.Checked);
  Dlg.DarkTheme.Checked := True;
  AssertFalse('one theme at a time', Dlg.SystemTheme.Checked);
  Dlg.Done(drOK);
  AssertTrue(FApplied.Appearance = apDark);
  S := TIdeSettings.Create();
  S.Appearance := apDark;
  Dlg := Driver(S);
  AssertTrue('shows the current theme', Dlg.DarkTheme.Checked);
end;

procedure TSettingsDialogTests.TestOpenProjectChoice;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertTrue('the default', Dlg.SameWindow.Checked);
  Dlg.AskEachTime.Checked := True;
  AssertFalse('one choice at a time', Dlg.SameWindow.Checked);
  Dlg.Done(drOK);
  AssertTrue(FApplied <> nil);
  AssertTrue(FApplied.OpenProject = opAsk);
end;

procedure TSettingsDialogTests.TestStartupChoice;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertTrue('the default', Dlg.ReopenLastProject.Checked);
  Dlg.ShowRecentProjects.Checked := True;
  AssertFalse('one choice at a time', Dlg.ReopenLastProject.Checked);
  Dlg.Done(drOK);
  AssertTrue(FApplied.Startup = suShowProjects);
end;

{ The accent colour: the theme's own, or one picked with the colour
  dialog (Choose…); Default goes back to the theme's. }
procedure TSettingsDialogTests.TestAccentColour;
var
  Dlg: TSettingsDialog;
  Picker: TColourDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertEquals('the theme''s', '', Dlg.AccentColour);
  Picker := Dlg.ChooseAccent();
  Picker.HexEdit.Text := '#c75450';
  Picker.Done(drOK);
  AssertEquals('#c75450', Dlg.AccentColour);
  Dlg.Done(drOK);
  AssertEquals('applied', '#c75450', FApplied.AccentColour);
  Dlg := Driver(FApplied);
  AssertEquals('shown when opened again', '#c75450', Dlg.AccentColour);
  Dlg.UseDefaultAccent();
  Dlg.Done(drOK);
  AssertEquals('the theme''s again', '', FApplied.AccentColour);
end;

{ Editor > Inlay Hints: the parameter name hints, on or off. }
procedure TSettingsDialogTests.TestParameterHints;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertTrue('on by default', Dlg.ParameterHints.Checked);
  Dlg.ShowPage(3);
  AssertTrue('on the Editor page', Dlg.ParameterHints.IsEffectivelyVisible());
  Dlg.ParameterHints.Checked := False;
  Dlg.Done(drOK);
  AssertFalse(FApplied.ParameterHints);
  Dlg := Driver(FApplied);
  AssertFalse('shown when opened again', Dlg.ParameterHints.Checked);
end;

procedure TSettingsDialogTests.TestPasBuild;
var
  Dlg: TSettingsDialog;
  S: TIdeSettings;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertEquals('empty: looked for', '', Dlg.PasBuild.Text);
  Dlg.ShowPage(4);
  AssertTrue('on the Build Tools page', Dlg.PasBuild.IsEffectivelyVisible());
  Dlg.PasBuild.Text := '  /opt/pasbuild/bin/pasbuild ';
  Dlg.Done(drOK);
  AssertEquals('trimmed', '/opt/pasbuild/bin/pasbuild', FApplied.PasBuild);
  S := TIdeSettings.Create();
  S.PasBuild := '/usr/local/bin/pasbuild';
  Dlg := Driver(S);
  AssertEquals('shown when opened again', '/usr/local/bin/pasbuild', Dlg.PasBuild.Text);
end;

procedure TSettingsDialogTests.TestKeymap;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  Dlg.ShowPage(2);
  AssertTrue(Dlg.KeymapList.Visible);
  AssertTrue(Dlg.KeymapList.ItemCount() >= 2);
  Dlg.KeymapList.ItemIndex := Dlg.KeymapIndexOf('intellij-macos');
  Dlg.Apply();
  AssertEquals('Apply keeps it open and applies', 'intellij-macos', FKeymap);
  AssertTrue(FWin.PopupCount() > 0);
end;

procedure TSettingsDialogTests.TestCancelChangesNothing;
var
  Dlg: TSettingsDialog;
  S: TIdeSettings;
begin
  S := TIdeSettings.Create();
  Dlg := Driver(S);
  Dlg.NewWindow.Checked := True;
  Dlg.Done(drCancel);
  AssertTrue(FApplied = nil);
  AssertTrue(S.OpenProject = opSameWindow);
end;

procedure TSettingsDialogTests.TestCommitMessageHistory;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  AssertTrue('on by default', Dlg.CommitMessageHistory.Checked);
  Dlg.ShowPage(5);
  AssertTrue('on the Version Control page', Dlg.CommitMessageHistory.IsEffectivelyVisible());
  Dlg.CommitMessageHistory.Checked := False;
  Dlg.Done(drOK);
  AssertFalse(FApplied.CommitMessageHistory);
  Dlg := Driver(FApplied);
  AssertFalse('shown when opened again', Dlg.CommitMessageHistory.Checked);
end;

initialization
  RegisterTest(TSettingsDialogTests);
end.
