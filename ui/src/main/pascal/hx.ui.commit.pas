{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Commit tool window (docs/plan.adoc, "Git"), as IntelliJ IDEA lays it
  out without a staging area: the changed files, each with a box saying
  whether it goes into the commit (changed files ticked, unversioned ones
  not), a message under a divider that drags its height (kept when the
  window is resized), Amend, and Commit.  Space or the box ticks a file; a
  double click or Enter shows its diff.  Ctrl+Enter (Cmd+Enter on macOS)
  in the message commits.  The window does the git work; this panel says
  what was asked. }

unit hx.ui.commit;

interface

uses
  SysUtils, Generics.Collections, bui.core.signals, bui.platform, bui.platform.events,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.toolkit.theme,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.containers, bui.widgets.checklist, bui.widgets.menus,
  hx.vcs.status, hx.vcs.git;

type
  { What a commit came to: Error is git's (or a hook's) complaint, '' when
    it was made. }
  TCommitResult = class
  public
    Error: string;
    Count: Int;
    Subject: string;
    { The whole message. }
    Message: string;
    Amend: Boolean;
  end;

  { HEAD's message, for Amend. }
  TMessageSource = reference to function(): string;

  { The message box: Ctrl+Enter (Cmd+Enter on macOS) commits. }
  TCommitMessage = class(TMemo)
  public
    Submit: TNotifySignal;
    constructor Create(AParent: TWidget);
    function KeyDown(const E: TKeyEvent): Boolean; override;
    procedure ReleaseHandlers(); override;
  end;

  TCommitPanel = class(TVBox)
  private
    FNote: TLabel;
    FList: TCheckList;
    FSplit: TSplitter;
    FPaths: TList<string>;
    FStatus: TVcsStatus;
    { The changes left out of each partly ticked file: their hunk keys
      (hx.core.diff HunkKeys). }
    FExcluded: TDictionary<string, TList<string>>;
    FMessage: TCommitMessage;
    FAmend: TCheckBox;
    FCommit: TButton;
    FRollback: TToolButton;
    FHistoryButton: TToolButton;
    FHistory: TList<string>;
    FTyped: string;
    FBusy: Boolean;
    FAmendMessage: TMessageSource;
    procedure AmendToggled(AOn: Boolean);
    procedure UpdateCommitButton();
    procedure RequestCommit();
    function MessageAction(const AMessage: string): TProc;
    function GetMessageHeight(): Float32;
    procedure SetMessageHeight(AValue: Float32);
  public
    CommitRequested: TNotifySignal;
    RollbackRequested: TNotifySignal;
    RefreshRequested: TNotifySignal;
    { A file's diff was asked for: its repository-relative path. }
    DiffRequested: TSignal<string>;
    constructor Create(AParent: TWidget);
    procedure ReleaseHandlers(); override;
    { Show AStatus's changed files (not ignored ones), keeping each
      file's box as it was; nil: none. }
    procedure SetStatus(AStatus: TVcsStatus);
    { Every file listed, in order. }
    function Paths(): TList<string>;
    { The ticked files, in order. }
    function CheckedPaths(): TList<string>;
    function IsChecked(const APath: string): Boolean;
    procedure SetChecked(const APath: string; AChecked: Boolean);
    { The changes of APath left out of the commit (keys from HunkKeys);
      empty when the whole file goes in (or, unticked, none of it). }
    function Excluded(const APath: string): TList<string>;
    { Leave AKeys of APath's changes out; empty: the whole file again. }
    procedure SetExcluded(const APath: string; AKeys: TList<string>);
    { The file of the current row; '' when there is none. }
    function SelectedPath(): string;
    { A line over the list (git's answer, an error); '' hides it. }
    procedure ShowNote(const AText: string);
    function Note(): string;
    { While a commit runs, Commit waits. }
    procedure SetBusy(ABusy: Boolean);
    { The commit was made: the message is cleared and Amend is off. }
    procedure Committed();
    function Message(): string;
    procedure SetMessage(const AText: string);
    function Amend(): Boolean;
    procedure SetAmend(AOn: Boolean);
    { Whether Commit can be pressed: a message, and files or Amend. }
    function CanCommit(): Boolean;
    { Commit Message History: AMessages, the latest first, are offered;
      nil turns it off (no button, no menu). }
    procedure SetMessageHistory(AMessages: TList<string>);
    { The menu of the messages kept, by subject, under the history button;
      the one chosen becomes the message.  nil when off, or when none are
      kept (a note says so). }
    function ShowMessageHistory(): TMenuPopup;
    property HistoryButton: TToolButton read FHistoryButton;
    property AmendMessage: TMessageSource read FAmendMessage write FAmendMessage;
    property List: TCheckList read FList;
    property MessageEdit: TCommitMessage read FMessage;
    property CommitButton: TButton read FCommit;
    { The message box's height, set by its divider (kept in the session). }
    property MessageHeight: Float32 read GetMessageHeight write SetMessageHeight;
  end;

const
  { Commit Message History keeps this many, as IntelliJ IDEA does. }
  MaxCommitMessages = 20;

{ How a file shows in the list: its name, and its directory (with the
  path it was renamed from). }
function ChangeDetail(const APath, AOriginal: string): string;
{ Commit APaths, and APartial's texts of files partly committed, with
  AMessage (TGitRepository.Commit); never raises. }
function CommitChanges(ARepo: TGitRepository; const AMessage: string; APaths: TList<string>;
  AAmend: Boolean; APartial: TDictionary<string, string> = nil): TCommitResult;
{ The status bar's line after a commit: "2 files committed: <subject>". }
function CommittedText(AResult: TCommitResult): string;

implementation

uses
  StrUtils, hx.ui.icons, hx.ui.vcs;

{ The index of the last '/' in S; -1 when there is none. }
function LastSlash(const S: string): Int;
var
  I: Int;
begin
  Result := -1;
  for I := Length(S) - 1 downto 0 do
    if S[I] = Ord('/') then
      Exit(I);
end;

function FileName(const APath: string): string;
begin
  Result := Copy(APath, LastSlash(APath) + 1, Length(APath));
end;

{ A message's first line. }
function Subject(const AMessage: string): string;
var
  I: Int;
begin
  I := Pos(#10, AMessage);
  if I < 0 then
    Result := Trim(AMessage)
  else
    Result := Trim(Copy(AMessage, 0, I));
end;

function ChangeDetail(const APath, AOriginal: string): string;
var
  I: Int;
begin
  I := LastSlash(APath);
  if I < 0 then
    Result := ''
  else
    Result := Copy(APath, 0, I);
  if AOriginal <> '' then
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + '(from ' + AOriginal + ')';
  end;
end;

function CommitChanges(ARepo: TGitRepository; const AMessage: string; APaths: TList<string>;
  AAmend: Boolean; APartial: TDictionary<string, string> = nil): TCommitResult;
begin
  Result := TCommitResult.Create();
  Result.Error := '';
  Result.Count := APaths.Count;
  if APartial <> nil then
    Result.Count := Result.Count + APartial.Count;
  Result.Amend := AAmend;
  Result.Subject := Subject(AMessage);
  Result.Message := AMessage;
  try
    ARepo.Commit(AMessage, APaths, AAmend, APartial);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function CommittedText(AResult: TCommitResult): string;
begin
  if AResult.Amend and (AResult.Count = 0) then
    Result := 'Commit amended'
  else if AResult.Count = 1 then
    Result := '1 file committed'
  else
    Result := IntToStr(AResult.Count) + ' files committed';
  Result := Result + ': ' + AResult.Subject;
end;

constructor TCommitMessage.Create(AParent: TWidget);
begin
  inherited Create(AParent);
  Submit := TNotifySignal.Create();
end;

function TCommitMessage.KeyDown(const E: TKeyEvent): Boolean;
var
  W: TWindow;
  Primary: TModifier;
begin
  if E.Key = kcEnter then
  begin
    W := Window();
    Primary := mdControl;
    if (W <> nil) and W.IsMacStyle() then
      Primary := mdSuper;
    if ShortcutModifiers(E.Modifiers) = [Primary] then
    begin
      Submit.Emit();
      Exit(True);
    end;
  end;
  Result := inherited KeyDown(E);
end;

procedure TCommitMessage.ReleaseHandlers();
begin
  inherited ReleaseHandlers();
  if Submit <> nil then
    Submit.DisconnectAll();
end;

constructor TCommitPanel.Create(AParent: TWidget);
var
  Bar, Foot: THBox;
  Refresh, Diff: TToolButton;
  Spacer: TWidget;
begin
  inherited Create(AParent);
  Spacing := 4;
  CommitRequested := TNotifySignal.Create();
  RollbackRequested := TNotifySignal.Create();
  RefreshRequested := TNotifySignal.Create();
  DiffRequested := TSignal<string>.Create();
  FPaths := TList<string>.Create();
  FExcluded := TDictionary<string, TList<string>>.Create();
  FTyped := '';
  Bar := THBox.Create(Self);
  Bar.Spacing := 4;
  Refresh := TToolButton.Create(Bar, 'Refresh');
  Refresh.Icon := Icon('refresh');
  Refresh.IconOnly := True;
  Refresh.Tooltip := 'Refresh the changes';
  Refresh.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.RefreshRequested.Emit();
    end);
  FRollback := TToolButton.Create(Bar, 'Rollback…');
  FRollback.Icon := Icon('revert');
  FRollback.IconOnly := True;
  FRollback.Tooltip := 'Rollback the ticked files to HEAD';
  FRollback.Clicked.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.CheckedPaths().Count > 0) then
        Self.RollbackRequested.Emit();
    end);
  FHistoryButton := TToolButton.Create(Bar, 'Commit Message History');
  FHistoryButton.Icon := Icon('history');
  FHistoryButton.IconOnly := True;
  FHistoryButton.Tooltip := 'Commit Message History';
  FHistoryButton.Visible := False;
  FHistoryButton.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowMessageHistory();
    end);
  Diff := TToolButton.Create(Bar, 'Show Diff');
  Diff.Icon := Icon('diff');
  Diff.IconOnly := True;
  Diff.Tooltip := 'Show the diff of the selected file';
  Diff.Clicked.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.SelectedPath() <> '') then
        Self.DiffRequested.Emit(Self.SelectedPath());
    end);
  FNote := TLabel.Create(Self, '');
  FNote.ColorRole := crTextSecondary;
  FNote.Layout.HAlign := alStart;
  FNote.WordWrap := True;
  FNote.Visible := False;
  { The list above, the message below a divider, as IntelliJ IDEA has
    them; the message keeps its height when the window is resized. }
  FSplit := TSplitter.Create(Self, orVertical);
  FSplit.AccessibleName := 'Commit message divider';
  FSplit.Layout.Stretch := 1;
  FSplit.KeepSecondPaneSize := True;
  FSplit.MinPaneSize := 48;
  FSplit.SecondPaneSize := 110;
  FList := TCheckList.Create(FSplit);
  FList.AccessibleName := 'Changes';
  FList.ActivateToggles := False;
  FList.NameWidth := 160;
  FList.Toggled.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if Self = nil then
        Exit;
      { The box puts the whole file in or out. }
      if (ARow >= 0) and (ARow < Self.FPaths.Count) and Self.FExcluded.ContainsKey(Self.FPaths[ARow]) then
      begin
        Self.FExcluded.Remove(Self.FPaths[ARow]);
        Self.SetStatus(Self.FStatus);
      end;
      Self.UpdateCommitButton();
    end);
  FList.Activated.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if (Self <> nil) and (ARow >= 0) and (ARow < Self.FPaths.Count) then
        Self.DiffRequested.Emit(Self.FPaths[ARow]);
    end);
  FMessage := TCommitMessage.Create(FSplit);
  FMessage.AccessibleName := 'Commit message';
  FMessage.Placeholder := 'Commit message';
  FMessage.WordWrap := True;
  FMessage.TextChanged.Connect(procedure [Weak Self] (AText: string)
    begin
      if Self <> nil then
        Self.UpdateCommitButton();
    end);
  FMessage.Submit.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.RequestCommit();
    end);
  Foot := THBox.Create(Self);
  Foot.Spacing := 8;
  FAmend := TCheckBox.Create(Foot, 'Amend');
  FAmend.Toggled.Connect(procedure [Weak Self] (AOn: Boolean)
    begin
      if Self <> nil then
        Self.AmendToggled(AOn);
    end);
  Spacer := TWidget.Create(Foot);
  Spacer.Layout.Stretch := 1;
  FCommit := TButton.Create(Foot, 'Commit');
  FCommit.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.RequestCommit();
    end);
  UpdateCommitButton();
