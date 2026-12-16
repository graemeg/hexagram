{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Talking to the remotes (docs/plan.adoc, "Git"): the Push dialog, as
  IntelliJ IDEA's (Ctrl+Shift+K): where the branch goes, the commits that
  go with it, and Force push; and fetch, pull and push as work for a
  worker thread that never raises, its outcome in a TGitOutcome. }

unit hx.ui.push;

interface

uses
  SysUtils, Generics.Collections, bui.core.geometry,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.toolkit.theme,
  bui.widgets.basic, bui.widgets.views, bui.widgets.dialogs,
  hx.vcs.status, hx.vcs.log, hx.vcs.git;

type
  { What a fetch, pull, push or checkout came to: Error is git's
    complaint, '' when it worked; Text says what was done, for the status
    bar. }
  TGitOutcome = class
  public
    Error: string;
    Text: string;
  end;

  TPushProc = reference to procedure(AForce: Boolean);

  TPushDialog = class(TDialog)
  private
    FTarget: TLabel;
    FModel: TStringListModel;
    FList: TListView;
    FForce: TCheckBox;
    FCount: Int;
    FOnPush: TPushProc;
  protected
    function Accept(): Boolean; override;
  public
    { ABranch pushed to ARemote's branch ARemoteBranch (ANew: one made
      by this push), taking ACommits, newest first. }
    constructor Create(const ABranch, ARemote, ARemoteBranch: string; ANew: Boolean; ACommits: TList<TCommit>);
    function CommitCount(): Int;
    { "main → origin : main", "(new)" after a branch made by the push. }
    function TargetText(): string;
    function CommitText(AIndex: Int): string;
    property Force: TCheckBox read FForce;
    property OnPush: TPushProc read FOnPush write FOnPush;
  end;

{ "2 commits", "1 commit". }
function CommitsText(ACount: Int): string;
{ git fetch, pull and push for RunGit's worker; never raise. }
function FetchChanges(ARepo: TGitRepository): TGitOutcome;
function PullChanges(ARepo: TGitRepository): TGitOutcome;
function PushChanges(ARepo: TGitRepository; const ABranch: TVcsBranch; AForce: Boolean;
  const AWhere: string; ACount: Int): TGitOutcome;

implementation

function CommitsText(ACount: Int): string;
begin
  if ACount = 1 then
    Result := '1 commit'
  else
    Result := IntToStr(ACount) + ' commits';
end;

constructor TPushDialog.Create(const ABranch, ARemote, ARemoteBranch: string; ANew: Boolean;
  ACommits: TList<TCommit>);
var
  C: TCommit;
  Text: string;
  Empty: TLabel;
begin
  inherited Create('Push Commits to ' + ARemote);
  Text := ABranch + ' → ' + ARemote + ' : ' + ARemoteBranch;
  if ANew then
    Text := Text + ' (new)';
  FTarget := TLabel.Create(Content(), Text);
  FTarget.TextStyle := tsBodyStrong;
  FTarget.Layout.HAlign := alStart;
  FModel := TStringListModel.Create();
  for C in ACommits do
    FModel.Add(C.Subject + '  —  ' + C.AuthorName + ', ' + C.ShortHash());
  FCount := ACommits.Count;
  FList := TListView.Create(Content());
  FList.Model := FModel;
  FList.AccessibleName := 'Commits to push';
  FList.Layout.MinSize := SizeF(480, 200);
  if FCount = 0 then
  begin
    Empty := TLabel.Create(Content(), 'No commits to push');
    Empty.ColorRole := crTextSecondary;
    Empty.Layout.HAlign := alStart;
  end;
  FForce := TCheckBox.Create(Content(), 'Force push (only over commits already fetched)');
  FForce.Layout.HAlign := alStart;
  AddButton('Cancel', drCancel);
  AddButton('Push', drOK, True);
end;

function TPushDialog.Accept(): Boolean;
begin
  Result := True;
  if FOnPush <> nil then
    FOnPush(FForce.Checked);
end;

function TPushDialog.CommitCount(): Int;
begin
  Result := FCount;
end;

function TPushDialog.TargetText(): string;
begin
  Result := FTarget.Text;
end;

function TPushDialog.CommitText(AIndex: Int): string;
begin
  Result := FModel.Text(AIndex);
end;

function FetchChanges(ARepo: TGitRepository): TGitOutcome;
begin
  Result := TGitOutcome.Create();
  Result.Error := '';
  Result.Text := 'Fetched from the remotes';
  try
    ARepo.Fetch();
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function PullChanges(ARepo: TGitRepository): TGitOutcome;
begin
  Result := TGitOutcome.Create();
  Result.Error := '';
  Result.Text := 'Project updated';
  try
    ARepo.Pull();
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function PushChanges(ARepo: TGitRepository; const ABranch: TVcsBranch; AForce: Boolean;
  const AWhere: string; ACount: Int): TGitOutcome;
begin
  Result := TGitOutcome.Create();
  Result.Error := '';
  if ACount = 0 then
    Result.Text := 'Pushed to ' + AWhere
  else
    Result.Text := 'Pushed ' + CommitsText(ACount) + ' to ' + AWhere;
  try
    ARepo.Push(ABranch, AForce);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

end.
