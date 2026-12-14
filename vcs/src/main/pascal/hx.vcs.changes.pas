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

  { Replace AText's bytes from Start up to Stop with Text. }
  TTextEdit = record
    Start, Stop: Int;
    Text: string;
  end;

function LineChanges(const ABase, ACurrent: string): TList<TLineChange>;
{ The index of the change that marks line ALine; -1 when none does. }
function ChangeAtLine(AChanges: TList<TLineChange>; ALine: Int): Int;
{ The change after (before) the one at line ALine, wrapping round; -1
  when there are none. }
function NextChange(AChanges: TList<TLineChange>; ALine: Int): Int;
function PreviousChange(AChanges: TList<TLineChange>; ALine: Int): Int;
{ The base's lines AChange replaced, without the last line break. }
function BaseText(const ABase: string; const AChange: TLineChange): string;
{ The edit to ACurrent that gives AChange's lines back as ABase had them
  ("rollback"), leaving the other changes as they are. }
function RollbackEdit(const ACurrent, ABase: string; const AChange: TLineChange): TTextEdit;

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


function NextChange(AChanges: TList<TLineChange>; ALine: Int): Int;
var
  I: Int;
begin
  if AChanges.Count = 0 then
    Exit(-1);
  for I := 0 to AChanges.Count - 1 do
    if AChanges[I].Line > ALine then
      Exit(I);
  Result := 0;
end;

function PreviousChange(AChanges: TList<TLineChange>; ALine: Int): Int;
var
  I: Int;
begin
  if AChanges.Count = 0 then
    Exit(-1);
  for I := AChanges.Count - 1 downto 0 do
    if AChanges[I].Line < ALine then
      Exit(I);
  Result := AChanges.Count - 1;
end;

{ Where line ALine starts in AText: after its ALine-th line break, or the
  end when there are fewer. }
function LineOffset(const AText: string; ALine: Int): Int;
var
  I, Seen: Int;
begin
  if ALine <= 0 then
    Exit(0);
  Seen := 0;
  for I := 0 to Length(AText) - 1 do
    if AText[I] = 10 then
    begin
      Seen := Seen + 1;
      if Seen = ALine then
        Exit(I + 1);
    end;
  Result := Length(AText);
end;

function EndsUnterminated(const AText: string): Boolean;
begin
  Result := (AText <> '') and (AText[Length(AText) - 1] <> 10);
end;

function BaseText(const ABase: string; const AChange: TLineChange): string;
var
  A, B: Int;
begin
  A := LineOffset(ABase, AChange.BaseLine);
  B := LineOffset(ABase, AChange.BaseLine + AChange.BaseCount);
  Result := Copy(ABase, A, B - A);
  if (Result <> '') and (Result[Length(Result) - 1] = 10) then
    Result := Copy(Result, 0, Length(Result) - 1);
  if (Result <> '') and (Result[Length(Result) - 1] = 13) then
    Result := Copy(Result, 0, Length(Result) - 1);
end;

function RollbackEdit(const ACurrent, ABase: string; const AChange: TLineChange): TTextEdit;
var
  BStart, BStop: Int;
begin
  Result.Start := LineOffset(ACurrent, AChange.Line);
  Result.Stop := LineOffset(ACurrent, AChange.Line + AChange.Count);
  BStart := LineOffset(ABase, AChange.BaseLine);
  BStop := LineOffset(ABase, AChange.BaseLine + AChange.BaseCount);
  Result.Text := Copy(ABase, BStart, BStop - BStart);
  { The change is past the current text's last line, which has no line
    break: the base's lines follow one. }
  if (Result.Start = Length(ACurrent)) and EndsUnterminated(ACurrent) and (Result.Text <> '') then
    Result.Text := #10 + Result.Text;
  { The base ends, without a line break, where the change starts: the line
    break before the change goes with it. }
  if (BStart = Length(ABase)) and EndsUnterminated(ABase) and (Result.Start > 0) and
    (ACurrent[Result.Start - 1] = 10) then
    Result.Start := Result.Start - 1;
end;

end.
