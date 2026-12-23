{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The chooser popup behind Search Everywhere, Go to File, Find Action and
  Recent Files (docs/plan.adoc, "Actions and Search Everywhere"): a
  pattern field over a list of ranked items with icons, highlighted
  matches and a detail column.  Up/Down move, Enter chooses, Escape
  closes.  The provider ranks; the popup only shows. }

unit hx.ui.chooser;

interface

uses
  Generics.Collections,
  bui.core.geometry, bui.graphics.canvas, bui.graphics.hvif,
  bui.platform.events,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.views,
  hx.core.fuzzy;

type
  TChooserItem = record
    Text: string;
    Detail: string;
    { Identifies the choice for the caller (a path, an action id). }
    Key: string;
    Icon: THvifIcon;
    Positions: TMatchPositions;
  end;

  { The list a provider returns. }
  TChooserItems = TList<TChooserItem>;

  TChooserProvider = reference to function(const APattern: string): TChooserItems;
  TChooserChosen = reference to procedure(const AItem: TChooserItem);

  TChooserList = class(TListView)
  public
    Items: TChooserItems;
    { The height ARows rows take, for a popup that sizes itself to them. }
    function RowsHeight(ARows: Int): Float32;
  protected
    procedure PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean); override;
  end;

  TChooserPopup = class(TPopup)
  private
    FFrame: TVBox;
    FTitle: TLabel;
    FEdit: TEdit;
    FList: TChooserList;
    FModel: TStringListModel;
    FProvider: TChooserProvider;
    FChosen: TChooserChosen;
    procedure Refresh();
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
    function KeyDown(const E: TKeyEvent): Boolean; override;
  public
    constructor Create(const ATitle, APlaceholder: string; AProvider: TChooserProvider;
      AChosen: TChooserChosen);
    { Show near the top of AWindow with AText as the initial pattern. }
    procedure ShowIn(AWindow: TWindow; const AText: string = '');
    { Choose result ARow, as Enter on it does. }
    procedure Choose(ARow: Int);
    function ItemCount(): Int;
    function Item(AIndex: Int): TChooserItem;
    property Edit: TEdit read FEdit;
    property List: TChooserList read FList;
  end;

{ A chooser item for AText matched against APattern; False when it does
  not match.  AScore orders the results. }
function MatchItem(const APattern, AText, ADetail, AKey: string; AIcon: THvifIcon;
  out AItem: TChooserItem; out AScore: Int): Boolean;
{ Sort AItems by AScores, best first (stable for equal scores). }
procedure SortByScore(AItems: TChooserItems; AScores: TList<Int>);

implementation

uses
  SysUtils, bui.core.colour, bui.graphics.paint, bui.text.layout, bui.toolkit.theme;

const
  PopupWidth = 640;
  PopupHeight = 420;

function MatchItem(const APattern, AText, ADetail, AKey: string; AIcon: THvifIcon;
  out AItem: TChooserItem; out AScore: Int): Boolean;
begin
  Result := FuzzyMatch(APattern, AText, AScore, AItem.Positions);
  AItem.Text := AText;
  AItem.Detail := ADetail;
  AItem.Key := AKey;
  AItem.Icon := AIcon;
end;

procedure SortByScore(AItems: TChooserItems; AScores: TList<Int>);
var
  I, J: Int;
  T: TChooserItem;
  S: Int;
begin
  { Insertion sort: lists are short, and it is stable. }
  for I := 1 to AItems.Count - 1 do
  begin
    T := AItems[I];
    S := AScores[I];
    J := I - 1;
    while (J >= 0) and (AScores[J] < S) do
    begin
      AItems[J + 1] := AItems[J];
      AScores[J + 1] := AScores[J];
      J := J - 1;
    end;
    AItems[J + 1] := T;
    AScores[J + 1] := S;
  end;
end;

{ TChooserList }

function TChooserList.RowsHeight(ARows: Int): Float32;
begin
  Result := ARows * RowHeight();
end;

procedure TChooserList.PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean);
var
  T: TTheme;
  It: TChooserItem;
  X, Y: Float32;
  Ink, Accent, Dim: TColor;
  F: TFont;
  I, Start: Int;
  Hit: Boolean;
  Seg: TTextLine;

  function IsHit(AIndex: Int): Boolean;
  var
    K: Int;
  begin
    for K := 0 to Length(It.Positions) - 1 do
      if It.Positions[K] = AIndex then
        Exit(True);
    Result := False;
  end;

