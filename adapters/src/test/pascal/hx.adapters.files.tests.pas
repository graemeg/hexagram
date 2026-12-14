{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.adapters.files.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.files, hx.adapters.files;

type
  TLocalFileSystemTests = class(TTestCase)
  private
    function Root(): string;
  published
    procedure TestWriteReadAndList;
    procedure TestMissingFile;
    procedure TestRemoveFile;
  end;

implementation

function TLocalFileSystemTests.Root(): string;
begin
  Result := GetCurrentDir() + '/fs-test-tmp';
end;

procedure TLocalFileSystemTests.TestWriteReadAndList;
var
  F: IFileSystem;
  R: string;
  E: TList<TDirEntry>;
begin
  F := TLocalFileSystem.Create();
  R := Root();
  F.WriteText(R + '/sub/b.txt', 'bee');
  F.WriteText(R + '/a.txt', 'ay' + #10 + 'line two');
  AssertTrue(F.IsDirectory(R + '/sub'));
  AssertTrue(F.Exists(R + '/a.txt'));
  AssertFalse(F.IsDirectory(R + '/a.txt'));
  AssertEquals('ay' + #10 + 'line two', F.ReadText(R + '/a.txt'));
  AssertTrue('has a time', F.ModifiedTime(R + '/a.txt') > 0);
  E := F.List(R);
  AssertEquals(2, E.Count);
  AssertEquals('a.txt', E[0].Name);
  AssertFalse(E[0].IsDir);
  AssertEquals('sub', E[1].Name);
  AssertTrue(E[1].IsDir);
  DeleteFile(R + '/sub/b.txt');
  DeleteFile(R + '/a.txt');
  RemoveDir(R + '/sub');
  RemoveDir(R);
end;

procedure TLocalFileSystemTests.TestMissingFile;
var
  F: IFileSystem;
  Raised: Boolean;
begin
  F := TLocalFileSystem.Create();
  AssertFalse(F.Exists('/nonexistent/hexagram/x'));
  AssertEquals(0, F.List('/nonexistent/hexagram').Count);
  Raised := False;
  try
    F.ReadText('/nonexistent/hexagram/x');
  except
    on E: EFileError do
      Raised := True;
  end;
  AssertTrue(Raised);
end;

procedure TLocalFileSystemTests.TestRemoveFile;
var
  F: IFileSystem;
  R: string;
begin
  F := TLocalFileSystem.Create();
  R := Root() + '-rm';
  F.WriteText(R + '/a.txt', 'ay');
  F.RemoveFile(R + '/a.txt');
  AssertFalse(F.Exists(R + '/a.txt'));
  { A missing file is no error. }
  F.RemoveFile(R + '/a.txt');
  RemoveDir(R);
end;

initialization
  RegisterTest(TLocalFileSystemTests);

end.
