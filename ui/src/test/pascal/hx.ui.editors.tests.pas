{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.editors.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, bui.core.bytes,
  bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  bui.widgets.codeedit,
  bui.widgets.dialogs, bui.toolkit.theme, bui.toolkit.theme.highcontrast, bui.graphics.golden,
  hx.core.memfs, hx.ui.icons, hx.ui.icondata, hx.ui.imageviewer, hx.ui.editors, hx.ui.diskwatch, hx.ui.highlighters, hx.ui.fakes;

type
  TEditorAreaTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FFs: TMemoryFileSystem;
    FArea: TEditorArea;
    FWatcher: TFakeWatcher;
    FDisk: TDiskWatch;
    function Driver(): TTestDriver;
    procedure Watching();
    procedure Pump(const APath, AText: string; AMs: Int);
    function WatchedSoon(const APath: string; AWatched: Boolean): Boolean;
  protected
    procedure TearDown; override;
  published
    procedure TestOpenShowsATab;
    procedure TestOpeningTwiceSwitches;
    procedure TestDocumentHighlighting;
    procedure TestTypingMarksModifiedAndSaveClears;
    procedure TestOpenAtLine;
    procedure TestLibrarySourcesAreReadOnly;
    procedure TestGoldenReadOnlyBanner;
    procedure TestCloseUnmodified;
    procedure TestCloseModifiedAsks;
    procedure TestOverlayAndRecent;
    procedure TestMissingFile;
    procedure TestWatchesOpenFiles;
    procedure TestWatchIsShared;
    procedure TestReloadsAnUneditedFile;
    { Local History hears of an opened file, and of a reload before and
      after the text is replaced. }
    procedure TestOpenAndReloadAreSignalled;
    procedure TestOwnSaveIsQuiet;
    procedure TestAsksWhenEdited;
    procedure TestKeepMemoryChanges;
    { A change event while typing, the disk as it was (NFS revalidating its
      attributes, a touch): no question. }
    procedure TestUnchangedDiskIsQuietWhileEdited;
    procedure TestAtomicSaveRewatches;
    procedure TestDeletedOnDisk;
    procedure TestAnImageOpensInAViewer;
    procedure TestImageTabsAmongEditors;
    procedure TestAnImageReloadsWhenChangedOnDisk;
    { A comparison opens in a tab of its own, one a key: opening it again
      shows the new texts in the same tab; the file itself opens in an
      editor beside it. }
    procedure TestADiffOpensInATab;
  end;

implementation

function TEditorAreaTests.Driver(): TTestDriver;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/p/a.pas', 'unit a;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.');
  FFs.AddFile('/p/b.txt', 'notes');
  FFs.AddFile('/p/project.xml', '<project/>');
  FFs.AddFile('/p/README.md', '# Read me');
  FFs.AddFile('/p/plan.adoc', '= Plan');
  FFs.AddFile('/lib/x.pas', 'unit x;');
  FFs.AddFile('/p/res/grid.hvif', StringOfBytes(IconData('grid', False)));
  FFs.AddFile('/p/res/run.hvif', StringOfBytes(IconData('run', False)));
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Editors', 800, 600);
  FArea := TEditorArea.Create(nil, FFs,
    function (const APath: string; out ABanner: string): Boolean
    begin
      Result := Copy(APath, 0, 5) = '/lib/';
      ABanner := 'x 1.0';
    end);
  FWin.SetRoot(FArea);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

procedure TEditorAreaTests.TestOpenShowsATab;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue(FArea.Open('/p/a.pas'));
  D.RunFrames(1);
  AssertTrue(D.Exists(srTab, 'a.pas'));
  AssertEquals('/p/a.pas', FArea.Active().Path);
  AssertTrue('Pascal highlighting', FArea.Active().Editor.Highlighter <> nil);
  AssertTrue('focused', FWin.Focus = FArea.Active().Editor);
end;

procedure TEditorAreaTests.TestOpeningTwiceSwitches;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/a.pas');
  FArea.Open('/p/b.txt');
  FArea.Open('/p/a.pas');
  AssertEquals(2, FArea.TabCount());
  AssertEquals(0, FArea.ActiveIndex());
  AssertTrue('no highlighting for text', FArea.Doc(1).Editor.Highlighter = nil);
end;

procedure TEditorAreaTests.TestDocumentHighlighting;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/project.xml');
  FArea.Open('/p/README.md');
  FArea.Open('/p/plan.adoc');
  AssertTrue('xml', FArea.Doc(0).Editor.Highlighter is TXmlHighlighter);
  AssertTrue('markdown', FArea.Doc(1).Editor.Highlighter is TMarkdownHighlighter);
  AssertTrue('asciidoc', FArea.Doc(2).Editor.Highlighter is TAsciiDocHighlighter);
end;

procedure TEditorAreaTests.TestTypingMarksModifiedAndSaveClears;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/b.txt');
  D.TypeText('x');
  AssertTrue(FArea.Active().Modified);
  AssertTrue(D.Exists(srTab, '*b.txt'));
  AssertTrue(FArea.Save(FArea.Active()));
  AssertFalse(FArea.Active().Modified);
  AssertTrue(D.Exists(srTab, 'b.txt'));
  AssertEquals('xnotes', FFs.ReadText('/p/b.txt'));
end;

procedure TEditorAreaTests.TestOpenAtLine;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/a.pas', 2, 3);
  AssertTrue(FArea.Active().Editor.Caret = CodePos(2, 3));
end;

procedure TEditorAreaTests.TestLibrarySourcesAreReadOnly;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/lib/x.pas');
  D.RunFrames(1);
  AssertTrue(FArea.Active().ReadOnly);
  AssertTrue(FArea.Active().Editor.ReadOnly);
  AssertTrue('banner', D.Exists(srLabel, 'Library source (read-only). x 1.0  /lib/x.pas'));
  D.TypeText('zzz');
  AssertFalse('cannot modify', FArea.Active().Modified);
  AssertFalse(FArea.Save(FArea.Active()));
end;

{ A tinted strip above the text, in both appearances. }
procedure TEditorAreaTests.TestGoldenReadOnlyBanner;
var
  D: TTestDriver;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FArea.Open('/lib/x.pas');
  D.RunFrames(1);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'read-only-banner', Msg);
  AssertTrue(Msg, Ok);
  CurrentTheme().Dark := True;
  UseDarkIcons(True);
  try
    FWin.InvalidateAll();
    D.RunFrames(1);
    Ok := D.MatchesGolden(ModuleTestResource('golden'), 'read-only-banner-dark', Msg);
    AssertTrue(Msg, Ok);
    SetCurrentTheme(THighContrastTheme.Create());
    CurrentTheme().Dark := True;
    FWin.InvalidateAll();
    D.RunFrames(1);
    Ok := D.MatchesGolden(ModuleTestResource('golden'), 'read-only-banner-hc-dark', Msg);
    AssertTrue(Msg, Ok);
    CurrentTheme().Dark := False;
    UseDarkIcons(False);
    FWin.InvalidateAll();
    D.RunFrames(1);
    Ok := D.MatchesGolden(ModuleTestResource('golden'), 'read-only-banner-hc', Msg);
    AssertTrue(Msg, Ok);
  finally
    SetCurrentTheme(TTheme.Create());
    UseDarkIcons(False);
  end;
