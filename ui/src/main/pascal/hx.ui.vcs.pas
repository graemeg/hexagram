{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Git in the window (docs/plan.adoc, "Git"): the colours of file states
  and changed lines, as IntelliJ IDEA's New UI uses them, the branch
  widget's text, and the job that reads git's state on a worker thread. }

unit hx.ui.vcs;

interface

uses
  SysUtils, Classes, Generics.Collections, bui.core.colour, bui.core.geometry, bui.platform,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.widgets.basic, bui.widgets.containers, bui.widgets.codeedit,
  hx.vcs.status, hx.vcs.changes, hx.vcs.git;

type
  { What one refresh found: the status, and the HEAD text of each file
    asked for (a file HEAD does not have is absent). }
  TVcsSnapshot = class
  public
    Status: TVcsStatus;
    Heads: TDictionary<string, string>;
    { Why git could not answer; '' when it did. }
    Error: string;
    constructor Create();
  end;

  TVcsDone = reference to procedure(ASnapshot: TVcsSnapshot);

  { Runs git status, and git show for each of APaths (absolute), on a
    worker thread; ADone runs on the UI thread. }
  TVcsJob = class(TThread)
  private
    FRepo: TGitRepository;
    FPaths: TList<string>;
    FPlatform: IPlatform;
    FDone: TVcsDone;
  protected
    procedure Execute; override;
  public
    constructor Create(ARepo: TGitRepository; APaths: TList<string>; APlatform: IPlatform; ADone: TVcsDone);
  end;

  TGitWork = reference to function(): TObject;
  TGitDone = reference to procedure(AJob: TThread; AResult: TObject);

  { Runs AWork on a worker thread (git blame, git log); ADone gets its
    result on the UI thread, nil when AWork raised. }
  TGitJob = class(TThread)
  private
    FWork: TGitWork;
    FPlatform: IPlatform;
    FDone: TGitDone;
  protected
    procedure Execute; override;
  public
    constructor Create(AWork: TGitWork; APlatform: IPlatform; ADone: TGitDone);
  end;

