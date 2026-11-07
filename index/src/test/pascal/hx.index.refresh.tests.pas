{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.index.refresh.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.files, hx.core.memfs, hx.index.code,
  hx.index.refresh;

type
  TIndexRefreshTests = class(TTestCase)
  private
    FFs: TMemoryFileSystem;
    FIndex: TCodeIndex;
    FRefresh: TIndexRefresh;
    FOpen: string;
    function Apply(const APath: string; ADeleted: Boolean): TRefreshChanges;
    function Joined(L: TList<string>): string;
  protected
    procedure SetUp; override;
  published
    procedure TestRootIsWatched;
    procedure TestChangedFileIsIndexedAgain;
    procedure TestChangedFileSeenFromItsDirectory;
    procedure TestOpenFileIsLeftToItsEditor;
    procedure TestNewFile;
    procedure TestNewDirectory;
    procedure TestDeletedFile;
    procedure TestAtomicSave;
    procedure TestDeletedDirectory;
    procedure TestOtherPathsAreIgnored;
  end;

implementation

function UnitText(const AName, AType: string): string;
begin
  Result := 'unit ' + AName + ';' + #10 + 'interface' + #10 + 'type' + #10 + '  ' + AType + ' = class' + #10 +
    '  end;' + #10 + 'implementation' + #10 + 'end.';
end;

procedure TIndexRefreshTests.SetUp;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/p/project.xml', '<project/>');
  FFs.AddFile('/p/src/a.pas', UnitText('a', 'TAlpha'));
  FFs.AddFile('/p/src/sub/b.pas', UnitText('b', 'TBeta'));
  FFs.AddFile('/p/src/readme.txt', 'notes');
  FFs.AddFile('/p/target/gen.pas', UnitText('gen', 'TGen'));
  FFs.AddFile('/p/.git/x.pas', UnitText('x', 'TX'));
  FIndex := TCodeIndex.Create();
  FIndex.Update('/p/src/a.pas', FFs.ReadText('/p/src/a.pas'));
  FIndex.Update('/p/src/sub/b.pas', FFs.ReadText('/p/src/sub/b.pas'));
  FRefresh := TIndexRefresh.Create(FIndex, FFs,
    function (const AName: string): Boolean
    begin
      Result := (AName = 'target') or (AName = '.git');
    end);
  FOpen := '';
end;

function TIndexRefreshTests.Apply(const APath: string; ADeleted: Boolean): TRefreshChanges;
var
  E: TFileEvent;
  Open: string;
begin
  E.Path := APath;
  E.Deleted := ADeleted;
  Open := FOpen;
  Result := FRefresh.Apply(E,
    function (const P: string): Boolean
    begin
      Result := P = Open;
    end);
end;

function TIndexRefreshTests.Joined(L: TList<string>): string;
var
  I: Int;
  Sorted: TList<string>;
begin
  Sorted := TList<string>.Create();
  Sorted.AddRange(L);
  Sorted.Sort((A, B) -> CompareStr(A, B));
  Result := '';
  for I := 0 to Sorted.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + Sorted[I];
  end;
end;

{ The directories under a root (build output and hidden ones left out)
  and the Pascal sources in them. }
procedure TIndexRefreshTests.TestRootIsWatched;
begin
  AssertEquals('directories only', '/p /p/src /p/src/sub', Joined(FRefresh.AddRoot('/p')));
  AssertEquals('indexing is the caller''s', 2, FIndex.FileCount());
  AssertEquals('a root once', '', Joined(FRefresh.AddRoot('/p')));
end;

procedure TIndexRefreshTests.TestChangedFileIsIndexedAgain;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.AddFile('/p/src/a.pas', UnitText('a', 'TAlphaRenamed'));
  C := Apply('/p/src/a.pas', False);
  AssertEquals('/p/src/a.pas', Joined(C.Updated));
  AssertEquals(1, FIndex.TopLevelNamed('TAlphaRenamed').Count);
  AssertEquals(0, FIndex.TopLevelNamed('TAlpha').Count);
end;

{ An open editor's text is what the index holds for its file. }
{ Sources are not watched one by one (a descriptor each): a directory's
  event lists it again, and a source whose time changed is indexed again. }
procedure TIndexRefreshTests.TestChangedFileSeenFromItsDirectory;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.AddFile('/p/src/a.pas', UnitText('a', 'TAlphaRewritten'));
  C := Apply('/p/src', False);
  AssertEquals('/p/src/a.pas', Joined(C.Updated));
  AssertEquals(1, FIndex.TopLevelNamed('TAlphaRewritten').Count);
  AssertEquals('unchanged since', '', Joined(Apply('/p/src', False).Updated));
end;

procedure TIndexRefreshTests.TestOpenFileIsLeftToItsEditor;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FOpen := '/p/src/a.pas';
  FFs.AddFile('/p/src/a.pas', UnitText('a', 'TAlphaRenamed'));
  C := Apply('/p/src/a.pas', False);
  AssertEquals('', Joined(C.Updated));
  AssertEquals(1, FIndex.TopLevelNamed('TAlpha').Count);
end;

procedure TIndexRefreshTests.TestNewFile;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.AddFile('/p/src/c.pas', UnitText('c', 'TGamma'));
  FFs.AddFile('/p/src/c.txt', 'not a source');
  C := Apply('/p/src', False);
  AssertEquals('/p/src/c.pas', Joined(C.Added));
  AssertEquals('', Joined(C.Watch));
  AssertEquals('/p/src', Joined(C.Directories));
  AssertEquals('c', FIndex.FindSymbols('TGamma', True, 5)[0].UnitName);
  AssertEquals('once', '', Joined(Apply('/p/src', False).Added));
end;

procedure TIndexRefreshTests.TestNewDirectory;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.AddFile('/p/src/more/deep/d.pas', UnitText('d', 'TDelta'));
  C := Apply('/p/src', False);
  AssertEquals('/p/src/more /p/src/more/deep', Joined(C.Watch));
  AssertEquals('/p/src/more/deep/d.pas', Joined(C.Added));
  AssertEquals(1, FIndex.FindSymbols('TDelta', True, 5).Count);
end;

procedure TIndexRefreshTests.TestDeletedFile;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.Remove('/p/src/a.pas');
  C := Apply('/p/src/a.pas', True);
  AssertEquals('/p/src/a.pas', Joined(C.Removed));
  AssertEquals('', Joined(C.Unwatch));
  AssertEquals(0, FIndex.TopLevelNamed('TAlpha').Count);
  AssertEquals('the directory''s event after it', '', Joined(Apply('/p/src', False).Removed));
end;

{ Written to a new file and renamed over the old one: the watch is lost,
  the file is still there with new text. }
procedure TIndexRefreshTests.TestAtomicSave;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.AddFile('/p/src/a.pas', UnitText('a', 'TAlphaSaved'));
  C := Apply('/p/src/a.pas', True);
  AssertEquals('/p/src/a.pas', Joined(C.Updated));
  AssertEquals('the watcher follows it itself', '', Joined(C.Watch) + Joined(C.Unwatch));
  AssertEquals('', Joined(C.Removed));
  AssertEquals(1, FIndex.FindSymbols('TAlphaSaved', True, 5).Count);
end;

procedure TIndexRefreshTests.TestDeletedDirectory;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  FFs.Remove('/p/src/sub');
  C := Apply('/p/src', False);
  AssertEquals('/p/src/sub/b.pas', Joined(C.Removed));
  AssertEquals('/p/src/sub', Joined(C.Unwatch));
  AssertEquals(0, FIndex.TopLevelNamed('TBeta').Count);
  FFs.AddFile('/p/src/sub/b.pas', UnitText('b', 'TBeta'));
  C := Apply('/p/src', False);
  AssertEquals('back again', '/p/src/sub', Joined(C.Watch));
  AssertEquals('/p/src/sub/b.pas', Joined(C.Added));
end;

procedure TIndexRefreshTests.TestOtherPathsAreIgnored;
var
  C: TRefreshChanges;
begin
  FRefresh.AddRoot('/p');
  C := Apply('/elsewhere/z.pas', False);
  AssertEquals('', Joined(C.Updated) + Joined(C.Added) + Joined(C.Removed) + Joined(C.Watch));
  C := Apply('/p/src/readme.txt', False);
  AssertEquals('', Joined(C.Updated));
end;

initialization
  RegisterTest(TIndexRefreshTests);
end.
