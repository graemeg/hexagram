{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Find in Files (docs/plan.adoc, Ctrl+Shift+F): plain-text search over a
  list of files, with case sensitivity and whole words.  An overlay
  supplies the text of unsaved editors, which wins over the disk.  Lines
  and columns are 0-based; columns are byte offsets. }

unit hx.core.search;

interface

uses
  Generics.Collections, hx.core.files;

type
  TSearchOptions = record
    CaseSensitive: Boolean;
    WholeWords: Boolean;
  end;

  TSearchHit = record
    Path: string;
    Line, Col, Length: Int;
    LineText: string;
  end;

  { True with AText when APath has an unsaved editor. }
  TTextOverlay = reference to function(const APath: string; out AText: string): Boolean;

function SearchOptions(ACaseSensitive, AWholeWords: Boolean): TSearchOptions;
function SearchFiles(AFs: IFileSystem; AFiles: TList<string>; const APattern: string;
  const AOptions: TSearchOptions; AOverlay: TTextOverlay; ALimit: Int): TList<TSearchHit>;
{ The hits in one text (for highlighting in an open editor too). }
procedure SearchText(const APath, AText, APattern: string; const AOptions: TSearchOptions;
  AHits: TList<TSearchHit>; ALimit: Int);

implementation

uses
  SysUtils;

function SearchOptions(ACaseSensitive, AWholeWords: Boolean): TSearchOptions;
begin
  Result.CaseSensitive := ACaseSensitive;
  Result.WholeWords := AWholeWords;
end;

function IsWordByte(B: Int): Boolean;
begin
  Result := ((B >= 48) and (B <= 57)) or ((B >= 65) and (B <= 90)) or ((B >= 97) and (B <= 122)) or
    (B = 95) or (B >= 128);
end;

procedure SearchText(const APath, AText, APattern: string; const AOptions: TSearchOptions;
  AHits: TList<TSearchHit>; ALimit: Int);
var
  Line, Hay, Pat: string;
  Start, I, LineNo, At, From, E: Int;
  H: TSearchHit;
  Ok: Boolean;
begin
  if APattern = '' then
    Exit;
  if AOptions.CaseSensitive then
    Pat := APattern
  else
    Pat := LowerCase(APattern);
  LineNo := 0;
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 10) then
    begin
      E := I;
      if (E > Start) and (AText[E - 1] = 13) then
        E := E - 1;
      Line := Copy(AText, Start, E - Start);
      if AOptions.CaseSensitive then
        Hay := Line
      else
        Hay := LowerCase(Line);
      From := 0;
      while From <= Length(Hay) - Length(Pat) do
      begin
        At := Pos(Pat, Copy(Hay, From, Length(Hay) - From));
        if At < 0 then
          Break;
        At := At + From;
        Ok := True;
        if AOptions.WholeWords then
          Ok := ((At = 0) or not IsWordByte(Hay[At - 1])) and
            ((At + Length(Pat) >= Length(Hay)) or not IsWordByte(Hay[At + Length(Pat)]));
        if Ok then
        begin
          if AHits.Count >= ALimit then
            Exit;
          H.Path := APath;
          H.Line := LineNo;
          H.Col := At;
          H.Length := Length(Pat);
          H.LineText := Line;
          AHits.Add(H);
        end;
        From := At + 1;
      end;
      LineNo := LineNo + 1;
      Start := I + 1;
    end;
end;

function SearchFiles(AFs: IFileSystem; AFiles: TList<string>; const APattern: string;
  const AOptions: TSearchOptions; AOverlay: TTextOverlay; ALimit: Int): TList<TSearchHit>;
var
  I: Int;
  Text: string;
begin
  Result := TList<TSearchHit>.Create();
  for I := 0 to AFiles.Count - 1 do
  begin
    if Result.Count >= ALimit then
      Exit;
    if (AOverlay = nil) or not AOverlay(AFiles[I], Text) then
    begin
      try
        Text := AFs.ReadText(AFiles[I]);
      except
        on E: EFileError do
          Continue;
      end;
    end;
    SearchText(AFiles[I], Text, APattern, AOptions, Result, ALimit);
  end;
end;

end.