end;

procedure TCommitPanel.ReleaseHandlers();
begin
  inherited ReleaseHandlers();
  if CommitRequested <> nil then
    CommitRequested.DisconnectAll();
  if RollbackRequested <> nil then
    RollbackRequested.DisconnectAll();
  if RefreshRequested <> nil then
    RefreshRequested.DisconnectAll();
  if DiffRequested <> nil then
    DiffRequested.DisconnectAll();
  FAmendMessage := nil;
end;

procedure TCommitPanel.SetStatus(AStatus: TVcsStatus);
var
  Was: TDictionary<string, Boolean>;
  Tracked, Untracked, Gone: TList<string>;
  P, Selected, Detail: string;
  I, Row: Int;
  State: TVcsFileState;
  On: Boolean;
begin
  FStatus := AStatus;
  Was := TDictionary<string, Boolean>.Create();
  for I := 0 to FPaths.Count - 1 do
    Was[FPaths[I]] := FList.IsChecked(I);
  Selected := SelectedPath();
  Tracked := TList<string>.Create();
  Untracked := TList<string>.Create();
  if AStatus <> nil then
    for P in AStatus.Files.Keys() do
      case AStatus.StateOf(P) of
        vfsUntracked: Untracked.Add(P);
        vfsIgnored, vfsUnmodified: ;
      else
        Tracked.Add(P);
      end;
  Tracked.Sort((A, B) -> CompareStr(A, B));
  Untracked.Sort((A, B) -> CompareStr(A, B));
  FPaths := TList<string>.Create();
  FPaths.AddRange(Tracked);
  FPaths.AddRange(Untracked);
  FList.Clear();
  Row := -1;
  for I := 0 to FPaths.Count - 1 do
  begin
    P := FPaths[I];
    State := AStatus.StateOf(P);
    if not Was.TryGetValue(P, On) then
      On := State <> vfsUntracked;
    Detail := ChangeDetail(P, AStatus.OriginalPath(P));
    if FExcluded.ContainsKey(P) then
    begin
      if Detail <> '' then
        Detail := Detail + ' · ';
      Detail := Detail + 'some changes';
    end;
    FList.AddItem(FileName(P), Detail, On);
    FList.SetColour(I, VcsStateColor(State, Theme().Dark));
    if P = Selected then
      Row := I;
  end;
  if Row >= 0 then
    FList.SelectRow(Row);
  { A file no longer changed has nothing left out. }
  Gone := TList<string>.Create();
  for P in FExcluded.Keys() do
    if FPaths.IndexOf(P) < 0 then
      Gone.Add(P);
  for P in Gone do
    FExcluded.Remove(P);
  UpdateCommitButton();
