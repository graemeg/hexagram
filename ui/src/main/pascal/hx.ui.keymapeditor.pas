{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Settings > Keymap's editor, as IntelliJ IDEA's: every action with its
  shortcuts, filtered as a name or a shortcut is typed; Add Keyboard
  Shortcut records one (a stroke, or a chord of two), Remove takes an
  action's away, Reset puts the keymap's own back.

  The changes to a keymap are a keymap derived from the bundled one with
  the same id (hx.core.keymap UserKeymap), one per keymap edited; Changes
  gives them as text for the window to keep.  A shortcut added is taken
  from any other action it was bound to. }

unit hx.ui.keymapeditor;

interface

uses
  SysUtils, Generics.Collections,
  bui.core.geometry, bui.graphics.canvas, bui.platform.events,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.views, bui.widgets.dialogs,
  hx.core.keys, hx.core.keymap, hx.ui.actions, hx.ui.chooser;

type
  { The user's saved changes to keymap AId, as keymap text ('' for none). }
  TKeymapOverridesFunc = reference to function(const AId: string): string;
  TShortcutChosen = reference to procedure(const ABinding: TKeyBinding);
  TStrokeProc = reference to procedure(const AStroke: TKeyStroke);

  { Where a shortcut is pressed: it takes every key but a plain Escape
    and Tab. }
  TShortcutField = class(TVBox)
  private
    FLabel: TLabel;
    FOnStroke: TStrokeProc;
  protected
    procedure Paint(ACanvas: ICanvas); override;
    function KeyDown(const E: TKeyEvent): Boolean; override;
  public
    constructor Create(AParent: TWidget);
    property Caption: TLabel read FLabel;
  end;

  TShortcutDialog = class(TDialog)
  private
    FKeymap: TKeymap;
    FActions: TActionRegistry;
    FAction: string;
    FMac: Boolean;
    FField: TShortcutField;
    FSecond: TCheckBox;
    FConflicts: TLabel;
    FFirst, FNext: TKeyStroke;
    FHasFirst, FHasNext: Boolean;
    FOnChosen: TShortcutChosen;
    procedure Update_();
  protected
    function Accept(): Boolean; override;
    function InitialFocus(): TWidget; override;
  public
    constructor Create(AKeymap: TKeymap; AActions: TActionRegistry; const AAction: string; AMac: Boolean);
    { A key pressed in the field. }
    procedure Press(const AStroke: TKeyStroke);
    { The shortcut pressed so far; False before one is. }
    function Binding(out ABinding: TKeyBinding): Boolean;
    { What the shortcut is bound to already, as shown. }
    function ConflictText(): string;
    property SecondStroke: TCheckBox read FSecond;
    property OnChosen: TShortcutChosen read FOnChosen write FOnChosen;
  end;

  TKeymapEditor = class(TVBox)
  private
    FActions: TActionRegistry;
    FSaved: TKeymapOverridesFunc;
    FMac: Boolean;
    FId: string;
    FEdits: TDictionary<string, TKeymap>;
    FSearch: TEdit;
    FList: TChooserList;
    FModel: TStringListModel;
    FShown: TList<string>;
    procedure Refresh();
    { The keymap being edited: a keymap derived from the bundled one,
      holding the saved changes and the new ones. }
    function Edited(): TKeymap;
  public
    constructor Create(AParent: TWidget; AActions: TActionRegistry; ASaved: TKeymapOverridesFunc;
      const AKeymapId: string; AMac: Boolean);
    { Edit keymap AId (its changes so far are kept). }
    procedure ShowKeymap(const AId: string);
    { The keymap as edited. }
    function Keymap(): TKeymap;
    procedure Filter(const AText: string);
    function RowCount(): Int;
    function RowAction(ARow: Int): string;
    function RowShortcuts(ARow: Int): string;
    function SelectedAction(): string;
    procedure SelectAction(const AId: string);
    procedure AddShortcut(const AAction: string; const ABinding: TKeyBinding);
    procedure RemoveShortcuts(const AAction: string);
    procedure ResetAction(const AAction: string);
    procedure ResetAll();
    { Add Keyboard Shortcut for the selected action; nil when none is. }
    function ShowAddShortcut(): TShortcutDialog;
    { For every keymap edited, its id and its changes as keymap text ('' for
      none: as bundled). }
    function Changes(): TDictionary<string, string>;
    { An action's shortcuts as shown ('Ctrl+B, F12'; Cmd on macOS). }
    function ShortcutsText(const AAction: string): string;
    property Search: TEdit read FSearch;
  end;

{ ABinding as shown (Meta reads Cmd on macOS). }
function ShortcutText(const ABinding: TKeyBinding; AMac: Boolean): string;

implementation

uses
  StrUtils, bui.toolkit.theme, bui.graphics.paint, hx.ui.keyboard;

function ShortcutText(const ABinding: TKeyBinding; AMac: Boolean): string;
begin
  Result := ABinding.ToText();
  if AMac then
    Result := ReplaceAll(Result, 'Meta', 'Cmd');
end;

{ TShortcutField }

constructor TShortcutField.Create(AParent: TWidget);
begin
  inherited Create(AParent);
  Focusable := True;
  Padding := TInsets.Uniform(8);
  Layout.MinSize := SizeF(320, 0);
  FLabel := TLabel.Create(Self, 'Press the keys');
  FLabel.Layout.HAlign := alStart;
end;

procedure TShortcutField.Paint(ACanvas: ICanvas);
begin
  ACanvas.FillRoundRect(LocalRect(), TCornerRadii.Uniform(4), PaintSolid(Theme().Color(crControl)));
  inherited Paint(ACanvas);
end;

function TShortcutField.KeyDown(const E: TKeyEvent): Boolean;
var
  Input: TKeyInput;
begin
  if (ShortcutModifiers(E.Modifiers) = []) and ((E.Key = kcEscape) or (E.Key = kcTab)) then
  begin
    Result := inherited KeyDown(E);
    Exit;
  end;
  Input := KeyInputOf(E, 0);
  if not Input.Stroke.IsModifierKey() and (FOnStroke <> nil) then
    FOnStroke(Input.Stroke);
  Result := True;
end;

{ TShortcutDialog }

constructor TShortcutDialog.Create(AKeymap: TKeymap; AActions: TActionRegistry; const AAction: string;
  AMac: Boolean);
var
  A: TUiAction;
  What: string;
begin
  inherited Create('Keyboard Shortcut');
  FKeymap := AKeymap;
  FActions := AActions;
  FAction := AAction;
  FMac := AMac;
  What := AAction;
  A := AActions.Find(AAction);
  if A <> nil then
    What := A.Text;
  TLabel.Create(Content(), 'Press a keyboard shortcut for ' + What + ':').Layout.HAlign := alStart;
  FField := TShortcutField.Create(Content());
  FField.FOnStroke := procedure [Weak Self] (const AStroke: TKeyStroke)
    begin
      if Self <> nil then
        Self.Press(AStroke);
    end;
  FSecond := TCheckBox.Create(Content(), 'Second stroke');
  FSecond.Layout.HAlign := alStart;
  FConflicts := TLabel.Create(Content(), '');
  FConflicts.ColorRole := crWarning;
  FConflicts.Layout.HAlign := alStart;
  FConflicts.Visible := False;
  AddButton('Cancel', drCancel);
  AddButton('OK', drOK, True);
end;

function TShortcutDialog.InitialFocus(): TWidget;
begin
  Result := FField;
end;

procedure TShortcutDialog.Press(const AStroke: TKeyStroke);
begin
  if FSecond.Checked and FHasFirst and not FHasNext then
  begin
    FNext := AStroke;
    FHasNext := True;
  end
  else
  begin
    FFirst := AStroke;
    FHasFirst := True;
    FHasNext := False;
  end;
  Update_();
end;

function TShortcutDialog.Binding(out ABinding: TKeyBinding): Boolean;
begin
  Result := FHasFirst;
  if not Result then
    Exit;
  ABinding.First := FFirst;
  if FSecond.Checked and FHasNext then
  begin
    ABinding.Kind := kbChord;
    ABinding.Second := FNext;
  end
  else
    ABinding.Kind := kbStroke;
end;

function TShortcutDialog.ConflictText(): string;
begin
  Result := FConflicts.Text;
end;

procedure TShortcutDialog.Update_();
var
  B: TKeyBinding;
  Others: TList<string>;
  Names, Id: string;
  A: TUiAction;
begin
  if not Binding(B) then
    Exit;
  FField.Caption.Text := ShortcutText(B, FMac);
  Others := FKeymap.Conflicts(B, FAction);
  Names := '';
  for Id in Others do
  begin
    A := FActions.Find(Id);
    if Names <> '' then
      Names := Names + ', ';
    if A <> nil then
      Names := Names + A.Text
    else
      Names := Names + Id;
  end;
  if Names = '' then
    FConflicts.Text := ''
  else
    FConflicts.Text := 'Assigned to ' + Names + ', which will lose it.';
  FConflicts.Visible := Names <> '';
end;

function TShortcutDialog.Accept(): Boolean;
var
  B: TKeyBinding;
  Proc: TShortcutChosen;
begin
  Result := Binding(B);
  if Result and (FOnChosen <> nil) then
  begin
    Proc := FOnChosen;
    FOnChosen := nil;
    Proc(B);
  end;
end;

{ TKeymapEditor }

constructor TKeymapEditor.Create(AParent: TWidget; AActions: TActionRegistry; ASaved: TKeymapOverridesFunc;
  const AKeymapId: string; AMac: Boolean);
var
  Bar: THBox;
  B: TButton;
begin
  inherited Create(AParent);
  Spacing := 8;
  Layout.Stretch := 1;
  FActions := AActions;
  FSaved := ASaved;
  FMac := AMac;
  FId := AKeymapId;
  FEdits := TDictionary<string, TKeymap>.Create();
  FShown := TList<string>.Create();
  FSearch := TEdit.Create(Self, '');
  FSearch.Placeholder := 'Search actions or shortcuts';
  FSearch.AccessibleName := 'Search actions';
  FSearch.TextChanged.Connect(procedure [Weak Self] (AText: string)
    begin
      if Self <> nil then
        Self.Refresh();
    end);
  FModel := TStringListModel.Create();
  FList := TChooserList.Create(Self);
  FList.Items := TChooserItems.Create();
  FList.Model := FModel;
  FList.AccessibleName := 'Actions';
  FList.Layout.Stretch := 1;
  FList.Layout.MinSize := SizeF(480, 300);
  FList.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if Self <> nil then
        Self.ShowAddShortcut();
    end);
  Bar := THBox.Create(Self);
  Bar.Spacing := 6;
  B := TButton.Create(Bar, 'Add Keyboard Shortcut…');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ShowAddShortcut(); end);
  B := TButton.Create(Bar, 'Remove Shortcuts');
  B.Clicked.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.SelectedAction() <> '') then
        Self.RemoveShortcuts(Self.SelectedAction());
    end);
  B := TButton.Create(Bar, 'Reset');
  B.Clicked.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.SelectedAction() <> '') then
        Self.ResetAction(Self.SelectedAction());
    end);
  B := TButton.Create(Bar, 'Reset All');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ResetAll(); end);
  Refresh();
