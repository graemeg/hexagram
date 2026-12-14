{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Line operations as IntelliJ IDEA has them: Duplicate Line or Selection,
  Delete Line, Move Line Up and Down, and the swap of two blocks of lines
  that Move Statement makes.  Each takes the text and the selection
  (anchor and caret, 0-based lines and columns in bytes) and gives the
  lines to replace, what replaces them and the selection afterwards, for
  the editor to apply as one edit. }

unit hx.core.lineops;

interface

uses
  Generics.Collections;

type
  TLinePos = record
    Line, Col: Int;
  end;

  TLineEdit = record
    { False when there is nothing to do (a line at the top moved up). }
    Changed: Boolean;
    { The lines replaced, First..Last inclusive, and their replacement. }
    First, Last: Int;
    Lines: TList<string>;
    { The selection afterwards. }
    Anchor, Caret: TLinePos;
  end;

  TTextLines = array of string;

{ AText's lines (a final line break ends an empty last line). }
function SplitText(const AText: string): TTextLines;

{ With no selection, the caret's line again below it, the caret moving to
  the copy; with one, the selected text again after it, selected. }
function DuplicateLines(const AText: string; const AAnchor, ACaret: TLinePos): TLineEdit;
{ The caret's line, or the selected lines, removed; the caret keeps its
  column on the line that takes their place. }
function DeleteLines(const AText: string; const AAnchor, ACaret: TLinePos): TLineEdit;
{ The caret's line, or the selected lines, moved past the line above
  (AUp) or below; the selection moves with them. }
function MoveLines(const AText: string; const AAnchor, ACaret: TLinePos; AUp: Boolean): TLineEdit;
{ Lines AFirst1..ALast1 and AFirst2..ALast2 (the first block above the
  second) change places, the lines between staying between; the selection,
  in either block, moves with it.  When the second block's last line does
  not end its code with a semicolon and the first's does (a statement
  list's last statement), the semicolon stays at the end of the pair. }
function SwapBlocks(const AText: string; AFirst1, ALast1, AFirst2, ALast2: Int;
  const AAnchor, ACaret: TLinePos): TLineEdit;

implementation

uses
  SysUtils, StrUtils;

function LinePos(ALine, ACol: Int): TLinePos;
begin
  Result.Line := ALine;
  Result.Col := ACol;
end;

function SplitText(const AText: string): TTextLines;
var
  I, Start, N: Int;
begin
  SetLength(Result, 0);
  N := 0;
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 10) then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(AText, Start, I - Start);
      N := N + 1;
      Start := I + 1;
    end;
end;

function Before(const A, B: TLinePos): Boolean;
begin
  Result := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Col < B.Col));
end;

{ The selection's start and end, and the lines it covers (a selection
  ending at a line's start does not take that line). }
procedure Span(const AAnchor, ACaret: TLinePos; out AStart, AEnd: TLinePos; out AFirst, ALast: Int);
begin
  AStart := AAnchor;
  AEnd := ACaret;
  if Before(AEnd, AStart) then
  begin
    AStart := ACaret;
    AEnd := AAnchor;
  end;
  AFirst := AStart.Line;
  ALast := AEnd.Line;
  if (ALast > AFirst) and (AEnd.Col = 0) then
    ALast := ALast - 1;
end;

function NoEdit(const AAnchor, ACaret: TLinePos): TLineEdit;
begin
  Result.Changed := False;
  Result.First := 0;
  Result.Last := -1;
  Result.Lines := TList<string>.Create();
  Result.Anchor := AAnchor;
  Result.Caret := ACaret;
end;

function Edit(AFirst, ALast: Int; ALines: TList<string>; const AAnchor, ACaret: TLinePos): TLineEdit;
begin
  Result.Changed := True;
  Result.First := AFirst;
  Result.Last := ALast;
  Result.Lines := ALines;
  Result.Anchor := AAnchor;
  Result.Caret := ACaret;
end;

{ Where AText ends when it starts at AStart. }
function EndOf(const AStart: TLinePos; const AText: string): TLinePos;
var
  I: Int;
begin
  Result := AStart;
  for I := 0 to Length(AText) - 1 do
    if AText[I] = 10 then
    begin
      Result.Line := Result.Line + 1;
      Result.Col := 0;
    end
    else
      Result.Col := Result.Col + 1;
end;

function DuplicateLines(const AText: string; const AAnchor, ACaret: TLinePos): TLineEdit;
var
  L, Parts: TTextLines;
  S, E: TLinePos;
  First, Last, I: Int;
  Block, Sel, Head: string;
  New: TList<string>;
begin
  L := SplitText(AText);
  Span(AAnchor, ACaret, S, E, First, Last);
  New := TList<string>.Create();
  if (S.Line = E.Line) and (S.Col = E.Col) then
  begin
    New.Add(L[S.Line]);
    New.Add(L[S.Line]);
    Exit(Edit(S.Line, S.Line, New, LinePos(AAnchor.Line + 1, AAnchor.Col), LinePos(ACaret.Line + 1, ACaret.Col)));
  end;
  { The block of whole lines from S to E, the selection in it, and the
    selected text again at its end. }
  Block := '';
  for I := S.Line to E.Line do
  begin
    if I > S.Line then
      Block := Block + #10;
    Block := Block + L[I];
  end;
  Head := '';
  for I := S.Line to E.Line - 1 do
    Head := Head + L[I] + #10;
  Head := Head + Copy(L[E.Line], 0, E.Col);
  Sel := Copy(Block, S.Col, Length(Head) - S.Col);
  Block := Head + Sel + Copy(Block, Length(Head), Length(Block) - Length(Head));
  Parts := SplitText(Block);
  for I := 0 to Length(Parts) - 1 do
    New.Add(Parts[I]);
  Result := Edit(S.Line, E.Line, New, E, EndOf(E, Sel));
end;

function DeleteLines(const AText: string; const AAnchor, ACaret: TLinePos): TLineEdit;
var
  L: TTextLines;
  S, E: TLinePos;
  First, Last, Col: Int;
  New: TList<string>;
begin
  L := SplitText(AText);
  Span(AAnchor, ACaret, S, E, First, Last);
  New := TList<string>.Create();
  Col := ACaret.Col;
  if Last + 1 < Length(L) then
  begin
    { The line below takes their place. }
    New.Add(L[Last + 1]);
    if Col > Length(L[Last + 1]) then
      Col := Length(L[Last + 1]);
    if (S.Line <> E.Line) then
      Col := 0;
    Exit(Edit(First, Last + 1, New, LinePos(First, Col), LinePos(First, Col)));
  end;
  if First > 0 then
  begin
    { The last lines: the line above stays, the caret on it. }
    New.Add(L[First - 1]);
    if Col > Length(L[First - 1]) then
      Col := Length(L[First - 1]);
    Exit(Edit(First - 1, Last, New, LinePos(First - 1, Col), LinePos(First - 1, Col)));
  end;
  New.Add('');
  Result := Edit(First, Last, New, LinePos(0, 0), LinePos(0, 0));
end;

function MoveLines(const AText: string; const AAnchor, ACaret: TLinePos; AUp: Boolean): TLineEdit;
var
  L: TTextLines;
  S, E: TLinePos;
  First, Last, I, D: Int;
  New: TList<string>;
begin
  L := SplitText(AText);
  Span(AAnchor, ACaret, S, E, First, Last);
  if (AUp and (First = 0)) or (not AUp and (Last + 1 >= Length(L))) then
    Exit(NoEdit(AAnchor, ACaret));
  New := TList<string>.Create();
  if AUp then
  begin
    for I := First to Last do
      New.Add(L[I]);
    New.Add(L[First - 1]);
    D := -1;
    Result := Edit(First - 1, Last, New, AAnchor, ACaret);
  end
  else
  begin
    New.Add(L[Last + 1]);
    for I := First to Last do
      New.Add(L[I]);
    D := 1;
    Result := Edit(First, Last + 1, New, AAnchor, ACaret);
  end;
  Result.Anchor.Line := Result.Anchor.Line + D;
  Result.Caret.Line := Result.Caret.Line + D;
end;

{ Where a line's code ends: before trailing blanks and a // comment (not
  one inside a string). }
