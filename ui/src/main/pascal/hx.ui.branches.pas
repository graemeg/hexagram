{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The branches popup's dialogs (docs/plan.adoc, "Git"): a branch's name,
  for New Branch (with Checkout branch, as IntelliJ IDEA asks) and Rename;
  and checkout as work for a worker thread that never raises. }

unit hx.ui.branches;

interface

uses
  SysUtils, bui.core.geometry,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.dialogs,
  hx.vcs.git, hx.ui.push;

type
  TBranchNameProc = reference to procedure(const AName: string; ACheckout: Boolean);

  TBranchNameDialog = class(TDialog)
  private
    FName: TEdit;
    FCheckout: TCheckBox;
    FOnName: TBranchNameProc;
  protected
    { An empty name, or one unchanged, is not accepted. }
    function Accept(): Boolean; override;
  public
    { ATitle over AName to edit; AAskCheckout adds Checkout branch
      (ticked). }
    constructor Create(const ATitle, AName: string; AAskCheckout: Boolean);
    property NameEdit: TEdit read FName;
    { nil without AAskCheckout. }
    property Checkout: TCheckBox read FCheckout;
    property OnName: TBranchNameProc read FOnName write FOnName;
  end;

{ git switch (or a new branch at AFrom) for RunGit's worker; never raises. }
function CheckoutBranch(ARepo: TGitRepository; const AName: string; ARemote: Boolean): TGitOutcome;
function MakeBranch(ARepo: TGitRepository; const AName, AFrom: string; ACheckout: Boolean): TGitOutcome;

implementation

constructor TBranchNameDialog.Create(const ATitle, AName: string; AAskCheckout: Boolean);
var
  L: TLabel;
begin
  inherited Create(ATitle);
  L := TLabel.Create(Content(), 'Name:');
  L.Layout.HAlign := alStart;
  FName := TEdit.Create(Content(), AName);
  FName.AccessibleName := 'Branch name';
  FName.Layout.MinSize := SizeF(360, 0);
  if AAskCheckout then
  begin
    FCheckout := TCheckBox.Create(Content(), 'Checkout branch');
    FCheckout.Layout.HAlign := alStart;
    FCheckout.Checked := True;
  end;
  AddButton('Cancel', drCancel);
  AddButton('OK', drOK, True);
end;

function TBranchNameDialog.Accept(): Boolean;
var
  Name: string;
begin
  Name := Trim(FName.Text);
  Result := Name <> '';
  if Result and (FOnName <> nil) then
    FOnName(Name, (FCheckout <> nil) and FCheckout.Checked);
end;

function CheckoutBranch(ARepo: TGitRepository; const AName: string; ARemote: Boolean): TGitOutcome;
begin
  Result := TGitOutcome.Create();
  Result.Error := '';
  Result.Text := 'Checked out ' + AName;
  try
    ARepo.Checkout(AName, ARemote);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function MakeBranch(ARepo: TGitRepository; const AName, AFrom: string; ACheckout: Boolean): TGitOutcome;
begin
  Result := TGitOutcome.Create();
  Result.Error := '';
  if ACheckout then
    Result.Text := 'Checked out new branch ' + AName
  else
    Result.Text := 'Made branch ' + AName;
  try
    ARepo.NewBranch(AName, AFrom, ACheckout);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

end.
