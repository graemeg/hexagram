{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The completion popup (Ctrl+Space, and as a name is typed), as IntelliJ
  IDEA's lookup: a list under the caret of the names that fit, the
  matched letters marked, each with its kind's icon and its type or
  parameters.  The editor keeps the focus: the window hands Up, Down,
  Page Up, Page Down, Enter, Tab and Escape to HandleKey while it is open
  (hx.ui.mainwindow). }

unit hx.ui.completion;

interface

uses
  Generics.Collections,
  bui.core.geometry, bui.platform.events, bui.toolkit.types, bui.toolkit.widget,
  bui.widgets.views, hx.lang.resolve, hx.ui.chooser;

type
  { AReplace: Tab, which replaces the rest of the name after the caret
    too. }
  TCompletionChosen = reference to procedure(const AItem: TChooserItem; AReplace: Boolean);

  TCompletionPopup = class(TPopup)
  private
    FList: TChooserList;
    FModel: TStringListModel;
    FChosen: TCompletionChosen;
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
  public
    constructor Create(AChosen: TCompletionChosen);
    procedure SetItems(AItems: TChooserItems);
    { The keys the popup takes while the editor has the focus; True when
      it took E. }
    function HandleKey(const E: TKeyEvent): Boolean;
    procedure Choose(ARow: Int; AReplace: Boolean);
    function ItemCount(): Int;
    function Item(AIndex: Int): TChooserItem;
    function Selected(): Int;
    property List: TChooserList read FList;
  end;

{ AItems that match APrefix (FuzzyMatch: prefix, word starts, then the
  rest), best first and otherwise in their order (nearest first); each
  item's Key is its index in AItems. }
function RankCompletions(const APrefix: string; AItems: TNameItems): TChooserItems;
function NameKindIcon(AKind: TNameKind): string;

implementation

uses
  SysUtils, hx.core.fuzzy, hx.ui.icons;

const
  PopupWidth = 480;
  VisibleRows = 10;
  { FuzzyMatch's scores: exact 1000, prefix 800, word starts 600 (each
    with up to 100 for a short text); substrings and subsequences, which
    IntelliJ IDEA's completion does not offer, score less. }
  WordStartTier = 600;

function NameKindIcon(AKind: TNameKind): string;
begin
  case AKind of
    nkLocal, nkVariable: Result := 'variable';
    nkParameter: Result := 'parameter';
    nkField: Result := 'field';
    nkMethod: Result := 'method';
    nkProperty: Result := 'property';
    nkType: Result := 'class';
    nkConstant: Result := 'constant';
    nkRoutine: Result := 'function';
    nkEnumMember: Result := 'enum';
    nkUnit: Result := 'pascal';
  else
    Result := '';
  end;
end;

function RankCompletions(const APrefix: string; AItems: TNameItems): TChooserItems;
var
  I, Score: Int;
  Scores: TList<Int>;
  It: TChooserItem;
  Name: string;
begin
  Result := TChooserItems.Create();
  Scores := TList<Int>.Create();
  for I := 0 to AItems.Count - 1 do
  begin
    Name := AItems[I].Name;
    if APrefix = '' then
    begin
      Score := 0;
      SetLength(It.Positions, 0);
    end
    else if not FuzzyMatch(APrefix, Name, Score, It.Positions) or (Score < WordStartTier) then
      Continue
    else
      { By tier only: within one the nearest declaration comes first. }
      Score := (Score div 100) * 100;
    It.Text := Name;
    It.Detail := AItems[I].Detail;
    It.Key := IntToStr(I);
    if NameKindIcon(AItems[I].Kind) <> '' then
      It.Icon := Icon(NameKindIcon(AItems[I].Kind))
    else
      It.Icon := nil;
    Result.Add(It);
    Scores.Add(Score);
  end;
  SortByScore(Result, Scores);
end;

constructor TCompletionPopup.Create(AChosen: TCompletionChosen);
begin
  inherited Create();
  FChosen := AChosen;
  TakesFocus := False;
  DismissOnOutsideClick := True;
  FModel := TStringListModel.Create();
  FList := TChooserList.Create(Self);
  FList.Items := TChooserItems.Create();
  FList.Model := FModel;
  FList.AccessibleName := 'Completion';
  FList.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if Self <> nil then
        Self.Choose(ARow, False);
    end);
end;

procedure TCompletionPopup.SetItems(AItems: TChooserItems);
var
  I: Int;
begin
  FList.Items := AItems;
  FModel.Clear();
  for I := 0 to AItems.Count - 1 do
    FModel.Add(AItems[I].Text);
  if AItems.Count > 0 then
    FList.SelectRow(0);
  RequestLayout();
end;

function TCompletionPopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
var
  Rows: Int;
begin
  Rows := FList.Items.Count;
  if Rows > VisibleRows then
    Rows := VisibleRows;
  if Rows < 1 then
    Rows := 1;
  Result := SizeF(PopupWidth, Rows * FList.RowHeight() + 4);
end;

procedure TCompletionPopup.ArrangeContent(const ABounds: TRectF);
begin
  FList.Arrange(RectF(ABounds.Left + 2, ABounds.Top + 2, ABounds.Width - 4, ABounds.Height - 4));
end;

function TCompletionPopup.HandleKey(const E: TKeyEvent): Boolean;
var
  Row, N: Int;
begin
  Result := True;
  Row := FList.CurrentRow();
  N := FList.Items.Count;
  if ShortcutModifiers(E.Modifiers) - [mdShift] <> [] then
    Exit(False);
  case E.Key of
    kcDown: if Row + 1 < N then FList.SelectRow(Row + 1) else if N > 0 then FList.SelectRow(0);
    kcUp: if Row > 0 then FList.SelectRow(Row - 1) else if N > 0 then FList.SelectRow(N - 1);
    kcPageDown: if N > 0 then FList.SelectRow(MinI(N - 1, Row + VisibleRows));
    kcPageUp: if N > 0 then FList.SelectRow(MaxI(0, Row - VisibleRows));
    kcEnter: Choose(Row, False);
    kcTab: Choose(Row, True);
    kcEscape: Close();
  else
    Result := False;
  end;
end;

procedure TCompletionPopup.Choose(ARow: Int; AReplace: Boolean);
var
  It: TChooserItem;
begin
  if (ARow < 0) or (ARow >= FList.Items.Count) then
    Exit;
  It := FList.Items[ARow];
  Close();
  FChosen(It, AReplace);
end;

function TCompletionPopup.ItemCount(): Int;
begin
  Result := FList.Items.Count;
end;

function TCompletionPopup.Item(AIndex: Int): TChooserItem;
begin
  Result := FList.Items[AIndex];
end;

function TCompletionPopup.Selected(): Int;
begin
  Result := FList.CurrentRow();
end;

end.
