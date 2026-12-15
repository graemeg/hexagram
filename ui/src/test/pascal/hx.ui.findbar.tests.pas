{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.findbar.tests;

interface

uses
  SysUtils, blaise.testing,
  bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.toolkit.testing,
  bui.widgets.codeedit, bui.graphics.golden,
  hx.ui.findbar;

type
  TFindBarTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    FEd: TCodeEditor;
    FBar: TFindBar;
    function Driver(): TTestDriver;
  published
    procedure TestStartsHidden;
    procedure TestStartSelectsFirstHitAfterCaret;
    procedure TestTypingSearchesIncrementally;
    procedure TestNextAndPreviousWrap;
    procedure TestMatchCaseAndWords;
    procedure TestNoMatches;
    procedure TestEditingRefreshes;
    procedure TestReplaceCurrent;
    procedure TestReplaceAllIsOneUndo;
    procedure TestReadOnlyCannotReplace;
    procedure TestEnterAndShiftEnter;
    procedure TestEscapeCloses;
    procedure TestGoldenFindBar;
    procedure TestFarMatchIsCentredClearOfTheScrollBar;
    procedure TestVisibleMatchDoesNotScroll;
  end;

implementation

const
  Sample = 'Foo foo' + #10 + 'bar' + #10 + 'food foo';

{ ACount numbered lines, one of them long enough to need a horizontal
  scroll bar, with 'needle' on each line listed in ANeedles. }
function LongText(ACount: Int; const ANeedles: array of Int): string;
var
  I, J: Int;
  Line: string;
begin
  Result := '';
  for I := 0 to ACount - 1 do
  begin
    Line := 'line ' + IntToStr(I);
    if I = 1 then
      for J := 0 to 40 do
        Line := Line + ' a long line to scroll';
    for J := 0 to High(ANeedles) do
      if ANeedles[J] = I then
        Line := Line + ' needle';
    if I > 0 then
      Result := Result + #10;
    Result := Result + Line;
  end;
end;

function TFindBarTests.Driver(): TTestDriver;
var
  Box: TVBox;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Find', 800, 400);
  Box := TVBox.Create(nil);
  FEd := TCodeEditor.Create(nil);
  FBar := TFindBar.Create(Box, FEd);
  Box.AddChild(FEd);
  FEd.Layout.Stretch := 1;
  FEd.Text := Sample;
  FWin.SetRoot(Box);
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

procedure TFindBarTests.TestStartsHidden;
var
  D: TTestDriver;
begin
  D := Driver();
  AssertFalse(FBar.Visible);
  AssertEquals(0, FBar.HitCount());
end;

procedure TFindBarTests.TestStartSelectsFirstHitAfterCaret;
var
  D: TTestDriver;
begin
  D := Driver();
  FEd.SetCaret(0, 2);
  FBar.Start(False, 'foo');
  D.RunFrames(1);
  AssertTrue(FBar.Visible);
  AssertFalse('no replace row', FBar.ReplaceVisible());
  AssertEquals(4, FBar.HitCount());
  AssertEquals('every hit marked', 4, FEd.MarkCount());
  AssertTrue(FEd.Anchor = CodePos(0, 4));
  AssertTrue(FEd.Caret = CodePos(0, 7));
  AssertEquals('2/4', FBar.Status());
  AssertTrue('pattern focused', FWin.Focus = FBar.Pattern);
end;

procedure TFindBarTests.TestTypingSearchesIncrementally;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, '');
  D.TypeText('fo');
  AssertEquals(4, FBar.HitCount());
  D.TypeText('od');
  AssertEquals(1, FBar.HitCount());
  AssertTrue(FEd.Anchor = CodePos(2, 0));
  AssertEquals('1/1', FBar.Status());
end;

procedure TFindBarTests.TestNextAndPreviousWrap;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, 'foo');
  AssertEquals('1/4', FBar.Status());
  FBar.FindNext(True);
  FBar.FindNext(True);
  FBar.FindNext(True);
  AssertEquals('4/4', FBar.Status());
  AssertTrue(FEd.Anchor = CodePos(2, 5));
  FBar.FindNext(True);
  AssertEquals('wrapped', '1/4', FBar.Status());
  FBar.FindNext(False);
  AssertEquals('wrapped back', '4/4', FBar.Status());
  FBar.FindNext(False);
  AssertEquals('3/4', FBar.Status());
end;

procedure TFindBarTests.TestMatchCaseAndWords;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, 'foo');
  FBar.MatchCase.Checked := True;
  AssertEquals(3, FBar.HitCount());
  FBar.Words.Checked := True;
  AssertEquals('"food" is not the word', 2, FBar.HitCount());
end;