end;

procedure TEditorAreaTests.TestCloseUnmodified;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/a.pas');
  FArea.Open('/p/b.txt');
  D.Perform(srButton, 'Close a.pas', saPress);
  AssertEquals(1, FArea.TabCount());
  AssertEquals('/p/b.txt', FArea.Active().Path);
end;

procedure TEditorAreaTests.TestCloseModifiedAsks;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/b.txt');
  D.TypeText('y');
  FArea.CloseDoc(0);
  AssertEquals('asked', 1, FWin.PopupCount());
  D.Click(srButton, 'Cancel');
  AssertEquals('cancel keeps it', 1, FArea.TabCount());
  FArea.CloseDoc(0);
  D.Click(srButton, 'Yes');
  AssertEquals('saved and closed', 0, FArea.TabCount());
  AssertEquals('ynotes', FFs.ReadText('/p/b.txt'));
end;

procedure TEditorAreaTests.TestOverlayAndRecent;
var
  D: TTestDriver;
  T: string;
begin
  D := Driver();
  FArea.Open('/p/a.pas');
  FArea.Open('/p/b.txt');
  AssertFalse('unmodified: no overlay', FArea.OverlayText('/p/b.txt', T));
  D.TypeText('q');
  AssertTrue(FArea.OverlayText('/p/b.txt', T));
  AssertEquals('qnotes', T);
  AssertEquals('/p/b.txt', FArea.RecentFiles()[0]);
  AssertEquals('/p/a.pas', FArea.RecentFiles()[1]);
