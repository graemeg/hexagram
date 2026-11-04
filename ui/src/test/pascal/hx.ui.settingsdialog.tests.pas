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
  cui.platform, cui.platform.events, cui.platform.headless,
  cui.toolkit.types, cui.toolkit.widget, cui.toolkit.testing,
  cui.widgets.dialogs,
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
    procedure TestOpenProjectChoice;
    procedure TestKeymap;
    procedure TestCancelChangesNothing;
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
  AssertEquals(2, Dlg.PageCount());
  AssertEquals('System Settings', Dlg.PageTitle(0));
  AssertEquals('Keymap', Dlg.PageTitle(1));
  AssertTrue('the first page shown', Dlg.SameWindow.Visible);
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

procedure TSettingsDialogTests.TestKeymap;
var
  Dlg: TSettingsDialog;
begin
  Dlg := Driver(TIdeSettings.Create());
  Dlg.ShowPage(1);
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

initialization
  RegisterTest(TSettingsDialogTests);
end.
