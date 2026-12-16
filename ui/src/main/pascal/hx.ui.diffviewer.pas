{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}

{ Two versions of a file side by side in an editor tab (docs/plan.adoc,
  "Git"): BlaiseUI's TDiffView under a toolbar with Previous and Next
  Difference and the number of differences.  The texts are compared here
  (hx.core.diff's SideBySide); the view only shows the result. }

unit hx.ui.diffviewer;

interface

uses
  SysUtils,
  bui.core.geometry, bui.core.signals, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.controls, bui.widgets.containers, bui.widgets.codeedit, bui.widgets.diffview;

type
  TDiffViewer = class(TVBox)
  private
    FKey: string;
    FPath: string;
    FView: TDiffView;
    FSummary: TLabel;
  public
    { AKey tells one comparison from another (the editor area keeps one
      tab for each). }
    constructor Create(AParent: TWidget; const AKey: string);
    { Compare AOldText (left, under AOldTitle) with ANewText; APath, the
      file both are versions of, picks the highlighter. }
    procedure ShowTexts(const APath, AOldTitle, AOldText, ANewTitle, ANewText: string);
    function NextDifference(): Boolean;
    function PreviousDifference(): Boolean;
    { "3 differences", "No differences". }
    function Summary(): string;
    property Key: string read FKey;
    property Path: string read FPath;
    property View: TDiffView read FView;
  end;

implementation

uses
  bui.toolkit.theme, hx.core.diff, hx.ui.icons, hx.ui.highlighters;

function ToolButton(ABar: TWidget; const AName, AIcon: string): TToolButton;
begin
  Result := TToolButton.Create(ABar, AName);
  Result.Icon := Icon(AIcon);
  Result.IconOnly := True;
  Result.Tooltip := AName;
end;

constructor TDiffViewer.Create(AParent: TWidget; const AKey: string);
var
  Bar: THBox;
  B: TToolButton;
  Gap: TWidget;
begin
  inherited Create(AParent);
  FKey := AKey;
  Layout.Stretch := 1;
  Bar := THBox.Create(Self);
  Bar.Padding := TInsets.Create(6, 4, 8, 4);
  Bar.Spacing := 2;
  B := ToolButton(Bar, 'Previous Difference', 'up');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.PreviousDifference(); end);
  B := ToolButton(Bar, 'Next Difference', 'down');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.NextDifference(); end);
  Gap := TWidget.Create(Bar);
  Gap.Layout.Stretch := 1;
  FSummary := TLabel.Create(Bar, '');
  FSummary.ColorRole := crTextSecondary;
  FSummary.Layout.VAlign := alCentre;
  FView := TDiffView.Create(Self);
  FView.Layout.Stretch := 1;
end;

procedure TDiffViewer.ShowTexts(const APath, AOldTitle, AOldText, ANewTitle, ANewText: string);
var
  S: TSideBySide;
  Blocks: TDiffBlocks;
  L, R: TCodeMarks;
  I: Int;
begin
  FPath := APath;
  S := SideBySide(AOldText, ANewText);
  FView.LeftTitle := AOldTitle;
  FView.RightTitle := ANewTitle;
  FView.Left.Highlighter := HighlighterFor(APath);
  FView.Right.Highlighter := HighlighterFor(APath);
  FView.Left.Text := AOldText;
  FView.Right.Text := ANewText;
  SetLength(Blocks, S.Hunks.Count);
  for I := 0 to S.Hunks.Count - 1 do
    Blocks[I] := DiffBlock(S.Hunks[I].OldLine, S.Hunks[I].OldCount, S.Hunks[I].NewLine, S.Hunks[I].NewCount);
  FView.SetBlocks(Blocks);
  SetLength(L, S.OldWords.Count);
  for I := 0 to S.OldWords.Count - 1 do
    L[I] := CodeMark(S.OldWords[I].Line, S.OldWords[I].Col, S.OldWords[I].Length);
  SetLength(R, S.NewWords.Count);
  for I := 0 to S.NewWords.Count - 1 do
    R[I] := CodeMark(S.NewWords[I].Line, S.NewWords[I].Col, S.NewWords[I].Length);
  FView.SetWordChanges(L, R);
  FSummary.Text := Summary();
end;

function TDiffViewer.NextDifference(): Boolean;
begin
  Result := FView.NextDifference();
end;

function TDiffViewer.PreviousDifference(): Boolean;
begin
  Result := FView.PreviousDifference();
end;

function TDiffViewer.Summary(): string;
begin
  case FView.BlockCount() of
    0: Result := 'No differences';
    1: Result := '1 difference';
  else
    Result := IntToStr(FView.BlockCount()) + ' differences';
  end;
end;

end.
