{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Build tool window (docs/plan.adoc, Phase 2): the result of the last
  build goal, its problems (activating one opens the source at it) and the
  tool's output.  TBuildJob runs a goal on a worker thread and hands the
  result back on the UI thread, so the window stays responsive. }

unit hx.ui.buildpanel;

interface

uses
  Classes, Generics.Collections,
  bui.core.geometry, bui.core.signals, bui.graphics.canvas, bui.platform,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.views,
  hx.core.process, hx.project.buildtool, hx.project.diagnostics;

type
  TBuildDone = reference to procedure(const AResult: TProcessResult);

  { One build goal on a worker thread; ADone runs on the UI thread. }
  TBuildJob = class(TThread)
  private
    FTool: IBuildTool;
    FPlatform: IPlatform;
    FProjectFile, FGoal, FModule: string;
    FDone: TBuildDone;
  protected
    procedure Execute; override;
  public
    constructor Create(ATool: IBuildTool; APlatform: IPlatform; const AProjectFile, AGoal, AModule: string;
      ADone: TBuildDone);
  end;

  TProblemsList = class(TListView)
  public
    Problems: TList<TDiagnostic>;
  protected
    procedure PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean); override;
  end;

  TBuildPanel = class(TVBox)
  private
    FSummary: TLabel;
    FProblems: TProblemsList;
    FModel: TStringListModel;
    FOutput: TMemo;
  public
    ProblemActivated: TSignal<TDiagnostic>;
    constructor Create(AParent: TWidget);
    procedure ShowRunning(const AGoal: string);
    procedure ShowResult(const AGoal: string; const AResult: TProcessResult; AProblems: TList<TDiagnostic>);
    function ProblemCount(): Int;
    property Summary: TLabel read FSummary;
    property Problems: TProblemsList read FProblems;
  end;

implementation

uses
  SysUtils, bui.core.colour, bui.graphics.paint, bui.text.layout, bui.toolkit.types, bui.toolkit.theme,
  hx.core.paths;

constructor TBuildJob.Create(ATool: IBuildTool; APlatform: IPlatform; const AProjectFile, AGoal,
  AModule: string; ADone: TBuildDone);
begin
  FTool := ATool;
  FPlatform := APlatform;
  FProjectFile := AProjectFile;
  FGoal := AGoal;
  FModule := AModule;
  FDone := ADone;
  inherited Create(False);
end;

procedure TBuildJob.Execute;
var
  R, Got: TProcessResult;
  Done: TBuildDone;
begin
  try
    { Through Got, not straight into R, until a released Blaise fixes issue
      19 (docs/blaise-patches): on x86_64 a record result assigned to a
      local that a closure captures (R, below) is lost. }
    Got := FTool.RunGoal(FProjectFile, FGoal, FModule, Args([]));
    R := Got;
  except
    on E: Exception do
    begin
      R.ExitCode := -1;
      R.Output := E.Message;
    end;
  end;
  Done := FDone;
  FPlatform.InvokeLater(procedure ()
    begin
      Done(R);
    end);
end;

procedure TProblemsList.PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean);
var
  T: TTheme;
  D: TDiagnostic;
  L: TTextLine;
  X, Y: Float32;
  Ink, Mark: TColor;
  Where: string;
begin
  if (Problems = nil) or (ARow >= Problems.Count) then
    Exit;
  T := Theme();
  D := Problems[ARow];
  Ink := T.RowTextColor(ASelected, HasFocus());
  if D.Severity = dsError then
    Mark := TColor.FromHex('#db3b4b')
  else
    Mark := TColor.FromHex('#e66d17');
  ACanvas.FillEllipse(RectF(R.Left + 8, R.Top + R.Height / 2 - 4, 8, 8), PaintSolid(Mark));
  X := R.Left + 24;
  L := TTextLine.Create(T.Font(tsBody), D.Message);
  Y := R.Top + (R.Height - L.Height()) / 2;
  L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink));
  if D.Path <> '' then
    Where := BaseName(D.Path) + ':' + IntToStr(D.Line + 1)
  else
    Where := D.Unit_ + ':' + IntToStr(D.Line + 1);
  X := X + L.Width() + 12;
  L := TTextLine.Create(T.Font(tsBody), Where);
  if ASelected then
    L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink))
  else
    L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(T.Color(crTextSecondary)));
end;

constructor TBuildPanel.Create(AParent: TWidget);
begin
  inherited Create(AParent);
  Padding := TInsets.Uniform(4);
  Spacing := 4;
  ProblemActivated := TSignal<TDiagnostic>.Create();
  FSummary := TLabel.Create(Self, 'No build yet.  Build Project: Ctrl+F9');
  FSummary.Layout.HAlign := alStart;
  FModel := TStringListModel.Create();
  FProblems := TProblemsList.Create(Self);
  FProblems.Problems := TList<TDiagnostic>.Create();
  FProblems.Model := FModel;
  FProblems.AccessibleName := 'Problems';
  FProblems.Layout.Stretch := 1;
  FProblems.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if (Self <> nil) and (ARow >= 0) and (ARow < Self.FProblems.Problems.Count) then
        Self.ProblemActivated.Emit(Self.FProblems.Problems[ARow]);
    end);
  FOutput := TMemo.Create(Self);
  FOutput.ReadOnly := True;
  FOutput.AccessibleName := 'Build output';
  FOutput.Layout.Stretch := 1;
end;

procedure TBuildPanel.ShowRunning(const AGoal: string);
begin
  FSummary.Text := 'Running ' + AGoal + '…';
end;

procedure TBuildPanel.ShowResult(const AGoal: string; const AResult: TProcessResult;
  AProblems: TList<TDiagnostic>);
var
  I, Errors, Warnings: Int;
begin
  FProblems.Problems := AProblems;
  FModel.Clear();
  Errors := 0;
  Warnings := 0;
  for I := 0 to AProblems.Count - 1 do
  begin
    FModel.Add(AProblems[I].Message);
    if AProblems[I].Severity = dsError then
      Errors := Errors + 1
    else
      Warnings := Warnings + 1;
  end;
  if AResult.ExitCode = 0 then
    FSummary.Text := AGoal + ' succeeded'
  else
    FSummary.Text := AGoal + ' failed';
  FSummary.Text := FSummary.Text + ': ' + IntToStr(Errors) + ' errors, ' + IntToStr(Warnings) + ' warnings';
  FOutput.Text := AllOutput(AResult);
  if AProblems.Count > 0 then
    FProblems.SelectRow(0);
end;

function TBuildPanel.ProblemCount(): Int;
begin
  Result := FProblems.Problems.Count;
end;

end.