procedure TFindBarTests.TestNoMatches;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, 'zzz');
  AssertEquals(0, FBar.HitCount());
  AssertEquals(0, FEd.MarkCount());
  AssertEquals('No matches', FBar.Status());
  FBar.FindNext(True);
  AssertEquals('No matches', FBar.Status());
end;

procedure TFindBarTests.TestEditingRefreshes;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, 'bar');
  AssertEquals(1, FBar.HitCount());
  FEd.SetCaret(0, 0);
  FEd.ReplaceSelection('bar ');
  AssertEquals(2, FBar.HitCount());
  AssertEquals(2, FEd.MarkCount());
end;

procedure TFindBarTests.TestReplaceCurrent;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(True, 'foo');
  AssertTrue(FBar.ReplaceVisible());
  FBar.Replacement.Text := 'X';
  { The first hit is selected; replacing it moves to the next. }
  FBar.ReplaceCurrent();
  AssertEquals('X foo' + #10 + 'bar' + #10 + 'food foo', FEd.Text);
  AssertEquals(3, FBar.HitCount());
  AssertTrue(FEd.Anchor = CodePos(0, 2));
  FBar.ReplaceCurrent();
  AssertEquals('X X' + #10 + 'bar' + #10 + 'food foo', FEd.Text);
end;

procedure TFindBarTests.TestReplaceAllIsOneUndo;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(True, 'foo');
  FBar.Replacement.Text := 'baz';
  FBar.ReplaceAll();
  AssertEquals('baz baz' + #10 + 'bar' + #10 + 'bazd baz', FEd.Text);
  AssertEquals(0, FBar.HitCount());
  AssertEquals('4 replaced', FBar.Status());
  FEd.Undo();
  AssertEquals(Sample, FEd.Text);
end;

procedure TFindBarTests.TestReadOnlyCannotReplace;
var
  D: TTestDriver;
begin
  D := Driver();
  FEd.ReadOnly := True;
  FBar.Start(True, 'foo');
  AssertFalse('a read-only file gets find only', FBar.ReplaceVisible());
  FBar.Replacement.Text := 'X';
  FBar.ReplaceAll();
  AssertEquals(Sample, FEd.Text);
end;

procedure TFindBarTests.TestEnterAndShiftEnter;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, 'foo');
  D.PressKey(kcEnter, []);
  AssertEquals('2/4', FBar.Status());
  D.PressKey(kcEnter, [mdShift]);
  AssertEquals('1/4', FBar.Status());
end;

procedure TFindBarTests.TestEscapeCloses;
var
  D: TTestDriver;
begin
  D := Driver();
  FBar.Start(False, 'foo');
  D.PressKey(kcEscape, []);
  D.RunFrames(1);
  AssertFalse(FBar.Visible);
  AssertEquals(0, FEd.MarkCount());
  AssertTrue('editor focused', FWin.Focus = FEd);
  AssertTrue('selection kept', FEd.Anchor = CodePos(0, 0));
end;

procedure TFindBarTests.TestGoldenFindBar;
var
  D: TTestDriver;
  Msg: string;
  Ok: Boolean;
begin
  D := Driver();
  FBar.Start(True, 'foo');
  FBar.FindNext(True);
  D.RunFrames(1);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'find-bar', Msg);
  AssertTrue(Msg, Ok);
end;

procedure TFindBarTests.TestFarMatchIsCentredClearOfTheScrollBar;
var
  D: TTestDriver;
  Y: Float32;
begin
  D := Driver();
  FEd.Text := LongText(200, [150]);
  D.RunFrames(1);
  FBar.Start(False, 'needle');
  D.RunFrames(1);
  AssertTrue('match selected', FEd.Anchor.Line = 150);
  AssertTrue('match line clear of the scroll bar', FEd.LineVisible(150));
  Y := FEd.PointOf(CodePos(150, 0)).Y;
  AssertTrue('match in the middle third, at ' + FloatToStr(Y),
    (Y > FEd.Bounds.Height / 3) and (Y < FEd.Bounds.Height * 2 / 3));
end;

procedure TFindBarTests.TestVisibleMatchDoesNotScroll;
var
  D: TTestDriver;
  Y: Float32;
begin
  D := Driver();
  FEd.Text := LongText(200, [150, 152]);
  D.RunFrames(1);
  FBar.Start(False, 'needle');
  D.RunFrames(1);
  Y := FEd.ScrollOffset.Y;
  FBar.FindNext(True);
  D.RunFrames(1);
  AssertTrue('next match selected', FEd.Anchor.Line = 152);
  AssertTrue('view kept still', FEd.ScrollOffset.Y = Y);
end;

initialization
  RegisterTest(TFindBarTests);

end.