end;

function TCommitPanel.Excluded(const APath: string): TList<string>;
var
  K: TList<string>;
begin
  Result := TList<string>.Create();
  if FExcluded.TryGetValue(APath, K) then
    Result.AddRange(K);
end;

procedure TCommitPanel.SetExcluded(const APath: string; AKeys: TList<string>);
var
  K: TList<string>;
begin
  if AKeys.Count = 0 then
    FExcluded.Remove(APath)
  else
  begin
    K := TList<string>.Create();
    K.AddRange(AKeys);
    FExcluded[APath] := K;
  end;
  SetStatus(FStatus);
end;

function TCommitPanel.Paths(): TList<string>;
begin
  Result := TList<string>.Create();
  Result.AddRange(FPaths);
end;

function TCommitPanel.CheckedPaths(): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 0 to FPaths.Count - 1 do
    if FList.IsChecked(I) then
      Result.Add(FPaths[I]);
end;

function TCommitPanel.IsChecked(const APath: string): Boolean;
var
  I: Int;
begin
  I := FPaths.IndexOf(APath);
  Result := (I >= 0) and FList.IsChecked(I);
end;

procedure TCommitPanel.SetChecked(const APath: string; AChecked: Boolean);
begin
  FList.SetChecked(FPaths.IndexOf(APath), AChecked);
  UpdateCommitButton();
