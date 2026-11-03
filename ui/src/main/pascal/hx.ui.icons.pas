{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Hexagram's icons (HVIF, see tools/icons/import-icons.sh), parsed once
  and cached; the dark variants are used with a dark theme. }

unit hx.ui.icons;

interface

uses
  cui.graphics.hvif;

{ The icon AName ('folder', 'run', ...), or nil. }
function Icon(const AName: string): THvifIcon;
{ The icon for a file name, by its extension. }
function FileIcon(const AFileName: string): THvifIcon;
function FileIconName(const AFileName: string): string;
procedure UseDarkIcons(ADark: Boolean);

implementation

uses
  SysUtils, Generics.Collections, cui.core.bytes, hx.ui.icondata;

var
  Cache: TDictionary<string, THvifIcon>;
  Dark: Boolean;

procedure UseDarkIcons(ADark: Boolean);
begin
  Dark := ADark;
end;

function Icon(const AName: string): THvifIcon;
var
  Key: string;
  B: TBytes;
begin
  if Cache = nil then
    Cache := TDictionary<string, THvifIcon>.Create();
  Key := AName;
  if Dark then
    Key := Key + ':dark';
  if Cache.TryGetValue(Key, Result) then
    Exit;
  B := IconData(AName, Dark);
  if Length(B) = 0 then
    Exit(nil);
  try
    Result := THvifIcon.Parse(B);
  except
    on E: EHvifError do
      Result := nil;
  end;
  Cache[Key] := Result;
end;

function Extension(const AFileName: string): string;
var
  I: Int;
begin
  Result := '';
  for I := Length(AFileName) - 1 downto 0 do
  begin
    if AFileName[I] = 47 then
      Exit;
    if AFileName[I] = 46 then
      Exit(LowerCase(Copy(AFileName, I + 1, Length(AFileName) - I - 1)));
  end;
end;

function FileIconName(const AFileName: string): string;
var
  E: string;
begin
  E := Extension(AFileName);
  if (E = 'pas') or (E = 'pp') or (E = 'inc') or (E = 'lpr') or (E = 'dpr') then Result := 'pascal'
  else if (E = 'xml') or (E = 'html') or (E = 'htm') or (E = 'xsd') then Result := 'html'
  else if E = 'json' then Result := 'json'
  else if (E = 'md') or (E = 'adoc') or (E = 'asciidoc') then Result := 'markdown'
  else if (E = 'sh') or (E = 'bash') or (E = 'zsh') then Result := 'shell'
  else if (E = 'txt') or (E = 'log') then Result := 'text'
  else if (E = 'cfg') or (E = 'ini') or (E = 'conf') or (E = 'keymap') or (E = 'toml') or (E = 'yaml') or
    (E = 'yml') then Result := 'config'
  else if E = 'properties' then Result := 'properties'
  else if (E = 'png') or (E = 'jpg') or (E = 'jpeg') or (E = 'gif') or (E = 'svg') or (E = 'hvif') or
    (E = 'bmp') then Result := 'image'
  else if (E = 'zip') or (E = 'gz') or (E = 'tgz') or (E = 'bz2') or (E = 'xz') or (E = 'tar') then
    Result := 'archive'
  else if (E = 'patch') or (E = 'diff') then Result := 'patch'
  else if (E = 'c') or (E = 'h') then Result := 'c'
  else
    Result := 'unknown';
end;

function FileIcon(const AFileName: string): THvifIcon;
begin
  Result := Icon(FileIconName(AFileName));
end;

end.
