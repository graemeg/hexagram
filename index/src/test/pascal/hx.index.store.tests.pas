{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.index.store.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.memfs, hx.lang.outline, hx.index.code,
  hx.index.store;

type
  TIndexStoreTests = class(TTestCase)
  private
    FFs: TMemoryFileSystem;
    function Describe(F: TIndexedFile): string;
  protected
    procedure SetUp; override;
  published
    procedure TestContentHash;
    procedure TestRoundTrip;
    procedure TestAwkwardText;
    procedure TestStoreSavesAndLoads;
    procedure TestStaleEntryIsNotReturned;
    procedure TestOldFormatIsDiscarded;
    procedure TestDamagedStoreIsDiscarded;
    procedure TestSaveOnlyWhenChanged;
    procedure TestIndexFilesReusesUnchanged;
    procedure TestIndexFilesDropsVanishedEntries;
    procedure TestStoreForPath;
    procedure TestIndexFilesStopsWhenCancelled;
  end;

implementation

const
  Shapes =
    'unit demo.shapes;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class(TObject)' + #10 +
    '    function Area(const AScale: Float64): Float64; virtual;' + #10 +
    '  end;' + #10 +
    'const' + #10 +
    '  MaxShapes = 10;' + #10 +
    'implementation' + #10 +
    'function TShape.Area(const AScale: Float64): Float64;' + #10 +
    'begin' + #10 +
    '  Result := MaxShapes * AScale' + #10 +
    'end;' + #10 +
    'end.';

  Main =
    'program main;' + #10 +
    'uses demo.shapes;' + #10 +
    'var' + #10 +
    '  S: TShape;' + #10 +
    'begin' + #10 +
    '  S := TShape.Create();' + #10 +
    '  WriteLn(S.Area(2))' + #10 +
    'end.';

procedure TIndexStoreTests.SetUp;
begin
  FFs := TMemoryFileSystem.Create();
end;

{ Everything an indexed file holds, in a stable order. }
function TIndexStoreTests.Describe(F: TIndexedFile): string;
var
  S: TCodeSymbol;
  Keys: TList<string>;
  K: string;
  O: Int;
begin
  Result := F.Path + '|' + F.UnitName + '|' + F.Hash + #10;
  for S in F.Symbols do
    Result := Result + OutlineKindName(S.Kind) + ' ' + S.Container + '.' + S.Name + S.Detail + ' ' +
      S.Path + ' ' + S.UnitName + ' @' + IntToStr(S.Offset) + #10;
  Keys := F.Occurrences.Keys();
  Keys.Sort((A, B) -> CompareStr(A, B));
  for K in Keys do
  begin
    Result := Result + K + ':';
    for O in F.Occurrences[K] do
      Result := Result + ' ' + IntToStr(O);
    Result := Result + #10;
  end;
end;

procedure TIndexStoreTests.TestContentHash;
begin
  AssertEquals('stable', ContentHash('abc'), ContentHash('abc'));
  AssertTrue('differs', ContentHash('abc') <> ContentHash('abd'));
  AssertTrue('empty text has one', ContentHash('') <> '');
end;

procedure TIndexStoreTests.TestRoundTrip;
var
  X: TCodeIndex;
  F, G: TIndexedFile;
  P: Int;
  Enc: string;
begin
  X := TCodeIndex.Create();
  X.Update('/w/src/demo.shapes.pas', Shapes);
  F := X.FileAt('/w/src/demo.shapes.pas');
  AssertEquals('hashed when indexed', ContentHash(Shapes), F.Hash);
  Enc := EncodeIndexedFile(F);
  P := 0;
  G := DecodeIndexedFile(Enc, P);
  AssertEquals('all of it read', Length(Enc), P);
  AssertEquals(Describe(F), Describe(G));
end;

{ Names, details and paths with spaces, newlines and multi-byte text. }
procedure TIndexStoreTests.TestAwkwardText;
var
  F, G: TIndexedFile;
  S: TCodeSymbol;
  L: TList<Int>;
  P: Int;
begin
  F := TIndexedFile.Create('/w/my dir/naïve unit.pas');
  F.UnitName := 'naïve';
  F.Hash := 'h';
  S.Name := 'Größe';
  S.Container := 'T Odd';
  S.Kind := okFunction;
  S.Detail := '(const A: string = ''a b''' + #10 + '): Int';
  S.Path := F.Path;
  S.UnitName := F.UnitName;
  S.Offset := 7;
  F.Symbols.Add(S);
  L := TList<Int>.Create();
  L.Add(3);
  L.Add(40);
  L.Add(41);
  F.Occurrences['größe'] := L;
  P := 0;
  G := DecodeIndexedFile(EncodeIndexedFile(F), P);
  AssertEquals(Describe(F), Describe(G));
end;

procedure TIndexStoreTests.TestStoreSavesAndLoads;
var
  X: TCodeIndex;
  St, St2: TIndexStore;
  G: TIndexedFile;
begin
  X := TCodeIndex.Create();
  X.Update('/w/src/demo.shapes.pas', Shapes);
  X.Update('/w/src/main.pas', Main);
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Put(X.FileAt('/w/src/demo.shapes.pas'));
  St.Put(X.FileAt('/w/src/main.pas'));
  St.Save();
  AssertTrue('written', FFs.Exists('/w/.ide/index/files.idx'));
  St2 := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St2.Load();
  AssertEquals(2, St2.Count());
  G := St2.Lookup('/w/src/main.pas', ContentHash(Main));
  AssertTrue('found', G <> nil);
  AssertEquals(Describe(X.FileAt('/w/src/main.pas')), Describe(G));
end;

procedure TIndexStoreTests.TestStaleEntryIsNotReturned;
var
  X: TCodeIndex;
  St: TIndexStore;
begin
  X := TCodeIndex.Create();
  X.Update('/w/src/main.pas', Main);
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Put(X.FileAt('/w/src/main.pas'));
  AssertTrue('the same text', St.Lookup('/w/src/main.pas', ContentHash(Main)) <> nil);
  AssertTrue('edited since', St.Lookup('/w/src/main.pas', ContentHash(Main + ' ')) = nil);
  AssertTrue('another file', St.Lookup('/w/src/other.pas', ContentHash(Main)) = nil);
end;

procedure TIndexStoreTests.TestOldFormatIsDiscarded;
var
  St: TIndexStore;
begin
  FFs.AddFile('/w/.ide/index/files.idx', 'hexagram-index 0' + #10 + 'whatever');
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Load();
  AssertEquals(0, St.Count());
end;

procedure TIndexStoreTests.TestDamagedStoreIsDiscarded;
var
  X: TCodeIndex;
  St: TIndexStore;
  Text: string;
begin
  X := TCodeIndex.Create();
  X.Update('/w/src/main.pas', Main);
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Put(X.FileAt('/w/src/main.pas'));
  St.Save();
  Text := FFs.ReadText('/w/.ide/index/files.idx');
  FFs.AddFile('/w/.ide/index/files.idx', Copy(Text, 0, Length(Text) div 2));
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Load();
  AssertEquals('truncated', 0, St.Count());
  FFs.AddFile('/w/.ide/index/files.idx', 'hexagram-index ' + IntToStr(IndexFormatVersion) + #10 + 'F 99999:x');
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Load();
  AssertEquals('a length past the end', 0, St.Count());
end;

procedure TIndexStoreTests.TestSaveOnlyWhenChanged;
var
  X: TCodeIndex;
  St: TIndexStore;
begin
  X := TCodeIndex.Create();
  X.Update('/w/src/main.pas', Main);
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Load();
  AssertFalse('nothing yet', St.Changed());
  St.Save();
  AssertFalse('nothing written', FFs.Exists('/w/.ide/index/files.idx'));
  St.Put(X.FileAt('/w/src/main.pas'));
  AssertTrue(St.Changed());
  St.Save();
  AssertFalse('saved', St.Changed());
  St.Put(X.FileAt('/w/src/main.pas'));
  AssertFalse('the same entry again', St.Changed());
end;

procedure TIndexStoreTests.TestIndexFilesReusesUnchanged;
var
  X: TCodeIndex;
  Stores: TIndexStores;
  Paths: TList<string>;
  Stats: TIndexStats;
begin
  FFs.AddFile('/w/src/demo.shapes.pas', Shapes);
  FFs.AddFile('/w/src/main.pas', Main);
  Paths := TList<string>.Create();
  Paths.Add('/w/src/demo.shapes.pas');
  Paths.Add('/w/src/main.pas');
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  X := TCodeIndex.Create();
  Stats := IndexFiles(X, Paths, FFs, Stores);
  AssertEquals('cold: both parsed', 2, Stats.Parsed);
  AssertEquals(0, Stats.Reused);
  Stores.SaveAll();
  AssertTrue('in the project', FFs.Exists('/w/.ide/index/files.idx'));

  FFs.AddFile('/w/src/main.pas', Main + #10);
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  X := TCodeIndex.Create();
  Stats := IndexFiles(X, Paths, FFs, Stores);
  AssertEquals('warm: only the edited one parsed', 1, Stats.Parsed);
  AssertEquals(1, Stats.Reused);
  AssertEquals(2, X.FileCount());
  AssertEquals('the reused file answers queries', 'demo.shapes', X.FindSymbols('TShape', True, 5)[0].UnitName);
  AssertEquals('/w/src/demo.shapes.pas', X.UnitFile('', 'demo.shapes'));
  AssertEquals(1, X.FilesMentioning('MaxShapes').Count);
  AssertTrue('the edit is kept', Stores.Changed());
end;

procedure TIndexStoreTests.TestIndexFilesDropsVanishedEntries;
var
  X: TCodeIndex;
  Stores: TIndexStores;
  Paths: TList<string>;
  St: TIndexStore;
begin
  FFs.AddFile('/w/src/demo.shapes.pas', Shapes);
  FFs.AddFile('/w/src/main.pas', Main);
  Paths := TList<string>.Create();
  Paths.Add('/w/src/demo.shapes.pas');
  Paths.Add('/w/src/main.pas');
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  IndexFiles(TCodeIndex.Create(), Paths, FFs, Stores);
  Stores.SaveAll();

  Paths.Delete(1);
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  X := TCodeIndex.Create();
  IndexFiles(X, Paths, FFs, Stores);
  AssertTrue('a file no longer indexed is dropped', Stores.Changed());
  Stores.SaveAll();
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Load();
  AssertEquals(1, St.Count());
end;

{ Project files go to the project's store; others to a shared cache store
  per directory, so each library is indexed once for every project. }
procedure TIndexStoreTests.TestStoreForPath;
var
  Stores: TIndexStores;
  A, B, C, D: TIndexStore;
begin
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  A := Stores.StoreFor('/w/src/main.pas');
  B := Stores.StoreFor('/w/lib/deep/x.pas');
  C := Stores.StoreFor('/opt/blaise/stdlib/sysutils.pas');
  D := Stores.StoreFor('/opt/blaise/stdlib/classes.pas');
  AssertEquals('/w/.ide/index/files.idx', A.Path);
  AssertTrue('one project store', A = B);
  AssertTrue('one store per directory', C = D);
  AssertTrue('in the cache', Pos('/cache/', C.Path) = 0);
  AssertTrue('not the project''s', C <> A);
  AssertTrue('another directory, another store', Stores.StoreFor('/opt/blaise/rtl/system.pas') <> C);
end;

{ Asked to stop (the window is closing), indexing ends between files:
  what it did is kept, nothing is pruned, and the rest is left as it was. }
procedure TIndexStoreTests.TestIndexFilesStopsWhenCancelled;
var
  X: TCodeIndex;
  Stores: TIndexStores;
  Paths: TList<string>;
  Stats: TIndexStats;
  Asked: Int;
  St: TIndexStore;
begin
  FFs.AddFile('/w/src/demo.shapes.pas', Shapes);
  FFs.AddFile('/w/src/main.pas', Main);
  Paths := TList<string>.Create();
  Paths.Add('/w/src/demo.shapes.pas');
  Paths.Add('/w/src/main.pas');
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  IndexFiles(TCodeIndex.Create(), Paths, FFs, Stores);
  Stores.SaveAll();

  FFs.AddFile('/w/src/demo.shapes.pas', Shapes + #10);
  Stores := TIndexStores.Create(FFs, '/w', '/cache');
  X := TCodeIndex.Create();
  Asked := 0;
  Stats := IndexFiles(X, Paths, FFs, Stores,
    function (): Boolean
    begin
      Asked := Asked + 1;
      Result := Asked > 1;
    end);
  AssertTrue('stopped', Stats.Cancelled);
  AssertEquals('the first file only', 1, Stats.Parsed);
  AssertEquals(1, X.FileCount());
  Stores.SaveAll();
  St := TIndexStore.Create(FFs, '/w/.ide/index/files.idx');
  St.Load();
  AssertEquals('the file not reached is not pruned', 2, St.Count());
  AssertTrue('the edit is kept', St.Lookup('/w/src/demo.shapes.pas', ContentHash(Shapes + #10)) <> nil);
end;

initialization
  RegisterTest(TIndexStoreTests);

end.
