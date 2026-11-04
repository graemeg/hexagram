{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Fuzzy matching for Search Everywhere, Go to File, Go to Class and Find
  Action.  Tiers from Maximus's file finder (same author), best first:
  exact, prefix, word starts (CamelHumps and segments after . _ - / or a
  space: "cwcode" finds cui.widgets.codeedit), substring, subsequence.
  Case is ignored for matching and used for word starts.  Within a tier a
  shorter text scores higher.  Positions are byte offsets in AText, for
  highlighting. }

unit hx.core.fuzzy;

interface

type
  TMatchPositions = array of Int;

function FuzzyMatch(const APattern, AText: string; out AScore: Int; out APositions: TMatchPositions): Boolean;

implementation

uses
  SysUtils;

const
  ScoreExact = 1000;
  ScorePrefix = 800;
  ScoreWordStart = 600;
  ScoreSubstring = 400;
  ScoreSubsequence = 200;
  LengthBonusMax = 100;

function IsUpper(B: Int): Boolean;
begin
  Result := (B >= 65) and (B <= 90);
end;

function IsLower(B: Int): Boolean;
begin
  Result := (B >= 97) and (B <= 122);
end;

function IsDigit(B: Int): Boolean;
begin
  Result := (B >= 48) and (B <= 57);
end;

function IsSeparator(B: Int): Boolean;
begin
  Result := (B = 46) or (B = 95) or (B = 45) or (B = 47) or (B = 32);
end;

function IsWordStart(const AText: string; AIndex: Int): Boolean;
var
  C, P: Int;
begin
  if AIndex = 0 then
    Exit(True);
  C := AText[AIndex];
  P := AText[AIndex - 1];
  Result := IsSeparator(P) or (IsLower(P) and IsUpper(C)) or (IsDigit(C) and not IsDigit(P)) or
    (IsDigit(P) and not IsDigit(C) and not IsSeparator(C)) or
    { The last capital of a run, before a lower-case letter: TShape's S. }
    (IsUpper(P) and IsUpper(C) and (AIndex + 1 < Length(AText)) and IsLower(AText[AIndex + 1]));
end;

{ Match ALower[APi..] in the text from ATi on, each character either at a
  word start or right after the previous match. }
function WordMatch(const APattern, AText, ALower: string; APi, ATi, ALast: Int;
  var APositions: TMatchPositions): Boolean;
var
  J: Int;
begin
  if APi >= Length(APattern) then
    Exit(True);
  for J := ATi to Length(ALower) - 1 do
    if (ALower[J] = APattern[APi]) and (IsWordStart(AText, J) or ((ALast >= 0) and (J = ALast + 1))) then
    begin
      APositions[APi] := J;
      if WordMatch(APattern, AText, ALower, APi + 1, J + 1, J, APositions) then
        Exit(True);
    end;
  Result := False;
end;

function LengthBonus(const AText: string): Int;
begin
  Result := LengthBonusMax - Length(AText);
  if Result < 0 then
    Result := 0;
end;

function FuzzyMatch(const APattern, AText: string; out AScore: Int; out APositions: TMatchPositions): Boolean;
var
  P, T: string;
  I, J, K: Int;
begin
  SetLength(APositions, 0);
  AScore := 0;
  if APattern = '' then
    Exit(True);
  P := LowerCase(APattern);
  T := LowerCase(AText);
  if Length(P) > Length(T) then
    Exit(False);
  SetLength(APositions, Length(P));
  Result := True;
  if P = T then
  begin
    for I := 0 to Length(P) - 1 do
      APositions[I] := I;
    AScore := ScoreExact + LengthBonus(AText);
    Exit;
  end;
  if Copy(T, 0, Length(P)) = P then
  begin
    for I := 0 to Length(P) - 1 do
      APositions[I] := I;
    AScore := ScorePrefix + LengthBonus(AText);
    Exit;
  end;
  if WordMatch(P, AText, T, 0, 0, -1, APositions) then
  begin
    AScore := ScoreWordStart + LengthBonus(AText);
    Exit;
  end;
  K := Pos(P, T);
  if K >= 0 then
  begin
    for I := 0 to Length(P) - 1 do
      APositions[I] := K + I;
    AScore := ScoreSubstring + LengthBonus(AText);
    Exit;
  end;
  J := 0;
  for I := 0 to Length(T) - 1 do
    if (J < Length(P)) and (T[I] = P[J]) then
    begin
      APositions[J] := I;
      J := J + 1;
    end;
  if J = Length(P) then
  begin
    AScore := ScoreSubsequence + LengthBonus(AText);
    Exit;
  end;
  SetLength(APositions, 0);
  Result := False;
end;

end.
