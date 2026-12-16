{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ What to do when an open file changes outside the IDE, as IntelliJ does:
  nothing when the disk holds the text last read from or written to it
  (a watcher reports attribute changes too: a touch, a chmod, an NFS
  client revalidating its cache) or the editor's text (the IDE's own
  save); a silent reload when the editor has no unsaved changes; and a
  question (load the file system's changes, or keep the editor's) when it
  has. }

unit hx.core.diskchange;

interface

type
  TDiskAction = (daNone, daReload, daAsk, daDeleted);

{ AKnownText: the text last read from or written to the disk (or the
  disk's text the user chose to keep the editor's over). }
function DiskChangeAction(AExists, AModified: Boolean; const AEditorText, AKnownText, ADiskText: string): TDiskAction;
{ "2 lines changed, 1 added" between the editor's text and the disk's. }
function ChangeSummary(const AEditorText, ADiskText: string): string;

implementation

uses
  SysUtils, Generics.Collections, hx.core.diff;

function DiskChangeAction(AExists, AModified: Boolean; const AEditorText, AKnownText, ADiskText: string): TDiskAction;
begin
  if not AExists then
    Result := daDeleted
  else if (AEditorText = ADiskText) or (AKnownText = ADiskText) then
    Result := daNone
  else if AModified then
    Result := daAsk
  else
    Result := daReload;
end;

function Count(N: Int; const AWhat: string): string;
begin
  if N = 1 then
    Result := '1 line ' + AWhat
  else
    Result := IntToStr(N) + ' lines ' + AWhat;
end;

function ChangeSummary(const AEditorText, ADiskText: string): string;
var
  Runs: TList<TDiffRun>;
  I, Del, Ins, Changed, Added, Removed: Int;
  Parts: string;
begin
  Runs := DiffLines(SplitLines(AEditorText), SplitLines(ADiskText));
  Changed := 0;
  Added := 0;
  Removed := 0;
  I := 0;
  while I < Runs.Count do
  begin
    if Runs[I].Kind = dkEqual then
    begin
      I := I + 1;
      Continue;
    end;
    { A block of deletions and insertions between equal runs: lines that
      pair up were changed, the rest added or removed. }
    Del := 0;
    Ins := 0;
    while (I < Runs.Count) and (Runs[I].Kind <> dkEqual) do
    begin
      Del := Del + Runs[I].OldCount;
      Ins := Ins + Runs[I].NewCount;
      I := I + 1;
    end;
    if Del < Ins then
    begin
      Changed := Changed + Del;
      Added := Added + Ins - Del;
    end
    else
    begin
      Changed := Changed + Ins;
      Removed := Removed + Del - Ins;
    end;
  end;
  Parts := '';
  if Changed > 0 then
    Parts := Count(Changed, 'changed');
  if Added > 0 then
  begin
    if Parts = '' then Parts := Count(Added, 'added') else Parts := Parts + ', ' + IntToStr(Added) + ' added';
  end;
  if Removed > 0 then
  begin
    if Parts = '' then Parts := Count(Removed, 'removed') else Parts := Parts + ', ' + IntToStr(Removed) + ' removed';
  end;
  if Parts = '' then
    Parts := 'no differences';
  Result := Parts;
end;

end.
