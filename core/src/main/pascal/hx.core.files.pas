{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The file-system port (docs/plan.adoc, "Hexagonal structure").  The domain
  reads and lists files only through IFileSystem: hx.adapters.files
  implements it on the local disk, hx.core.memfs in memory for tests. }

unit hx.core.files;

interface

uses
  SysUtils, Generics.Collections;

type
  EFileError = class(Exception);

  TDirEntry = record
    Name: string;
    IsDir: Boolean;
  end;

  IFileSystem = interface
    function Exists(const APath: string): Boolean;
    function IsDirectory(const APath: string): Boolean;
    { The entries of ADir sorted by name; empty when it is missing. }
    function List(const ADir: string): TList<TDirEntry>;
    { Raises EFileError when the file cannot be read. }
    function ReadText(const APath: string): string;
    { Creates missing parent directories. }
    procedure WriteText(const APath, AText: string);
    { Creates APath and missing parents; nothing when it is a directory. }
    procedure CreateDirectory(const APath: string);
    { Deletes the file APath; nothing when it is missing.  Raises EFileError
      when it cannot be deleted. }
    procedure RemoveFile(const APath: string);
    { Seconds since the epoch, 0 when missing. }
    function ModifiedTime(const APath: string): Int64;
  end;

  { A watched path changed, or no longer names what was watched (deleted,
    or renamed away as an atomic save does; the watch is then dropped). }
  TFileEvent = record
    Path: string;
    Deleted: Boolean;
  end;

  { Notification of changes made outside the IDE (files and directories,
    not recursively).  Used from one thread. }
  IFileWatcher = interface
    { False when APath cannot be watched (missing). }
    function Watch(const APath: string): Boolean;
    procedure Unwatch(const APath: string);
    { The changes within ATimeoutMs, each path once; empty on timeout. }
    function Wait(ATimeoutMs: Int32): TList<TFileEvent>;
  end;

function DirEntry(const AName: string; AIsDir: Boolean): TDirEntry;

implementation

function DirEntry(const AName: string; AIsDir: Boolean): TDirEntry;
begin
  Result.Name := AName;
  Result.IsDir := AIsDir;
end;

end.
