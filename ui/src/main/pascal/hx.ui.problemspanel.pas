{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Problems tool window (Alt+6), as IntelliJ IDEA's Current File tab:
  the active file's problems, the compiler's and the parser's, in order;
  activating one goes there. }

unit hx.ui.problemspanel;

interface

uses
  Generics.Collections,
  bui.core.signals, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.views,
  hx.project.diagnostics, hx.ui.buildpanel;

type
  TProblemsPanel = class(TVBox)
  private
    FSummary: TLabel;
    FProblems: TProblemsList;
    FModel: TStringListModel;
  public
    ProblemActivated: TSignal<TDiagnostic>;
    constructor Create(AParent: TWidget);
    { The problems of APath ('' for no file). }
    procedure ShowFile(const APath: string; AProblems: TList<TDiagnostic>);
    function ProblemCount(): Int;
    property Summary: TLabel read FSummary;
    property Problems: TProblemsList read FProblems;
  end;

implementation

uses
  SysUtils, bui.core.geometry, bui.toolkit.types, hx.core.paths;

constructor TProblemsPanel.Create(AParent: TWidget);
begin
  inherited Create(AParent);
  Padding := TInsets.Uniform(4);
  Spacing := 4;
  ProblemActivated := TSignal<TDiagnostic>.Create();
  FSummary := TLabel.Create(Self, 'No file open');
  FSummary.Layout.HAlign := alStart;
  FModel := TStringListModel.Create();
  FProblems := TProblemsList.Create(Self);
  FProblems.Problems := TList<TDiagnostic>.Create();
  FProblems.Model := FModel;
  FProblems.AccessibleName := 'Current file problems';
  FProblems.Layout.Stretch := 1;
  FProblems.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if (Self <> nil) and (ARow >= 0) and (ARow < Self.FProblems.Problems.Count) then
        Self.ProblemActivated.Emit(Self.FProblems.Problems[ARow]);
    end);
end;

procedure TProblemsPanel.ShowFile(const APath: string; AProblems: TList<TDiagnostic>);
var
  I: Int;
begin
  FProblems.Problems := AProblems;
  FModel.Clear();
  for I := 0 to AProblems.Count - 1 do
    FModel.Add(AProblems[I].Message);
  if APath = '' then
    FSummary.Text := 'No file open'
  else if AProblems.Count = 1 then
    FSummary.Text := BaseName(APath) + ': 1 problem'
  else
    FSummary.Text := BaseName(APath) + ': ' + IntToStr(AProblems.Count) + ' problems';
end;

function TProblemsPanel.ProblemCount(): Int;
begin
  Result := FProblems.Problems.Count;
end;

end.
