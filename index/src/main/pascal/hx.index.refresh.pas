{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Keeping the code index current with changes made outside the IDE.

  The refresh knows the directories under its roots (build output and
  hidden directories left out) and the Pascal sources in them, with their
  modification times.  Only directories are watched (a watch holds a
  descriptor, and a project has far more files than directories): the
  caller watches what AddRoot and Apply return and passes each watcher
  event to Apply:

  * a directory changed (an entry created, deleted or renamed, as an
    atomic save or a checkout does): listed again; new sources and
    directories are indexed (and the directories watched), vanished ones
    removed, and sources whose time changed indexed again;
  * a source's own event (an editor watches the files it has open): it is
    indexed again, or removed when it is gone.

  A source open in an editor is not read: its text is what the index
  holds.  A file rewritten in place, with no entry renamed, is seen at the
  directory's next event.

  It does no I/O but through the IFileSystem port, and runs on the thread
  that owns the index. }

unit hx.index.refresh;

interface

uses
  Generics.Collections, hx.core.files, hx.index.code;

type
  { True for a directory name never looked into (target, .git). }
  TSkipDirFunc = reference to function(const AName: string): Boolean;
  { True for a file an editor has open. }
  TIsOpenFunc = reference to function(const APath: string): Boolean;

  { What an event changed: sources indexed again, added and removed;
    directories to watch (new) and to stop watching (gone); directories
    whose entries changed. }
  TRefreshChanges = record
    Updated, Added, Removed, Watch, Unwatch, Directories: TList<string>;
  end;

  TIndexRefresh = class
  private
    FIndex: TCodeIndex;
    FFs: IFileSystem;
    FSkip: TSkipDirFunc;
    FDirs: TDictionary<string, Boolean>;
    { Each known source's modification time. }
    FFiles: TDictionary<string, Int64>;
    procedure AddTree(const ADir: string; var C: TRefreshChanges; AIndexFiles: Boolean);
    procedure IndexFile(const APath: string; var C: TRefreshChanges; AList: TList<string>);
    procedure RemoveFile(const APath: string; var C: TRefreshChanges);
    procedure RemoveTree(const ADir: string; var C: TRefreshChanges);
    procedure Rescan(const ADir: string; AIsOpen: TIsOpenFunc; var C: TRefreshChanges);
  public
    constructor Create(AIndex: TCodeIndex; AFs: IFileSystem; ASkip: TSkipDirFunc);
    { Keeps ADir and what is below it current; the paths to watch (none
      when it is already kept).  The files are not indexed here. }
    function AddRoot(const ADir: string): TList<string>;
    function Apply(const AEvent: TFileEvent; AIsOpen: TIsOpenFunc): TRefreshChanges;
  end;

{ A Pascal source: .pas or .pp. }
function IsPascalSourcePath(const APath: string): Boolean;

implementation

uses
  SysUtils, StrUtils;

function IsPascalSourcePath(const APath: string): Boolean;
var
  L: string;
begin
  L := LowerCase(APath);
  Result := EndsStr('.pas', L) or EndsStr('.pp', L);
end;

function ParentOf(const APath: string): string;
var
  I: Int;
begin
  I := Length(APath) - 1;
  while (I > 0) and (APath[I] <> Ord('/')) do
    I := I - 1;
  Result := Copy(APath, 0, I);
end;

function NoChanges(): TRefreshChanges;
begin
  Result.Updated := TList<string>.Create();
  Result.Added := TList<string>.Create();
  Result.Removed := TList<string>.Create();
  Result.Watch := TList<string>.Create();
  Result.Unwatch := TList<string>.Create();
  Result.Directories := TList<string>.Create();
end;

constructor TIndexRefresh.Create(AIndex: TCodeIndex; AFs: IFileSystem; ASkip: TSkipDirFunc);
begin
  FIndex := AIndex;
  FFs := AFs;
  FSkip := ASkip;
  FDirs := TDictionary<string, Boolean>.Create();
  FFiles := TDictionary<string, Int64>.Create();
end;

function TIndexRefresh.AddRoot(const ADir: string): TList<string>;
var
  C: TRefreshChanges;
begin
  C := NoChanges();
  if not FDirs.ContainsKey(ADir) and FFs.IsDirectory(ADir) then
    AddTree(ADir, C, False);
  Result := C.Watch;
end;

procedure TIndexRefresh.AddTree(const ADir: string; var C: TRefreshChanges; AIndexFiles: Boolean);
var
  E: TDirEntry;
  P: string;
begin
  FDirs[ADir] := True;
  C.Watch.Add(ADir);
  for E in FFs.List(ADir) do
  begin
    P := ADir + '/' + E.Name;
    if E.IsDir then
    begin
      if not FSkip(E.Name) and not FDirs.ContainsKey(P) then
        AddTree(P, C, AIndexFiles);
    end
    else if IsPascalSourcePath(P) and not FFiles.ContainsKey(P) then
    begin
      FFiles[P] := FFs.ModifiedTime(P);
      if AIndexFiles then
        IndexFile(P, C, C.Added);
    end;
  end;
end;

procedure TIndexRefresh.IndexFile(const APath: string; var C: TRefreshChanges; AList: TList<string>);
begin
  try
    FIndex.Update(APath, FFs.ReadText(APath));
    AList.Add(APath);
  except
    on E: Exception do
      ;
  end;
end;

procedure TIndexRefresh.RemoveFile(const APath: string; var C: TRefreshChanges);
begin
  FFiles.Remove(APath);
  FIndex.Remove(APath);
  C.Removed.Add(APath);
end;

procedure TIndexRefresh.RemoveTree(const ADir: string; var C: TRefreshChanges);
var
  P: string;
  Gone: TList<string>;
begin
  Gone := TList<string>.Create();
  for P in FFiles.Keys() do
    if StartsStr(ADir + '/', P) then
      Gone.Add(P);
  for P in Gone do
    RemoveFile(P, C);
  Gone.Clear();
  for P in FDirs.Keys() do
    if (P = ADir) or StartsStr(ADir + '/', P) then
      Gone.Add(P);
  for P in Gone do
  begin
    FDirs.Remove(P);
    C.Unwatch.Add(P);
  end;
end;

procedure TIndexRefresh.Rescan(const ADir: string; AIsOpen: TIsOpenFunc; var C: TRefreshChanges);
var
  E: TDirEntry;
  P: string;
  T, Known: Int64;
  Here: TDictionary<string, Boolean>;
  Gone: TList<string>;
begin
  Here := TDictionary<string, Boolean>.Create();
  for E in FFs.List(ADir) do
  begin
    P := ADir + '/' + E.Name;
    Here[P] := True;
    if E.IsDir then
    begin
      if not FSkip(E.Name) and not FDirs.ContainsKey(P) then
        AddTree(P, C, True);
    end
    else if IsPascalSourcePath(P) then
    begin
      T := FFs.ModifiedTime(P);
      if not FFiles.TryGetValue(P, Known) then
      begin
        FFiles[P] := T;
        IndexFile(P, C, C.Added);
      end
      else if (T <> Known) then
      begin
        FFiles[P] := T;
        if (AIsOpen = nil) or not AIsOpen(P) then
          IndexFile(P, C, C.Updated);
      end;
    end;
  end;
  Gone := TList<string>.Create();
  for P in FFiles.Keys() do
    if (ParentOf(P) = ADir) and not Here.ContainsKey(P) then
      Gone.Add(P);
  for P in Gone do
    RemoveFile(P, C);
  Gone.Clear();
  for P in FDirs.Keys() do
    if (ParentOf(P) = ADir) and not Here.ContainsKey(P) then
      Gone.Add(P);
  for P in Gone do
    RemoveTree(P, C);
  C.Directories.Add(ADir);
end;

function TIndexRefresh.Apply(const AEvent: TFileEvent; AIsOpen: TIsOpenFunc): TRefreshChanges;
begin
  Result := NoChanges();
  if FDirs.ContainsKey(AEvent.Path) then
  begin
    if FFs.IsDirectory(AEvent.Path) then
      Rescan(AEvent.Path, AIsOpen, Result)
    else
    begin
      RemoveTree(AEvent.Path, Result);
      Result.Directories.Add(ParentOf(AEvent.Path));
    end;
  end
  else if FFiles.ContainsKey(AEvent.Path) then
  begin
    if not FFs.Exists(AEvent.Path) then
      RemoveFile(AEvent.Path, Result)
    else
    begin
      FFiles[AEvent.Path] := FFs.ModifiedTime(AEvent.Path);
      if (AIsOpen = nil) or not AIsOpen(AEvent.Path) then
        IndexFile(AEvent.Path, Result, Result.Updated);
    end;
  end;
end;

end.
