{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ IFileSystem on the local disk, through the Blaise RTL's file built-ins. }

unit hx.adapters.files;

interface

uses
  Generics.Collections, hx.core.files;

type
  TLocalFileSystem = class(IFileSystem)
  public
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

{ 0 missing, 1 file, 2 directory, 3 link, 4 other (rtl.platform). }
function _PathKind(const Path: string; FollowLinks: Int32): Int32; external name '_PathKind';

function TLocalFileSystem.Exists(const APath: string): Boolean;
begin
  Result := _PathKind(APath, 1) <> 0;
end;

function TLocalFileSystem.IsDirectory(const APath: string): Boolean;
begin
  Result := _PathKind(APath, 1) = 2;
end;

function TLocalFileSystem.List(const ADir: string): TList<TDirEntry>;
var
  Listing: string;
  Names: TList<string>;
  I, Start: Int;
begin
  Result := TList<TDirEntry>.Create();
  if not IsDirectory(ADir) then
    Exit;
  Listing := ListDir(ADir);
  Names := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(Listing) do
    if (I = Length(Listing)) or (Listing[I] = 10) then
    begin
      if I > Start then
        Names.Add(Copy(Listing, Start, I - Start));
      Start := I + 1;
    end;
  Names.Sort((A, B) -> CompareStr(A, B));
  for I := 0 to Names.Count - 1 do
    Result.Add(DirEntry(Names[I], IsDirectory(JoinPath(ADir, Names[I]))));
end;

function TLocalFileSystem.ReadText(const APath: string): string;
begin
  if _PathKind(APath, 1) <> 1 then
    raise EFileError.Create('cannot read ' + APath);
  try
    Result := ReadFile(APath);
  except
    on E: Exception do
      raise EFileError.Create('cannot read ' + APath + ': ' + E.Message);
  end;
end;

procedure TLocalFileSystem.WriteText(const APath, AText: string);
var
  Dir: string;
begin
  Dir := ParentDir(APath);
  if (Dir <> '') and not IsDirectory(Dir) then
    ForceDirectories(Dir);
  try
    WriteFile(APath, AText);
  except
    on E: Exception do
      raise EFileError.Create('cannot write ' + APath + ': ' + E.Message);
  end;
end;

procedure TLocalFileSystem.CreateDirectory(const APath: string);
begin
  if IsDirectory(APath) then
    Exit;
  try
    ForceDirectories(APath);
  except
    on E: Exception do
      raise EFileError.Create('cannot create ' + APath + ': ' + E.Message);
  end;
  if not IsDirectory(APath) then
    raise EFileError.Create('cannot create ' + APath);
end;

procedure TLocalFileSystem.RemoveFile(const APath: string);
begin
  if _PathKind(APath, 0) = 0 then
    Exit;
  try
    DeleteFile(APath);
  except
    on E: Exception do
      raise EFileError.Create('cannot delete ' + APath + ': ' + E.Message);
  end;
  if _PathKind(APath, 0) <> 0 then
    raise EFileError.Create('cannot delete ' + APath);
end;

function TLocalFileSystem.ModifiedTime(const APath: string): Int64;
begin
  if not Exists(APath) then
    Exit(0);
  Result := FileAge(APath);
end;

end.