function CodeEnd(const ALine: string): Int;
var
  I: Int;
  Quoted: Boolean;
begin
  Result := Length(ALine);
  Quoted := False;
  I := 0;
  while I < Length(ALine) do
  begin
    if ALine[I] = 39 then
      Quoted := not Quoted
    else if not Quoted and (ALine[I] = 47) and (I + 1 < Length(ALine)) and (ALine[I + 1] = 47) then
    begin
      Result := I;
      Break;
    end;
    I := I + 1;
  end;
  while (Result > 0) and ((ALine[Result - 1] = 32) or (ALine[Result - 1] = 9)) do
    Result := Result - 1;
end;

function EndsWithSemicolon(const ALine: string): Boolean;
var
  E: Int;
begin
  E := CodeEnd(ALine);
  Result := (E > 0) and (ALine[E - 1] = 59);
end;

function AddSemicolon(const ALine: string): string;
var
  E: Int;
begin
  E := CodeEnd(ALine);
  Result := Copy(ALine, 0, E) + ';' + Copy(ALine, E, Length(ALine) - E);
end;

function DropSemicolon(const ALine: string): string;
var
  E: Int;
begin
  E := CodeEnd(ALine);
  Result := Copy(ALine, 0, E - 1) + Copy(ALine, E, Length(ALine) - E);
end;

function SwapBlocks(const AText: string; AFirst1, ALast1, AFirst2, ALast2: Int;
  const AAnchor, ACaret: TLinePos): TLineEdit;
var
  L: TTextLines;
  A, B, Mid: TList<string>;
  New: TList<string>;
  I, Shift1, Shift2: Int;

  function Moved(const P: TLinePos): TLinePos;
  begin
    Result := P;
    if (P.Line >= AFirst1) and (P.Line <= ALast1) then
      Result.Line := P.Line + Shift1
    else if (P.Line >= AFirst2) and (P.Line <= ALast2) then
      Result.Line := P.Line + Shift2;
  end;

begin
  L := SplitText(AText);
  A := TList<string>.Create();
  B := TList<string>.Create();
  Mid := TList<string>.Create();
  for I := AFirst1 to ALast1 do
    A.Add(L[I]);
  for I := ALast1 + 1 to AFirst2 - 1 do
    Mid.Add(L[I]);
  for I := AFirst2 to ALast2 do
    B.Add(L[I]);
  if not EndsWithSemicolon(B[B.Count - 1]) and EndsWithSemicolon(A[A.Count - 1]) then
  begin
    B[B.Count - 1] := AddSemicolon(B[B.Count - 1]);
    A[A.Count - 1] := DropSemicolon(A[A.Count - 1]);
  end;
  New := TList<string>.Create();
  New.AddRange(B);
  New.AddRange(Mid);
  New.AddRange(A);
  { The second block now starts at AFirst1; the first after the middle. }
  Shift2 := AFirst1 - AFirst2;
  Shift1 := (AFirst1 + B.Count + Mid.Count) - AFirst1;
  Result := Edit(AFirst1, ALast2, New, Moved(AAnchor), Moved(ACaret));
end;

end.