type
  TChangeCommand = (ccPrevious, ccNext, ccRollback);
  TChangeCommandProc = reference to procedure(ACommand: TChangeCommand);

  { What a change mark's press shows, as IntelliJ IDEA does: Previous
    Change, Next Change and Rollback, over the lines as HEAD has them (none
    for an addition), numbered as HEAD numbers them. }
  TChangePopup = class(TPopup)
  private
    FBar: THBox;
    FCode: TCodeEditor;
    FCodeSize: TSizeF;
    FChange: TLineChange;
    FOnCommand: TChangeCommandProc;
    procedure AddButton(const AText, AIcon: string; ACommand: TChangeCommand);
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
  public
    { ABaseText: HEAD's lines the change replaced (BaseText). }
    constructor Create(const APath, ABaseText: string; const AChange: TLineChange; ADark: Boolean;
      AOnCommand: TChangeCommandProc);
    property Change: TLineChange read FChange;
    property BaseCode: TCodeEditor read FCode;
  end;

{ A file's text colour for AState; alpha 0 (the theme's) when unmodified. }
function VcsStateColor(AState: TVcsFileState; ADark: Boolean): TColor;
{ A change mark's colour. }
function ChangeColor(AKind: TLineChangeKind; ADark: Boolean): TColor;
function ChangeMarksOf(AChanges: TList<TLineChange>; ADark: Boolean): TChangeMarks;
{ The branch widget's text: the branch, or a detached HEAD's commit. }
function BranchText(AStatus: TVcsStatus): string;
{ Its tooltip: the branch, its upstream, and how far apart they are. }
function BranchTooltip(AStatus: TVcsStatus): string;

implementation

uses
  StrUtils, bui.text.layout, bui.toolkit.theme, hx.ui.icons, hx.ui.highlighters;

const
  Pad = 6;
  BaseLinesShown = 15;
  BaseColumnsShown = 100;

constructor TVcsSnapshot.Create();
begin
  Heads := TDictionary<string, string>.Create();
  Error := '';
end;

constructor TVcsJob.Create(ARepo: TGitRepository; APaths: TList<string>; APlatform: IPlatform; ADone: TVcsDone);
begin
  FRepo := ARepo;
  FPaths := APaths;
  FPlatform := APlatform;
  FDone := ADone;
  inherited Create(False);
end;

procedure TVcsJob.Execute;
var
  Snap: TVcsSnapshot;
  P, Rel, Text: string;
  Done: TVcsDone;
begin
  Snap := TVcsSnapshot.Create();
  try
    Snap.Status := FRepo.Status();
    for P in FPaths do
    begin
      Rel := FRepo.RelativePath(P);
      if (Rel <> '') and FRepo.HeadContent(Rel, Text) then
        Snap.Heads[P] := Text;
    end;
  except
    on E: Exception do
    begin
      Snap.Status := nil;
      Snap.Error := E.Message;
    end;
  end;
  Done := FDone;
  FPlatform.InvokeLater(procedure () begin Done(Snap); end);
end;

constructor TGitJob.Create(AWork: TGitWork; APlatform: IPlatform; ADone: TGitDone);
begin
  FWork := AWork;
  FPlatform := APlatform;
  FDone := ADone;
  inherited Create(False);
  { Execute hands Self to the closures it posts (the UI thread's callbacks
    name the job): the thread holds a reference of its own until Execute
    returns, so an owner letting go meanwhile cannot destroy the job under
    it (classes.pas, TThread). }
  FreeOnTerminate := True;
end;

procedure TGitJob.Execute;
var
  R: TObject;
  Done: TGitDone;
  Job: TThread;
begin
  R := nil;
  try
    R := FWork();
  except
    on E: Exception do
      R := nil;
  end;
  Done := FDone;
  Job := Self;
  FPlatform.InvokeLater(procedure () begin Done(Job, R); end);
end;

function VcsStateColor(AState: TVcsFileState; ADark: Boolean): TColor;
begin
  case AState of
    vfsModified, vfsRenamed:
      if ADark then Result := TColor.FromHex('#6f9fff') else Result := TColor.FromHex('#3574f0');
    vfsAdded:
      if ADark then Result := TColor.FromHex('#73bd79') else Result := TColor.FromHex('#208a3c');
    vfsDeleted:
      if ADark then Result := TColor.FromHex('#868a91') else Result := TColor.FromHex('#6c707e');
    vfsUntracked:
      if ADark then Result := TColor.FromHex('#e08855') else Result := TColor.FromHex('#c4521a');
    vfsIgnored:
      if ADark then Result := TColor.FromHex('#a8a83e') else Result := TColor.FromHex('#7d7d00');
    vfsConflicted:
      if ADark then Result := TColor.FromHex('#f75464') else Result := TColor.FromHex('#db3b4b');
  else
    Result := TColor.FromHex('#00000000');
  end;
end;

function ChangeColor(AKind: TLineChangeKind; ADark: Boolean): TColor;
begin
  case AKind of
    lcAdded: Result := VcsStateColor(vfsAdded, ADark);
    lcModified: Result := VcsStateColor(vfsModified, ADark);
  else
    Result := VcsStateColor(vfsDeleted, ADark);
  end;
end;

function ChangeMarksOf(AChanges: TList<TLineChange>; ADark: Boolean): TChangeMarks;
var
  I: Int;
begin
  SetLength(Result, AChanges.Count);
  for I := 0 to AChanges.Count - 1 do
    Result[I] := LineChangeMark(AChanges[I].Line, AChanges[I].Count, ChangeColor(AChanges[I].Kind, ADark));
end;

function BranchText(AStatus: TVcsStatus): string;
begin
  if AStatus.Branch.Detached then
    Result := Copy(AStatus.Branch.Oid, 0, 8)
  else
    Result := AStatus.Branch.Head;
end;

function BranchTooltip(AStatus: TVcsStatus): string;
begin
  if AStatus.Branch.Detached then
    Result := 'Git: HEAD detached at ' + Copy(AStatus.Branch.Oid, 0, 8)
  else
    Result := 'Git branch: ' + AStatus.Branch.Head;
  if AStatus.Branch.Upstream <> '' then
  begin
    Result := Result + ', tracking ' + AStatus.Branch.Upstream;
    if (AStatus.Branch.Ahead > 0) or (AStatus.Branch.Behind > 0) then
      Result := Result + ' (' + IntToStr(AStatus.Branch.Ahead) + ' ahead, ' +
        IntToStr(AStatus.Branch.Behind) + ' behind)';
  end;
end;


constructor TChangePopup.Create(const APath, ABaseText: string; const AChange: TLineChange; ADark: Boolean;
  AOnCommand: TChangeCommandProc);
var
  Lines, Longest, Start, I: Int;
  Tint: TLineDecorations;
begin
  inherited Create();
  TakesFocus := False;
  DismissOnOutsideClick := True;
  FChange := AChange;
  FOnCommand := AOnCommand;
  FBar := THBox.Create(Self);
  FBar.Spacing := 2;
  AddButton('Previous Change', 'up', ccPrevious);
  AddButton('Next Change', 'down', ccNext);
  AddButton('Rollback', 'revert', ccRollback);
  FCode := TCodeEditor.Create(Self);
  FCode.Highlighter := HighlighterFor(APath);
  FCode.Text := ABaseText;
  FCode.FirstLineNumber := AChange.BaseLine + 1;
  FCode.ReadOnly := True;
  FCode.AccessibleName := 'Lines in HEAD';
  FCode.Visible := AChange.BaseCount > 0;
  { HEAD's lines on the deleted colour, faintly. }
  SetLength(Tint, AChange.BaseCount);
  for I := 0 to AChange.BaseCount - 1 do
    Tint[I] := LineDecoration(I, ggNone, TColor.FromHex('#00000000'),
      ChangeColor(lcDeleted, ADark).WithAlpha(40));
  FCode.SetDecorations(Tint);
  Lines := 1;
  Longest := 0;
  Start := 0;
  for I := 0 to Length(ABaseText) do
    if (I = Length(ABaseText)) or (ABaseText[I] = 10) then
    begin
      if I - Start > Longest then
        Longest := I - Start;
      if I < Length(ABaseText) then
        Lines := Lines + 1;
      Start := I + 1;
    end;
  if Lines > BaseLinesShown then
    Lines := BaseLinesShown;
  if Longest > BaseColumnsShown then
    Longest := BaseColumnsShown;
  if Longest < 30 then
    Longest := 30;
  FCodeSize := SizeF(TTextLine.Create(Theme().Font(tsMonospace), DupeString(' ', Longest + 2)).Width() + 80,
    (Lines + 1) * FCode.LineHeight() + 2);
end;

procedure TChangePopup.AddButton(const AText, AIcon: string; ACommand: TChangeCommand);
var
  B: TToolButton;
begin
  B := TToolButton.Create(FBar, AText);
  B.Icon := Icon(AIcon);
  B.IconOnly := True;
  B.Tooltip := AText;
  B.Clicked.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FOnCommand <> nil) then
        Self.FOnCommand(ACommand);
    end);
end;

function TChangePopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
var
  B: TSizeF;
begin
  B := FBar.Measure(TSizeConstraints.Loose(SizeF(1000, 100)));
  if FCode.Visible then
    Result := SizeF(MaxF(B.Width, FCodeSize.Width) + 2 * Pad, B.Height + Pad + FCodeSize.Height + 2 * Pad)
  else
    Result := SizeF(B.Width + 2 * Pad, B.Height + 2 * Pad);
end;

procedure TChangePopup.ArrangeContent(const ABounds: TRectF);
var
  B: TSizeF;
begin
  B := FBar.Measure(TSizeConstraints.Loose(SizeF(ABounds.Width, 100)));
  FBar.Arrange(RectF(ABounds.Left + Pad, ABounds.Top + Pad, B.Width, B.Height));
  if FCode.Visible then
    FCode.Arrange(RectF(ABounds.Left + Pad, ABounds.Top + Pad + B.Height + Pad, ABounds.Width - 2 * Pad,
      ABounds.Height - 3 * Pad - B.Height));
end;

end.
