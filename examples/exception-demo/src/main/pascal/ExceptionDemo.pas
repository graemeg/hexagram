{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ A small program to try Run > Stop on Raised Exceptions on: run it under
  Debug (Shift+F9) and the debugger stops at the raise in Check, although
  the main block catches the exception. }

program ExceptionDemo;

uses
  SysUtils;

procedure Check(AValue: Int);
begin
  if AValue > 2 then
    raise Exception.Create('too big: ' + IntToStr(AValue));
  WriteLn('ok ', AValue);
end;

var
  I: Int;
begin
  for I := 1 to 3 do
    try
      Check(I);
    except
      on E: Exception do
        WriteLn('caught ', E.Message);
    end;
end.
