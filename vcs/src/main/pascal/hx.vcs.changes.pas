{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Changed lines against a base text (docs/plan.adoc, "Git": gutter change
  markers with "show diff" and "rollback").  The base is the file as HEAD
  has it; the current text is the editor's buffer, saved or not. }

unit hx.vcs.changes;

interface

uses
  Generics.Collections;

type
  TLineChangeKind = (lcAdded, lcModified, lcDeleted);

  { One run of changed lines.  Line and Count are 0-based lines of the
    current text (Count 0 for a deletion, whose Line is the line it
    precedes); BaseLine and BaseCount the base lines it replaced (BaseCount
    0 for an addition). }
  TLineChange = record
    Kind: TLineChangeKind;
    Line, Count: Int;
    BaseLine, BaseCount: Int;
  end;

function LineChanges(const ABase, ACurrent: string): TList<TLineChange>;
{ The index of the change that marks line ALine; -1 when none does. }
function ChangeAtLine(AChanges: TList<TLineChange>; ALine: Int): Int;

implementation

uses
  hx.core.diff;

function LineChanges(const ABase, ACurrent: string): TList<TLineChange>;
var
  Runs: TList<TDiffRun>;
  I: Int;
  R: TDiffRun;
  C: TLineChange;
begin
  Result := TList<TLineChange>.Create();
  Runs := DiffLines(SplitLines(ABase), SplitLines(ACurrent));
  I := 0;
  while I < Runs.Count do
  begin
    R := Runs[I];
    if R.Kind = dkEqual then
      I := I + 1
    else
    begin
      { Every run between two equal ones is one change, whatever order the
        diff gives its deletions and insertions in. }
      C.Line := R.NewStart;
      C.BaseLine := R.OldStart;
      C.Count := 0;
      C.BaseCount := 0;
      while (I < Runs.Count) and (Runs[I].Kind <> dkEqual) do
      begin
        C.Count := C.Count + Runs[I].NewCount;
        C.BaseCount := C.BaseCount + Runs[I].OldCount;
        I := I + 1;
      end;
      if C.BaseCount = 0 then
        C.Kind := lcAdded
      else if C.Count = 0 then
        C.Kind := lcDeleted
      else
        C.Kind := lcModified;
      Result.Add(C);
    end;
  end;
end;

function ChangeAtLine(AChanges: TList<TLineChange>; ALine: Int): Int;
var
  I: Int;
  C: TLineChange;
begin
  for I := 0 to AChanges.Count - 1 do
  begin
    C := AChanges[I];
    if C.Count = 0 then
    begin
      if C.Line = ALine then
        Exit(I);
    end
    else if (ALine >= C.Line) and (ALine < C.Line + C.Count) then
      Exit(I);
  end;
  Result := -1;
end;

end.
