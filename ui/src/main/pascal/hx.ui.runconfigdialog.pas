{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Run/Debug Configurations dialog (Run > Edit Configurations…), as
  IntelliJ IDEA's: the configurations on the left under PasBuild, with
  Add, Remove and Copy; the selected one's name, module, arguments,
  working directory and PasBuild profiles (one checkbox per profile of
  project.xml) on the right; Run, Debug, Cancel, Apply and OK.

  It edits copies; OK, Apply, Run and Debug hand them to OnSave (which
  writes .ide/run.json), and Run and Debug then start the selected one. }

unit hx.ui.runconfigdialog;

interface

uses
  SysUtils, Generics.Collections,
  bui.core.signals,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.views, bui.widgets.menus, bui.widgets.dialogs,
  hx.core.process, hx.project.model, hx.project.runconfig;

type
  TRunConfigsProc = reference to procedure(AConfigs: TRunConfigs);
  TLaunchProc = reference to procedure(const AName: string; ADebug: Boolean);

  TRunConfigDialog = class(TDialog)
  private
    FProject: TProject;
    FConfigs: TRunConfigs;
    FCurrent: Int;
    FLoading: Boolean;
    FList: TListView;
    FModel: TStringListModel;
    FBanner: TLabel;
    FName, FArgs, FDir: TEdit;
    FModule: TComboBox;
    FProfiles: TList<TCheckBox>;
    FOnSave: TRunConfigsProc;
    FOnLaunch: TLaunchProc;
    procedure Show_(AIndex: Int);
    procedure Commit();
    procedure RefreshList();
    procedure Finished_(AResult: TDialogResult);
  public
    constructor Create(AProject: TProject; AConfigs: TRunConfigs; const ASelected: string);
    procedure AddConfig();
    procedure CopyConfig();
    procedure RemoveConfig();
    { Save without closing. }
    procedure Apply();
    function ConfigCount(): Int;
    function ProfileCount(): Int;
    function Profile(AIndex: Int): TCheckBox;
    function Banner(): string;
    property NameEdit: TEdit read FName;
    property ArgsEdit: TEdit read FArgs;
    property DirEdit: TEdit read FDir;
    property OnSave: TRunConfigsProc read FOnSave write FOnSave;
    property OnLaunch: TLaunchProc read FOnLaunch write FOnLaunch;
  end;

{ Show the dialog over AWindow with ASelected chosen. }
function ShowRunConfigDialog(AWindow: TWindow; AProject: TProject; AConfigs: TRunConfigs; const ASelected: string;
  AOnSave: TRunConfigsProc; AOnLaunch: TLaunchProc): TRunConfigDialog;
{ Arguments as typed: words separated by spaces, "double quotes" around
  words with spaces. }
function ParseArgList(const AText: string): TArgs;
function FormatArgList(const AArgs: TArgs): string;

implementation

uses
  bui.core.geometry, bui.toolkit.theme, bui.widgets.containers, hx.ui.icons;

{ An icon-only tool button; AText is its accessible name and tooltip. }
function IconButton(AParent: TWidget; const AText, AIcon: string): TToolButton;
begin
  Result := TToolButton.Create(AParent, AText);
  Result.Icon := Icon(AIcon);
  Result.IconOnly := True;
end;

function ParseArgList(const AText: string): TArgs;
var
  I: Int;
  Word: string;
  Quoted, Have: Boolean;
  L: TList<string>;
begin
  L := TList<string>.Create();
  Word := '';
  Quoted := False;
  Have := False;
  for I := 0 to Length(AText) - 1 do
  begin
    if AText[I] = Ord('"') then
    begin
      Quoted := not Quoted;
      Have := True;
    end
    else if (AText[I] = 32) and not Quoted then
    begin
      if Have then
        L.Add(Word);
      Word := '';
      Have := False;
    end
    else
    begin
      Word := Word + Chr(AText[I]);
      Have := True;
    end;
  end;
  if Have then
    L.Add(Word);
  SetLength(Result, L.Count);
  for I := 0 to L.Count - 1 do
    Result[I] := L[I];