end;

function TKeymapEditor.Edited(): TKeymap;
var
  Text: string;
  K: TKeymap;
begin
  if FEdits.TryGetValue(FId, Result) then
    Exit;
  Text := '';
  if FSaved <> nil then
    Text := FSaved(FId);
  K := UserKeymap(FId, Text);
  if K = nil then
    Exit(nil);
  { No changes saved: the bundled keymap itself, so a derived one. }
  if Trim(Text) = '' then
    K := DeriveKeymap(K);
  FEdits[FId] := K;
  Result := K;
end;

procedure TKeymapEditor.ShowKeymap(const AId: string);
begin
  FId := AId;
  Refresh();
end;

function TKeymapEditor.Keymap(): TKeymap;
begin
  Result := Edited();
end;

function TKeymapEditor.ShortcutsText(const AAction: string): string;
var
  B: TKeyBinding;
  K: TKeymap;
begin
  Result := '';
  K := Edited();
  if K = nil then
    Exit;
  for B in K.ActiveBindingsOf(AAction) do
  begin
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + ShortcutText(B, FMac);
  end;
end;

{ Every action, by name. }
procedure TKeymapEditor.Refresh();
var
  I: Int;
  A: TUiAction;
  Sorted: TList<TUiAction>;
  It: TChooserItem;
  Pattern, Keys, Selected: string;
