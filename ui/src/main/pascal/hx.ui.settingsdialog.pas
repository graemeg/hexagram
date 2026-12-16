{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The IDE's Settings dialog (the toolbar's cog > Settings…), as IntelliJ
  IDEA's: pages listed on the left, the chosen page on the right, Cancel,
  Apply and OK.  Pages so far: Appearance (the system's theme, or light, dark or high contrast),
  System Settings (how another project is opened), Keymap (the keymap,
  and with the window's actions its editor, hx.ui.keymapeditor), Editor
  (the inlay hints), Build Tools (the PasBuild to run) and Version
  Control (whether commit messages are remembered).  It edits
  a copy and hands it to OnApply, and the keymaps' changes to
  OnKeymapChanges. }

unit hx.ui.settingsdialog;

interface

uses
  SysUtils, Generics.Collections,
  bui.core.geometry, bui.core.colour, bui.graphics.canvas,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.controls, bui.widgets.views, bui.widgets.menus, bui.widgets.dialogs,
  bui.widgets.edit,
  hx.core.settings, hx.ui.actions, hx.ui.keymapeditor;

type
  TSettingsApplyProc = reference to procedure(ASettings: TIdeSettings; const AKeymapId: string);
  { For every keymap edited, its id and its changes as keymap text. }
  TKeymapChangesProc = reference to procedure(AChanges: TDictionary<string, string>);

  { A small sample of a colour: the accent chosen, or the theme's. }
  TColourSwatch = class(TWidget)
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure Paint(ACanvas: ICanvas); override;
  public
    { '#rrggbb', or '' for the theme's accent. }
    Colour: string;
  end;

  TSettingsDialog = class(TDialog)
  private
    FSettings: TIdeSettings;
    FPages: TList<TWidget>;
    FTitles: TStringListModel;
    FList: TListView;
    FSystem, FLight, FDark, FContrastLight, FContrastDark: TRadioButton;
    FSame, FNew, FAsk: TRadioButton;
    FReopenLast, FShowRecent: TRadioButton;
    FAccent: string;
    FSwatch: TColourSwatch;
    FAccentText: TLabel;
    procedure SetAccent(const AColour: string);
    FKeymaps: TComboBox;
    FKeymapIds: TList<string>;
    FOnApply: TSettingsApplyProc;
    FEditor: TKeymapEditor;
    FOnKeymapChanges: TKeymapChangesProc;
    FParameterHints: TCheckBox;
    FPasBuild: TEdit;
    FCommitHistory: TCheckBox;
    procedure Finished_(AResult: TDialogResult);
  public
    { With AActions, the Keymap page edits the keymaps' shortcuts, starting
      from the changes ASaved gives. }
    constructor Create(ASettings: TIdeSettings; const AKeymapId: string; AActions: TActionRegistry = nil;
      ASaved: TKeymapOverridesFunc = nil; AMac: Boolean = False);
    procedure ShowPage(AIndex: Int);
    procedure Apply();
    function PageCount(): Int;
    function PageTitle(AIndex: Int): string;
    function KeymapIndexOf(const AId: string): Int;
    { Pick the accent colour (the Choose… button). }
    function ChooseAccent(): TColourDialog;
    { The theme's own accent again (the Restore Default button). }
    procedure UseDefaultAccent();
    { Pick the PasBuild executable (the Browse… button). }
    function BrowsePasBuild(): TFileDialog;
    { '#rrggbb', or '' for the theme's. }
    property AccentColour: string read FAccent;
    property SystemTheme: TRadioButton read FSystem;
    property LightTheme: TRadioButton read FLight;
    property DarkTheme: TRadioButton read FDark;
    property HighContrastLightTheme: TRadioButton read FContrastLight;
    property HighContrastDarkTheme: TRadioButton read FContrastDark;
    property SameWindow: TRadioButton read FSame;
    property NewWindow: TRadioButton read FNew;
    property AskEachTime: TRadioButton read FAsk;
    property ReopenLastProject: TRadioButton read FReopenLast;
    property ShowRecentProjects: TRadioButton read FShowRecent;
    property KeymapList: TComboBox read FKeymaps;
    property ParameterHints: TCheckBox read FParameterHints;
    { The PasBuild to run; empty to look for one. }
    property PasBuild: TEdit read FPasBuild;
    property CommitMessageHistory: TCheckBox read FCommitHistory;
    { nil without the window's actions. }
    property KeymapEditor: TKeymapEditor read FEditor;
    property OnApply: TSettingsApplyProc read FOnApply write FOnApply;
    property OnKeymapChanges: TKeymapChangesProc read FOnKeymapChanges write FOnKeymapChanges;
  end;

function ShowSettingsDialog(AWindow: TWindow; ASettings: TIdeSettings; const AKeymapId: string;
  AOnApply: TSettingsApplyProc; AActions: TActionRegistry = nil; ASaved: TKeymapOverridesFunc = nil;
  AMac: Boolean = False): TSettingsDialog;

implementation

uses
  bui.toolkit.theme, bui.graphics.paint, hx.core.keymap;

function TColourSwatch.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
begin
  Result := SizeF(36, 20);
end;

procedure TColourSwatch.Paint(ACanvas: ICanvas);
var
  C: TColor;
begin
  if (Colour = '') or not TColor.TryFromHex(Colour, C) then
    C := Theme().Color(crAccent);
  ACanvas.FillRoundRect(LocalRect(), TCornerRadii.Uniform(4), PaintSolid(C));
end;

function Heading(AParent: TWidget; const AText: string): TLabel;
begin
  Result := TLabel.Create(AParent, AText);
  Result.TextStyle := tsBodyStrong;
  Result.Layout.HAlign := alStart;
end;

constructor TSettingsDialog.Create(ASettings: TIdeSettings; const AKeymapId: string; AActions: TActionRegistry = nil;
  ASaved: TKeymapOverridesFunc = nil; AMac: Boolean = False);
var
  Body: THBox;
  Right, Page: TVBox;
  Row: THBox;
  B: TButton;
  L: TLabel;
  Ids: TList<string>;
  I: Int;
begin
  inherited Create('Settings');
  { A copy, so Cancel leaves the settings as they were. }
  FSettings := TIdeSettings.Create();
  FSettings.Assign(ASettings);
  FPages := TList<TWidget>.Create();
  FKeymapIds := TList<string>.Create();

  Body := THBox.Create(Content());
  Body.Spacing := 16;
  FTitles := TStringListModel.Create();
  FList := TListView.Create(Body);
  FList.Model := FTitles;
  FList.AccessibleName := 'Settings pages';
  FList.Layout.MinSize := SizeF(200, 280);
  FList.Selection.Changed.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FList.CurrentRow() >= 0) then
        Self.ShowPage(Self.FList.CurrentRow());
    end);
  Right := TVBox.Create(Body);
  Right.Layout.MinSize := SizeF(440, 280);

  { Appearance }
  Page := TVBox.Create(Right);
  Page.Spacing := 8;
  Heading(Page, 'Theme');
  FSystem := TRadioButton.Create(Page, 'Same as the system (dark mode and increased contrast)', 'theme');
  FLight := TRadioButton.Create(Page, 'Light', 'theme');
  FDark := TRadioButton.Create(Page, 'Dark', 'theme');
  FContrastLight := TRadioButton.Create(Page, 'High contrast light', 'theme');
  FContrastDark := TRadioButton.Create(Page, 'High contrast dark', 'theme');
  case FSettings.Appearance of
    apLight: FLight.Checked := True;
    apDark: FDark.Checked := True;
    apHighContrastLight: FContrastLight.Checked := True;
    apHighContrastDark: FContrastDark.Checked := True;
  else
    FSystem.Checked := True;
  end;
  Heading(Page, 'Accent colour');
  Row := THBox.Create(Page);
  Row.Spacing := 8;
  FSwatch := TColourSwatch.Create(Row);
  FSwatch.Layout.VAlign := alCentre;
  FAccentText := TLabel.Create(Row, '');
  FAccentText.Layout.VAlign := alCentre;
  B := TButton.Create(Row, 'Choose…');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ChooseAccent(); end);
  B := TButton.Create(Row, 'Restore Default');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.UseDefaultAccent(); end);
  SetAccent(FSettings.AccentColour);
  FTitles.Add('Appearance');
  FPages.Add(Page);

  { System Settings }
  Page := TVBox.Create(Right);
  Page.Spacing := 8;
  Heading(Page, 'Project');
  L := TLabel.Create(Page, 'Open another project:');
  L.Layout.HAlign := alStart;
  FSame := TRadioButton.Create(Page, 'In this window', 'openProject');
  FNew := TRadioButton.Create(Page, 'In a new window', 'openProject');
  FAsk := TRadioButton.Create(Page, 'Ask each time', 'openProject');
  case FSettings.OpenProject of
    opSameWindow: FSame.Checked := True;
    opNewWindow: FNew.Checked := True;
    opAsk: FAsk.Checked := True;
  end;
  L := TLabel.Create(Page, 'When Hexagram starts without a project named:');
  L.Layout.HAlign := alStart;
  FReopenLast := TRadioButton.Create(Page, 'Reopen the last project', 'startup');
  FShowRecent := TRadioButton.Create(Page, 'Show the recent projects', 'startup');
  if FSettings.Startup = suShowProjects then
    FShowRecent.Checked := True
  else
    FReopenLast.Checked := True;
  FTitles.Add('System Settings');
  FPages.Add(Page);

  { Keymap }
  Page := TVBox.Create(Right);
  Page.Spacing := 8;
  Heading(Page, 'Keymap');
  FKeymaps := TComboBox.Create(Page);
  FKeymaps.AccessibleName := 'Keymap';
  Ids := BundledKeymapIds();
  for I := 0 to Ids.Count - 1 do
  begin
    FKeymapIds.Add(Ids[I]);
    FKeymaps.AddItem(BundledKeymap(Ids[I]).Name);
    if Ids[I] = AKeymapId then
      FKeymaps.ItemIndex := I;
  end;
  if AActions <> nil then
  begin
    Page.Layout.Stretch := 1;
    FEditor := TKeymapEditor.Create(Page, AActions, ASaved, AKeymapId, AMac);
    FKeymaps.SelectionChanged.Connect(procedure [Weak Self] (AIndex: Int)
      begin
        if (Self <> nil) and (AIndex >= 0) and (AIndex < Self.FKeymapIds.Count) then
          Self.FEditor.ShowKeymap(Self.FKeymapIds[AIndex]);
      end);
  end;
  FTitles.Add('Keymap');
  FPages.Add(Page);

  { Editor }
  Page := TVBox.Create(Right);
  Page.Spacing := 8;
  Heading(Page, 'Inlay Hints');
  FParameterHints := TCheckBox.Create(Page, 'Show parameter name hints');
  FParameterHints.Layout.HAlign := alStart;
  FParameterHints.Checked := FSettings.ParameterHints;
  L := TLabel.Create(Page, 'A parameter''s name before a literal argument: Clamp(N, ALow: 0, AHigh: 10)');
  L.TextStyle := tsCaption;
  L.Layout.HAlign := alStart;
  FTitles.Add('Editor');
  FPages.Add(Page);

  { Build Tools }
  Page := TVBox.Create(Right);
  Page.Spacing := 8;
  Heading(Page, 'PasBuild');
  Row := THBox.Create(Page);
  Row.Spacing := 8;
  FPasBuild := TEdit.Create(Row, FSettings.PasBuild);
  FPasBuild.AccessibleName := 'PasBuild executable';
  FPasBuild.Placeholder := 'Look for pasbuild';
  FPasBuild.Layout.Stretch := 1;
  B := TButton.Create(Row, 'Browse…');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.BrowsePasBuild(); end);
  L := TLabel.Create(Page, 'Empty: $HEXAGRAM_PASBUILD, else pasbuild on the PATH, else the one beside ' +
    'Hexagram.  A program started from the desktop may not have the PATH your shell sets up.');
  L.TextStyle := tsCaption;
  { The dialog is as wide as its content asks: the page's width, not the
    caption's one line. }
  L.WrapWidth := 440;
  L.WordWrap := True;
  L.Layout.HAlign := alStart;
  FTitles.Add('Build Tools');
  FPages.Add(Page);

  { Version Control }
  Page := TVBox.Create(Right);
  Page.Spacing := 8;
  Heading(Page, 'Commit');
  FCommitHistory := TCheckBox.Create(Page, 'Remember commit messages');
  FCommitHistory.Layout.HAlign := alStart;
  FCommitHistory.Checked := FSettings.CommitMessageHistory;
  L := TLabel.Create(Page, 'Each project keeps its last 20 messages for Commit Message History in the ' +
    'Commit tool window.  Off: none are kept, and those kept are forgotten.');
  L.TextStyle := tsCaption;
  L.WrapWidth := 440;
  L.WordWrap := True;
  L.Layout.HAlign := alStart;
  FTitles.Add('Version Control');
  FPages.Add(Page);

  AddButton('Cancel', drCancel);
  AddButton('Apply', drApply);
  AddButton('OK', drOK, True);
  OnResult := procedure [Weak Self] (AResult: TDialogResult)
    begin
      if Self <> nil then
        Self.Finished_(AResult);
    end;
  ShowPage(0);
end;

procedure TSettingsDialog.ShowPage(AIndex: Int);
var
  I: Int;
begin
  for I := 0 to FPages.Count - 1 do
    FPages[I].Visible := I = AIndex;
  if FList.CurrentRow() <> AIndex then
    FList.SelectRow(AIndex);
end;

procedure TSettingsDialog.SetAccent(const AColour: string);
begin
  FAccent := AColour;
  FSwatch.Colour := AColour;
  if AColour = '' then
    FAccentText.Text := 'The theme''s'
  else
    FAccentText.Text := AColour;
  FSwatch.Invalidate();
end;

function TSettingsDialog.ChooseAccent(): TColourDialog;
var
  Initial: TColor;
begin
  if (FAccent = '') or not TColor.TryFromHex(FAccent, Initial) then
    Initial := Theme().Color(crAccent);
  Result := ShowColourDialog(Window(), Initial,
    procedure [Weak Self] (AOk: Boolean; const AColour: TColor)
    begin
      { '#rrggbb': the accent is opaque. }
      if (Self <> nil) and AOk then
        Self.SetAccent(Copy(AColour.ToHex(), 0, 7));
    end);
end;

procedure TSettingsDialog.UseDefaultAccent();
begin
  SetAccent('');
end;

function TSettingsDialog.BrowsePasBuild(): TFileDialog;
var
  Dir: string;
begin
  Dir := ExtractFilePath(Trim(FPasBuild.Text));
  Result := ShowFileDialog(Window(), fdOpen, 'PasBuild', Dir, '*',
    procedure [Weak Self] (AOk: Boolean; const APath: string)
    begin
      if (Self <> nil) and AOk then
        Self.FPasBuild.Text := APath;
    end);
end;

procedure TSettingsDialog.Apply();
var
  Id: string;
begin
  FSettings.PasBuild := Trim(FPasBuild.Text);
  FSettings.AccentColour := FAccent;
  FSettings.ParameterHints := FParameterHints.Checked;
  FSettings.CommitMessageHistory := FCommitHistory.Checked;
  if FNew.Checked then
    FSettings.OpenProject := opNewWindow
  else if FAsk.Checked then
    FSettings.OpenProject := opAsk
  else
    FSettings.OpenProject := opSameWindow;
  if FShowRecent.Checked then
    FSettings.Startup := suShowProjects
  else
    FSettings.Startup := suReopenLast;
  if FLight.Checked then
    FSettings.Appearance := apLight
  else if FDark.Checked then
    FSettings.Appearance := apDark
  else if FContrastLight.Checked then
    FSettings.Appearance := apHighContrastLight
  else if FContrastDark.Checked then
    FSettings.Appearance := apHighContrastDark
  else
    FSettings.Appearance := apSystem;
  Id := '';
  if (FKeymaps.ItemIndex >= 0) and (FKeymaps.ItemIndex < FKeymapIds.Count) then
    Id := FKeymapIds[FKeymaps.ItemIndex];
  if (FEditor <> nil) and (FOnKeymapChanges <> nil) then
    FOnKeymapChanges(FEditor.Changes());
  if FOnApply <> nil then
    FOnApply(FSettings, Id);
end;

procedure TSettingsDialog.Finished_(AResult: TDialogResult);
begin
  if (AResult = drOK) or (AResult = drApply) then
    Apply();
end;

function TSettingsDialog.PageCount(): Int;
begin
  Result := FPages.Count;
end;

function TSettingsDialog.PageTitle(AIndex: Int): string;
begin
  Result := FTitles.Text(AIndex);
end;

function TSettingsDialog.KeymapIndexOf(const AId: string): Int;
begin
  Result := FKeymapIds.IndexOf(AId);
end;

function ShowSettingsDialog(AWindow: TWindow; ASettings: TIdeSettings; const AKeymapId: string;
  AOnApply: TSettingsApplyProc; AActions: TActionRegistry = nil; ASaved: TKeymapOverridesFunc = nil;
  AMac: Boolean = False): TSettingsDialog;
begin
  Result := TSettingsDialog.Create(ASettings, AKeymapId, AActions, ASaved, AMac);
  Result.OnApply := AOnApply;
  Result.ShowIn(AWindow);
end;

end.
