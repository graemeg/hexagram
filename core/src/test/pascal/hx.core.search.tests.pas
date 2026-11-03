{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.search.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.files, hx.core.memfs, hx.core.search;

type
  TSearchTests = class(TTestCase)
  private
    function Fs(): TMemoryFileSystem;
    function Files(): TList<string>;
  published
    procedure TestFindsEveryOccurrence;
    procedure TestCaseSensitivity;
    procedure TestWholeWords;
    procedure TestOverlayWins;
    procedure TestLimit;
    procedure TestMemoryFileSystem;
  end;

implementation

function TSearchTests.Fs(): TMemoryFileSystem;
begin
  Result := TMemoryFileSystem.Create();
  Result.AddFile('/p/a.pas', 'unit A;' + #10 + 'procedure Foo;' + #10 + 'begin Foo; FooBar end;');
  Result.AddFile('/p/b.pas', 'FOO' + #13#10 + 'nothing');
end;

function TSearchTests.Files(): TList<string>;
begin
  Result := TList<string>.Create();
  Result.Add('/p/a.pas');
  Result.Add('/p/b.pas');
end;

procedure TSearchTests.TestFindsEveryOccurrence;
var
  H: TList<TSearchHit>;
begin
  H := SearchFiles(Fs(), Files(), 'foo', SearchOptions(False, False), nil, 100);
  AssertEquals(4, H.Count);
  AssertEquals('/p/a.pas', H[0].Path);
  AssertEquals(1, H[0].Line);
  AssertEquals(10, H[0].Col);
  AssertEquals('procedure Foo;', H[0].LineText);
  AssertEquals('second on a line', 11, H[2].Col);
  AssertEquals('CRLF stripped', 'FOO', H[3].LineText);
end;

procedure TSearchTests.TestCaseSensitivity;
begin
  AssertEquals(3, SearchFiles(Fs(), Files(), 'Foo', SearchOptions(True, False), nil, 100).Count);
end;

procedure TSearchTests.TestWholeWords;
begin
  AssertEquals('FooBar excluded', 3, SearchFiles(Fs(), Files(), 'foo', SearchOptions(False, True), nil, 100).Count);
end;

procedure TSearchTests.TestOverlayWins;
var
  H: TList<TSearchHit>;
begin
  { An unsaved editor buffer is searched instead of the file on disk. }
  H := SearchFiles(Fs(), Files(), 'foo', SearchOptions(False, False),
    function (const APath: string; out AText: string): Boolean
    begin
      Result := APath = '/p/b.pas';
      AText := 'no match here';
    end, 100);
  AssertEquals(3, H.Count);
end;

procedure TSearchTests.TestLimit;
begin
  AssertEquals(2, SearchFiles(Fs(), Files(), 'foo', SearchOptions(False, False), nil, 2).Count);
end;

procedure TSearchTests.TestMemoryFileSystem;
var
  F: TMemoryFileSystem;
  E: TList<TDirEntry>;
begin
  F := Fs();
  F.AddFile('/p/sub/c.pas', 'x');
  AssertTrue(F.IsDirectory('/p'));
  AssertTrue(F.IsDirectory('/p/sub'));
  AssertTrue(F.Exists('/p/a.pas'));
  AssertFalse(F.IsDirectory('/p/a.pas'));
  E := F.List('/p');
  AssertEquals(3, E.Count);
  AssertEquals('a.pas', E[0].Name);
  AssertEquals('sub', E[2].Name);
  AssertTrue(E[2].IsDir);
  F.WriteText('/p/a.pas', 'new');
  AssertEquals('new', F.ReadText('/p/a.pas'));
end;

initialization
  RegisterTest(TSearchTests);

end.
