{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The diff viewer: two texts compared and shown side by side, with their
  titles, the blocks that differ and the words within them; the number of
  differences; Previous and Next Difference on the toolbar.  Golden
  'diff-viewer'. }
unit hx.ui.diffviewer.tests;

interface

uses
  SysUtils, blaise.testing,
  bui.core.geometry, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing, bui.graphics.golden,
  bui.widgets.codeedit, bui.widgets.diffview,
  hx.ui.diffviewer;

type
  TDiffViewerTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    function Viewer(out AViewer: TDiffViewer): TTestDriver;
  published
    procedure TestShowsBothSidesAndTheirDifferences;
    procedure TestNoDifferences;
    procedure TestDifferenceButtons;
    procedure TestGoldenDiffViewer;
  end;

implementation

const
  OldText = 'unit greet;' + #10 + '' + #10 + 'interface' + #10 + '' + #10
    + 'procedure Hello;' + #10 + '' + #10 + 'implementation' + #10 + '' + #10
    + 'procedure Hello;' + #10 + 'begin' + #10 + '  WriteLn(''Hello'');' + #10 + '  Beep();' + #10
    + 'end;' + #10 + '' + #10 + 'end.' + #10;
  NewText = 'unit greet;' + #10 + '' + #10 + 'interface' + #10 + '' + #10
    + 'procedure Hello(const AName: string);' + #10 + '' + #10 + 'implementation' + #10 + '' + #10
    + 'uses' + #10 + '  SysUtils;' + #10 + '' + #10
    + 'procedure Hello(const AName: string);' + #10 + 'begin' + #10 + '  WriteLn(''Hello, '' + AName);' + #10
    + 'end;' + #10 + '' + #10 + 'end.' + #10;

function TDiffViewerTests.Viewer(out AViewer: TDiffViewer): TTestDriver;
var
  W: TWindow;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  W := TWindow.Create(FApp, 'Diff', 760, 360);
  AViewer := TDiffViewer.Create(nil, 'HEAD:/w/app/src/greet.pas');
  W.SetRoot(AViewer);
  Result := TTestDriver.Create(W, FPlatform);
  Result.Show();
end;

procedure TDiffViewerTests.TestShowsBothSidesAndTheirDifferences;
var
  D: TTestDriver;
  V: TDiffViewer;
begin
  D := Viewer(V);
  V.ShowTexts('/w/app/src/greet.pas', '3f2a9c1', OldText, 'Your version', NewText);
  D.RunFrames(1);
  AssertEquals(OldText, V.View.Left.Text);
  AssertEquals(NewText, V.View.Right.Text);
  AssertEquals('3f2a9c1', V.View.LeftTitle);
  AssertEquals('Your version', V.View.RightTitle);
  AssertEquals('/w/app/src/greet.pas', V.Path);
  { The declaration; the uses clause inserted next to the changed
    heading, one block; and the body. }
  AssertEquals('blocks', 3, V.View.BlockCount());
  AssertTrue('the declaration changed', V.View.BlockKind(0) = dbChanged);
  AssertTrue('the uses clause and heading changed', V.View.BlockKind(1) = dbChanged);
  AssertEquals('one line on the left', 1, V.View.Block(1).LeftCount);
  AssertEquals('four on the right', 4, V.View.Block(1).RightCount);
  AssertTrue('changed words on the left', V.View.Left.HighlightCount() >= 1);
  AssertTrue('changed words on the right', V.View.Right.HighlightCount() >= 3);
  AssertEquals('3 differences', V.Summary());
  AssertTrue(D.Exists(srLabel, '3 differences'));
  AssertTrue('Pascal highlighting', V.View.Left.Highlighter <> nil);
end;

procedure TDiffViewerTests.TestNoDifferences;
var
  D: TTestDriver;
  V: TDiffViewer;
begin
  D := Viewer(V);
  V.ShowTexts('/w/app/notes.txt', 'HEAD', 'same' + #10, 'Your version', 'same' + #10);
  AssertEquals(0, V.View.BlockCount());
  AssertEquals('No differences', V.Summary());
end;

procedure TDiffViewerTests.TestDifferenceButtons;
var
  D: TTestDriver;
  V: TDiffViewer;
begin
  D := Viewer(V);
  V.ShowTexts('/w/app/src/greet.pas', '3f2a9c1', OldText, 'Your version', NewText);
  D.RunFrames(1);
  D.Click(srButton, 'Next Difference');
  AssertEquals('the declaration', 4, V.View.Right.Caret.Line);
  D.Click(srButton, 'Next Difference');
  AssertEquals('the uses clause and heading', V.View.Block(1).RightLine, V.View.Right.Caret.Line);
  D.Click(srButton, 'Previous Difference');
  AssertEquals('back', 4, V.View.Right.Caret.Line);
end;

procedure TDiffViewerTests.TestGoldenDiffViewer;
var
  D: TTestDriver;
  V: TDiffViewer;
  Msg: string;
  Ok: Boolean;
begin
  D := Viewer(V);
  V.ShowTexts('/w/app/src/greet.pas', '3f2a9c1', OldText, 'Your version', NewText);
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'diff-viewer', Msg);
  AssertTrue(Msg, Ok);
end;

initialization
  RegisterTest(TDiffViewerTests);

end.
