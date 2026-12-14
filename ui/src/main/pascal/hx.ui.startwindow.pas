{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The window shown with no project open: why (when a project failed to
  load, wrapped to the window's width in the error colour), the projects
  opened recently (activating one opens it), an Open Project button that
  asks for a project.xml, and a Settings button (the PasBuild to run, when
  the one found cannot load the project).  The project goes to the
  composition root, and this window closes. }

unit hx.ui.startwindow;

interface

uses
  Generics.Collections, bui.platform, bui.toolkit.widget, bui.widgets.basic, bui.widgets.views;

type
  TOpenProjectProc = reference to procedure(const AProjectFile: string);

  TStartWindow = class(TWindow)
  private
    FOnOpen: TOpenProjectProc;
    FDirectory: string;
    FRecentFiles: TList<string>;
    FRecentModel: TStringListModel;
    FRecent: TListView;
    FProblem: TLabel;
    FOnSettings: TProc;
    procedure OpenClicked();
    procedure SettingsClicked();
    procedure Open(const AProjectFile: string);
  public
    { ARecent: project files, the most recent first. }
    constructor Create(AApp: TApplication; const AProblem, ADirectory: string;
      ARecent: TList<string>; AOnOpen: TOpenProjectProc);
    { One line per recent project, as listed. }
    function RecentText(): string;
    property Recent: TListView read FRecent;
    { Why the project could not be loaded; nil when nothing failed. }
    property Problem: TLabel read FProblem;
    { Called by the Settings… button (the composition root shows them). }
    property OnSettings: TProc read FOnSettings write FOnSettings;
  end;

implementation

uses
  bui.core.geometry, bui.toolkit.types, bui.toolkit.theme, bui.toolkit.layouts,
  bui.widgets.dialogs, hx.core.paths;

constructor TStartWindow.Create(AApp: TApplication; const AProblem, ADirectory: string;
  ARecent: TList<string>; AOnOpen: TOpenProjectProc);
var
  Root: TVBox;
  L: TLabel;
  B: TButton;
  Buttons: THBox;
  F, Dir: string;
begin
  inherited Create(AApp, 'Hexagram — the Blaise IDE', 720, 460);
  FOnOpen := AOnOpen;
  FDirectory := ADirectory;
  FRecentFiles := TList<string>.Create();
  Root := TVBox.Create(nil);
  Root.Padding := TInsets.Uniform(24);
  Root.Spacing := 12;
  L := TLabel.Create(Root, 'Hexagram');
  L.TextStyle := tsHeading1;
  L.Layout.HAlign := alStart;
  L := TLabel.Create(Root, 'The Blaise IDE.  Open a PasBuild project (project.xml) to start.');
  L.ColorRole := crTextSecondary;
  L.Layout.HAlign := alStart;
  if AProblem <> '' then
  begin
    FProblem := TLabel.Create(Root, AProblem);
    FProblem.WordWrap := True;
    FProblem.ColorRole := crError;
    FProblem.Layout.HAlign := alStart;
  end;
  FRecentModel := TStringListModel.Create();
  for F in ARecent do
  begin
    Dir := ParentDir(F);
    FRecentFiles.Add(F);
    FRecentModel.Add(BaseName(Dir) + ' — ' + Dir);
  end;
  if FRecentFiles.Count > 0 then
  begin
    L := TLabel.Create(Root, 'Recent projects');
    L.TextStyle := tsBodyStrong;
    L.Layout.HAlign := alStart;
  end;
  FRecent := TListView.Create(Root);
  FRecent.Model := FRecentModel;
  FRecent.AccessibleName := 'Recent projects';
  FRecent.Layout.Stretch := 1;
  FRecent.Visible := FRecentFiles.Count > 0;
  FRecent.Activated.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if (Self <> nil) and (AIndex >= 0) and (AIndex < Self.FRecentFiles.Count) then
        Self.Open(Self.FRecentFiles[AIndex]);
    end);
  Buttons := THBox.Create(Root);
  Buttons.Spacing := 8;
  Buttons.Layout.HAlign := alStart;
  B := TButton.Create(Buttons, 'Open Project…');
  B.StyleClass := 'primary';
  B.Clicked.ConnectMethod(Self, @OpenClicked);
  B := TButton.Create(Buttons, 'Settings…');
  B.Clicked.ConnectMethod(Self, @SettingsClicked);
  SetRoot(Root);
end;

function TStartWindow.RecentText(): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to FRecentModel.RowCount() - 1 do
    Result := Result + FRecentModel.Text(I) + #10;
end;

procedure TStartWindow.Open(const AProjectFile: string);
begin
  if FOnOpen <> nil then
    FOnOpen(AProjectFile);
  { The project's window (or a new start window saying why it failed)
    replaces this one. }
  Close();
end;

procedure TStartWindow.SettingsClicked();
begin
  if FOnSettings <> nil then
    FOnSettings();
end;

procedure TStartWindow.OpenClicked();
begin
  ShowFileDialog(Self, fdOpen, 'Open Project', FDirectory, '*.xml',
    procedure [Weak Self] (AOk: Boolean; const APath: string)
    begin
      if (Self <> nil) and AOk then
        Self.Open(APath);
    end);
end;

end.
