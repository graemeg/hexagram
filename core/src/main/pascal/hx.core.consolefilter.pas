{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The debug adapter's stderr carries the program's output together with
  the adapter's own diagnostics ("[INFO] Stepped to line: …", "#0  main at
  Main.pas:19").  TConsoleFilter keeps the program's output and the
  adapter's errors, and drops the rest, a line at a time.  Text arrives in
  arbitrary pieces: a partial line is held back only while it could still
  become an adapter line, so a prompt the program writes without a line
  break shows at once. }

unit hx.core.consolefilter;

interface

type
  TConsoleFilter = class
  private
    { The start of a line that may be an adapter line. }
    FPending: string;
    { Part of the current line has been shown: the rest of it is too. }
    FInLine: Boolean;
  public
    { The part of AChunk to show. }
    function Feed(const AChunk: string): string;
    { What is still held back (the output ended mid-line). }
    function Flush(): string;
  end;

{ ALine (without its line break) is one of the adapter's diagnostics. }
function IsAdapterLine(const ALine: string): Boolean;

implementation

uses
  SysUtils, hx.core.text;

const
  Tags: array[0..2] of string = ('[INFO] ', '[DEBUG] ', '[WARN] ');

function IsDigit(B: Byte): Boolean;
begin
  Result := (B >= Ord('0')) and (B <= Ord('9'));
end;

{ How much of ALine matches the frame line prefix "#<digits>  ": the
  length matched when all of ALine fits it (it may still become one), -1
  when it cannot be one; Length(ALine) or more when it is one. }
function FrameState(const ALine: string; out AComplete: Boolean): Boolean;
var
  I, Spaces: Int;
begin
  AComplete := False;
  Result := False;
  if (Length(ALine) = 0) or (ALine[0] <> Ord('#')) then
    Exit;
  I := 1;
  while (I < Length(ALine)) and IsDigit(ALine[I]) do
    Inc(I);
  if I = Length(ALine) then
    Exit(True);                 { "#", "#12": may become one }
  if I = 1 then
    Exit;                       { no digits }
  Spaces := 0;
  while (I < Length(ALine)) and (Spaces < 2) and (ALine[I] = Ord(' ')) do
  begin
    Inc(I);
    Inc(Spaces);
  end;
  if Spaces = 2 then
  begin
    AComplete := True;
    Exit(True);
  end;
  Result := I = Length(ALine);  { "#0 ": may become one }
end;

function IsAdapterLine(const ALine: string): Boolean;
var
  T: string;
  Complete: Boolean;
begin
  for T in Tags do
    if StartsWith(ALine, T) then
      Exit(True);
  Result := FrameState(ALine, Complete) and Complete;
end;

{ AText, the start of a line, may still become an adapter line. }
function MayBecomeAdapterLine(const AText: string): Boolean;
var
  T: string;
  Complete: Boolean;
begin
  for T in Tags do
    if StartsWith(T, AText) or StartsWith(AText, T) then
      Exit(True);
  Result := FrameState(AText, Complete);
end;

function TConsoleFilter.Feed(const AChunk: string): string;
var
  Buf, Line, Bare: string;
  I: Int;
begin
  Result := '';
  Buf := FPending + AChunk;
  FPending := '';
  while Buf <> '' do
  begin
    I := Pos(#10, Buf);
    if I < 0 then
    begin
      if FInLine or not MayBecomeAdapterLine(Buf) then
      begin
        Result := Result + Buf;
        FInLine := True;
      end
      else
        FPending := Buf;
      Exit;
    end;
    Line := Copy(Buf, 0, I + 1);
    Buf := Copy(Buf, I + 1, Length(Buf) - I - 1);
    if FInLine then
    begin
      Result := Result + Line;
      FInLine := False;
      Continue;
    end;
    Bare := Copy(Line, 0, Length(Line) - 1);
    if EndsWith(Bare, #13) then
      Bare := Copy(Bare, 0, Length(Bare) - 1);
    if not IsAdapterLine(Bare) then
      Result := Result + Line;
  end;
end;

function TConsoleFilter.Flush(): string;
begin
  Result := FPending;
  FPending := '';
  FInLine := False;
end;

end.