begin
  Selected := SelectedAction();
  Pattern := LowerCase(Trim(FSearch.Text));
  FShown.Clear();
  FList.Items := TChooserItems.Create();
  FModel.Clear();
  SetLength(It.Positions, 0);
  It.Icon := nil;
  Sorted := TList<TUiAction>.Create();
  for I := 0 to FActions.Count() - 1 do
    Sorted.Add(FActions.Item(I));
  Sorted.Sort((X, Y) -> CompareText(X.Text, Y.Text));
  for I := 0 to Sorted.Count - 1 do
  begin
    A := Sorted[I];
    Keys := ShortcutsText(A.Id);
    if (Pattern <> '') and (Pos(Pattern, LowerCase(A.Text)) < 0) and (Pos(Pattern, LowerCase(Keys)) < 0) then
      Continue;
    It.Text := A.Text;
    It.Detail := Keys;
    It.Key := A.Id;
    FList.Items.Add(It);
    FModel.Add(A.Text);
    FShown.Add(A.Id);
  end;
  if Selected <> '' then
    SelectAction(Selected);
end;

procedure TKeymapEditor.Filter(const AText: string);
begin
  FSearch.Text := AText;
  Refresh();
end;

function TKeymapEditor.RowCount(): Int;
begin
  Result := FShown.Count;
