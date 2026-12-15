{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}

{ Pure path arithmetic on '/'-separated strings (no file system access).
  Used by the domain to resolve PasBuild's relative paths; adapters convert
  to and from native separators when Windows arrives. }

unit hx.core.paths;

interface

type
  TPathSegments = array of string;

{ ABase joined with ARelative; an absolute ARelative is returned as is. }
function JoinPath(const ABase, ARelative: string): string;
{ The directory part of APath ('' when APath has no directory part). }
function ParentDir(const APath: string): string;
{ The last segment of APath, ignoring a trailing separator. }
function BaseName(const APath: string): string;
function IsAbsolutePath(const APath: string): Boolean;
{ Removes '.' segments, empty segments and resolvable '..' segments. }
function NormalisePath(const APath: string): string;
{ The non-empty segments of APath. }
function PathSegments(const APath: string): TPathSegments;
{ How many leading directories the directories of APath and AOther share
  (the root counts as one): nearness, for a unit several modules declare. }
function SharedDirs(const APath, AOther: string): Int;
{ APath names a picture the image viewer shows (PNG, JPEG, BMP, WebP,
  HVIF), by its extension in any case.  SVG is not: it opens as XML. }
function IsImagePath(const APath: string): Boolean;

implementation

uses
  SysUtils;

const
  Sep = 47;  { '/' }

function StripTrailingSep(const APath: string): string;
begin
  Result := APath;
  while (Length(Result) > 1) and (Result[Length(Result) - 1] = Sep) do
    Result := Copy(Result, 0, Length(Result) - 1);
end;

function JoinPath(const ABase, ARelative: string): string;
begin
  if ARelative = '' then
    Exit(ABase);
  if (ABase = '') or IsAbsolutePath(ARelative) then
    Exit(ARelative);
  if ABase[Length(ABase) - 1] = Sep then
    Result := ABase + ARelative
  else
    Result := ABase + '/' + ARelative;
end;

function LastSep(const S: string): Int;
var
  I: Int;
begin
  for I := Length(S) - 1 downto 0 do
    if S[I] = Sep then
      Exit(I);
  Result := -1;
end;

function ParentDir(const APath: string): string;
var
  P: string;
  I: Int;
begin
  P := StripTrailingSep(APath);
  I := LastSep(P);
  if I < 0 then
    Exit('');
  if I = 0 then
    Exit('/');
  Result := Copy(P, 0, I);
end;

function BaseName(const APath: string): string;
var
  P: string;
  I: Int;
begin
  P := StripTrailingSep(APath);
  I := LastSep(P);
  Result := Copy(P, I + 1, Length(P) - I - 1);
end;

function IsAbsolutePath(const APath: string): Boolean;
begin
  Result := (Length(APath) > 0) and (APath[0] = Sep);
end;

function PathSegments(const APath: string): TPathSegments;
var
  I, Start, N: Int;
begin
  SetLength(Result, 0);
  N := 0;
  Start := 0;
  for I := 0 to Length(APath) do
    if (I = Length(APath)) or (APath[I] = Sep) then
    begin
      if I > Start then
      begin
        SetLength(Result, N + 1);
        Result[N] := Copy(APath, Start, I - Start);
        N := N + 1;
      end;
      Start := I + 1;
    end;
end;

function SharedDirs(const APath, AOther: string): Int;
var
  I, N: Int;
begin
  Result := 0;
  N := Length(APath);
  if Length(AOther) < N then
    N := Length(AOther);
  for I := 0 to N - 1 do
  begin
    if APath[I] <> AOther[I] then
      Exit;
    if APath[I] = Sep then
      Result := Result + 1;
  end;
end;

function NormalisePath(const APath: string): string;
var
  Parts, Kept: TPathSegments;
  I, N: Int;
  Absolute: Boolean;
begin
  Absolute := IsAbsolutePath(APath);
  Parts := PathSegments(APath);
  SetLength(Kept, Length(Parts));
  N := 0;
  for I := 0 to Length(Parts) - 1 do
  begin
    if Parts[I] = '.' then
      Continue;
    if Parts[I] = '..' then
    begin
      if (N > 0) and (Kept[N - 1] <> '..') then
        N := N - 1
      else if not Absolute then
      begin
        Kept[N] := '..';
        N := N + 1;
      end;
      Continue;
    end;
    Kept[N] := Parts[I];
    N := N + 1;
  end;
  Result := '';
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      Result := Result + '/';
    Result := Result + Kept[I];
  end;
  if Absolute then
    Result := '/' + Result
  else if Result = '' then
    Result := '.';
end;

function IsImagePath(const APath: string): Boolean;
var
  N, E: string;
  I, Dot: Int;
begin
  N := BaseName(APath);
  Dot := -1;
  for I := Length(N) - 1 downto 0 do
    if N[I] = 46 then
    begin
      Dot := I;
      Break;
    end;
  if Dot < 0 then
    Exit(False);
  E := LowerCase(Copy(N, Dot + 1, Length(N) - Dot - 1));
  Result := (E = 'png') or (E = 'jpg') or (E = 'jpeg') or (E = 'bmp') or (E = 'webp') or (E = 'hvif');
end;

end.
