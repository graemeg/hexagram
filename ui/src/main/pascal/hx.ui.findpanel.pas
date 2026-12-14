{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Find tool window (Alt+3), filled by Find in Files (Ctrl+Shift+F): a
  pattern, match-case and whole-word options, and the hits as
  "file:line  text" rows; activating one opens the file at the match. }

unit hx.ui.findpanel;

interface

uses
  Generics.Collections,
  bui.core.geometry, bui.core.signals, bui.graphics.canvas,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.platform, bui.platform.events,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.views,
  hx.core.files, hx.core.search;

type
  { The files to search and the unsaved text that overrides them. }
  TSearchScope = reference to function(): TList<string>;

  TFindResults = class(TListView)
  public
    Hits: TList<TSearchHit>;
  protected
    procedure PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean); override;
  end;

  TFindPanel = class(TVBox)
  private
    FFs: IFileSystem;
    FScope: TSearchScope;
    FOverlay: TTextOverlay;
    FPattern: TEdit;
    FCase, FWords: TCheckBox;
    FSummary: TLabel;
    FResults: TFindResults;
    FModel: TStringListModel;
    FAction, FDismiss: TButton;
    FOnAction: TProc;
    procedure ClearAction();
  protected
    function KeyDown(const E: TKeyEvent): Boolean; override;
  public
    { A hit was activated. }
    HitActivated: TSignal<TSearchHit>;
    constructor Create(AParent: TWidget; AFs: IFileSystem; AScope: TSearchScope; AOverlay: TTextOverlay);
    procedure Search();
    { Show hits found another way (Find Usages), summed up as ASummary. }
    procedure ShowHits(AHits: TList<TSearchHit>; const ASummary: string);
    { A button beside the summary that runs AAction once (a refactoring's
      Do Refactor), with Cancel; the next search or hits take them away. }
    procedure OfferAction(const AText: string; AAction: TProc);
    function ActionButton(): TButton;
    function Summary(): string;
    { Focus the pattern with AText (typically the editor's selection). }
    procedure Start(const AText: string);
    function HitCount(): Int;
    property Pattern: TEdit read FPattern;
    property Results: TFindResults read FResults;
  end;

implementation

uses
  SysUtils, bui.core.colour, bui.graphics.paint, bui.text.layout, bui.toolkit.types, bui.toolkit.theme,
  hx.core.paths;

const
  ResultLimit = 2000;

procedure TFindResults.PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean);
var
  T: TTheme;
  H: TSearchHit;
  L: TTextLine;
  X, Y: Float32;
  Ink: TColor;
begin
  if (Hits = nil) or (ARow >= Hits.Count) then
    Exit;
  T := Theme();
  H := Hits[ARow];
  Ink := T.RowTextColor(ASelected, HasFocus());
  L := TTextLine.Create(T.Font(tsBody), BaseName(H.Path) + ':' + IntToStr(H.Line + 1));
  Y := R.Top + (R.Height - L.Height()) / 2;
  X := R.Left + 8;
  if ASelected then
    L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink))
  else
    L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(T.Color(crTextSecondary)));
  X := X + MaxF(L.Width() + 16, 200);
  L := TTextLine.Create(T.Font(tsBody), Trim(H.LineText));
  L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink));
end;

constructor TFindPanel.Create(AParent: TWidget; AFs: IFileSystem; AScope: TSearchScope; AOverlay: TTextOverlay);
var
  Row: THBox;
  Go: TButton;