end;

function FormatArgList(const AArgs: TArgs): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to Length(AArgs) - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    if (Pos(' ', AArgs[I]) >= 0) or (AArgs[I] = '') then
      Result := Result + '"' + AArgs[I] + '"'
    else
      Result := Result + AArgs[I];
  end;
end;

function CloneConfig(C: TRunConfig): TRunConfig;
var
  I: Int;
begin
  Result := TRunConfig.Create();
  Result.Name := C.Name;
  Result.Module := C.Module;
  Result.Executable := C.Executable;
  Result.WorkingDirectory := C.WorkingDirectory;
  Result.Derived := C.Derived;
  SetLength(Result.Args, Length(C.Args));
  for I := 0 to Length(C.Args) - 1 do
    Result.Args[I] := C.Args[I];
  SetLength(Result.Profiles, Length(C.Profiles));
  for I := 0 to Length(C.Profiles) - 1 do
    Result.Profiles[I] := C.Profiles[I];
end;

function Label_(AParent: TWidget; const AText: string): TLabel;
begin
  Result := TLabel.Create(AParent, AText);
  Result.Layout.HAlign := alStart;
end;

constructor TRunConfigDialog.Create(AProject: TProject; AConfigs: TRunConfigs; const ASelected: string);
var
  Body, Bar: THBox;
  Left, Right: TVBox;
  G: TGrid;
  B: TButton;
  Tool: TToolButton;
  L: TLabel;
  CB: TCheckBox;
  I, Sel: Int;
begin
  inherited Create('Run/Debug Configurations');
  FProject := AProject;
  FConfigs := TRunConfigs.Create();
  for I := 0 to AConfigs.Count - 1 do
    FConfigs.Add(CloneConfig(AConfigs[I]));
  FCurrent := -1;
  FProfiles := TList<TCheckBox>.Create();

  Body := THBox.Create(Content());
  Body.Spacing := 16;
  Left := TVBox.Create(Body);
  Left.Spacing := 6;
  Left.Layout.MinSize := SizeF(220, 320);
  Bar := THBox.Create(Left);
  Bar.Spacing := 4;
  Tool := IconButton(Bar, 'Add Configuration', 'add');
  Tool.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.AddConfig(); end);
  Tool := IconButton(Bar, 'Remove Configuration', 'remove');
  Tool.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.RemoveConfig(); end);
  Tool := IconButton(Bar, 'Copy Configuration', 'copy');
  Tool.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.CopyConfig(); end);
  L := Label_(Left, 'PasBuild');
  L.TextStyle := tsBodyStrong;
  FModel := TStringListModel.Create();
  FList := TListView.Create(Left);
  FList.Model := FModel;
  FList.AccessibleName := 'Configurations';
  FList.Layout.Stretch := 1;
  FList.Selection.Changed.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and not Self.FLoading and (Self.FList.CurrentRow() >= 0) and
        (Self.FList.CurrentRow() <> Self.FCurrent) then
      begin
        Self.Commit();
        Self.Show_(Self.FList.CurrentRow());
      end;
    end);

  Right := TVBox.Create(Body);
  Right.Spacing := 10;
  Right.Layout.MinSize := SizeF(460, 320);
  FBanner := Label_(Right, '');
  FBanner.ColorRole := crTextSecondary;
  G := TGrid.Create(Right);
  G.ColumnSpacing := 12;
  G.RowSpacing := 8;
  G.AddColumn(tkAuto);
  G.AddColumn(tkStar, 1);
  for I := 0 to 3 do
    G.AddRow(tkAuto);
  G.Place(Label_(G, 'Name'), 0, 0);
  FName := TEdit.Create(G);
  FName.AccessibleName := 'Name';
  G.Place(FName, 0, 1);
  G.Place(Label_(G, 'Module'), 1, 0);
  FModule := TComboBox.Create(G);
  FModule.AccessibleName := 'Module';
  for I := 0 to AProject.Modules.Count - 1 do
    if AProject.Modules[I].Executable <> '' then
      FModule.AddItem(AProject.Modules[I].Name);
  G.Place(FModule, 1, 1);
  G.Place(Label_(G, 'Arguments'), 2, 0);
  FArgs := TEdit.Create(G);
  FArgs.AccessibleName := 'Arguments';
  G.Place(FArgs, 2, 1);
  G.Place(Label_(G, 'Working directory'), 3, 0);
  FDir := TEdit.Create(G);
  FDir.AccessibleName := 'Working directory';
  G.Place(FDir, 3, 1);
  L := Label_(Right, 'Profiles');
  L.TextStyle := tsBodyStrong;
  if AProject.AvailableProfiles.Count = 0 then
    Label_(Right, 'project.xml defines no profiles.').ColorRole := crTextSecondary;
  for I := 0 to AProject.AvailableProfiles.Count - 1 do
  begin
    CB := TCheckBox.Create(Right, AProject.AvailableProfiles[I]);
    FProfiles.Add(CB);
  end;
  if AProject.AvailableProfiles.IndexOf('debug') >= 0 then
    Label_(Right, 'Debug also builds with the debug profile.').ColorRole := crTextSecondary;

  AddButton('Run', drYes);
  AddButton('Debug', drNo);
  AddButton('Cancel', drCancel);
  B := AddButton('Apply', drApply);
  AddButton('OK', drOK, True);
  OnResult := procedure [Weak Self] (AResult: TDialogResult)
    begin
      if Self <> nil then
        Self.Finished_(AResult);
    end;

  RefreshList();
  Sel := 0;
  for I := 0 to FConfigs.Count - 1 do
    if FConfigs[I].Name = ASelected then
      Sel := I;
  if FConfigs.Count > 0 then
    Show_(Sel);
