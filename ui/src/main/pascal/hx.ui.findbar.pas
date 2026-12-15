{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The find bar above an editor (Ctrl+F, and Ctrl+R with a replace row).
  Typing searches incrementally from where the search started; every hit
  is marked in the editor, the current one is selected, and the bar shows
  "current/total".  Enter and Shift+Enter (or F3 and Shift+F3) step
  through the hits, wrapping round; Escape closes the bar.  Replace All
  is one undoable edit.  A read-only editor gets the find row only. }

unit hx.ui.findbar;

interface

uses
  Generics.Collections,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.platform.events,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.containers, bui.widgets.codeedit,
  hx.core.search;

type
  TFindBar = class(TVBox)
  private
    FEditor: TCodeEditor;
    FPattern, FReplacement: TEdit;
    FCase, FWords: TCheckBox;
    FStatus: TLabel;
    FReplaceRow: THBox;
    FHits: TList<TSearchHit>;
    FOrigin: TCodePos;
    FBusy: Boolean;
    procedure Refresh(ASelect: Boolean);
    procedure UpdateStatus();
    procedure SelectHit(AIndex: Int);
    procedure ShowHit(const AHit: TSearchHit);
    function CurrentHit(): Int;
    function SelStart(): TCodePos;
    function SelEnd(): TCodePos;
  protected
    function KeyDown(const E: TKeyEvent): Boolean; override;
  public
    constructor Create(AParent: TWidget; AEditor: TCodeEditor);
    { Show the bar (with the replace row when AReplace) and search for
      AText, or for the current pattern when AText is empty. }
    procedure Start(AReplace: Boolean; const AText: string);
    { Hide the bar and its marks; the editor gets the focus. }
    procedure Close();
    procedure FindNext(AForward: Boolean);
    { Replace the selected hit and go to the next; with no hit selected,
      go to the next hit first. }
    procedure ReplaceCurrent();
    procedure ReplaceAll();
    function HitCount(): Int;
    function Status(): string;
    function ReplaceVisible(): Boolean;
    property Pattern: TEdit read FPattern;
    property Replacement: TEdit read FReplacement;
    property MatchCase: TCheckBox read FCase;
    property Words: TCheckBox read FWords;
    property Editor: TCodeEditor read FEditor;
  end;

implementation

uses
  SysUtils, bui.core.geometry, bui.toolkit.types, hx.core.findinfile, hx.ui.icons;

const
  HitLimit = 10000;

function Less(const A, B: TCodePos): Boolean;
begin
  Result := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Col < B.Col));
end;

constructor TFindBar.Create(AParent: TWidget; AEditor: TCodeEditor);
var
  Row: THBox;
  B: TToolButton;
  Btn: TButton;
begin
  inherited Create(AParent);
  FEditor := AEditor;
  FHits := TList<TSearchHit>.Create();
  Padding := TInsets.Uniform(4);
  Spacing := 4;
  Visible := False;

  Row := THBox.Create(Self);
  Row.Spacing := 6;
  FPattern := TEdit.Create(Row);
  FPattern.AccessibleName := 'Find';
  FPattern.Placeholder := 'Find';
  FPattern.Layout.Stretch := 1;
  FPattern.TextChanged.Connect(procedure [Weak Self] (AText: string)
    begin
      if (Self <> nil) and not Self.FBusy then
        Self.Refresh(True);
    end);
  FCase := TCheckBox.Create(Row, 'Match case');
  FCase.Toggled.Connect(procedure [Weak Self] (AOn: Boolean)
    begin
      if Self <> nil then Self.Refresh(True);
    end);
  FWords := TCheckBox.Create(Row, 'Words');
  FWords.Toggled.Connect(procedure [Weak Self] (AOn: Boolean)
    begin
      if Self <> nil then Self.Refresh(True);
    end);
  FStatus := TLabel.Create(Row, '');
  FStatus.ColorRole := crTextSecondary;
  B := TToolButton.Create(Row, 'Previous Occurrence');
  B.Icon := Icon('up');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.FindNext(False); end);
  B := TToolButton.Create(Row, 'Next Occurrence');
  B.Icon := Icon('down');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.FindNext(True); end);
  B := TToolButton.Create(Row, 'Close');
  B.Icon := Icon('close');
  B.IconOnly := True;
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.Close(); end);

  FReplaceRow := THBox.Create(Self);
  FReplaceRow.Spacing := 6;
  FReplacement := TEdit.Create(FReplaceRow);
  FReplacement.AccessibleName := 'Replace';
  FReplacement.Placeholder := 'Replace';
  FReplacement.Layout.Stretch := 1;
  Btn := TButton.Create(FReplaceRow, 'Replace');
  Btn.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ReplaceCurrent(); end);
  Btn := TButton.Create(FReplaceRow, 'Replace All');
  Btn.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ReplaceAll(); end);

  FEditor.TextChanged.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and Self.Visible and not Self.FBusy then
        Self.Refresh(False);
    end);
  FEditor.CaretMoved.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and Self.Visible then
        Self.UpdateStatus();
    end);
end;

function TFindBar.SelStart(): TCodePos;
begin
  if Less(FEditor.Caret, FEditor.Anchor) then
    Result := FEditor.Caret
  else
    Result := FEditor.Anchor;
end;