begin
  inherited Create(AParent);
  FFs := AFs;
  FScope := AScope;
  FOverlay := AOverlay;
  HitActivated := TSignal<TSearchHit>.Create();
  Padding := TInsets.Uniform(4);
  Spacing := 4;
  Row := THBox.Create(Self);
  Row.Spacing := 8;
  FPattern := TEdit.Create(Row);
  FPattern.AccessibleName := 'Find in files';
  FPattern.Placeholder := 'Text to find';
  FPattern.Layout.Stretch := 1;
  FCase := TCheckBox.Create(Row, 'Match case');
  FWords := TCheckBox.Create(Row, 'Words');
  Go := TButton.Create(Row, 'Find');
  Go.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.Search();
    end);
  Row := THBox.Create(Self);
  Row.Spacing := 8;
  FSummary := TLabel.Create(Row, '');
  FSummary.ColorRole := crTextSecondary;
  FSummary.Layout.HAlign := alStart;
  FSummary.Layout.Stretch := 1;
  FAction := TButton.Create(Row, '');
  FAction.Visible := False;
  FAction.Clicked.Connect(procedure [Weak Self] ()
    var
      Action: TProc;
    begin
      if Self = nil then
        Exit;
      Action := Self.FOnAction;
      Self.ClearAction();
      if Assigned(Action) then
        Action();
    end);
  FDismiss := TButton.Create(Row, 'Cancel');
  FDismiss.Visible := False;
  FDismiss.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ClearAction();
    end);
  FModel := TStringListModel.Create();
  FResults := TFindResults.Create(Self);
  FResults.Hits := TList<TSearchHit>.Create();
  FResults.Model := FModel;
  FResults.AccessibleName := 'Find results';
  FResults.Layout.Stretch := 1;
  FResults.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if (Self <> nil) and (ARow >= 0) and (ARow < Self.FResults.Hits.Count) then
        Self.HitActivated.Emit(Self.FResults.Hits[ARow]);
    end);
end;

procedure TFindPanel.Search();
var
  I: Int;
  Files: TList<string>;
  H: TSearchHit;
begin
  ClearAction();
  FModel.Clear();
  if FPattern.Text = '' then
  begin
    FResults.Hits := TList<TSearchHit>.Create();
    FSummary.Text := '';
    Exit;
  end;
  Files := FScope();
  FResults.Hits := SearchFiles(FFs, Files, FPattern.Text, SearchOptions(FCase.Checked, FWords.Checked),
    FOverlay, ResultLimit);
  for I := 0 to FResults.Hits.Count - 1 do
  begin
    H := FResults.Hits[I];
    FModel.Add(BaseName(H.Path) + ':' + IntToStr(H.Line + 1) + ' ' + Trim(H.LineText));
  end;
  FSummary.Text := IntToStr(FResults.Hits.Count) + ' matches in ' + IntToStr(Files.Count) + ' files';
  if FResults.Hits.Count >= ResultLimit then
    FSummary.Text := FSummary.Text + ' (stopped at ' + IntToStr(ResultLimit) + ')';
  if FResults.Hits.Count > 0 then
    FResults.SelectRow(0);
end;

procedure TFindPanel.ClearAction();
begin
  FOnAction := nil;
  FAction.Visible := False;
  FDismiss.Visible := False;
end;

procedure TFindPanel.OfferAction(const AText: string; AAction: TProc);
begin
  FOnAction := AAction;
  FAction.Text := AText;
  FAction.Visible := True;
  FDismiss.Visible := True;
end;

function TFindPanel.ActionButton(): TButton;
begin
  Result := FAction;
end;

procedure TFindPanel.ShowHits(AHits: TList<TSearchHit>; const ASummary: string);
var
  H: TSearchHit;
begin
  ClearAction();
  FModel.Clear();
  FResults.Hits := AHits;
  for H in AHits do
    FModel.Add(BaseName(H.Path) + ':' + IntToStr(H.Line + 1) + ' ' + Trim(H.LineText));
  FSummary.Text := ASummary;
  if AHits.Count > 0 then
    FResults.SelectRow(0);
end;

function TFindPanel.Summary(): string;
begin
  Result := FSummary.Text;
end;

procedure TFindPanel.Start(const AText: string);
begin
  if AText <> '' then
    FPattern.Text := AText;
  FPattern.SelectAll();
  if Window() <> nil then
    Window().FocusWidget(FPattern, True);
end;

function TFindPanel.KeyDown(const E: TKeyEvent): Boolean;
begin
  if (E.Key = kcEnter) and FPattern.HasFocus() then
  begin
    Search();
    Exit(True);
  end;
  Result := inherited KeyDown(E);
end;

function TFindPanel.HitCount(): Int;
begin
  Result := FResults.Hits.Count;
end;

end.
