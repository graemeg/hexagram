{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Text as lines: SplitLines takes a final line break to end the last line,
  as an editor counts lines, where StrUtils.SplitLines starts an empty one
  after it.  Other string helpers come from StrUtils. }

unit hx.core.text;

interface

uses
  Generics.Collections;

{ The lines of AText (LF or CRLF), without their line ends. }
function SplitLines(const AText: string): TList<string>;

implementation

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

end.