function TFindBar.SelEnd(): TCodePos;
begin
  if Less(FEditor.Caret, FEditor.Anchor) then
    Result := FEditor.Anchor
  else
    Result := FEditor.Caret;
end;

procedure TFindBar.Refresh(ASelect: Boolean);
var
  Marks: TCodeMarks;
  I, N: Int;
begin
  FHits.Clear();
  SearchText('', FEditor.Text, FPattern.Text, SearchOptions(FCase.Checked, FWords.Checked), FHits, HitLimit);
  SetLength(Marks, FHits.Count);
  for I := 0 to FHits.Count - 1 do
    Marks[I] := CodeMark(FHits[I].Line, FHits[I].Col, FHits[I].Length);
  FEditor.SetMarks(Marks);
  if ASelect then
  begin
    N := NextHit(FHits, FOrigin.Line, FOrigin.Col, True);
    if N >= 0 then
    begin
      FBusy := True;
      ShowHit(FHits[N]);
      FBusy := False;
    end;
  end;
  UpdateStatus();
end;

function TFindBar.CurrentHit(): Int;
var
  A, B: TCodePos;
begin
  A := SelStart();
  B := SelEnd();
  Result := HitAt(FHits, A.Line, A.Col, B.Line, B.Col);
end;

procedure TFindBar.UpdateStatus();
var
  K: Int;
begin
  if FPattern.Text = '' then
    FStatus.Text := ''
  else if FHits.Count = 0 then
    FStatus.Text := 'No matches'
  else
  begin
    K := CurrentHit();
    if K >= 0 then
      FStatus.Text := IntToStr(K + 1) + '/' + IntToStr(FHits.Count)
    else if FHits.Count = 1 then
      FStatus.Text := '1 match'
    else
      FStatus.Text := IntToStr(FHits.Count) + ' matches';
  end;
end;

procedure TFindBar.SelectHit(AIndex: Int);
var
  H: TSearchHit;
begin
  H := FHits[AIndex];
  FOrigin := CodePos(H.Line, H.Col);
  ShowHit(H);
  UpdateStatus();
end;

{ Selects AHit. A match already in view is selected where it is; one out
  of view (or under a scroll bar) is brought to the middle of the editor,
  so the lines around it show too. }
procedure TFindBar.ShowHit(const AHit: TSearchHit);
var
  Shown: Boolean;
begin
  Shown := FEditor.LineVisible(AHit.Line);
  FEditor.SetSelection(CodePos(AHit.Line, AHit.Col), CodePos(AHit.Line, AHit.Col + AHit.Length));
  if not Shown then
    FEditor.CentreCaret();
end;

procedure TFindBar.Start(AReplace: Boolean; const AText: string);
begin
  FOrigin := SelStart();
  Visible := True;
  FReplaceRow.Visible := AReplace and not FEditor.ReadOnly;
  if AText <> '' then
  begin
    FBusy := True;
    FPattern.Text := AText;
    FBusy := False;
  end;
  Refresh(True);
  FPattern.SelectAll();
  if Window() <> nil then
    Window().FocusWidget(FPattern, True);
end;

procedure TFindBar.Close();
begin
  Visible := False;
  FEditor.ClearMarks();
  if Window() <> nil then
    Window().FocusWidget(FEditor, False);
end;

procedure TFindBar.FindNext(AForward: Boolean);
var
  P: TCodePos;
  N: Int;
begin
  if AForward then
    P := SelEnd()
  else
    P := SelStart();
  N := NextHit(FHits, P.Line, P.Col, AForward);
  if N >= 0 then
    SelectHit(N);
end;

procedure TFindBar.ReplaceCurrent();
begin
  if FEditor.ReadOnly then
    Exit;
  if CurrentHit() < 0 then
  begin
    FindNext(True);
    Exit;
  end;
  FBusy := True;
  FEditor.ReplaceSelection(FReplacement.Text);
  FBusy := False;
  Refresh(False);
  FindNext(True);
end;

procedure TFindBar.ReplaceAll();
var
  N: Int;
  Text: string;
begin
  if FEditor.ReadOnly or (FHits.Count = 0) then
    Exit;
  N := FHits.Count;
  Text := ReplaceHits(FEditor.Text, FHits, FReplacement.Text);
  FBusy := True;
  FEditor.SelectAll();
  FEditor.ReplaceSelection(Text);
  FEditor.SetCaret(FOrigin.Line, FOrigin.Col);
  FBusy := False;
  Refresh(False);
  FStatus.Text := IntToStr(N) + ' replaced';
end;

function TFindBar.HitCount(): Int;
begin
  Result := FHits.Count;
end;

function TFindBar.Status(): string;
begin
  Result := FStatus.Text;
end;

function TFindBar.ReplaceVisible(): Boolean;
begin
  Result := Visible and FReplaceRow.Visible;
end;

function TFindBar.KeyDown(const E: TKeyEvent): Boolean;
begin
  if E.Phase = kpDown then
  begin
    if E.Key = kcEscape then
    begin
      Close();
      Exit(True);
    end;
    if E.Key = kcEnter then
    begin
      if FReplacement.HasFocus() then
        ReplaceCurrent()
      else
        FindNext(not (mdShift in E.Modifiers));
      Exit(True);
    end;
  end;
  Result := inherited KeyDown(E);
end;

end.
