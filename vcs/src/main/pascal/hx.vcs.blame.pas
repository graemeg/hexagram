{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Annotate (git blame, docs/plan.adoc, "Git"): the commit that last
  changed each line, from git blame --porcelain.

  The IDE blames the file as HEAD has it, and shows each line of the
  editor against the line of HEAD it is unchanged from (BaseLines, over
  the same changes the gutter marks), as IntelliJ IDEA does: a line
  changed since HEAD has no annotation, and typing never needs git to run
  again. }

unit hx.vcs.blame;

interface

uses
  SysUtils, Generics.Collections, hx.vcs.changes;

type
  TBlameCommit = class
  public
    Hash: string;
    Author, AuthorMail: string;
    { Seconds since 1970 (UTC), and the author's zone in minutes. }
    AuthorTime: Int64;
    AuthorTz: Int;
    Summary: string;
    { git's all-zero hash: a line not committed yet. }
    function Uncommitted(): Boolean;
  end;

  TLineMap = array of Int;

  TBlame = class
  public
    { The commit of each line of the blamed text. }
    Lines: TList<TBlameCommit>;
    { Each line's 0-based line in its commit's version of the file. }
    OriginalLines: TList<Int>;
    constructor Create();
    { The committed commits, each once, in the order of the lines. }
    function CommitHashes(): TList<string>;
  end;

function ParseBlame(const AText: string): TBlame;
{ For each of the current text's ALineCount lines, the base line it is
  unchanged from (AChanges: LineChanges of the base and the current text);
  -1 for a line a change added or modified. }
function BaseLines(AChanges: TList<TLineChange>; ALineCount: Int): TLineMap;

implementation

uses
  StrUtils, hx.vcs.log;

function TBlameCommit.Uncommitted(): Boolean;
var
  I: Int;
begin
  for I := 0 to Length(Hash) - 1 do
    if Hash[I] <> Ord('0') then
      Exit(False);
  Result := True;
end;

constructor TBlame.Create();
begin
  Lines := TList<TBlameCommit>.Create();
  OriginalLines := TList<Int>.Create();
end;

function TBlame.CommitHashes(): TList<string>;
var
  Seen: TDictionary<string, Boolean>;
  C: TBlameCommit;
begin
  Result := TList<string>.Create();
  Seen := TDictionary<string, Boolean>.Create();
  for C in Lines do
    if not C.Uncommitted() and not Seen.ContainsKey(C.Hash) then
    begin
      Seen[C.Hash] := True;
      Result.Add(C.Hash);
    end;
end;

function IsHash(const S: string): Boolean;
var
  I: Int;
  B: Byte;
begin
  if Length(S) < 40 then
    Exit(False);
  for I := 0 to Length(S) - 1 do
  begin
    B := S[I];
    if not (((B >= Ord('0')) and (B <= Ord('9'))) or ((B >= Ord('a')) and (B <= Ord('f')))) then
      Exit(False);
  end;
  Result := True;
end;

type
  TBlameEntry = record
    Final, Original: Int;
    Commit: TBlameCommit;
  end;

{ A header is '<hash> <original line> <final line> [<lines in group>]',
  1-based; the fields after it, up to the line's text (after a tab),
  describe the commit the first time it is seen. }
function ParseBlame(const AText: string): TBlame;
var
  Commits: TDictionary<string, TBlameCommit>;
  Entries: TList<TBlameEntry>;
  Line, Key, Value: string;
  Parts: TList<string>;
  Cur: TBlameCommit;
  E: TBlameEntry;
  P, I, Start: Int;
begin
  Result := TBlame.Create();
  Commits := TDictionary<string, TBlameCommit>.Create();
  Entries := TList<TBlameEntry>.Create();
  Cur := nil;
  Start := 0;
  for I := 0 to Length(AText) do
  begin
    if (I < Length(AText)) and (AText[I] <> 10) then
      Continue;
    Line := Copy(AText, Start, I - Start);
    Start := I + 1;
    if Line = '' then
      Continue;
    if Line[0] = 9 then
    begin
      Cur := nil;
      Continue;
    end;
    if Cur = nil then
    begin
      Parts := TList<string>.Create();
      for Value in SplitChar(Line, 32) do
        Parts.Add(Value);
      if (Parts.Count < 3) or not IsHash(Parts[0]) then
        Continue;
      if not Commits.TryGetValue(Parts[0], Cur) then
      begin
        Cur := TBlameCommit.Create();
        Cur.Hash := Parts[0];
        Commits[Cur.Hash] := Cur;
      end;
      E.Original := StrToIntDef(Parts[1], 1) - 1;
      E.Final := StrToIntDef(Parts[2], 1) - 1;
      E.Commit := Cur;
      Entries.Add(E);
      Continue;
    end;
    P := Pos(' ', Line);
    if P < 0 then
      Continue;
    Key := Copy(Line, 0, P);
    Value := Copy(Line, P + 1, Length(Line) - P - 1);
    if Key = 'author' then
      Cur.Author := Value
    else if Key = 'author-mail' then
    begin
      if StartsStr('<', Value) and EndsStr('>', Value) then
        Value := Copy(Value, 1, Length(Value) - 2);
      Cur.AuthorMail := Value;
    end
    else if Key = 'author-time' then
      Cur.AuthorTime := StrToInt64Def(Value, 0)
    else if Key = 'author-tz' then
      Cur.AuthorTz := ParseTimeZone(Value)
    else if Key = 'summary' then
      Cur.Summary := Value;
  end;
  Entries.Sort((A, B) -> A.Final - B.Final);
  for E in Entries do
  begin
    Result.Lines.Add(E.Commit);
    Result.OriginalLines.Add(E.Original);
  end;
end;

function BaseLines(AChanges: TList<TLineChange>; ALineCount: Int): TLineMap;
var
  I, J, Delta: Int;
  C: TLineChange;
begin
  SetLength(Result, ALineCount);
  J := 0;
  Delta := 0;
  for I := 0 to ALineCount - 1 do
  begin
    { The changes wholly before line I (a deletion on it too) shift it. }
    while (J < AChanges.Count) and (AChanges[J].Line + AChanges[J].Count <= I) do
    begin
      Delta := Delta + AChanges[J].Count - AChanges[J].BaseCount;
      J := J + 1;
    end;
    Result[I] := I - Delta;
    if J < AChanges.Count then
    begin
      C := AChanges[J];
      if (C.Count > 0) and (I >= C.Line) then
        Result[I] := -1;
    end;
  end;
end;

end.
