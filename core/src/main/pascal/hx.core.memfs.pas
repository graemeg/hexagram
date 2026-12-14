{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ An in-memory IFileSystem for tests of every module. }

unit hx.core.memfs;

interface

uses
  Generics.Collections, hx.core.files;

type
  TMemoryFileSystem = class(IFileSystem)
  private
    FFiles: TDictionary<string, string>;
    FTimes: TDictionary<string, Int64>;
    FDirs: TDictionary<string, Boolean>;
    FClock: Int64;
    procedure AddDirs(const APath: string);
  public
    constructor Create();
    procedure AddFile(const APath, AText: string);
    procedure Remove(const APath: string);
    function Exists(const APath: string): Boolean;
    function IsDirectory(const APath: string): Boolean;
    function List(const ADir: string): TList<TDirEntry>;
    function ReadText(const APath: string): string;
    procedure WriteText(const APath, AText: string);
    procedure CreateDirectory(const APath: string);
    procedure RemoveFile(const APath: string);
    function ModifiedTime(const APath: string): Int64;
  end;

implementation

uses
  SysUtils, hx.core.paths;

constructor TMemoryFileSystem.Create();
begin
  FFiles := TDictionary<string, string>.Create();
  FTimes := TDictionary<string, Int64>.Create();
  FDirs := TDictionary<string, Boolean>.Create();
  FClock := 1000;
  FDirs['/'] := True;
end;

procedure TMemoryFileSystem.AddDirs(const APath: string);
var
  D: string;
begin
  D := ParentDir(APath);
  while (D <> '') and not FDirs.ContainsKey(D) do
  begin
    FDirs[D] := True;
    D := ParentDir(D);
  end;
end;

procedure TMemoryFileSystem.AddFile(const APath, AText: string);
begin
  WriteText(APath, AText);
end;

function TMemoryFileSystem.Exists(const APath: string): Boolean;
begin
  Result := FFiles.ContainsKey(APath) or FDirs.ContainsKey(APath);
end;

function TMemoryFileSystem.IsDirectory(const APath: string): Boolean;
begin
  Result := FDirs.ContainsKey(APath);
end;

function TMemoryFileSystem.List(const ADir: string): TList<TDirEntry>;
var
  Names: TList<string>;
  Seen: TDictionary<string, Boolean>;
  I: Int;
  Keys, Dirs: TList<string>;
begin
  Result := TList<TDirEntry>.Create();
  Names := TList<string>.Create();
  Seen := TDictionary<string, Boolean>.Create();
  Keys := FFiles.Keys();
  Dirs := FDirs.Keys();
  for I := 0 to Dirs.Count - 1 do
    Keys.Add(Dirs[I]);
  for I := 0 to Keys.Count - 1 do
    if (Keys[I] <> ADir) and (ParentDir(Keys[I]) = ADir) and not Seen.ContainsKey(Keys[I]) then
    begin
      Seen[Keys[I]] := True;
      Names.Add(Keys[I]);
    end;
  Names.Sort((A, B) -> CompareStr(A, B));
  for I := 0 to Names.Count - 1 do
    Result.Add(DirEntry(BaseName(Names[I]), FDirs.ContainsKey(Names[I])));
end;

function TMemoryFileSystem.ReadText(const APath: string): string;
begin
  if not FFiles.TryGetValue(APath, Result) then
    raise EFileError.Create('no such file: ' + APath);
end;

procedure TMemoryFileSystem.WriteText(const APath, AText: string);
begin
  AddDirs(APath);
  FFiles[APath] := AText;
  FClock := FClock + 1;
  FTimes[APath] := FClock;
end;

procedure TMemoryFileSystem.CreateDirectory(const APath: string);
begin
  AddDirs(APath);
  FDirs[APath] := True;
end;

procedure TMemoryFileSystem.Remove(const APath: string);
var
  K: string;
  Gone: TList<string>;
begin
  FFiles.Remove(APath);
  FTimes.Remove(APath);
  if not FDirs.ContainsKey(APath) then
    Exit;
  { A directory goes with everything below it. }
  Gone := TList<string>.Create();
  for K in FFiles.Keys() do
    if Copy(K, 0, Length(APath) + 1) = APath + '/' then
      Gone.Add(K);
  for K in Gone do
  begin
    FFiles.Remove(K);
    FTimes.Remove(K);
  end;
  Gone.Clear();
  for K in FDirs.Keys() do
    if (K = APath) or (Copy(K, 0, Length(APath) + 1) = APath + '/') then
      Gone.Add(K);
  for K in Gone do
    FDirs.Remove(K);
end;

procedure TMemoryFileSystem.RemoveFile(const APath: string);
begin
  FFiles.Remove(APath);
  FTimes.Remove(APath);
end;

function TMemoryFileSystem.ModifiedTime(const APath: string): Int64;
begin
  if not FTimes.TryGetValue(APath, Result) then
    Result := 0;
end;

end.
