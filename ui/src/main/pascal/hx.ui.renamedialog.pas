{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Refactor > Rename (Shift+F6), as IntelliJ IDEA's dialog: the new name,
  with the old one selected; Refactor renames at once, Preview lists every
  place first (the Find tool window, with Do Refactor).  A name that is
  not an identifier, a keyword or the old name is refused in the dialog. }

unit hx.ui.renamedialog;

interface

uses
  SysUtils,
  bui.core.geometry, bui.toolkit.types, bui.toolkit.widget,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.dialogs;

type
  TRenameDialog = class(TDialog)
  private
    FOldName: string;
    FEdit: TEdit;
    FError: TLabel;
  protected
    function Accept(): Boolean; override;
  public
    { AWhat says what is renamed ('method Area'). }
    constructor Create(const AWhat, AOldName: string);
    function NewName(): string;
    property Edit: TEdit read FEdit;
    { Why the name was refused; hidden until then. }
    property Error: TLabel read FError;
  end;

implementation

uses
  hx.index.rename;

constructor TRenameDialog.Create(const AWhat, AOldName: string);
begin
  inherited Create('Rename');
  FOldName := AOldName;
  TLabel.Create(Content(), 'Rename ' + AWhat + ' and its usages to:');
  FEdit := TEdit.Create(Content(), AOldName);
  FEdit.AccessibleName := 'New name';
  FEdit.Layout.MinSize := SizeF(320, 0);
  FEdit.SelectAll();
  FError := TLabel.Create(Content(), '');
  FError.ColorRole := crError;
  FError.Visible := False;
  AddButton('Cancel', drCancel);
  AddButton('Preview', drYes);
  AddButton('Refactor', drOK, True);
end;

function TRenameDialog.NewName(): string;
begin
  Result := Trim(FEdit.Text);
end;

function TRenameDialog.Accept(): Boolean;
var
  Why: string;
begin
  Why := IdentifierProblem(NewName());
  if (Why = '') and (NewName() = FOldName) then
    Why := 'The new name is the old one';
  FError.Text := Why;
  FError.Visible := Why <> '';
  Result := Why = '';
end;

end.
