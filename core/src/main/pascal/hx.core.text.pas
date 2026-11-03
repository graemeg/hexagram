{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ String helpers the stdlib lacks (docs/upstream-gaps.adoc, B5). }

unit hx.core.text;

interface

uses
  Generics.Collections;

{ AText with every occurrence of AFrom replaced by ATo. }
function ReplaceAll(const AText, AFrom, ATo: string): string;
{ The lines of AText (LF or CRLF), without their line ends. }
function SplitLines(const AText: string): TList<string>;
function StartsWith(const AText, APrefix: string): Boolean;
function EndsWith(const AText, ASuffix: string): Boolean;

implementation

function ReplaceAll(const AText, AFrom, ATo: string): string;
var
  I, J: Int;
  Match: Boolean;
begin
  if AFrom = '' then
    Exit(AText);
  Result := '';
  I := 0;
  while I < Length(AText) do
  begin
    Match := I + Length(AFrom) <= Length(AText);
    if Match then
      for J := 0 to Length(AFrom) - 1 do
        if AText[I + J] <> AFrom[J] then
        begin
          Match := False;
          Break;
        end;
    if Match then
    begin
      Result := Result + ATo;
      I := I + Length(AFrom);
    end
    else
    begin
      Result := Result + Copy(AText, I, 1);
      I := I + 1;
    end;
  end;
end;

function SplitLines(const AText: string): TList<string>;
var
  I, Start, E: Int;
begin
  Result := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 10) then
    begin
      E := I;
      if (E > Start) and (AText[E - 1] = 13) then
        E := E - 1;
      if (I < Length(AText)) or (Start < Length(AText)) then
        Result.Add(Copy(AText, Start, E - Start));
      Start := I + 1;
    end;
end;

function StartsWith(const AText, APrefix: string): Boolean;
begin
  Result := Copy(AText, 0, Length(APrefix)) = APrefix;
end;

function EndsWith(const AText, ASuffix: string): Boolean;
begin
  Result := (Length(AText) >= Length(ASuffix)) and
    (Copy(AText, Length(AText) - Length(ASuffix), Length(ASuffix)) = ASuffix);
end;

end.
