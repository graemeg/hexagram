{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Find and replace in one text (Ctrl+F, Ctrl+R): stepping through the hits
  of SearchText from a position, and replacing them.  Hits are in document
  order, as SearchText produces them; positions are 0-based lines and byte
  columns. }

unit hx.core.findinfile;

interface

uses
  Generics.Collections, hx.core.search;

{ The hit to go to from ALine, ACol: forwards, the first starting at or
  after it; backwards, the last starting before it.  Both wrap round the
  text; -1 when there are no hits. }
function NextHit(AHits: TList<TSearchHit>; ALine, ACol: Int; AForward: Boolean): Int;
{ The hit covering exactly the range AStartLine:AStartCol to AEndLine:AEndCol
  (a selection), or -1. }
function HitAt(AHits: TList<TSearchHit>; AStartLine, AStartCol, AEndLine, AEndCol: Int): Int;
{ AText with every hit replaced by AReplacement. }
function ReplaceHits(const AText: string; AHits: TList<TSearchHit>; const AReplacement: string): string;

implementation

function Before(const H: TSearchHit; ALine, ACol: Int): Boolean;
begin
  Result := (H.Line < ALine) or ((H.Line = ALine) and (H.Col < ACol));
end;

function NextHit(AHits: TList<TSearchHit>; ALine, ACol: Int; AForward: Boolean): Int;
var
  I: Int;
begin
  if AHits.Count = 0 then
    Exit(-1);
  if AForward then
  begin
    for I := 0 to AHits.Count - 1 do
      if not Before(AHits[I], ALine, ACol) then
        Exit(I);
    Result := 0;
  end
  else
  begin
    for I := AHits.Count - 1 downto 0 do
      if Before(AHits[I], ALine, ACol) then
        Exit(I);
    Result := AHits.Count - 1;
  end;
end;

function HitAt(AHits: TList<TSearchHit>; AStartLine, AStartCol, AEndLine, AEndCol: Int): Int;
var
  I: Int;
  H: TSearchHit;
begin
  if AStartLine <> AEndLine then
    Exit(-1);
  for I := 0 to AHits.Count - 1 do
  begin
    H := AHits[I];
    if (H.Line = AStartLine) and (H.Col = AStartCol) and (H.Col + H.Length = AEndCol) then
      Exit(I);
  end;
  Result := -1;
end;

function ReplaceHits(const AText: string; AHits: TList<TSearchHit>; const AReplacement: string): string;
var
  LineNo, LineStart, Done, I, K, At: Int;
begin
  Result := '';
  Done := 0;
  LineNo := 0;
  LineStart := 0;
  I := 0;
  for K := 0 to AHits.Count - 1 do
  begin
    { Advance to the hit's line. }
    while LineNo < AHits[K].Line do
    begin
      while (I < Length(AText)) and (AText[I] <> 10) do
        I := I + 1;
      I := I + 1;
      LineNo := LineNo + 1;
      LineStart := I;
    end;
    At := LineStart + AHits[K].Col;
    Result := Result + Copy(AText, Done, At - Done) + AReplacement;
    Done := At + AHits[K].Length;
  end;
  Result := Result + Copy(AText, Done, Length(AText) - Done);
end;

end.
