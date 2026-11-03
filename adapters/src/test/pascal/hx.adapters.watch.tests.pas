{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.adapters.watch.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.files, hx.adapters.files, hx.adapters.watch;

type
  TNativeFileWatcherTests = class(TTestCase)
  published
    procedure TestChangeAndDelete;
  end;

implementation

function Events(W: IFileWatcher; const APath: string): string;
var
  L: TList<TFileEvent>;
  I, Round: Int;
begin
  Result := '';
  for Round := 1 to 10 do
  begin
    L := W.Wait(100);
    for I := 0 to L.Count - 1 do
      if L[I].Path = APath then
        if L[I].Deleted then
          Exit(Result + 'D')
        else if Result = '' then
          Result := 'C';
  end;
end;

procedure TNativeFileWatcherTests.TestChangeAndDelete;
var
  Fs: IFileSystem;
  W: IFileWatcher;
  P: string;
begin
  Fs := TLocalFileSystem.Create();
  P := GetCurrentDir() + '/watch-test.txt';
  Fs.WriteText(P, 'one');
  W := TNativeFileWatcher.Create();
  AssertTrue(W.Watch(P));
  Fs.WriteText(P, 'two');
  AssertEquals('C', Events(W, P));
  DeleteFile(P);
  AssertEquals('D', Events(W, P));
  AssertFalse(W.Watch(P));
end;

initialization
  RegisterTest(TNativeFileWatcherTests);
end.