begin
  if (Items = nil) or (ARow >= Items.Count) then
    Exit;
  T := Theme();
  It := Items[ARow];
  F := T.Font(tsBody);
  Ink := T.RowTextColor(ASelected, HasFocus());
  Accent := T.Color(crAccent);
  if ASelected then
    Accent := Ink;
  Dim := T.Color(crTextSecondary);
  X := R.Left + 8;
  if It.Icon <> nil then
    It.Icon.Draw(ACanvas, RectF(X, R.Top + (R.Height - 16) / 2, 16, 16));
  X := X + 24;
  Seg := TTextLine.Create(F, It.Text);
  Y := R.Top + (R.Height - Seg.Height()) / 2;
  { Runs of matched and unmatched bytes, matched ones in the accent. }
  Start := 0;
  while Start < Length(It.Text) do
  begin
    Hit := IsHit(Start);
    I := Start;
    while (I < Length(It.Text)) and (IsHit(I) = Hit) do
      I := I + 1;
    Seg := TTextLine.Create(F, Copy(It.Text, Start, I - Start));
    if Hit then
      Seg.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Accent))
    else
      Seg.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink));
    X := X + Seg.Width();
    Start := I;
  end;
  if It.Detail <> '' then
  begin
    Seg := TTextLine.Create(F, It.Detail);
    if ASelected then
      Seg.DrawAt(ACanvas, PointF(X + 12, Y), PaintSolid(Ink))
    else
      Seg.DrawAt(ACanvas, PointF(X + 12, Y), PaintSolid(Dim));
  end;
end;

{ TChooserPopup }

constructor TChooserPopup.Create(const ATitle, APlaceholder: string; AProvider: TChooserProvider;
  AChosen: TChooserChosen);
begin
  inherited Create();
  FProvider := AProvider;
  FChosen := AChosen;
  DismissOnOutsideClick := True;
  FFrame := TVBox.Create(Self);
  FFrame.Padding := TInsets.Uniform(8);
  FFrame.Spacing := 6;
  FTitle := TLabel.Create(FFrame, ATitle);
  FTitle.TextStyle := tsBodyStrong;
  FTitle.Layout.HAlign := alStart;
  FEdit := TEdit.Create(FFrame);
  FEdit.Placeholder := APlaceholder;
  FEdit.AccessibleName := ATitle;
  FModel := TStringListModel.Create();
  FList := TChooserList.Create(FFrame);
  FList.Items := TChooserItems.Create();
  FList.Model := FModel;
  FList.Layout.Stretch := 1;
  FList.AccessibleName := ATitle + ' results';
  FEdit.TextChanged.Connect(procedure [Weak Self] (AText: string)
    begin
      if Self <> nil then
        Self.Refresh();
    end);
  FList.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if Self <> nil then
        Self.Choose(ARow);
    end);
end;

procedure TChooserPopup.Refresh();
var
  I: Int;
begin
  FList.Items := FProvider(FEdit.Text);
  FModel.Clear();
  for I := 0 to FList.Items.Count - 1 do
    FModel.Add(FList.Items[I].Text);
  if FList.Items.Count > 0 then
    FList.SelectRow(0);
end;

procedure TChooserPopup.Choose(ARow: Int);
var
  It: TChooserItem;
  W: TWindow;
begin
  if (ARow < 0) or (ARow >= FList.Items.Count) then
    Exit;
  It := FList.Items[ARow];
  W := Window();
  if W <> nil then
    W.ClosePopup(Self);
  FChosen(It);
end;

function TChooserPopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
begin
  Result := SizeF(PopupWidth, PopupHeight);
end;

procedure TChooserPopup.ArrangeContent(const ABounds: TRectF);
begin
  FFrame.Arrange(ABounds);
end;

function TChooserPopup.KeyDown(const E: TKeyEvent): Boolean;
var
  Row: Int;
begin
  Result := True;
  Row := FList.CurrentRow();
  case E.Key of
    kcDown: if Row + 1 < FList.Items.Count then FList.SelectRow(Row + 1);
    kcUp: if Row > 0 then FList.SelectRow(Row - 1);
    kcPageDown: if FList.Items.Count > 0 then FList.SelectRow(MinI(FList.Items.Count - 1, Row + 10));
    kcPageUp: if FList.Items.Count > 0 then FList.SelectRow(MaxI(0, Row - 10));
    kcEnter: Choose(Row);
  else
    Result := inherited KeyDown(E);
  end;
end;

procedure TChooserPopup.ShowIn(AWindow: TWindow; const AText: string = '');
var
  W: Float32;
begin
  W := MinF(PopupWidth, AWindow.Size.Width);
  AWindow.ShowPopup(Self, RectF((AWindow.Size.Width - W) / 2, AWindow.Size.Height / 8, 0, 0), plAt);
  FEdit.Text := AText;
  FEdit.SelectAll();
  Refresh();
  AWindow.FocusWidget(FEdit, True);
end;

function TChooserPopup.ItemCount(): Int;
begin
  Result := FList.Items.Count;
end;

function TChooserPopup.Item(AIndex: Int): TChooserItem;
begin
  Result := FList.Items[AIndex];
end;

end.