end;

function TCommitPanel.SelectedPath(): string;
var
  Row: Int;
begin
  Row := FList.CurrentRow();
  if (Row >= 0) and (Row < FPaths.Count) then
    Result := FPaths[Row]
  else
    Result := '';
end;

procedure TCommitPanel.ShowNote(const AText: string);
begin
  FNote.Text := AText;
  FNote.Visible := AText <> '';
end;

function TCommitPanel.Note(): string;
begin
  Result := FNote.Text;
end;

procedure TCommitPanel.SetBusy(ABusy: Boolean);
begin
  FBusy := ABusy;
  UpdateCommitButton();
end;

procedure TCommitPanel.Committed();
begin
  { What was left out is a change of its own now, ticked as any other. }
  FExcluded.Clear();
  FTyped := '';
  FAmend.Checked := False;
  FMessage.Text := '';
  UpdateCommitButton();
end;

function TCommitPanel.Message(): string;
begin
  Result := FMessage.Text;
end;

procedure TCommitPanel.SetMessage(const AText: string);
begin
  FMessage.Text := AText;
  UpdateCommitButton();
end;

function TCommitPanel.Amend(): Boolean;
begin
  Result := FAmend.Checked;
end;

procedure TCommitPanel.SetAmend(AOn: Boolean);
begin
  FAmend.Checked := AOn;
