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
  SysUtils, blaise.testing,
  cui.platform, cui.platform.events, cui.platform.headless,
  cui.toolkit.types, cui.toolkit.widget, cui.toolkit.testing,
  cui.widgets.codeedit,
  hx.core.memfs, hx.ui.editors;

type
  TEditorAreaTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FFs: TMemoryFileSystem;
    FArea: TEditorArea;
    function Driver(): TTestDriver;
  published
    procedure TestOpenShowsATab;
    procedure TestOpeningTwiceSwitches;
    procedure TestTypingMarksModifiedAndSaveClears;
    procedure TestOpenAtLine;
    procedure TestLibrarySourcesAreReadOnly;
    procedure TestCloseUnmodified;
    procedure TestCloseModifiedAsks;
    procedure TestOverlayAndRecent;
    procedure TestMissingFile;
  end;

implementation

function TEditorAreaTests.Driver(): TTestDriver;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/p/a.pas', 'unit a;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.');
  FFs.AddFile('/p/b.txt', 'notes');
  FFs.AddFile('/lib/x.pas', 'unit x;');
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Editors', 800, 600);
  FArea := TEditorArea.Create(nil, FFs,
    function (const APath: string; out ABanner: string): Boolean
    begin
      Result := Copy(APath, 0, 5) = '/lib/';
      ABanner := 'Library x 1.0 (read-only)';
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
  AssertEquals(2, FArea.DocCount());
  AssertEquals(0, FArea.ActiveIndex());
  AssertTrue('no highlighting for text', FArea.Doc(1).Editor.Highlighter = nil);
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
  AssertTrue('banner', D.Exists(srLabel, 'Library x 1.0 (read-only)'));
  D.TypeText('zzz');
  AssertFalse('cannot modify', FArea.Active().Modified);
  AssertFalse(FArea.Save(FArea.Active()));
end;

procedure TEditorAreaTests.TestCloseUnmodified;
var
  D: TTestDriver;
begin
  D := Driver();
  FArea.Open('/p/a.pas');
  FArea.Open('/p/b.txt');
  D.Perform(srButton, 'Close a.pas', saPress);
  AssertEquals(1, FArea.DocCount());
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
  AssertEquals('cancel keeps it', 1, FArea.DocCount());
  FArea.CloseDoc(0);
  D.Click(srButton, 'Yes');
  AssertEquals('saved and closed', 0, FArea.DocCount());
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
  AssertEquals(0, FArea.DocCount());
end;

initialization
  RegisterTest(TEditorAreaTests);

end.