end;

procedure TRunConfigDialog.RefreshList();
var
  I: Int;
begin
  FLoading := True;
  try
    FModel.Clear();
    for I := 0 to FConfigs.Count - 1 do
      FModel.Add(FConfigs[I].Name);
    if (FCurrent >= 0) and (FCurrent < FConfigs.Count) then
      FList.SelectRow(FCurrent);
  finally
    FLoading := False;
  end;
end;

procedure TRunConfigDialog.Show_(AIndex: Int);
var
  C: TRunConfig;
  I, K: Int;
  On_: Boolean;
begin
  FCurrent := AIndex;
  FLoading := True;
  try
    FList.SelectRow(AIndex);
  finally
    FLoading := False;
  end;
  C := FConfigs[AIndex];
  if C.Derived then
    FBanner.Text := 'Detected from the project.  Changes are saved in .ide/run.json, which overrides it.'
  else
    FBanner.Text := 'Saved in .ide/run.json.';
  FName.Text := C.Name;
  for I := 0 to FModule.ItemCount() - 1 do
    if FModule.ItemText(I) = C.Module then
      FModule.ItemIndex := I;
  FArgs.Text := FormatArgList(C.Args);
  FDir.Text := C.WorkingDirectory;
  for I := 0 to FProfiles.Count - 1 do
  begin
    On_ := False;
    for K := 0 to Length(C.Profiles) - 1 do
      if C.Profiles[K] = FProfiles[I].Text then
        On_ := True;
    FProfiles[I].Checked := On_;
  end;
end;

{ The fields back into the selected configuration. }
procedure TRunConfigDialog.Commit();
var
  C: TRunConfig;
  I, N: Int;
  M: TModule;
