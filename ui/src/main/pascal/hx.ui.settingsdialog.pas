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
  System Settings (how another project is opened) and Keymap.  It edits a copy and hands it to OnApply. }

unit hx.ui.settingsdialog;

interface

uses
  SysUtils, Generics.Collections,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.controls, bui.widgets.views, bui.widgets.menus, bui.widgets.dialogs,
  hx.core.settings;

type
  TSettingsApplyProc = reference to procedure(ASettings: TIdeSettings; const AKeymapId: string);

  TSettingsDialog = class(TDialog)
  private
    FSettings: TIdeSettings;
    FPages: TList<TWidget>;
    FTitles: TStringListModel;
    FList: TListView;
    FSystem, FLight, FDark, FContrastLight, FContrastDark: TRadioButton;
    FSame, FNew, FAsk: TRadioButton;
    FReopenLast, FShowRecent: TRadioButton;
    FKeymaps: TComboBox;
    FKeymapIds: TList<string>;
    FOnApply: TSettingsApplyProc;
    procedure Finished_(AResult: TDialogResult);
  public
    constructor Create(ASettings: TIdeSettings; const AKeymapId: string);
    procedure ShowPage(AIndex: Int);
    procedure Apply();
    function PageCount(): Int;
    function PageTitle(AIndex: Int): string;
    function KeymapIndexOf(const AId: string): Int;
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
    property OnApply: TSettingsApplyProc read FOnApply write FOnApply;
  end;

function ShowSettingsDialog(AWindow: TWindow; ASettings: TIdeSettings; const AKeymapId: string;
  AOnApply: TSettingsApplyProc): TSettingsDialog;

implementation

uses
  bui.core.geometry, hx.core.keymap;

function Heading(AParent: TWidget; const AText: string): TLabel;
begin
  Result := TLabel.Create(AParent, AText);
  Result.TextStyle := tsBodyStrong;
  Result.Layout.HAlign := alStart;
end;

constructor TSettingsDialog.Create(ASettings: TIdeSettings; const AKeymapId: string);
var
  Body: THBox;
  Right, Page: TVBox;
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
  FTitles.Add('Keymap');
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

procedure TSettingsDialog.Apply();
var
  Id: string;
begin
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
  AOnApply: TSettingsApplyProc): TSettingsDialog;
begin
  Result := TSettingsDialog.Create(ASettings, AKeymapId);
  Result.OnApply := AOnApply;
  Result.ShowIn(AWindow);
end;

end.