end;

procedure TEditorAreaTests.TestMissingFile;
begin
  Driver();
  AssertFalse(FArea.Open('/nope.pas'));
  AssertEquals(0, FArea.TabCount());
end;

procedure TEditorAreaTests.Watching();
begin
  FWatcher := TFakeWatcher.Create();
  FDisk := TDiskWatch.Create(FWatcher, FPlatform);
  FArea.DiskWatch := FDisk;
end;

procedure TEditorAreaTests.TearDown;
begin
  if FDisk <> nil then
    FDisk.Stop();
  FDisk := nil;
end;

{ Pump the UI for up to AMs milliseconds, until APath's editor holds AText
  or a dialog opens. }
procedure TEditorAreaTests.Pump(const APath, AText: string; AMs: Int);
var
  Ms, I: Int;
begin
  Ms := 0;
  while (Ms < AMs) and (FArea.DocOf(APath).Editor.Text <> AText) and (FArea.DiskDialog() = nil) do
  begin
    for I := 1 to 50 do
      FPlatform.ProcessPending();
    Sleep(1);
    Ms := Ms + 1;
  end;
  for I := 1 to 200 do
    FPlatform.ProcessPending();
end;

{ The watcher thread applies requests on its next turn. }
function TEditorAreaTests.WatchedSoon(const APath: string; AWatched: Boolean): Boolean;
var
  Ms: Int;
begin
  Ms := 0;
  while (FWatcher.IsWatched(APath) <> AWatched) and (Ms < 2000) do
  begin
    Sleep(1);
    Ms := Ms + 1;
  end;
  Result := FWatcher.IsWatched(APath) = AWatched;
end;

procedure TEditorAreaTests.TestWatchesOpenFiles;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/a.pas');
  AssertTrue(WatchedSoon('/p/a.pas', True));
  FArea.CloseDoc(0);
  AssertTrue('closing stops watching', WatchedSoon('/p/a.pas', False));
end;

{ The editors and the index refresh watch through one TDiskWatch: a path
  stays watched until everyone who asked has let it go. }
procedure TEditorAreaTests.TestWatchIsShared;
begin
  Driver();
  Watching();
  FDisk.Watch('/p/a.pas');
  FArea.Open('/p/a.pas');
  AssertTrue(WatchedSoon('/p/a.pas', True));
  FArea.CloseDoc(0);
  Sleep(250);
  AssertTrue('still wanted by the other', FWatcher.IsWatched('/p/a.pas'));
  FDisk.Unwatch('/p/a.pas');
  AssertTrue('let go by both', WatchedSoon('/p/a.pas', False));
end;

procedure TEditorAreaTests.TestReloadsAnUneditedFile;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  FFs.AddFile('/p/b.txt', 'changed elsewhere');
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', 'changed elsewhere', 3000);
  AssertEquals('changed elsewhere', FArea.DocOf('/p/b.txt').Editor.Text);
  AssertFalse('not modified', FArea.DocOf('/p/b.txt').Modified);
  AssertTrue('no question asked', FArea.DiskDialog() = nil);
end;

procedure TEditorAreaTests.TestOpenAndReloadAreSignalled;
var
  D: TTestDriver;
  Heard: TList<string>;
begin
  D := Driver();
  Watching();
  Heard := TList<string>.Create();
  FArea.Opened.Connect(procedure [Weak Self] (APath: string)
    begin
      Heard.Add('opened ' + APath);
    end);
  FArea.Reloading.Connect(procedure [Weak Self] (APath: string)
    begin
      Heard.Add('reloading ' + Self.FArea.DocOf(APath).Editor.Text);
    end);
  FArea.Reloaded.Connect(procedure [Weak Self] (APath: string)
    begin
      Heard.Add('reloaded ' + Self.FArea.DocOf(APath).Editor.Text);
    end);
  FArea.Open('/p/b.txt');
  FArea.Open('/p/b.txt');
  FFs.AddFile('/p/b.txt', 'changed elsewhere');
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', 'changed elsewhere', 3000);
  AssertEquals(3, Heard.Count);
  AssertEquals('opened /p/b.txt', Heard[0]);
  AssertEquals('reloading notes', Heard[1]);
  AssertEquals('reloaded changed elsewhere', Heard[2]);
end;