begin
  if (FCurrent < 0) or (FCurrent >= FConfigs.Count) then
    Exit;
  C := FConfigs[FCurrent];
  if Trim(FName.Text) <> '' then
    C.Name := Trim(FName.Text);
  if FModule.ItemIndex >= 0 then
  begin
    C.Module := FModule.SelectedText();
    M := FProject.FindModule(C.Module);
    if M <> nil then
      C.Executable := M.Executable;
  end;
  C.Args := ParseArgList(FArgs.Text);
  if Trim(FDir.Text) <> '' then
    C.WorkingDirectory := Trim(FDir.Text);
  N := 0;
  SetLength(C.Profiles, 0);
  for I := 0 to FProfiles.Count - 1 do
    if FProfiles[I].Checked then
    begin
      SetLength(C.Profiles, N + 1);
      C.Profiles[N] := FProfiles[I].Text;
      N := N + 1;
    end;
  FLoading := True;
  try
    FModel.SetText(FCurrent, C.Name);
  finally
    FLoading := False;
  end;
end;

procedure TRunConfigDialog.AddConfig();
var
  C: TRunConfig;
  M: TModule;
  I: Int;
begin
  Commit();
  M := nil;
  for I := 0 to FProject.Modules.Count - 1 do
    if (M = nil) and (FProject.Modules[I].Executable <> '') then
      M := FProject.Modules[I];
  if M = nil then
    Exit;
  C := TRunConfig.Create();
  C.Name := 'Unnamed';
  C.Module := M.Name;
  C.Executable := M.Executable;
  C.WorkingDirectory := M.ProjectDir;
  SetLength(C.Args, 0);
  SetLength(C.Profiles, 0);
  FConfigs.Add(C);
  FCurrent := FConfigs.Count - 1;
  RefreshList();
  Show_(FCurrent);
end;

procedure TRunConfigDialog.CopyConfig();
var
  C: TRunConfig;
begin
  if (FCurrent < 0) or (FCurrent >= FConfigs.Count) then
    Exit;
  Commit();
  C := CloneConfig(FConfigs[FCurrent]);
  C.Name := C.Name + ' (copy)';
  C.Derived := False;
  FConfigs.Add(C);
  FCurrent := FConfigs.Count - 1;
  RefreshList();
  Show_(FCurrent);
end;

procedure TRunConfigDialog.RemoveConfig();
begin
  if (FCurrent < 0) or (FCurrent >= FConfigs.Count) then
    Exit;
  FConfigs.Delete(FCurrent);
  if FCurrent >= FConfigs.Count then
    FCurrent := FConfigs.Count - 1;
  RefreshList();
  if FCurrent >= 0 then
    Show_(FCurrent);
end;

procedure TRunConfigDialog.Apply();
begin
  Commit();
  if FOnSave <> nil then
    FOnSave(FConfigs);
end;

procedure TRunConfigDialog.Finished_(AResult: TDialogResult);
var
  Name: string;
begin
  if AResult = drApply then
  begin
    Apply();
    Exit;
  end;
  if AResult = drCancel then
    Exit;
  Apply();
  Name := '';
  if (FCurrent >= 0) and (FCurrent < FConfigs.Count) then
    Name := FConfigs[FCurrent].Name;
  if (Name <> '') and (FOnLaunch <> nil) then
    if AResult = drYes then
      FOnLaunch(Name, False)
    else if AResult = drNo then
      FOnLaunch(Name, True);
end;

function TRunConfigDialog.ConfigCount(): Int;
begin
  Result := FConfigs.Count;
end;

function TRunConfigDialog.ProfileCount(): Int;
begin
  Result := FProfiles.Count;
end;

function TRunConfigDialog.Profile(AIndex: Int): TCheckBox;
begin
  Result := FProfiles[AIndex];
end;

function TRunConfigDialog.Banner(): string;
begin
  Result := FBanner.Text;
end;

function ShowRunConfigDialog(AWindow: TWindow; AProject: TProject; AConfigs: TRunConfigs; const ASelected: string;
  AOnSave: TRunConfigsProc; AOnLaunch: TLaunchProc): TRunConfigDialog;
begin
  Result := TRunConfigDialog.Create(AProject, AConfigs, ASelected);
  Result.OnSave := AOnSave;
  Result.OnLaunch := AOnLaunch;
  Result.ShowIn(AWindow);
end;

end.