end;

{ Amend on: the message becomes HEAD's, as IntelliJ IDEA has it; off: the
  message typed before comes back. }
procedure TCommitPanel.AmendToggled(AOn: Boolean);
begin
  if AOn then
  begin
    FTyped := FMessage.Text;
    if Assigned(FAmendMessage) then
      FMessage.Text := FAmendMessage();
    FCommit.Text := 'Amend Commit';
  end
  else
  begin
    FMessage.Text := FTyped;
    FCommit.Text := 'Commit';
  end;
  UpdateCommitButton();
end;

function TCommitPanel.GetMessageHeight(): Float32;
begin
  Result := FSplit.SecondPaneSize;
end;

procedure TCommitPanel.SetMessageHeight(AValue: Float32);
begin
  FSplit.SecondPaneSize := AValue;
end;

procedure TCommitPanel.SetMessageHistory(AMessages: TList<string>);
begin
  FHistory := AMessages;
  FHistoryButton.Visible := AMessages <> nil;
end;

function TCommitPanel.ShowMessageHistory(): TMenuPopup;
var
  M: TMenu;
  I: Int;
begin
  Result := nil;
  if FHistory = nil then
    Exit;
  if FHistory.Count = 0 then
  begin
    ShowNote('No commit messages yet');
    Exit;
  end;
  M := TMenu.Create('Commit Message History');
  for I := 0 to FHistory.Count - 1 do
    M.Add(Subject(FHistory[I]), MessageAction(FHistory[I]));
  Result := ShowDropDownMenu(FHistoryButton, M);
end;

function TCommitPanel.MessageAction(const AMessage: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.SetMessage(AMessage);
        Self.FMessage.SetFocus();
      end;
    end;
end;

function TCommitPanel.CanCommit(): Boolean;
begin
  Result := not FBusy and (Trim(FMessage.Text) <> '') and ((CheckedPaths().Count > 0) or FAmend.Checked);
end;

procedure TCommitPanel.UpdateCommitButton();
begin
  FCommit.Enabled := CanCommit();
end;

procedure TCommitPanel.RequestCommit();
begin
  if CanCommit() then
    CommitRequested.Emit();
end;

end.