procedure TEditorAreaTests.TestOwnSaveIsQuiet;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  FArea.Active().Editor.SetCaret(0, 5);
  D.TypeText('!');
  FArea.Save(FArea.Active());
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', '-', 300);
  AssertEquals('notes!', FArea.Active().Editor.Text);
  AssertTrue(FArea.DiskDialog() = nil);
end;

procedure TEditorAreaTests.TestAsksWhenEdited;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  FArea.Active().Editor.SetCaret(0, 5);
  D.TypeText('!');
  FFs.AddFile('/p/b.txt', 'notes' + #10 + 'more');
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', '-', 3000);
  AssertTrue('asks', FArea.DiskDialog() <> nil);
  AssertEquals('notes!', FArea.Active().Editor.Text);
  FArea.DiskDialog().Done(drYes);
  AssertEquals('loads the file system''s changes', 'notes' + #10 + 'more', FArea.Active().Editor.Text);
  AssertFalse(FArea.Active().Modified);
end;

procedure TEditorAreaTests.TestKeepMemoryChanges;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  FArea.Active().Editor.SetCaret(0, 5);
  D.TypeText('!');
  FFs.AddFile('/p/b.txt', 'other');
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', '-', 3000);
  FArea.DiskDialog().Done(drNo);
  AssertEquals('notes!', FArea.Active().Editor.Text);
  AssertTrue('still unsaved', FArea.Active().Modified);
  { Another event, the disk still 'other': already answered. }
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', '-', 300);
  AssertTrue('not asked again', FArea.DiskDialog() = nil);
end;

procedure TEditorAreaTests.TestUnchangedDiskIsQuietWhileEdited;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  FArea.Active().Editor.SetCaret(0, 5);
  D.TypeText('!');
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', '-', 300);
  AssertTrue('no question', FArea.DiskDialog() = nil);
  AssertEquals('notes!', FArea.Active().Editor.Text);
  AssertTrue('still unsaved', FArea.Active().Modified);
  { Saved, edited again, an event: the disk is what was saved. }
  FArea.Save(FArea.Active());
  D.TypeText('?');
  FWatcher.Push('/p/b.txt', False);
  Pump('/p/b.txt', '-', 300);
  AssertTrue('no question after a save either', FArea.DiskDialog() = nil);
  AssertEquals('notes!?', FArea.Active().Editor.Text);
end;

procedure TEditorAreaTests.TestAtomicSaveRewatches;
var
  D: TTestDriver;
  Before: Int;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  Before := FWatcher.WatchCalls();
  { Written to a new file and renamed over the old: the watch reports a
    deletion, but the path names the new file. }
  FFs.AddFile('/p/b.txt', 'replaced');
  FWatcher.Push('/p/b.txt', True);
  Pump('/p/b.txt', 'replaced', 3000);
  AssertEquals('replaced', FArea.Active().Editor.Text);
  AssertTrue('watched again', WatchedSoon('/p/b.txt', True));
  AssertTrue(FWatcher.WatchCalls() > Before);
end;

procedure TEditorAreaTests.TestDeletedOnDisk;
var
  D: TTestDriver;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/b.txt');
  FFs.Remove('/p/b.txt');
  FWatcher.Push('/p/b.txt', True);
  Pump('/p/b.txt', '-', 300);
  D.RunFrames(1);
  AssertTrue('the tab says so', D.Exists(srTab, 'b.txt (deleted)'));
  AssertEquals('the text stays', 'notes', FArea.Active().Editor.Text);
  FArea.Save(FArea.Active());
  D.RunFrames(1);
  AssertTrue('saving brings it back', D.Exists(srTab, 'b.txt'));
  AssertTrue(WatchedSoon('/p/b.txt', True));
end;

procedure TEditorAreaTests.TestAnImageOpensInAViewer;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertTrue(FArea.Open('/p/res/grid.hvif'));
  D.RunFrames(1);
  AssertTrue(D.Exists(srTab, 'grid.hvif'));
  AssertEquals(1, FArea.TabCount());
  AssertTrue('no text editor', FArea.Active() = nil);
  AssertTrue(FArea.ActiveImage() <> nil);
  AssertEquals('/p/res/grid.hvif', FArea.ActiveImage().Path);
  AssertEquals('/p/res/grid.hvif', FArea.TabPath(0));
  AssertTrue('shown', FArea.ActiveImage().Canvas.Icon <> nil);
  AssertTrue(D.Exists(srButton, 'Zoom In'));
  { A line asked for: there is none. }
  AssertTrue(FArea.Open('/p/res/grid.hvif', 3, 0));
  AssertEquals('switched to, not opened again', 1, FArea.TabCount());
  AssertTrue(FArea.RecentFiles().IndexOf('/p/res/grid.hvif') >= 0);
end;

{ Tabs of both kinds: the index of a tab is the same for each, Doc is nil
  for an image's, and closing, switching and cycling see every tab. }
procedure TEditorAreaTests.TestImageTabsAmongEditors;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/a.pas');
  FArea.Open('/p/res/grid.hvif');
  FArea.Open('/p/b.txt');
  AssertEquals(3, FArea.TabCount());
  AssertEquals('/p/a.pas', FArea.Doc(0).Path);
  AssertTrue(FArea.Doc(1) = nil);
  AssertEquals('/p/res/grid.hvif', FArea.TabPath(1));
  AssertEquals('/p/b.txt', FArea.Doc(2).Path);
  AssertTrue(FArea.DocOf('/p/res/grid.hvif') = nil);
  FArea.PreviousTab();
  AssertEquals(1, FArea.ActiveIndex());
  AssertTrue(FArea.Active() = nil);
  FArea.NextTab();
  AssertEquals('/p/b.txt', FArea.Active().Path);
  FArea.NextTab();
  AssertEquals('round to the first', '/p/a.pas', FArea.Active().Path);
  FArea.Open('/p/res/grid.hvif');
  FArea.CloseDoc(FArea.ActiveIndex());
  AssertEquals(2, FArea.TabCount());
  AssertFalse(D.Exists(srTab, 'grid.hvif'));
  AssertEquals('/p/b.txt', FArea.TabPath(1));
  FArea.Open('/p/res/run.hvif');
  FArea.SaveAll();
  AssertEquals(3, FArea.TabCount());
end;

procedure TEditorAreaTests.TestAnImageReloadsWhenChangedOnDisk;
var
  D: TTestDriver;
  Ms: Int;
begin
  D := Driver();
  Watching();
  FArea.Open('/p/res/grid.hvif');
  AssertTrue(WatchedSoon('/p/res/grid.hvif', True));
  FFs.AddFile('/p/res/grid.hvif', 'not a picture any more');
  FWatcher.Push('/p/res/grid.hvif', False);
  Ms := 0;
  while (FArea.ActiveImage().Problem() = '') and (Ms < 3000) do
  begin
    FPlatform.ProcessPending();
    Sleep(1);
    Ms := Ms + 1;
  end;
  AssertTrue('read again', FArea.ActiveImage().Problem() <> '');
  FArea.CloseDoc(0);
  AssertTrue('closing stops watching', WatchedSoon('/p/res/grid.hvif', False));
end;

procedure TEditorAreaTests.TestADiffOpensInATab;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.OpenDiff('HEAD:/p/a.pas', 'a.pas (HEAD)', '/p/a.pas', 'HEAD', 'unit a;' + #10, 'Your version', 'unit b;' + #10);
  D.RunFrames(1);
  AssertTrue(D.Exists(srTab, 'a.pas (HEAD)'));
  AssertEquals(1, FArea.TabCount());
  AssertTrue('no text editor', FArea.Active() = nil);
  AssertTrue('no picture', FArea.ActiveImage() = nil);
  AssertTrue(FArea.ActiveDiff() <> nil);
  AssertEquals('no file of its own', '', FArea.TabPath(0));
  AssertEquals('unit a;' + #10, FArea.ActiveDiff().View.Left.Text);
  AssertEquals('1 difference', FArea.ActiveDiff().Summary());
  AssertTrue(D.Exists(srButton, 'Next Difference'));
  FArea.OpenDiff('HEAD:/p/a.pas', 'a.pas (HEAD)', '/p/a.pas', 'HEAD', 'unit a;' + #10, 'Your version', 'unit a;' + #10);
  AssertEquals('the same tab', 1, FArea.TabCount());
  AssertEquals('No differences', FArea.ActiveDiff().Summary());
  AssertTrue(FArea.Open('/p/a.pas'));
  AssertEquals('the file beside it', 2, FArea.TabCount());
  AssertTrue(FArea.Active() <> nil);
  FArea.Tabs.Current := 0;
  AssertTrue(FArea.ActiveDiff() <> nil);
  FArea.CloseDoc(0);
  AssertEquals(1, FArea.TabCount());
  AssertEquals('/p/a.pas', FArea.TabPath(0));
end;

initialization
  RegisterTest(TEditorAreaTests);

end.