end;

function TKeymapEditor.RowAction(ARow: Int): string;
begin
  Result := FShown[ARow];
end;

function TKeymapEditor.RowShortcuts(ARow: Int): string;
begin
  Result := FList.Items[ARow].Detail;
end;

function TKeymapEditor.SelectedAction(): string;
begin
  Result := '';
  if (FList <> nil) and (FList.CurrentRow() >= 0) and (FList.CurrentRow() < FShown.Count) then
    Result := FShown[FList.CurrentRow()];
end;

procedure TKeymapEditor.SelectAction(const AId: string);
var
  Row: Int;
begin
  Row := FShown.IndexOf(AId);
  if Row >= 0 then
    FList.SelectRow(Row);
end;

procedure TKeymapEditor.AddShortcut(const AAction: string; const ABinding: TKeyBinding);
var
  K: TKeymap;
  Other: string;
  B, Kept: TList<TKeyBinding>;
  X: TKeyBinding;
begin
  K := Edited();
  if K = nil then
    Exit;
  { Taken from the actions that had it. }
  for Other in K.Conflicts(ABinding, AAction) do
  begin
    Kept := TList<TKeyBinding>.Create();
    for X in K.BindingsOf(Other) do
      if not X.First.Same(ABinding.First) then
        Kept.Add(X);
    K.Bind(Other, Kept);
  end;
  B := TList<TKeyBinding>.Create();
  for X in K.BindingsOf(AAction) do
    if X.ToText() <> ABinding.ToText() then
      B.Add(X);
  B.Add(ABinding);
  K.Bind(AAction, B);
  Refresh();
end;

procedure TKeymapEditor.RemoveShortcuts(const AAction: string);
var
  K: TKeymap;
begin
  K := Edited();
  if K = nil then
    Exit;
  K.Bind(AAction, TList<TKeyBinding>.Create());
  Refresh();
end;

procedure TKeymapEditor.ResetAction(const AAction: string);
var
  K: TKeymap;
begin
  K := Edited();
  if K = nil then
    Exit;
  K.Unbind(AAction);
  Refresh();
end;

procedure TKeymapEditor.ResetAll();
var
  Bundled: TKeymap;
begin
  Bundled := BundledKeymap(FId);
  if Bundled = nil then
    Exit;
  FEdits[FId] := DeriveKeymap(Bundled);
  Refresh();
end;

function TKeymapEditor.ShowAddShortcut(): TShortcutDialog;
var
  A: string;
begin
  Result := nil;
  A := SelectedAction();
  if (A = '') or (Edited() = nil) or (Window() = nil) then
    Exit;
  Result := TShortcutDialog.Create(Edited(), FActions, A, FMac);
  Result.OnChosen := procedure [Weak Self] (const ABinding: TKeyBinding)
    begin
      if Self <> nil then
        Self.AddShortcut(A, ABinding);
    end;
  Result.ShowIn(Window());
end;

function TKeymapEditor.Changes(): TDictionary<string, string>;
var
  Id: string;
begin
  Result := TDictionary<string, string>.Create();
  for Id in FEdits.Keys() do
    Result[Id] := OverridesText(FEdits[Id]);
end;

end.
