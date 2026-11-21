{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ New, as in IntelliJ IDEA's Project view: the menu of what can be created
  in a directory (hx.project.newfile), and the dialog that asks for its
  name, which stays open with the reason while the name is not allowed. }

unit hx.ui.newelement;

interface

uses
  SysUtils, bui.platform, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.theme,
  bui.widgets.basic, bui.widgets.dialogs, bui.widgets.menus,
  hx.core.files, hx.project.model, hx.project.newfile;

type
  TNewElementProc = reference to procedure(AKind: TNewKind; const ADir: string);

  TNewElementDialog = class(TInputDialog)
  private
    FFs: IFileSystem;
    FKind: TNewKind;
    FDir: string;
    FPath: string;
    FError: TLabel;
  protected
    function Accept(): Boolean; override;
  public
    constructor Create(AFs: IFileSystem; AKind: TNewKind; const ADir: string);
    property Kind: TNewKind read FKind;
    property Dir: string read FDir;
    { Where the accepted name goes. }
    property Path: string read FPath;
    { Why the name was refused; hidden until then. }
    property Error: TLabel read FError;
  end;

{ Add an item to AMenu for each kind offered in ADir; choosing one calls
  AOnChoose. }
procedure AddNewItems(AMenu: TMenu; AProject: TProject; const ADir: string; AOnChoose: TNewElementProc);

implementation

constructor TNewElementDialog.Create(AFs: IFileSystem; AKind: TNewKind; const ADir: string);
begin
  inherited Create('New ' + NewKindTitle(AKind), NewKindPrompt(AKind), '');
  FFs := AFs;
  FKind := AKind;
  FDir := ADir;
  FError := TLabel.Create(Content(), '');
  FError.ColorRole := crError;
  FError.Visible := False;
end;

function TNewElementDialog.Accept(): Boolean;
var
  Why: string;
begin
  Result := NewElementPath(FFs, FKind, FDir, Edit.Text, FPath, Why);
  FError.Text := Why;
  FError.Visible := not Result;
end;

function ChooseAction(AOnChoose: TNewElementProc; AKind: TNewKind; const ADir: string): TProc;
begin
  Result := procedure ()
    begin
      AOnChoose(AKind, ADir);
    end;
end;

procedure AddNewItems(AMenu: TMenu; AProject: TProject; const ADir: string; AOnChoose: TNewElementProc);
var
  K: TNewKind;
begin
  for K in NewKindsIn(AProject, ADir) do
    AMenu.Add(NewKindTitle(K), ChooseAction(AOnChoose, K, ADir));
end;

end.
