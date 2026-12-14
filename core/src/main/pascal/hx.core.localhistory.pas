{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Local History (docs/plan.adoc, Phase 5): the texts a file had, kept by
  the IDE whatever the version control says.

  Each file has a directory under the history directory, named by a hash
  of its path, holding an index and one text per revision:

    <dir>/<hash>/index      path<TAB><file path>
                            <id><TAB><time ms><TAB><caption>, oldest first
    <dir>/<hash>/<id>.txt   the revision's text

  A revision equal to the newest one is not kept again.  Revisions older
  than the days to keep, and the oldest beyond the most kept per file, are
  dropped when a revision is added; the newest always stays. }

unit hx.core.localhistory;

interface

uses
  Generics.Collections, hx.core.files;

type
  TRevision = record
    Id: Int;
    { Milliseconds since the Unix epoch. }
    Time: Int64;
    { What made it: Saved, External change, Before revert, ... }
    Caption: string;
  end;

  TRecentChange = record
    Path: string;
    Revision: TRevision;
  end;

  TLocalHistory = class
  private
    FFs: IFileSystem;
    FDir: string;
    FKeepDays: Int;
    FMaxPerFile: Int;
    function IndexPath(const APath: string): string;
    function BlobPath(const APath: string; AId: Int): string;
    { The revisions in an index file, oldest first, and the path it is for. }
    function LoadIndex(const AIndexPath: string; out APath: string): TList<TRevision>;
    function Load(const APath: string): TList<TRevision>;
    procedure Save(const APath: string; ARevisions: TList<TRevision>);
  public
    constructor Create(AFs: IFileSystem; const ADir: string; AKeepDays: Int = 5; AMaxPerFile: Int = 50);
    { The directory holding APath's revisions. }
    function DirOf(const APath: string): string;
    { Keeps AText as APath's newest revision; False when it equals the
      newest already kept. }
    function Add(const APath, AText, ACaption: string; ATime: Int64): Boolean;
    { Newest first. }
    function Revisions(const APath: string): TList<TRevision>;
    { Raises EFileError when the revision's text is gone. }
    function TextOf(const APath: string; const ARevision: TRevision): string;
    { The newest revisions of every file, newest first, at most ALimit. }
    function RecentChanges(ALimit: Int): TList<TRecentChange>;
  end;

implementation

uses
  SysUtils, hx.core.paths, hx.core.diff;

const
  DayMs = Int64(24 * 60 * 60 * 1000);

function PathHash(const APath: string): string;
const
  Digits = '0123456789abcdef';
var
  H: UInt64;
  I: Int;
begin
  H := 14695981039346656037;
  for I := 0 to Length(APath) - 1 do
    H := (H xor APath[I]) * 1099511628211;
  Result := '';
  for I := 0 to 15 do
  begin
    Result := Copy(Digits, Int(H and 15), 1) + Result;
    H := H shr 4;
  end;
end;

{ ACaption on one line, without tabs. }
function OneLine(const ACaption: string): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to Length(ACaption) - 1 do
    if (ACaption[I] = 9) or (ACaption[I] = 10) or (ACaption[I] = 13) then
      Result := Result + ' '
    else
      Result := Result + Copy(ACaption, I, 1);
end;

{ The text before the first tab of ALine, the rest left in ALine. }
function NextField(var ALine: string): string;
var
  At: Int;
begin
  At := Pos(#9, ALine);
  if At < 0 then
  begin
    Result := ALine;
    ALine := '';
    Exit;
  end;
  Result := Copy(ALine, 0, At);
  ALine := Copy(ALine, At + 1, Length(ALine) - At - 1);
end;

constructor TLocalHistory.Create(AFs: IFileSystem; const ADir: string; AKeepDays: Int = 5; AMaxPerFile: Int = 50);
begin
  FFs := AFs;
  FDir := ADir;
  FKeepDays := AKeepDays;
  FMaxPerFile := AMaxPerFile;
end;

function TLocalHistory.DirOf(const APath: string): string;
begin
  Result := JoinPath(FDir, PathHash(APath));
end;

function TLocalHistory.IndexPath(const APath: string): string;
begin
  Result := JoinPath(DirOf(APath), 'index');
end;

function TLocalHistory.BlobPath(const APath: string; AId: Int): string;
begin
  Result := JoinPath(DirOf(APath), IntToStr(AId) + '.txt');
end;

function TLocalHistory.LoadIndex(const AIndexPath: string; out APath: string): TList<TRevision>;
var
  Lines: TList<string>;
  Line, Field: string;
  R: TRevision;
  I: Int;
begin
  Result := TList<TRevision>.Create();
  APath := '';
  if not FFs.Exists(AIndexPath) then
    Exit;
  try
    Lines := SplitLines(FFs.ReadText(AIndexPath));
  except
    on E: EFileError do
      Exit;
  end;
  for I := 0 to Lines.Count - 1 do
  begin
    Line := Lines[I];
    Field := NextField(Line);
    if Field = 'path' then
      APath := Line
    else if Field <> '' then
    begin
      R.Id := StrToIntDef(Field, -1);
      R.Time := StrToInt64Def(NextField(Line), 0);
      R.Caption := Line;
      if R.Id >= 0 then
        Result.Add(R);
    end;
  end;
end;

function TLocalHistory.Load(const APath: string): TList<TRevision>;
var
  Owner: string;
begin
  Result := LoadIndex(IndexPath(APath), Owner);
end;

procedure TLocalHistory.Save(const APath: string; ARevisions: TList<TRevision>);
var
  S: string;
  I: Int;
begin
  S := 'path' + #9 + APath + #10;
  for I := 0 to ARevisions.Count - 1 do
    S := S + IntToStr(ARevisions[I].Id) + #9 + IntToStr(ARevisions[I].Time) + #9 + ARevisions[I].Caption + #10;
  FFs.WriteText(IndexPath(APath), S);
end;

function TLocalHistory.Add(const APath, AText, ACaption: string; ATime: Int64): Boolean;
var
  Revs: TList<TRevision>;
  R: TRevision;
  NextId, I: Int;
begin
  Revs := Load(APath);
  NextId := 1;
  for I := 0 to Revs.Count - 1 do
    if Revs[I].Id >= NextId then
      NextId := Revs[I].Id + 1;
  if Revs.Count > 0 then
  begin
    try
      if TextOf(APath, Revs[Revs.Count - 1]) = AText then
        Exit(False);
    except
      on E: EFileError do
        ;
    end;
  end;
  R.Id := NextId;
  R.Time := ATime;
  R.Caption := OneLine(ACaption);
  FFs.WriteText(BlobPath(APath, R.Id), AText);
  Revs.Add(R);
  while (Revs.Count > 1) and ((Revs.Count > FMaxPerFile) or (Revs[0].Time < ATime - FKeepDays * DayMs)) do
  begin
    FFs.RemoveFile(BlobPath(APath, Revs[0].Id));
    Revs.Delete(0);
  end;
  Save(APath, Revs);
  Result := True;
end;

function TLocalHistory.Revisions(const APath: string): TList<TRevision>;
var
  Revs: TList<TRevision>;
  I: Int;
begin
  Revs := Load(APath);
  Result := TList<TRevision>.Create();
  for I := Revs.Count - 1 downto 0 do
    Result.Add(Revs[I]);
end;

function TLocalHistory.TextOf(const APath: string; const ARevision: TRevision): string;
begin
  Result := FFs.ReadText(BlobPath(APath, ARevision.Id));
end;

function TLocalHistory.RecentChanges(ALimit: Int): TList<TRecentChange>;
var
  Entries: TList<TDirEntry>;
  Revs: TList<TRevision>;
  C: TRecentChange;
  Owner: string;
  I, J: Int;
begin
  Result := TList<TRecentChange>.Create();
  Entries := FFs.List(FDir);
  for I := 0 to Entries.Count - 1 do
    if Entries[I].IsDir then
    begin
      Revs := LoadIndex(JoinPath(JoinPath(FDir, Entries[I].Name), 'index'), Owner);
      if Owner = '' then
        Continue;
      for J := 0 to Revs.Count - 1 do
      begin
        C.Path := Owner;
        C.Revision := Revs[J];
        Result.Add(C);
      end;
    end;
  Result.Sort((A, B) -> Ord(B.Revision.Time > A.Revision.Time) - Ord(B.Revision.Time < A.Revision.Time));
  while Result.Count > ALimit do
    Result.Delete(Result.Count - 1);
end;

end.
