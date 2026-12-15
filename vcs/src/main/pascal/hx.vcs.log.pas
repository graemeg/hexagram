{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Commits as git log gives them (docs/plan.adoc, "Git": log with graph,
  filters and per-file history; blame).  git writes each commit in
  LogFormat: its fields apart by the unit separator (US, #31), the record
  ended by the record separator (RS, #30), which no commit message holds.
  A commit's changed files come from --name-status -z.

  Dates are shown in the author's own time zone, as git shows them. }

unit hx.vcs.log;

interface

uses
  SysUtils, Generics.Collections;

const
  { git log's --format for ParseLog, with --date=raw: hash, parents,
    author name, mail and date, committer name, mail and date, refs,
    subject, body. }
  LogFormat = '--format=%H%x1f%P%x1f%an%x1f%ae%x1f%ad%x1f%cn%x1f%ce%x1f%cd%x1f%D%x1f%s%x1f%b%x1e';

type
  TCommit = class
  public
    Hash: string;
    Parents: TList<string>;
    AuthorName, AuthorMail: string;
    { Seconds since 1970 (UTC), and the author's offset from UTC in
      minutes. }
    AuthorTime: Int64;
    AuthorTz: Int;
    CommitterName, CommitterMail: string;
    CommitTime: Int64;
    CommitTz: Int;
    { The branches and tags at this commit, as git decorates them
      ('HEAD -> main', 'origin/main', 'tag: v1.0'). }
    Refs: TList<string>;
    Subject: string;
    { The message after its subject line and the blank line, without its
      last line break; '' when there is none. }
    Body: string;
    constructor Create();
    { The whole message: the subject, then the body after a blank line. }
    function Message(): string;
    function ShortHash(): string;
    { Every word of AFilter (any case) is in the subject, the body, the
      author's name or mail, or begins the hash; '' matches every commit. }
    function Matches(const AFilter: string): Boolean;
  end;

  TCommitFileKind = (cfModified, cfAdded, cfDeleted, cfRenamed, cfCopied);

  { A file a commit changed, by its path in the repository after it (and
    before it, for a rename or copy). }
  TCommitFile = record
    Kind: TCommitFileKind;
    Path, OldPath: string;
  end;

{ The commits in AText, git log's output in LogFormat; a damaged record is
  skipped. }
function ParseLog(const AText: string): TList<TCommit>;
{ --name-status -z output. }
function ParseNameStatus(const AText: string): TList<TCommitFile>;
{ '+0130' as minutes east of UTC (90); 0 when it is not a zone. }
function ParseTimeZone(const AText: string): Int;
{ ATime (seconds since 1970, UTC) at ATzMinutes from UTC: 2026-12-15. }
function FormatDate(ATime: Int64; ATzMinutes: Int): string;
{ The same with the time: 2026-12-15 14:03. }
function FormatDateTime(ATime: Int64; ATzMinutes: Int): string;
{ AName in at most AMax bytes: the whole name when it fits, else its first
  word, cut with an ellipsis when that is still too long. }
function ShortAuthor(const AName: string; AMax: Int): string;

implementation

uses
  StrUtils;

const
  UnitSep = 31;
  RecordSep = 30;

{ AText's parts between ASep bytes, empty ones kept. }
function Fields(const AText: string; ASep: Int): TList<string>;
var
  I, Start: Int;
begin
  Result := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = ASep) then
    begin
      Result.Add(Copy(AText, Start, I - Start));
      Start := I + 1;
    end;
end;

constructor TCommit.Create();
begin
  Parents := TList<string>.Create();
  Refs := TList<string>.Create();
end;

function TCommit.Message(): string;
begin
  if Body = '' then
    Result := Subject
  else
    Result := Subject + #10 + #10 + Body;
end;

function TCommit.ShortHash(): string;
begin
  Result := Copy(Hash, 0, 8);
end;

function TCommit.Matches(const AFilter: string): Boolean;
var
  Words: TList<string>;
  W, Text: string;
begin
  Text := LowerCase(Subject + #10 + Body + #10 + AuthorName + #10 + AuthorMail);
  Words := TList<string>.Create();
  for W in Fields(LowerCase(AFilter), 32) do
    if W <> '' then
      Words.Add(W);
  for W in Words do
    if (Pos(W, Text) < 0) and not StartsStr(W, LowerCase(Hash)) then
      Exit(False);
  Result := True;
end;

function ParseTimeZone(const AText: string): Int;
var
  T: string;
  H, M: Int;
begin
  Result := 0;
  T := Trim(AText);
  if (Length(T) <> 5) or ((T[0] <> Ord('+')) and (T[0] <> Ord('-'))) then
    Exit;
  H := StrToIntDef(Copy(T, 1, 2), -1);
  M := StrToIntDef(Copy(T, 3, 2), -1);
  if (H < 0) or (M < 0) then
    Exit;
  Result := H * 60 + M;
  if T[0] = Ord('-') then
    Result := -Result;
end;

{ A raw date, '1765800000 +0100': the time and the zone. }
procedure ParseRawDate(const AText: string; out ATime: Int64; out ATz: Int);
var
  P: Int;
  T: string;
begin
  T := Trim(AText);
  P := Pos(' ', T);
  if P < 0 then
  begin
    ATime := StrToInt64Def(T, 0);
    ATz := 0;
  end
  else
  begin
    ATime := StrToInt64Def(Copy(T, 0, P), 0);
    ATz := ParseTimeZone(Copy(T, P + 1, Length(T) - P - 1));
  end;
end;

function WithoutTrailingBreaks(const S: string): string;
var
  N: Int;
begin
  N := Length(S);
  while (N > 0) and ((S[N - 1] = 10) or (S[N - 1] = 13)) do
    N := N - 1;
  Result := Copy(S, 0, N);
end;

function ParseLog(const AText: string): TList<TCommit>;
var
  Rec, P, R: string;
  F: TList<string>;
  C: TCommit;
begin
  Result := TList<TCommit>.Create();
  for Rec in Fields(AText, RecordSep) do
  begin
    { git's line break after the previous record. }
    R := Rec;
    while (Length(R) > 0) and ((R[0] = 10) or (R[0] = 13)) do
      R := Copy(R, 1, Length(R) - 1);
    if R = '' then
      Continue;
    F := Fields(R, UnitSep);
    if F.Count < 11 then
      Continue;
    C := TCommit.Create();
    C.Hash := F[0];
    for P in Fields(F[1], 32) do
      if P <> '' then
        C.Parents.Add(P);
    C.AuthorName := F[2];
    C.AuthorMail := F[3];
    ParseRawDate(F[4], C.AuthorTime, C.AuthorTz);
    C.CommitterName := F[5];
    C.CommitterMail := F[6];
    ParseRawDate(F[7], C.CommitTime, C.CommitTz);
    for P in Fields(F[8], Ord(',')) do
      if Trim(P) <> '' then
        C.Refs.Add(Trim(P));
    C.Subject := F[9];
    C.Body := WithoutTrailingBreaks(F[10]);
    Result.Add(C);
  end;
end;

function ParseNameStatus(const AText: string): TList<TCommitFile>;
var
  F: TList<string>;
  I: Int;
  S: string;
  E: TCommitFile;
begin
  Result := TList<TCommitFile>.Create();
  F := Fields(AText, 0);
  I := 0;
  while I < F.Count do
  begin
    S := F[I];
    I := I + 1;
    if (S = '') or (I >= F.Count) then
      Continue;
    E.OldPath := '';
    case S[0] of
      Ord('A'): E.Kind := cfAdded;
      Ord('D'): E.Kind := cfDeleted;
      Ord('R'): E.Kind := cfRenamed;
      Ord('C'): E.Kind := cfCopied;
    else
      E.Kind := cfModified;
    end;
    if (E.Kind = cfRenamed) or (E.Kind = cfCopied) then
    begin
      if I + 1 >= F.Count then
        Break;
      E.OldPath := F[I];
      E.Path := F[I + 1];
      I := I + 2;
    end
    else
    begin
      E.Path := F[I];
      I := I + 1;
    end;
    Result.Add(E);
  end;
end;

function Pad2(N: Int): string;
begin
  Result := IntToStr(N);
  if N < 10 then
    Result := '0' + Result;
end;

{ Days since 1970-01-01 as a civil date (Howard Hinnant's algorithm). }
procedure CivilFromDays(ADays: Int64; out AYear, AMonth, ADay: Int);
var
  Z, Era, Doe, Yoe, Doy, Mp: Int64;
begin
  Z := ADays + 719468;
  if Z >= 0 then
    Era := Z div 146097
  else
    Era := (Z - 146096) div 146097;
  Doe := Z - Era * 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  ADay := Doy - (153 * Mp + 2) div 5 + 1;
  if Mp < 10 then
    AMonth := Mp + 3
  else
    AMonth := Mp - 9;
  AYear := Yoe + Era * 400;
  if AMonth <= 2 then
    AYear := AYear + 1;
end;

{ The local seconds split into days and seconds of the day, flooring. }
procedure SplitTime(ATime: Int64; ATzMinutes: Int; out ADays, ASeconds: Int64);
var
  T: Int64;
begin
  T := ATime + Int64(ATzMinutes) * 60;
  ADays := T div 86400;
  ASeconds := T - ADays * 86400;
  if ASeconds < 0 then
  begin
    ADays := ADays - 1;
    ASeconds := ASeconds + 86400;
  end;
end;

function FormatDate(ATime: Int64; ATzMinutes: Int): string;
var
  Days, Secs: Int64;
  Y, M, D: Int;
begin
  SplitTime(ATime, ATzMinutes, Days, Secs);
  CivilFromDays(Days, Y, M, D);
  Result := IntToStr(Y) + '-' + Pad2(M) + '-' + Pad2(D);
end;

function FormatDateTime(ATime: Int64; ATzMinutes: Int): string;
var
  Days, Secs: Int64;
begin
  SplitTime(ATime, ATzMinutes, Days, Secs);
  Result := FormatDate(ATime, ATzMinutes) + ' ' + Pad2(Secs div 3600) + ':' + Pad2((Secs mod 3600) div 60);
end;

function ShortAuthor(const AName: string; AMax: Int): string;
var
  P, N: Int;
begin
  Result := Trim(AName);
  if Length(Result) <= AMax then
    Exit;
  P := Pos(' ', Result);
  if P > 0 then
    Result := Copy(Result, 0, P);
  if Length(Result) <= AMax then
    Exit;
  { Back to the start of a character: never between a UTF-8 sequence's
    bytes. }
  N := AMax - 1;
  while (N > 0) and ((Result[N] and $C0) = $80) do
    N := N - 1;
  Result := Copy(Result, 0, N) + '…';
end;

end.
