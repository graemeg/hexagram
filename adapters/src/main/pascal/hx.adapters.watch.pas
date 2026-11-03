{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ IFileWatcher over the stdlib's IO.Watch (kqueue on macOS and FreeBSD,
  inotify on Linux). }

unit hx.adapters.watch;

interface

uses
  Generics.Collections, IO.Watch, hx.core.files;

type
  TNativeFileWatcher = class(IFileWatcher)
  private
    FWatcher: TFileWatcher;
  public
    constructor Create();
    function Watch(const APath: string): Boolean;
    procedure Unwatch(const APath: string);
    function Wait(ATimeoutMs: Int32): TList<TFileEvent>;
  end;

implementation

constructor TNativeFileWatcher.Create();
begin
  FWatcher := TFileWatcher.Create();
end;

function TNativeFileWatcher.Watch(const APath: string): Boolean;
begin
  Result := FWatcher.Watch(APath);
end;

procedure TNativeFileWatcher.Unwatch(const APath: string);
begin
  FWatcher.Unwatch(APath);
end;

function TNativeFileWatcher.Wait(ATimeoutMs: Int32): TList<TFileEvent>;
var
  Changes: TList<TFileChange>;
  E: TFileEvent;
  I: Int;
begin
  Changes := FWatcher.Wait(ATimeoutMs);
  Result := TList<TFileEvent>.Create();
  for I := 0 to Changes.Count - 1 do
  begin
    E.Path := Changes[I].Path;
    E.Deleted := Changes[I].Kind = fcDeleted;
    Result.Add(E);
  end;
end;

end.
