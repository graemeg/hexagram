{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The window shown with no project open: why (when a project failed to
  load) and an Open Project button that asks for a project.xml, then hands
  it to the composition root and closes. }

unit hx.app.startwindow;

interface

uses
  cui.toolkit.widget;

type
  TOpenProjectProc = reference to procedure(const AProjectFile: string);

  TStartWindow = class(TWindow)
  private
    FOnOpen: TOpenProjectProc;
    FDirectory: string;
    procedure OpenClicked();
  public
    constructor Create(AApp: TApplication; const AProblem, ADirectory: string; AOnOpen: TOpenProjectProc);
  end;

implementation

uses
  cui.core.geometry, cui.toolkit.types, cui.toolkit.theme, cui.toolkit.layouts,
  cui.widgets.basic, cui.widgets.dialogs;

constructor TStartWindow.Create(AApp: TApplication; const AProblem, ADirectory: string;
  AOnOpen: TOpenProjectProc);
var
  Root: TVBox;
  L: TLabel;
  B: TButton;
begin
  inherited Create(AApp, 'Hexagram — the Blaise IDE', 720, 420);
  FOnOpen := AOnOpen;
  FDirectory := ADirectory;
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
    L := TLabel.Create(Root, AProblem);
    L.Layout.HAlign := alStart;
  end;
  B := TButton.Create(Root, 'Open Project…');
  B.StyleClass := 'primary';
  B.Layout.HAlign := alStart;
  B.Clicked.ConnectMethod(Self, @OpenClicked);
  SetRoot(Root);
end;

procedure TStartWindow.OpenClicked();
begin
  ShowFileDialog(Self, fdOpen, 'Open Project', FDirectory, '*.xml',
    procedure [Weak Self] (AOk: Boolean; const APath: string)
    begin
      if (Self = nil) or not AOk then
        Exit;
      Self.FOnOpen(APath);
      { The project's window (or a new start window saying why it failed)
        replaces this one. }
      Self.Close();
    end);
end;

end.
