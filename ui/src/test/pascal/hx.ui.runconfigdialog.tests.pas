{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.runconfigdialog.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  cui.platform, cui.platform.events, cui.platform.headless,
  cui.toolkit.types, cui.toolkit.widget, cui.toolkit.testing,
  cui.widgets.dialogs,
  hx.core.process, hx.project.model, hx.project.runconfig, hx.ui.runconfigdialog;

type
  TRunConfigDialogTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FDlg: TRunConfigDialog;
    FSaved: TRunConfigs;
    FLaunched: string;
    function Project(): TProject;
    function Driver(): TTestDriver;
  published
    procedure TestShowsTheConfigurations;
    procedure TestProfilesAreCheckboxes;
    procedure TestEditAndSave;
    procedure TestAddCopyRemove;
    procedure TestRunAndDebug;
    procedure TestArguments;
  end;

implementation

function TRunConfigDialogTests.Project(): TProject;
var
  M: TModule;
begin
  Result := TProject.Create();
  Result.Name := 'app';
  Result.ProjectDir := '/w/app';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.Kind := mkApplication;
  M.Executable := '/w/app/target/app';
  Result.Modules.Add(M);
  Result.AvailableProfiles.Add('debug');
  Result.AvailableProfiles.Add('release');
end;

function TRunConfigDialogTests.Driver(): TTestDriver;
var
  P: TProject;
  Configs: TRunConfigs;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Main', 1000, 700);
  FWin.SetRoot(TWidget.Create(nil));
  P := Project();
  Configs := DeriveRunConfigs(P);
  FSaved := nil;
  FLaunched := '';
  FDlg := ShowRunConfigDialog(FWin, P, Configs, 'app',
    procedure (AConfigs: TRunConfigs) begin FSaved := AConfigs; end,
    procedure (const AName: string; ADebug: Boolean)
    begin
      if ADebug then FLaunched := 'debug ' + AName else FLaunched := 'run ' + AName;
    end);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

procedure TRunConfigDialogTests.TestShowsTheConfigurations;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertEquals(1, FDlg.ConfigCount());
  AssertEquals('the chosen one is selected', 'app', FDlg.NameEdit.Text);
  AssertTrue(D.Exists(srLabel, 'PasBuild'));
  AssertTrue('a detected configuration says so', Pos('Detected from the project', FDlg.Banner()) >= 0);
end;

procedure TRunConfigDialogTests.TestProfilesAreCheckboxes;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertEquals('one per profile in project.xml', 2, FDlg.ProfileCount());
  AssertEquals('debug', FDlg.Profile(0).Text);
  AssertFalse(FDlg.Profile(0).Checked);
  AssertTrue(D.Exists(srCheckBox, 'release'));
end;

procedure TRunConfigDialogTests.TestEditAndSave;
var
  D: TTestDriver;
begin
  D := Driver();
  FDlg.Profile(1).Checked := True;
  FDlg.NameEdit.Text := 'app (release)';
  FDlg.Done(drOK);
  AssertTrue('saved', FSaved <> nil);
  AssertEquals('app (release)', FSaved[0].Name);
  AssertEquals('release', JoinArgs(FSaved[0].Profiles));
end;

procedure TRunConfigDialogTests.TestAddCopyRemove;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertEquals('icon buttons name themselves in a tooltip', 'Remove Configuration',
    D.Find(srButton, 'Remove Configuration').Description);
  D.Perform(srButton, 'Copy Configuration', saPress);
  AssertEquals(2, FDlg.ConfigCount());
  AssertEquals('the copy is selected', 'app (copy)', FDlg.NameEdit.Text);
  AssertTrue('and is the user''s own', Pos('Detected', FDlg.Banner()) < 0);
  D.Perform(srButton, 'Add Configuration', saPress);
  AssertEquals(3, FDlg.ConfigCount());
  AssertEquals('Unnamed', FDlg.NameEdit.Text);
  D.Perform(srButton, 'Remove Configuration', saPress);
  AssertEquals(2, FDlg.ConfigCount());
  FDlg.Done(drApply);
  AssertEquals('Apply saves without closing', 2, FSaved.Count);
  AssertTrue(FWin.PopupCount() > 0);
end;

procedure TRunConfigDialogTests.TestRunAndDebug;
var
  D: TTestDriver;
begin
  D := Driver();
  FDlg.Done(drNo);
  AssertEquals('debug app', FLaunched);
  AssertTrue('saved first', FSaved <> nil);
end;

procedure TRunConfigDialogTests.TestArguments;
var
  D: TTestDriver;
begin
  D := Driver();
  FDlg.ArgsEdit.Text := '--demo "two words" x';
  FDlg.Done(drYes);
  AssertEquals('run app', FLaunched);
  AssertEquals(3, Length(FSaved[0].Args));
  AssertEquals('two words', FSaved[0].Args[1]);
  AssertEquals('shown quoted', '--demo "two words" x', FormatArgList(FSaved[0].Args));
end;

initialization
  RegisterTest(TRunConfigDialogTests);
end.
