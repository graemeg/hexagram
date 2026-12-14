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
  SysUtils, Classes, Generics.Collections, bui.core.colour, bui.platform, bui.widgets.codeedit,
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

end.
