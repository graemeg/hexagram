{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The working tree's state (docs/plan.adoc, "Git"): the branch and each
  changed file, read from `git status --porcelain=v2 -z --branch`.

  Porcelain v2 is git's stable machine format.  With -z every record ends
  in a NUL and paths are not quoted; a rename record is followed by a
  second record holding the original path. }

unit hx.vcs.status;

interface

uses
  SysUtils, Generics.Collections;

type
  { What the project tree and the tabs colour a file by. }
  TVcsFileState = (vfsUnmodified, vfsModified, vfsAdded, vfsDeleted,
    vfsRenamed, vfsUntracked, vfsIgnored, vfsConflicted);

  TVcsBranch = record
    { The branch name; '' when HEAD is detached. }
    Head: string;
    Detached: Boolean;
    { The commit HEAD names; '' before the first commit. }
    Oid: string;
    { '' when the branch tracks none. }
    Upstream: string;
    Ahead, Behind: Int;
  end;

  TVcsStatus = class
  private
    FOriginals: TDictionary<string, string>;
  public
    Branch: TVcsBranch;
    { Repository-relative paths, separated by '/', of every file that is
      not unmodified. }
    Files: TDictionary<string, TVcsFileState>;
    constructor Create();
    function StateOf(const APath: string): TVcsFileState;
    { The path a renamed file had; '' for any other. }
    function OriginalPath(const APath: string): string;
    procedure SetOriginalPath(const APath, AOriginal: string);
  end;

function ParseStatus(const AOutput: string): TVcsStatus;

implementation

uses
  StrUtils;

constructor TVcsStatus.Create();
begin
  Files := TDictionary<string, TVcsFileState>.Create();
  FOriginals := TDictionary<string, string>.Create();
end;

function TVcsStatus.StateOf(const APath: string): TVcsFileState;
begin
  if Files.ContainsKey(APath) then
    Result := Files[APath]
  else
    Result := vfsUnmodified;
end;

function TVcsStatus.OriginalPath(const APath: string): string;
begin
  if FOriginals.ContainsKey(APath) then
    Result := FOriginals[APath]
  else
    Result := '';
end;

procedure TVcsStatus.SetOriginalPath(const APath, AOriginal: string);
begin
  FOriginals[APath] := AOriginal;
end;

{ What follows the first ACount space-separated fields of ARecord: the
  path, which may itself hold spaces. }
function AfterFields(const ARecord: string; ACount: Int): string;
var
  I, Seen: Int;
begin
  Seen := 0;
  I := 0;
  while (I < Length(ARecord)) and (Seen < ACount) do
  begin
    if ARecord[I] = 32 then
      Seen := Seen + 1;
    I := I + 1;
  end;
  Result := Copy(ARecord, I, Length(ARecord) - I);
end;

{ The state of an ordinary changed entry, from its XY field (index, work
  tree): a new file stays new however it changed since it was added. }
function StateOfXY(const AXY: string): TVcsFileState;
begin
  if (AXY[0] = Ord('A')) then
    Result := vfsAdded
  else if (AXY[0] = Ord('D')) or (AXY[1] = Ord('D')) then
    Result := vfsDeleted
  else
    Result := vfsModified;
end;

procedure ParseHeader(S: TVcsStatus; const ARecord: string);
var
  Value, Tok: string;
  Space: Int;
begin
  if StartsStr('# branch.oid ', ARecord) then
  begin
    Value := Copy(ARecord, 13, Length(ARecord) - 13);
    if Value <> '(initial)' then
      S.Branch.Oid := Value;
  end
  else if StartsStr('# branch.head ', ARecord) then
  begin
    Value := Copy(ARecord, 14, Length(ARecord) - 14);
    if Value = '(detached)' then
      S.Branch.Detached := True
    else
      S.Branch.Head := Value;
  end
  else if StartsStr('# branch.upstream ', ARecord) then
    S.Branch.Upstream := Copy(ARecord, 18, Length(ARecord) - 18)
  else if StartsStr('# branch.ab ', ARecord) then
  begin
    { '+<ahead> -<behind>' }
    Value := Copy(ARecord, 12, Length(ARecord) - 12);
    Space := Pos(' ', Value);
    if Space > 1 then
    begin
      Tok := Copy(Value, 1, Space - 1);
      S.Branch.Ahead := StrToIntDef(Tok, 0);
      Tok := Copy(Value, Space + 2, Length(Value) - Space - 2);
      S.Branch.Behind := StrToIntDef(Tok, 0);
    end;
  end;
end;

function ParseStatus(const AOutput: string): TVcsStatus;
var
  Records: TList<string>;
  Start, I: Int;
  Rec, Path: string;
begin
  Result := TVcsStatus.Create();
  Records := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(AOutput) - 1 do
    if AOutput[I] = 0 then
    begin
      Records.Add(Copy(AOutput, Start, I - Start));
      Start := I + 1;
    end;
  if Start < Length(AOutput) then
    Records.Add(Copy(AOutput, Start, Length(AOutput) - Start));

  I := 0;
  while I < Records.Count do
  begin
    Rec := Records[I];
    if Length(Rec) >= 2 then
    begin
      if Rec[0] = Ord('#') then
        ParseHeader(Result, Rec)
      else if Rec[0] = Ord('1') then
        Result.Files[AfterFields(Rec, 8)] := StateOfXY(Copy(Rec, 2, 2))
      else if Rec[0] = Ord('2') then
      begin
        Path := AfterFields(Rec, 9);
        Result.Files[Path] := vfsRenamed;
        if I + 1 < Records.Count then
        begin
          Result.SetOriginalPath(Path, Records[I + 1]);
          I := I + 1;
        end;
      end
      else if Rec[0] = Ord('u') then
        Result.Files[AfterFields(Rec, 10)] := vfsConflicted
      else if Rec[0] = Ord('?') then
        Result.Files[Copy(Rec, 2, Length(Rec) - 2)] := vfsUntracked
      else if Rec[0] = Ord('!') then
        Result.Files[Copy(Rec, 2, Length(Rec) - 2)] := vfsIgnored;
    end;
    I := I + 1;
  end;
end;

end.
