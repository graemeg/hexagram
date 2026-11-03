{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Debug Adapter Protocol framing: each message is a JSON body after a
  "Content-Length: N" header (N in bytes) and a blank line.  TDapDecoder
  takes the adapter's output in whatever pieces it arrives and hands out
  complete bodies. }

unit hx.core.dap;

interface

type
  TDapDecoder = class
  private
    FBuffer: string;
  public
    procedure Feed(const AChunk: string);
    { The next complete body; False until one has fully arrived. }
    function Next(out ABody: string): Boolean;
  end;

function DapEncode(const ABody: string): string;

implementation

uses
  SysUtils, hx.core.text;

function DapEncode(const ABody: string): string;
begin
  Result := 'Content-Length: ' + IntToStr(Length(ABody)) + #13#10#13#10 + ABody;
end;

procedure TDapDecoder.Feed(const AChunk: string);
begin
  FBuffer := FBuffer + AChunk;
end;

function TDapDecoder.Next(out ABody: string): Boolean;
var
  HeaderEnd, Len, Start, LineEnd: Int;
  Headers, Line: string;
begin
  ABody := '';
  Result := False;
  HeaderEnd := Pos(#13#10#13#10, FBuffer);
  if HeaderEnd < 0 then
    Exit;
  Headers := Copy(FBuffer, 0, HeaderEnd);
  Len := -1;
  Start := 0;
  while Start < Length(Headers) do
  begin
    LineEnd := Pos(#13#10, Copy(Headers, Start, Length(Headers) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Headers) - Start;
    Line := Copy(Headers, Start, LineEnd);
    if StartsWith(LowerCase(Line), 'content-length:') then
      Len := StrToIntDef(Trim(Copy(Line, 15, Length(Line) - 15)), -1);
    Start := Start + LineEnd + 2;
  end;
  if Len < 0 then
  begin
    { No length: drop the header block rather than stall for ever. }
    FBuffer := Copy(FBuffer, HeaderEnd + 4, Length(FBuffer) - HeaderEnd - 4);
    Exit;
  end;
  if Length(FBuffer) < HeaderEnd + 4 + Len then
    Exit;
  ABody := Copy(FBuffer, HeaderEnd + 4, Len);
  FBuffer := Copy(FBuffer, HeaderEnd + 4 + Len, Length(FBuffer) - HeaderEnd - 4 - Len);
  Result := True;
end;

end.
