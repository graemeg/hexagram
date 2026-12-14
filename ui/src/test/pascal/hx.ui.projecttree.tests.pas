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
  bui.core.colour, bui.platform, bui.platform.headless, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  hx.core.memfs, hx.project.model, hx.ui.projecttree;

type
  TProjectTreeTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FTree: TProjectTree;
    FFs: TMemoryFileSystem;
    function Driver(): TTestDriver;
  published
    procedure TestRootListsTheProjectDirectory;
    procedure TestBuildOutputIsHidden;
    procedure TestDirectoriesLoadWhenExpanded;
    procedure TestActivatingAFileReportsIt;
    procedure TestExternalLibraries;
    procedure TestReveal;
    procedure TestRefreshDir;
    procedure TestStatusColours;
  end;

implementation

function TProjectTreeTests.Driver(): TTestDriver;
var
  P: TProject;
  M: TModule;
  L: TLibrary;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/w/app/project.xml', '<project/>');
  FFs.AddFile('/w/app/src/main/pascal/App.pas', 'program App;');
  FFs.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;');
  FFs.AddFile('/w/app/target/units/App.o', 'x');
  FFs.AddFile('/w/app/.ide/session.json', '{}');
  FFs.AddFile('/repo/bui-core/src/bui.core.geometry.pas', 'unit x;');
  P := TProject.Create();
  P.Name := 'app';
  P.ProjectDir := '/w/app';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := '/w/app/src/main/pascal';
  P.Modules.Add(M);
  L := TLibrary.Create();
  L.Name := 'bui-core';
  L.Version := '0.1';
  L.SourceDir := '/repo/bui-core/src';
  P.Libraries.Add(L);
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Tree', 500, 600);
  FTree := TProjectTree.Create(nil, P, FFs);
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
  D.Perform(srTreeItem, 'bui-core  0.1', saExpand);
  AssertTrue(D.Exists(srTreeItem, 'bui.core.geometry.pas'));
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

{ A directory changed on disk: its entries are listed again, what was
  expanded below it stays expanded; one never loaded is left alone. }
procedure TProjectTreeTests.TestRefreshDir;
var
  D: TTestDriver;
begin
  D := Driver();
  D.Perform(srTreeItem, 'src', saExpand);
  D.Perform(srTreeItem, 'main', saExpand);
  D.Perform(srTreeItem, 'pascal', saExpand);
  FFs.AddFile('/w/app/src/main/pascal/Fresh.pas', 'unit Fresh; end.');
  FFs.Remove('/w/app/src/main/pascal/App.pas');
  FTree.RefreshDir('/w/app/src/main/pascal');
  D.RunFrames(1);
  AssertTrue('new', D.Exists(srTreeItem, 'Fresh.pas'));
  AssertFalse('gone', D.Exists(srTreeItem, 'App.pas'));
  FFs.AddFile('/w/app/src/notes.txt', 'n');
  FTree.RefreshDir('/w/app/src');
  D.RunFrames(1);
  AssertTrue(D.Exists(srTreeItem, 'notes.txt'));
  AssertTrue('still expanded below', D.Exists(srTreeItem, 'Fresh.pas'));
  FTree.RefreshDir('/w/app/nowhere');
  FTree.RefreshDir('/w/app/src/test');
  D.RunFrames(1);
  AssertFalse('never loaded', D.Exists(srTreeItem, 'app.tests.pas'));
end;

procedure TProjectTreeTests.TestStatusColours;
var
  D: TTestDriver;
  Blue: TColor;
  Changed: string;
begin
  D := Driver();
  Blue := TColor.FromHex('#3574f0');
  Changed := '/w/app/src/main/pascal/app.util.pas';
  FTree.StatusColor := function (const APath: string): TColor
    begin
      if APath = Changed then
        Result := Blue
      else
        Result := TColor.FromHex('#00000000');
    end;
  { Items loaded from now on take their colour. }
  AssertTrue(FTree.Reveal(Changed));
  AssertTrue('coloured as it loads', FTree.ItemAt(FTree.CurrentRow()).TextColor = Blue);
  AssertTrue(FTree.Reveal('/w/app/src/main/pascal/App.pas'));
  AssertEquals('another file keeps the theme''s', 0, Int(FTree.ItemAt(FTree.CurrentRow()).TextColor.A));
  { The status changed: every loaded item takes its new colour. }
  Changed := '/w/app/src/main/pascal/App.pas';
  FTree.Recolor();
  AssertTrue(FTree.ItemAt(FTree.CurrentRow()).TextColor = Blue);
  AssertTrue(FTree.Reveal('/w/app/src/main/pascal/app.util.pas'));
  AssertEquals(0, Int(FTree.ItemAt(FTree.CurrentRow()).TextColor.A));
  { Directories are not coloured. }
  AssertTrue(FTree.Reveal('/w/app/src/main/pascal'));
  AssertEquals(0, Int(FTree.ItemAt(FTree.CurrentRow()).TextColor.A));
end;

initialization
  RegisterTest(TProjectTreeTests);

end.
