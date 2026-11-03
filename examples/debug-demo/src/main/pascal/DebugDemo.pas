{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ A small program to try the debugger on: set a breakpoint in Sum, run it
  under Debug (Shift+F9), step and look at the variables. }

program DebugDemo;

function Sum(ACount: Int): Int;
var
  I, Total: Int;
begin
  Total := 0;
  for I := 1 to ACount do
    Total := Total + I;
  Result := Total;
end;

var
  N, Answer: Int;
begin
  N := 4;
  Answer := Sum(N);
  WriteLn('Sum of 1..', N, ' is ', Answer);
end.
