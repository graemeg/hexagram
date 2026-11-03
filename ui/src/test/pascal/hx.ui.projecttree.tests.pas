{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.projecttree.tests;

interface

uses
  SysUtils, blaise.testing,
  cui.platform, cui.platform.headless, cui.toolkit.types, cui.toolkit.widget, cui.toolkit.testing,
  hx.core.memfs, hx.project.model, hx.ui.projecttree;

type
  TProjectTreeTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FTree: TProjectTree;
    function Driver(): TTestDriver;
  published
    procedure TestRootListsTheProjectDirectory;
    procedure TestBuildOutputIsHidden;
    procedure TestDirectoriesLoadWhenExpanded;
    procedure TestActivatingAFileReportsIt;
    procedure TestExternalLibraries;
    procedure TestReveal;
  end;

implementation

function TProjectTreeTests.Driver(): TTestDriver;
var
  Fs: TMemoryFileSystem;
  P: TProject;
  M: TModule;
  L: TLibrary;
begin
  Fs := TMemoryFileSystem.Create();
  Fs.AddFile('/w/app/project.xml', '<project/>');
  Fs.AddFile('/w/app/src/main/pascal/App.pas', 'program App;');
  Fs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;');
  Fs.AddFile('/w/app/target/units/App.o', 'x');
  Fs.AddFile('/w/app/.ide/session.json', '{}');
  Fs.AddFile('/repo/cui-core/src/cui.core.geometry.pas', 'unit x;');
  P := TProject.Create();
  P.Name := 'app';
  P.ProjectDir := '/w/app';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := '/w/app/src/main/pascal';
  P.Modules.Add(M);
  L := TLibrary.Create();
  L.Name := 'cui-core';
  L.Version := '0.1';
  L.SourceDir := '/repo/cui-core/src';
  P.Libraries.Add(L);
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Tree', 500, 600);
  FTree := TProjectTree.Create(nil, P, Fs);
  FWin.SetRoot(FTree);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

procedure TProjectTreeTests.TestRootListsTheProjectDirectory;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue(D.Exists(srTreeItem, 'app'));
  AssertTrue(D.Exists(srTreeItem, 'src'));
  AssertTrue(D.Exists(srTreeItem, 'project.xml'));
  AssertTrue('directories first', FTree.RowOf(FTree.ItemAt(1)) < FTree.RowOf(FTree.ItemAt(2)));
  AssertEquals('src', FTree.ItemAt(1).Text);
end;

procedure TProjectTreeTests.TestBuildOutputIsHidden;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertFalse(D.Exists(srTreeItem, 'target'));
  AssertFalse(D.Exists(srTreeItem, '.ide'));
end;

procedure TProjectTreeTests.TestDirectoriesLoadWhenExpanded;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertFalse(D.Exists(srTreeItem, 'main'));
  D.Perform(srTreeItem, 'src', saExpand);
  AssertTrue(D.Exists(srTreeItem, 'main'));
  D.Perform(srTreeItem, 'main', saExpand);
  D.Perform(srTreeItem, 'pascal', saExpand);
  AssertTrue(D.Exists(srTreeItem, 'App.pas'));
end;

procedure TProjectTreeTests.TestActivatingAFileReportsIt;
var
  D: TTestDriver;
  Got: string;
begin
  D := Driver();
  Got := '';
  FTree.FileActivated.Connect(procedure (APath: string) begin Got := APath; end);
  D.Perform(srTreeItem, 'project.xml', saPress);
  AssertEquals('/w/app/project.xml', Got);
end;

procedure TProjectTreeTests.TestExternalLibraries;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue(D.Exists(srTreeItem, 'External Libraries'));
  D.Perform(srTreeItem, 'External Libraries', saExpand);
  D.Perform(srTreeItem, 'cui-core  0.1', saExpand);
  AssertTrue(D.Exists(srTreeItem, 'cui.core.geometry.pas'));
end;

procedure TProjectTreeTests.TestReveal;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue(FTree.Reveal('/w/app/src/main/pascal/app.util.pas'));
  AssertTrue(D.Exists(srTreeItem, 'app.util.pas'));
  AssertTrue('selected', ssSelected in D.Find(srTreeItem, 'app.util.pas').States);
  AssertFalse(FTree.Reveal('/elsewhere/x.pas'));
end;

initialization
  RegisterTest(TProjectTreeTests);

end.
