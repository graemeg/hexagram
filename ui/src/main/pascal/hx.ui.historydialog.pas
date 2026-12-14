{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ File > Local History > Show History, as IntelliJ IDEA's: a file's
  revisions, newest first, on the left; on the right the differences
  between the chosen revision and the editor's text, as a unified diff.
  Revert puts the revision's text in the editor (one undo step). }

unit hx.ui.historydialog;

interface

uses
  SysUtils, Generics.Collections,
  bui.core.geometry, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.views, bui.widgets.codeedit, bui.widgets.dialogs,
  hx.core.localhistory;

type
  TRevertProc = reference to procedure(const AText: string);
  TClockFunc = reference to function(): Int64;

  TLocalHistoryDialog = class(TDialog)
  private
    FPath: string;
    FCurrent: string;
    FHistory: TLocalHistory;
    FRevisions: TList<TRevision>;
    FModel: TStringListModel;
    FList: TListView;
    FDiff: TCodeEditor;
    FChosen: Int;
    FOnRevert: TRevertProc;
    procedure ShowDiff();
  protected
    { Revert: hands the chosen revision's text to OnRevert. }
    function Accept(): Boolean; override;
  public
    { ACurrent: the editor's text, which the revisions are compared with. }
    constructor Create(const APath, ACurrent: string; AHistory: TLocalHistory);
    function RevisionCount(): Int;
    function RevisionText(AIndex: Int): string;
    procedure Choose(AIndex: Int);
    function Chosen(): Int;
    { The differences shown; '' when there are no revisions. }
    function DiffText(): string;
    { Revert to the chosen revision, and close. }
    procedure Revert();
    property OnRevert: TRevertProc read FOnRevert write FOnRevert;
  end;

{ AMs (milliseconds since the Unix epoch) as local 'YYYY-MM-DD HH:MM:SS'. }
function RevisionTime(AMs: Int64): string;
{ Now, in milliseconds since the Unix epoch. }
function NowMs(): Int64;

implementation

uses
  dateutils, bui.core.colour, bui.toolkit.theme, hx.core.files, hx.core.diff, hx.core.paths;

function RevisionTime(AMs: Int64): string;
var
  S: string;
begin
  S := MakeInstantUnixMillis(AMs).ToLocalDateTime(SystemOffset()).ToString();
  Result := Copy(S, 0, 10) + ' ' + Copy(S, 11, Length(S) - 11);
end;

function NowMs(): Int64;
begin
  Result := InstantNow().ToUnixMillis();
end;

constructor TLocalHistoryDialog.Create(const APath, ACurrent: string; AHistory: TLocalHistory);
var
  Body: THBox;
  Left: TVBox;
  I: Int;
begin
  inherited Create('Local History: ' + BaseName(APath));
  FPath := APath;
  FCurrent := ACurrent;
  FHistory := AHistory;
  FRevisions := AHistory.Revisions(APath);
  FChosen := -1;
  Body := THBox.Create(Content());
  Body.Spacing := 12;
  Left := TVBox.Create(Body);
  Left.Layout.MinSize := SizeF(260, 360);
  FModel := TStringListModel.Create();
  for I := 0 to FRevisions.Count - 1 do
    FModel.Add(RevisionTime(FRevisions[I].Time) + '  ' + FRevisions[I].Caption);
  FList := TListView.Create(Left);
  FList.Model := FModel;
  FList.AccessibleName := 'Revisions';
  FList.Layout.Stretch := 1;
  FList.Selection.Changed.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FList.CurrentRow() >= 0) and (Self.FList.CurrentRow() <> Self.FChosen) then
      begin
        Self.FChosen := Self.FList.CurrentRow();
        Self.ShowDiff();
      end;
    end);
  FDiff := TCodeEditor.Create(Body);
  FDiff.ReadOnly := True;
  FDiff.AccessibleName := 'Differences';
  FDiff.Layout.MinSize := SizeF(560, 360);
  FDiff.Layout.Stretch := 1;
  if FRevisions.Count = 0 then
    FDiff.Text := 'No local history for ' + BaseName(APath) + ' yet.'
  else
    Choose(0);
  AddButton('Close', drCancel);
  AddButton('Revert', drOK, True);
end;

function TLocalHistoryDialog.RevisionCount(): Int;
begin
  Result := FRevisions.Count;
end;

function TLocalHistoryDialog.RevisionText(AIndex: Int): string;
begin
  Result := FModel.Text(AIndex);
end;

procedure TLocalHistoryDialog.Choose(AIndex: Int);
begin
  if (AIndex < 0) or (AIndex >= FRevisions.Count) then
    Exit;
  FChosen := AIndex;
  FList.SelectRow(AIndex);
  ShowDiff();
end;

function TLocalHistoryDialog.Chosen(): Int;
begin
  Result := FChosen;
end;

procedure TLocalHistoryDialog.ShowDiff();
var
  Old, Diff: string;
  Lines: TList<string>;
  A: TLineDecorations;
  I, N: Int;
  Added, Removed, Hunk: TColor;
begin
  try
    Old := FHistory.TextOf(FPath, FRevisions[FChosen]);
  except
    on E: EFileError do
    begin
      FDiff.ClearDecorations();
      FDiff.Text := 'The text of this revision is gone.';
      Exit;
    end;
  end;
  Diff := UnifiedDiff('revision', 'current', SplitLines(Old), SplitLines(FCurrent), 3);
  FDiff.ClearDecorations();
  if Diff = '' then
  begin
    FDiff.Text := 'The same as the current text.';
    Exit;
  end;
  FDiff.Text := Diff;
  Added := TColor.FromHex('#3fb950');
  Removed := TColor.FromHex('#f85149');
  Hunk := TColor.FromHex('#3574f0');
  Lines := SplitLines(Diff);
  SetLength(A, Lines.Count);
  N := 0;
  for I := 0 to Lines.Count - 1 do
  begin
    if Pos('@@', Lines[I]) = 0 then
      A[N] := LineDecoration(I, ggNone, Hunk, Hunk.WithAlpha(40))
    else if (Pos('+', Lines[I]) = 0) and (Pos('+++', Lines[I]) <> 0) then
      A[N] := LineDecoration(I, ggNone, Added, Added.WithAlpha(48))
    else if (Pos('-', Lines[I]) = 0) and (Pos('---', Lines[I]) <> 0) then
      A[N] := LineDecoration(I, ggNone, Removed, Removed.WithAlpha(48))
    else
      Continue;
    N := N + 1;
  end;
  SetLength(A, N);
  FDiff.SetDecorations(A);
end;

function TLocalHistoryDialog.DiffText(): string;
begin
  if FRevisions.Count = 0 then
    Result := ''
  else
    Result := FDiff.Text;
end;

procedure TLocalHistoryDialog.Revert();
begin
  Done(drOK);
end;

function TLocalHistoryDialog.Accept(): Boolean;
var
  Text: string;
  Proc: TRevertProc;
begin
  Result := True;
  if (FChosen < 0) or (FOnRevert = nil) then
    Exit;
  try
    Text := FHistory.TextOf(FPath, FRevisions[FChosen]);
  except
    on E: EFileError do
      Exit;
  end;
  Proc := FOnRevert;
  FOnRevert := nil;
  Proc(Text);
end;

end.
