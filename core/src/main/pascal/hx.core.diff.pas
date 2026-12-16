{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The diff engine (docs/plan.adoc, "Git integration": used by the "file
  changed on disk" dialog, Local History, AI edit proposals and Git).

  Myers' O(ND) difference algorithm in linear space (the middle-snake
  bisection), over lines or words.  Elements are interned to integers, and
  a common prefix and suffix are trimmed before the search.  The result is
  a list of runs: equal, deleted from the old sequence, inserted from the
  new one; a replacement is a deletion followed by an insertion. }

unit hx.core.diff;

interface

uses
  Generics.Collections;

type
  TDiffKind = (dkEqual, dkDelete, dkInsert);

  { A run of one kind.  Starts are 0-based element indices (lines, or bytes
    for DiffWords); a deletion has NewCount 0 and an insertion OldCount 0,
    each with the position where it applies in the other sequence. }
  TDiffRun = record
    Kind: TDiffKind;
    OldStart, OldCount: Int;
    NewStart, NewCount: Int;
  end;

  { OldCount lines from OldLine (0-based) replaced by NewCount lines from
    NewLine; a count of 0 is the place, before that line, where the other
    side's lines are (an insertion or a deletion). }
  TDiffHunk = record
    OldLine, OldCount: Int;
    NewLine, NewCount: Int;
  end;

  { Length bytes from Col on Line (0-based). }
  TLineRange = record
    Line, Col, Length: Int;
  end;

  { Two texts compared for showing side by side: the hunks of lines that
    differ, and within changed hunks the words that differ on each side. }
  TSideBySide = class
  public
    Hunks: TList<TDiffHunk>;
    OldWords: TList<TLineRange>;
    NewWords: TList<TLineRange>;
    constructor Create();
  end;

{ The lines of AText without their terminators (LF or CR LF); a final line
  break ends the last line rather than starting an empty one. }
function SplitLines(const AText: string): TList<string>;
function DiffLines(AOld, ANew: TList<string>): TList<TDiffRun>;
{ A diff of words, runs of white space and single punctuation characters;
  the runs' starts and counts are byte offsets into the two texts. }
function DiffWords(const AOld, ANew: string): TList<TDiffRun>;
{ A unified diff (as `diff -u`) with AContext lines around each change;
  '' when the sequences are equal. }
function UnifiedDiff(const AOldName, ANewName: string; AOld, ANew: TList<string>; AContext: Int): string;
{ AOld and ANew compared line by line, deleted and inserted lines next to
  each other making one hunk; the words of changed hunks up to
  MaxWordDiffLines lines a side. }
function SideBySide(const AOld, ANew: string): TSideBySide;
{ The hunks of SideBySide(AOld, ANew), each as a key that stays the same
  while its lines do (changes elsewhere move it, not change it): its old
  lines, a NUL, its new lines. }
function HunkKeys(const AOld, ANew: string): TList<string>;
{ Committing part of a file: AOld with the hunks of SideBySide(AOld, ANew)
  as ANew has them, except those whose keys (HunkKeys) are in AExcluded,
  which stay as AOld has them.  Each line keeps its own line break. }
function PartialText(const AOld, ANew: string; AExcluded: TList<string>): string;

const
  MaxWordDiffLines = 200;

implementation

uses
  SysUtils;

type
  TIntArray = array of Int;

  TDiffer = class
  private
    FA, FB: TIntArray;
    FRuns: TList<TDiffRun>;
    procedure Emit(AKind: TDiffKind; AOldStart, AOldCount, ANewStart, ANewCount: Int);
    procedure Compare(AALo, AAHi, ABLo, ABHi: Int);
    procedure Bisect(AALo, AAHi, ABLo, ABHi: Int);
  public
    constructor Create(const A, B: TIntArray);
    function Run(): TList<TDiffRun>;
  end;

constructor TDiffer.Create(const A, B: TIntArray);
begin
  FA := A;
  FB := B;
  FRuns := TList<TDiffRun>.Create();
end;

{ Append a run, merging it into the previous one of the same kind. }
procedure TDiffer.Emit(AKind: TDiffKind; AOldStart, AOldCount, ANewStart, ANewCount: Int);
var
  R: TDiffRun;
begin
  if AOldCount + ANewCount = 0 then
    Exit;
  if FRuns.Count > 0 then
  begin
    R := FRuns[FRuns.Count - 1];
    if R.Kind = AKind then
    begin
      R.OldCount := R.OldCount + AOldCount;
      R.NewCount := R.NewCount + ANewCount;
      FRuns[FRuns.Count - 1] := R;
      Exit;
    end;
  end;
  R.Kind := AKind;
  R.OldStart := AOldStart;
  R.OldCount := AOldCount;
  R.NewStart := ANewStart;
  R.NewCount := ANewCount;
  FRuns.Add(R);
end;

{ Diff FA[AALo..AAHi) against FB[ABLo..ABHi), emitting runs in order. }
procedure TDiffer.Compare(AALo, AAHi, ABLo, ABHi: Int);
var
  Pre, Suf: Int;
begin
  Pre := 0;
  while (AALo + Pre < AAHi) and (ABLo + Pre < ABHi) and (FA[AALo + Pre] = FB[ABLo + Pre]) do
    Pre := Pre + 1;
  Emit(dkEqual, AALo, Pre, ABLo, Pre);
  AALo := AALo + Pre;
  ABLo := ABLo + Pre;
  Suf := 0;
  while (AAHi - Suf > AALo) and (ABHi - Suf > ABLo) and (FA[AAHi - Suf - 1] = FB[ABHi - Suf - 1]) do
    Suf := Suf + 1;
  AAHi := AAHi - Suf;
  ABHi := ABHi - Suf;
  if AALo = AAHi then
    Emit(dkInsert, AALo, 0, ABLo, ABHi - ABLo)
  else if ABLo = ABHi then
    Emit(dkDelete, AALo, AAHi - AALo, ABLo, 0)
  else
    Bisect(AALo, AAHi, ABLo, ABHi);
  Emit(dkEqual, AAHi, Suf, ABHi, Suf);
end;

{ Find the middle snake of a shortest edit script and split the problem
  there (Myers 1986, section 4b).  The forward search runs from the start,
  the reverse one from the end; when they overlap, the forward path's end
  is a point on a shortest script. }
procedure TDiffer.Bisect(AALo, AAHi, ABLo, ABHi: Int);
var
  N, M, MaxD, VOff, VLen, Delta: Int;
  V1, V2: TIntArray;
  Front: Boolean;
  K1Start, K1End, K2Start, K2End: Int;
  D, K1, K2, K1Off, K2Off, X1, Y1, X2, Y2, I: Int;
begin
  N := AAHi - AALo;
  M := ABHi - ABLo;
  MaxD := (N + M + 1) div 2;
  VOff := MaxD;
  VLen := 2 * MaxD + 2;
  SetLength(V1, VLen);
  SetLength(V2, VLen);
  for I := 0 to VLen - 1 do
  begin
    V1[I] := -1;
    V2[I] := -1;
  end;
  V1[VOff + 1] := 0;
  V2[VOff + 1] := 0;
  Delta := N - M;
  Front := (Delta mod 2) <> 0;
  K1Start := 0;
  K1End := 0;
  K2Start := 0;
  K2End := 0;
  for D := 0 to MaxD - 1 do
  begin
    { Forward. }
    K1 := -D + K1Start;
    while K1 <= D - K1End do
    begin
      K1Off := VOff + K1;
      if (K1 = -D) or ((K1 <> D) and (V1[K1Off - 1] < V1[K1Off + 1])) then
        X1 := V1[K1Off + 1]
      else
        X1 := V1[K1Off - 1] + 1;
      Y1 := X1 - K1;
      while (X1 < N) and (Y1 < M) and (FA[AALo + X1] = FB[ABLo + Y1]) do
      begin
        X1 := X1 + 1;
        Y1 := Y1 + 1;
      end;
      V1[K1Off] := X1;
      if X1 > N then
        K1End := K1End + 2
      else if Y1 > M then
        K1Start := K1Start + 2
      else if Front then
      begin
        K2Off := VOff + Delta - K1;
        if (K2Off >= 0) and (K2Off < VLen) and (V2[K2Off] <> -1) then
        begin
          X2 := N - V2[K2Off];
          if X1 >= X2 then
          begin
            Compare(AALo, AALo + X1, ABLo, ABLo + Y1);
            Compare(AALo + X1, AAHi, ABLo + Y1, ABHi);
            Exit;
          end;
        end;
      end;
      K1 := K1 + 2;
    end;
    { Reverse. }
    K2 := -D + K2Start;
    while K2 <= D - K2End do
    begin
      K2Off := VOff + K2;
      if (K2 = -D) or ((K2 <> D) and (V2[K2Off - 1] < V2[K2Off + 1])) then
        X2 := V2[K2Off + 1]
      else
        X2 := V2[K2Off - 1] + 1;
      Y2 := X2 - K2;
      while (X2 < N) and (Y2 < M) and (FA[AALo + N - X2 - 1] = FB[ABLo + M - Y2 - 1]) do
      begin
        X2 := X2 + 1;
        Y2 := Y2 + 1;
      end;
      V2[K2Off] := X2;
      if X2 > N then
        K2End := K2End + 2
      else if Y2 > M then
        K2Start := K2Start + 2
      else if not Front then
      begin
        K1Off := VOff + Delta - K2;
        if (K1Off >= 0) and (K1Off < VLen) and (V1[K1Off] <> -1) then
        begin
          X1 := V1[K1Off];
          Y1 := VOff + X1 - K1Off;
          if X1 >= N - X2 then
          begin
            Compare(AALo, AALo + X1, ABLo, ABLo + Y1);
            Compare(AALo + X1, AAHi, ABLo + Y1, ABHi);
            Exit;
          end;
        end;
      end;
      K2 := K2 + 2;
    end;
  end;
  { Nothing in common. }
  Emit(dkDelete, AALo, N, ABLo, 0);
  Emit(dkInsert, AAHi, 0, ABLo, M);
end;

function TDiffer.Run(): TList<TDiffRun>;
begin
  Compare(0, Length(FA), 0, Length(FB));
  Result := FRuns;
end;

{ Intern each string to an integer; equal strings share one. }
function Intern(AItems: TList<string>; ATable: TDictionary<string, Int>): TIntArray;
var
  I, Id: Int;
begin
  SetLength(Result, AItems.Count);
  for I := 0 to AItems.Count - 1 do
  begin
    if not ATable.TryGetValue(AItems[I], Id) then
    begin
      Id := ATable.Count;
      ATable[AItems[I]] := Id;
    end;
    Result[I] := Id;
  end;
end;

function DiffLines(AOld, ANew: TList<string>): TList<TDiffRun>;
var
  Table: TDictionary<string, Int>;
begin
  Table := TDictionary<string, Int>.Create();
  Result := TDiffer.Create(Intern(AOld, Table), Intern(ANew, Table)).Run();
end;

function SplitLines(const AText: string): TList<string>;
var
  I, Start, Stop: Int;
begin
  Result := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(AText) - 1 do
    if AText[I] = 10 then
    begin
      Stop := I;
      if (Stop > Start) and (AText[Stop - 1] = 13) then
        Stop := Stop - 1;
      Result.Add(Copy(AText, Start, Stop - Start));
      Start := I + 1;
    end;
  if Start < Length(AText) then
    Result.Add(Copy(AText, Start, Length(AText) - Start));
end;

function IsWordByte(B: Byte): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or ((B >= Ord('A')) and (B <= Ord('Z'))) or
    ((B >= Ord('0')) and (B <= Ord('9'))) or (B = Ord('_')) or (B >= 128);
end;

function IsSpaceByte(B: Byte): Boolean;
begin
  Result := (B = 32) or (B = 9) or (B = 10) or (B = 13);
end;

{ Words, runs of white space, and single other characters; AStarts gets
  each token's byte offset, with Length(AText) appended. }
function Tokens(const AText: string; AStarts: TList<Int>): TList<string>;
var
  I, J: Int;
begin
  Result := TList<string>.Create();
  I := 0;
  while I < Length(AText) do
  begin
    J := I + 1;
    if IsWordByte(AText[I]) then
    begin
      while (J < Length(AText)) and IsWordByte(AText[J]) do
        J := J + 1;
    end
    else if IsSpaceByte(AText[I]) then
    begin
      while (J < Length(AText)) and IsSpaceByte(AText[J]) do
        J := J + 1;
    end;
    AStarts.Add(I);
    Result.Add(Copy(AText, I, J - I));
    I := J;
  end;
  AStarts.Add(Length(AText));
end;

function DiffWords(const AOld, ANew: string): TList<TDiffRun>;
var
  OldStarts, NewStarts: TList<Int>;
  OldTokens, NewTokens: TList<string>;
  Table: TDictionary<string, Int>;
  Runs: TList<TDiffRun>;
  R, B: TDiffRun;
  I: Int;
begin
  OldStarts := TList<Int>.Create();
  NewStarts := TList<Int>.Create();
  OldTokens := Tokens(AOld, OldStarts);
  NewTokens := Tokens(ANew, NewStarts);
  Table := TDictionary<string, Int>.Create();
  Runs := TDiffer.Create(Intern(OldTokens, Table), Intern(NewTokens, Table)).Run();
  Result := TList<TDiffRun>.Create();
  for I := 0 to Runs.Count - 1 do
  begin
    R := Runs[I];
    B.Kind := R.Kind;
    B.OldStart := OldStarts[R.OldStart];
    B.OldCount := OldStarts[R.OldStart + R.OldCount] - B.OldStart;
    B.NewStart := NewStarts[R.NewStart];
    B.NewCount := NewStarts[R.NewStart + R.NewCount] - B.NewStart;
    Result.Add(B);
  end;
end;

function UnifiedDiff(const AOldName, ANewName: string; AOld, ANew: TList<string>; AContext: Int): string;
var
  Runs: TList<TDiffRun>;
  First, Last, I, J, K, OldFrom, OldTo, NewFrom, NewTo: Int;
  R: TDiffRun;
  Body: string;
begin
  Result := '';
  Runs := DiffLines(AOld, ANew);
  I := 0;
  while I < Runs.Count do
  begin
    if Runs[I].Kind = dkEqual then
    begin
      I := I + 1;
      Continue;
    end;
    { A hunk: changes from run I, joined while the equal run between two
      changes is short enough for their contexts to meet. }
    First := I;
    Last := I;
    J := I + 1;
    while J < Runs.Count do
    begin
      if Runs[J].Kind <> dkEqual then
        Last := J
      else if (J + 1 >= Runs.Count) or (Runs[J].OldCount > 2 * AContext) then
        Break;
      J := J + 1;
    end;
    OldFrom := Runs[First].OldStart - AContext;
    if OldFrom < 0 then
      OldFrom := 0;
    NewFrom := Runs[First].NewStart - (Runs[First].OldStart - OldFrom);
    OldTo := Runs[Last].OldStart + Runs[Last].OldCount + AContext;
    if OldTo > AOld.Count then
      OldTo := AOld.Count;
    NewTo := Runs[Last].NewStart + Runs[Last].NewCount + (OldTo - Runs[Last].OldStart - Runs[Last].OldCount);
    Body := '';
    for K := OldFrom to Runs[First].OldStart - 1 do
      Body := Body + ' ' + AOld[K] + #10;
    for J := First to Last do
    begin
      R := Runs[J];
      case R.Kind of
        dkEqual:
          for K := R.OldStart to R.OldStart + R.OldCount - 1 do
            Body := Body + ' ' + AOld[K] + #10;
        dkDelete:
          for K := R.OldStart to R.OldStart + R.OldCount - 1 do
            Body := Body + '-' + AOld[K] + #10;
        dkInsert:
          for K := R.NewStart to R.NewStart + R.NewCount - 1 do
            Body := Body + '+' + ANew[K] + #10;
      end;
    end;
    for K := Runs[Last].OldStart + Runs[Last].OldCount to OldTo - 1 do
      Body := Body + ' ' + AOld[K] + #10;
    if Result = '' then
      Result := '--- ' + AOldName + #10 + '+++ ' + ANewName + #10;
    Result := Result + '@@ -' + IntToStr(OldFrom + 1) + ',' + IntToStr(OldTo - OldFrom) +
      ' +' + IntToStr(NewFrom + 1) + ',' + IntToStr(NewTo - NewFrom) + ' @@' + #10 + Body;
    I := Last + 1;
  end;
end;

constructor TSideBySide.Create();
begin
  Hunks := TList<TDiffHunk>.Create();
  OldWords := TList<TLineRange>.Create();
  NewWords := TList<TLineRange>.Create();
end;

{ Lines AFirst to AFirst + ACount - 1 of ALines joined by line feeds. }
function JoinLines(ALines: TList<string>; AFirst, ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := AFirst to AFirst + ACount - 1 do
  begin
    if I > AFirst then
      Result := Result + #10;
    Result := Result + ALines[I];
  end;
end;

{ Bytes AStart to AStart + ACount - 1 of the lines AFirst.. of ALines,
  joined by line feeds, added to ARanges a range a line. }
procedure AddRanges(ALines: TList<string>; AFirst, ACount, AStart, ALength: Int; ARanges: TList<TLineRange>);
var
  K, LineStart, A, B: Int;
  R: TLineRange;
begin
  LineStart := 0;
  for K := AFirst to AFirst + ACount - 1 do
  begin
    A := AStart;
    if LineStart > A then
      A := LineStart;
    B := AStart + ALength;
    if LineStart + Length(ALines[K]) < B then
      B := LineStart + Length(ALines[K]);
    if B > A then
    begin
      R.Line := K;
      R.Col := A - LineStart;
      R.Length := B - A;
      ARanges.Add(R);
    end;
    LineStart := LineStart + Length(ALines[K]) + 1;
  end;
end;

procedure AddWords(S: TSideBySide; AOld, ANew: TList<string>; const H: TDiffHunk);
var
  Runs: TList<TDiffRun>;
  R: TDiffRun;
begin
  Runs := DiffWords(JoinLines(AOld, H.OldLine, H.OldCount), JoinLines(ANew, H.NewLine, H.NewCount));
  for R in Runs do
    if (R.Kind = dkDelete) and (R.OldCount > 0) then
      AddRanges(AOld, H.OldLine, H.OldCount, R.OldStart, R.OldCount, S.OldWords)
    else if (R.Kind = dkInsert) and (R.NewCount > 0) then
      AddRanges(ANew, H.NewLine, H.NewCount, R.NewStart, R.NewCount, S.NewWords);
end;

procedure AddHunk(S: TSideBySide; AOld, ANew: TList<string>; const H: TDiffHunk);
begin
  S.Hunks.Add(H);
  if (H.OldCount > 0) and (H.NewCount > 0) and (H.OldCount <= MaxWordDiffLines)
    and (H.NewCount <= MaxWordDiffLines) then
    AddWords(S, AOld, ANew, H);
end;

function SideBySide(const AOld, ANew: string): TSideBySide;
var
  OldLines, NewLines: TList<string>;
  Runs: TList<TDiffRun>;
  I: Int;
  H: TDiffHunk;
  Open: Boolean;
begin
  Result := TSideBySide.Create();
  OldLines := SplitLines(AOld);
  NewLines := SplitLines(ANew);
  Runs := DiffLines(OldLines, NewLines);
  Open := False;
  for I := 0 to Runs.Count - 1 do
  begin
    if Runs[I].Kind = dkEqual then
    begin
      if Open then
        AddHunk(Result, OldLines, NewLines, H);
      Open := False;
      Continue;
    end;
    if not Open then
    begin
      H.OldLine := Runs[I].OldStart;
      H.OldCount := 0;
      H.NewLine := Runs[I].NewStart;
      H.NewCount := 0;
      Open := True;
    end;
    H.OldCount := H.OldCount + Runs[I].OldCount;
    H.NewCount := H.NewCount + Runs[I].NewCount;
  end;
  if Open then
    AddHunk(Result, OldLines, NewLines, H);
end;

function HunkKey(AOld, ANew: TList<string>; const H: TDiffHunk): string;
begin
  Result := JoinLines(AOld, H.OldLine, H.OldCount) + #0 + JoinLines(ANew, H.NewLine, H.NewCount);
end;

function HunkKeys(const AOld, ANew: string): TList<string>;
var
  S: TSideBySide;
  OldLines, NewLines: TList<string>;
  I: Int;
begin
  S := SideBySide(AOld, ANew);
  OldLines := SplitLines(AOld);
  NewLines := SplitLines(ANew);
  Result := TList<string>.Create();
  for I := 0 to S.Hunks.Count - 1 do
    Result.Add(HunkKey(OldLines, NewLines, S.Hunks[I]));
end;

{ The lines of AText with their line breaks, split as SplitLines does. }
function LinesWithBreaks(const AText: string): TList<string>;
var
  I, Start: Int;
begin
  Result := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(AText) - 1 do
    if AText[I] = 10 then
    begin
      Result.Add(Copy(AText, Start, I + 1 - Start));
      Start := I + 1;
    end;
  if Start < Length(AText) then
    Result.Add(Copy(AText, Start, Length(AText) - Start));
end;

{ Lines AFirst to AFirst + ACount - 1 of ALines (with their breaks) added
  to AText; a line after a last one that had no break gets ABreak. }
procedure AddLines(var AText: string; ALines: TList<string>; AFirst, ACount: Int; const ABreak: string);
var
  K: Int;
begin
  for K := AFirst to AFirst + ACount - 1 do
  begin
    if (AText <> '') and (AText[Length(AText) - 1] <> 10) then
      AText := AText + ABreak;
    AText := AText + ALines[K];
  end;
end;

function PartialText(const AOld, ANew: string; AExcluded: TList<string>): string;
var
  S: TSideBySide;
  OldLines, NewLines, OldFull, NewFull: TList<string>;
  I, At: Int;
  H: TDiffHunk;
  Break_, Text: string;
begin
  S := SideBySide(AOld, ANew);
  OldLines := SplitLines(AOld);
  NewLines := SplitLines(ANew);
  OldFull := LinesWithBreaks(AOld);
  NewFull := LinesWithBreaks(ANew);
  if Pos(#13#10, AOld) >= 0 then
    Break_ := #13#10
  else
    Break_ := #10;
  Text := '';
  At := 0;
  for I := 0 to S.Hunks.Count - 1 do
  begin
    H := S.Hunks[I];
    AddLines(Text, OldFull, At, H.OldLine - At, Break_);
    if AExcluded.IndexOf(HunkKey(OldLines, NewLines, H)) >= 0 then
      AddLines(Text, OldFull, H.OldLine, H.OldCount, Break_)
    else
      AddLines(Text, NewFull, H.NewLine, H.NewCount, Break_);
    At := H.OldLine + H.OldCount;
  end;
  AddLines(Text, OldFull, At, OldFull.Count - At, Break_);
  Result := Text;
end;

end.
