{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The persisted code index (docs/plan.adoc, "Code graph", Scopes and
  storage).  Each indexed file is kept with the ContentHash of the text it
  was built from; a warm start reads and hashes every file, and parses only
  those whose hash is not stored.

  A project's own files are stored in <project>/.ide/index/files.idx.  Any
  other file (the toolchain's units, PasBuild library sources) is stored in
  the cache directory, one store per source directory, so that every
  project shares it.

  Format: a header line 'hexagram-index <version>', then per file

    F <path> <unit> <hash> <symbols> <identifiers>
    S <kind> <name> <container> <detail> <offset>      (one per symbol)
    O <identifier> <count> <offset delta>...          (one per identifier)

  with each string written as <length>:<bytes> and each line ended by a
  line feed.  A store that is unreadable, damaged or of another version is
  discarded and rebuilt; bump IndexFormatVersion when the content of an
  entry changes meaning (the outline, the occurrence rules).  Stores belong
  to one thread at a time.

  Version 2: version 1 stores could hold entries lexed without keywords
  (a race over the keyword table between the indexing thread and the UI
  thread), reused for as long as the file's text did not change. }

unit hx.index.store;

interface

uses
  SysUtils, Generics.Collections, hx.core.files, hx.index.code;

const
  IndexFormatVersion = 2;

type
  EIndexFormat = class(Exception);

  TIndexStore = class
  private
    FFs: IFileSystem;
    FPath: string;
    FEntries: TDictionary<string, TIndexedFile>;
    FChanged: Boolean;
  public
    constructor Create(AFs: IFileSystem; const APath: string);
    { Read the store file; nothing when it is missing, unreadable, damaged
      or of another format version. }
    procedure Load();
    function Count(): Int;
    { The entry for APath built from text with AHash; nil when there is
      none or the file has changed since. }
    function Lookup(const APath, AHash: string): TIndexedFile;
    procedure Put(AFile: TIndexedFile);
    procedure Remove(const APath: string);
    function Paths(): TList<string>;
    { Whether it differs from the store file. }
    function Changed(): Boolean;
    { Write the store file when it has changed. }
    procedure Save();
    property Path: string read FPath;
  end;

  { The stores of one project: its own, and the shared ones in the cache. }
  TIndexStores = class
  private
    FFs: IFileSystem;
    FProjectDir: string;
    FCacheDir: string;
    FStores: TDictionary<string, TIndexStore>;
    { The paths indexed through each store this time. }
    FSeen: TDictionary<string, Boolean>;
  public
    constructor Create(AFs: IFileSystem; const AProjectDir, ACacheDir: string);
    { The store APath belongs in, loaded on first use. }
    function StoreFor(const APath: string): TIndexStore;
    procedure MarkSeen(const APath: string);
    { Drop entries of files no longer indexed: in the project's store,
      every path not seen this time; in a shared store, files that no
      longer exist (another project may index the rest). }
    procedure Prune();
    function Changed(): Boolean;
    { Save every changed store; a store that cannot be written is left to
      be rebuilt next time. }
    procedure SaveAll();
  end;

  TIndexStats = record
    { Files parsed, and files taken from a store unchanged. }
    Parsed: Int;
    Reused: Int;
    { Files that could not be read. }
    Failed: Int;
    { Stopped early when asked (the stores were not pruned). }
    Cancelled: Boolean;
  end;

  { Asked between files; True stops the indexing. }
  TIndexCancelled = reference to function(): Boolean;

function EncodeIndexedFile(AFile: TIndexedFile): string;
{ The file record at APos, which is left after it; raises EIndexFormat. }
function DecodeIndexedFile(const AText: string; var APos: Int): TIndexedFile;
{ Index APaths into AIndex, reusing the stored entry of each file whose
  text is unchanged and storing the rest; then prune the stores. }
function IndexFiles(AIndex: TCodeIndex; APaths: TList<string>; AFs: IFileSystem;
  AStores: TIndexStores): TIndexStats; overload;
{ As above, stopping between files once ACancelled says so: what was done
  is kept and the stores are not pruned. }
function IndexFiles(AIndex: TCodeIndex; APaths: TList<string>; AFs: IFileSystem;
  AStores: TIndexStores; ACancelled: TIndexCancelled): TIndexStats; overload;
{ The index of APaths: through the stores of AProjectDir and ACacheDir,
  which are saved afterwards, or parsed afresh when ACacheDir is ''.  A
  file that cannot be read or parsed is left out. }
function BuildIndex(APaths: TList<string>; AFs: IFileSystem; const AProjectDir, ACacheDir: string): TCodeIndex; overload;
{ As above, stopping between files once ACancelled says so. }
function BuildIndex(APaths: TList<string>; AFs: IFileSystem; const AProjectDir, ACacheDir: string;
  ACancelled: TIndexCancelled): TCodeIndex; overload;
{ ~/.cache/hexagram/index ($XDG_CACHE_HOME when set). }
function DefaultIndexCacheDir(): string;
{ <project>/.ide/index/files.idx }
function ProjectStorePath(const AProjectDir: string): string;

implementation

uses
  StrUtils, hx.core.text, hx.lang.outline;

const
  Header = 'hexagram-index ';

procedure PutStr(SB: TStringBuilder; const S: string);
begin
  SB.Append(IntToStr(Length(S)));
  SB.Append(':');
  SB.Append(S);
  SB.Append(' ');
end;

procedure PutInt(SB: TStringBuilder; N: Int);
begin
  SB.Append(IntToStr(N));
  SB.Append(' ');
end;

function EncodeIndexedFile(AFile: TIndexedFile): string;
var
  SB: TStringBuilder;
  S: TCodeSymbol;
  Keys: TList<string>;
  K: string;
  L: TList<Int>;
  I, Prev: Int;
begin
  SB := TStringBuilder.Create();
  Keys := AFile.Occurrences.Keys();
  SB.Append('F ');
  PutStr(SB, AFile.Path);
  PutStr(SB, AFile.UnitName);
  PutStr(SB, AFile.Hash);
  PutInt(SB, AFile.Symbols.Count);
  PutInt(SB, Keys.Count);
  SB.Append(#10);
  for S in AFile.Symbols do
  begin
    SB.Append('S ');
    PutStr(SB, OutlineKindName(S.Kind));
    PutStr(SB, S.Name);
    PutStr(SB, S.Container);
    PutStr(SB, S.Detail);
    PutInt(SB, S.Offset);
    SB.Append(#10);
  end;
  for K in Keys do
  begin
    L := AFile.Occurrences[K];
    SB.Append('O ');
    PutStr(SB, K);
    PutInt(SB, L.Count);
    Prev := 0;
    for I := 0 to L.Count - 1 do
    begin
      PutInt(SB, L[I] - Prev);
      Prev := L[I];
    end;
    SB.Append(#10);
  end;
  Result := SB.ToString();
end;

type
  TReader = class
  private
    FText: string;
    FPos: Int;
    procedure Fail(const AWhat: string);
  public
    constructor Create(const AText: string; APos: Int);
    procedure Expect(B: Byte);
    function ReadInt(): Int;
    function ReadStr(): string;
    procedure EndLine();
  end;

constructor TReader.Create(const AText: string; APos: Int);
begin
  FText := AText;
  FPos := APos;
end;

procedure TReader.Fail(const AWhat: string);
begin
  raise EIndexFormat.Create('Damaged index: ' + AWhat + ' at ' + IntToStr(FPos));
end;

procedure TReader.Expect(B: Byte);
begin
  if (FPos >= Length(FText)) or (FText[FPos] <> B) then
    Fail('expected ' + Chr(B));
  FPos := FPos + 1;
end;

function TReader.ReadInt(): Int;
var
  Neg: Boolean;
  Digits: Int;
begin
  Result := 0;
  Neg := (FPos < Length(FText)) and (FText[FPos] = Ord('-'));
  if Neg then
    FPos := FPos + 1;
  Digits := 0;
  while (FPos < Length(FText)) and (FText[FPos] >= Ord('0')) and (FText[FPos] <= Ord('9')) do
  begin
    Result := Result * 10 + (FText[FPos] - Ord('0'));
    FPos := FPos + 1;
    Digits := Digits + 1;
  end;
  if (Digits = 0) or (Digits > 18) then
    Fail('a number');
  if Neg then
    Result := -Result;
  Expect(Ord(' '));
end;

function TReader.ReadStr(): string;
var
  N: Int;
  Digits: Int;
begin
  N := 0;
  Digits := 0;
  while (FPos < Length(FText)) and (FText[FPos] >= Ord('0')) and (FText[FPos] <= Ord('9')) do
  begin
    N := N * 10 + (FText[FPos] - Ord('0'));
    FPos := FPos + 1;
    Digits := Digits + 1;
  end;
  if (Digits = 0) or (Digits > 18) then
    Fail('a length');
  Expect(Ord(':'));
  if N > Length(FText) - FPos then
    Fail('a length past the end');
  Result := Copy(FText, FPos, N);
  FPos := FPos + N;
  Expect(Ord(' '));
end;

procedure TReader.EndLine();
begin
  Expect(10);
end;

function KindNamed(const AName: string; out AKind: TOutlineKind): Boolean;
var
  K: TOutlineKind;
begin
  for K := okClass to okVar do
    if OutlineKindName(K) = AName then
    begin
      AKind := K;
      Exit(True);
    end;
  Result := False;
end;

function DecodeIndexedFile(const AText: string; var APos: Int): TIndexedFile;
var
  R: TReader;
  NSym, NOcc, I, J, N, At: Int;
  S: TCodeSymbol;
  K: string;
  L: TList<Int>;
begin
  R := TReader.Create(AText, APos);
  R.Expect(Ord('F'));
  R.Expect(Ord(' '));
  Result := TIndexedFile.Create(R.ReadStr());
  Result.UnitName := R.ReadStr();
  Result.Hash := R.ReadStr();
  NSym := R.ReadInt();
  NOcc := R.ReadInt();
  R.EndLine();
  if (NSym < 0) or (NOcc < 0) then
    R.Fail('a count');
  for I := 0 to NSym - 1 do
  begin
    R.Expect(Ord('S'));
    R.Expect(Ord(' '));
    if not KindNamed(R.ReadStr(), S.Kind) then
      R.Fail('a kind');
    S.Name := R.ReadStr();
    S.Container := R.ReadStr();
    S.Detail := R.ReadStr();
    S.Offset := R.ReadInt();
    S.Path := Result.Path;
    S.UnitName := Result.UnitName;
    R.EndLine();
    Result.Symbols.Add(S);
  end;
  for I := 0 to NOcc - 1 do
  begin
    R.Expect(Ord('O'));
    R.Expect(Ord(' '));
    K := R.ReadStr();
    N := R.ReadInt();
    if N < 0 then
      R.Fail('a count');
    L := TList<Int>.Create();
    At := 0;
    for J := 0 to N - 1 do
    begin
      At := At + R.ReadInt();
      L.Add(At);
    end;
    R.EndLine();
    Result.Occurrences[K] := L;
  end;
  APos := R.FPos;
end;

{ TIndexStore }

constructor TIndexStore.Create(AFs: IFileSystem; const APath: string);
begin
  FFs := AFs;
  FPath := APath;
  FEntries := TDictionary<string, TIndexedFile>.Create();
end;

procedure TIndexStore.Load();
var
  Text, First: string;
  P, Nl: Int;
  F: TIndexedFile;
  Loaded: TDictionary<string, TIndexedFile>;
begin
  FEntries := TDictionary<string, TIndexedFile>.Create();
  FChanged := False;
  if not FFs.Exists(FPath) then
    Exit;
  try
    Text := FFs.ReadText(FPath);
  except
    on E: Exception do
      Exit;
  end;
  Nl := Pos(#10, Text);
  if Nl < 0 then
    Exit;
  First := Copy(Text, 0, Nl);
  if First <> Header + IntToStr(IndexFormatVersion) then
    Exit;
  Loaded := TDictionary<string, TIndexedFile>.Create();
  P := Nl + 1;
  try
    while P < Length(Text) do
    begin
      F := DecodeIndexedFile(Text, P);
      Loaded[F.Path] := F;
    end;
  except
    on E: EIndexFormat do
      Exit;
  end;
  FEntries := Loaded;
end;

function TIndexStore.Count(): Int;
begin
  Result := FEntries.Count;
end;

function TIndexStore.Lookup(const APath, AHash: string): TIndexedFile;
begin
  if not FEntries.TryGetValue(APath, Result) or (Result.Hash <> AHash) then
    Result := nil;
end;

procedure TIndexStore.Put(AFile: TIndexedFile);
var
  Old: TIndexedFile;
begin
  if FEntries.TryGetValue(AFile.Path, Old) and (Old.Hash = AFile.Hash) then
    Exit;
  FEntries[AFile.Path] := AFile;
  FChanged := True;
end;

procedure TIndexStore.Remove(const APath: string);
begin
  if FEntries.ContainsKey(APath) then
  begin
    FEntries.Remove(APath);
    FChanged := True;
  end;
end;

function TIndexStore.Paths(): TList<string>;
begin
  Result := FEntries.Keys();
end;

function TIndexStore.Changed(): Boolean;
begin
  Result := FChanged;
end;

procedure TIndexStore.Save();
var
  SB: TStringBuilder;
  Keys: TList<string>;
  K: string;
begin
  if not FChanged then
    Exit;
  SB := TStringBuilder.Create();
  SB.Append(Header + IntToStr(IndexFormatVersion));
  SB.Append(#10);
  Keys := FEntries.Keys();
  Keys.Sort((A, B) -> CompareStr(A, B));
  for K in Keys do
    SB.Append(EncodeIndexedFile(FEntries[K]));
  FFs.WriteText(FPath, SB.ToString());
  FChanged := False;
end;

{ TIndexStores }

constructor TIndexStores.Create(AFs: IFileSystem; const AProjectDir, ACacheDir: string);
begin
  FFs := AFs;
  FProjectDir := ExcludeTrailingPathDelimiter(AProjectDir);
  FCacheDir := ExcludeTrailingPathDelimiter(ACacheDir);
  FStores := TDictionary<string, TIndexStore>.Create();
  FSeen := TDictionary<string, Boolean>.Create();
end;

function DirOf(const APath: string): string;
var
  I: Int;
begin
  I := Length(APath) - 1;
  while (I >= 0) and (APath[I] <> Ord('/')) do
    I := I - 1;
  if I <= 0 then
    Exit('/');
  Result := Copy(APath, 0, I);
end;

function NameOf(const ADir: string): string;
var
  I: Int;
begin
  I := Length(ADir) - 1;
  while (I >= 0) and (ADir[I] <> Ord('/')) do
    I := I - 1;
  Result := Copy(ADir, I + 1, Length(ADir) - I - 1);
end;

function ProjectStorePath(const AProjectDir: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(AProjectDir) + '/.ide/index/files.idx';
end;

function TIndexStores.StoreFor(const APath: string): TIndexStore;
var
  Where, Dir: string;
begin
  if (FProjectDir <> '') and StartsWith(APath, FProjectDir + '/') then
    Where := ProjectStorePath(FProjectDir)
  else
  begin
    { One store per directory, named for it and its full path's hash. }
    Dir := DirOf(APath);
    Where := FCacheDir + '/' + NameOf(Dir) + '-' + ContentHash(Dir) + '.idx';
  end;
  if not FStores.TryGetValue(Where, Result) then
  begin
    Result := TIndexStore.Create(FFs, Where);
    Result.Load();
    FStores[Where] := Result;
  end;
end;

procedure TIndexStores.MarkSeen(const APath: string);
begin
  FSeen[APath] := True;
end;

procedure TIndexStores.Prune();
var
  Where, P: string;
  St: TIndexStore;
  Own: string;
begin
  Own := ProjectStorePath(FProjectDir);
  for Where in FStores.Keys() do
  begin
    St := FStores[Where];
    for P in St.Paths() do
      if Where = Own then
      begin
        if not FSeen.ContainsKey(P) then
          St.Remove(P);
      end
      else if not FSeen.ContainsKey(P) and not FFs.Exists(P) then
        St.Remove(P);
  end;
end;

function TIndexStores.Changed(): Boolean;
var
  St: TIndexStore;
begin
  for St in FStores.Values() do
    if St.Changed() then
      Exit(True);
  Result := False;
end;

procedure TIndexStores.SaveAll();
var
  St: TIndexStore;
begin
  for St in FStores.Values() do
    try
      St.Save();
    except
      on E: Exception do
        ;
    end;
end;

function IndexFiles(AIndex: TCodeIndex; APaths: TList<string>; AFs: IFileSystem;
  AStores: TIndexStores): TIndexStats;
begin
  Result := IndexFiles(AIndex, APaths, AFs, AStores, nil);
end;

function IndexFiles(AIndex: TCodeIndex; APaths: TList<string>; AFs: IFileSystem;
  AStores: TIndexStores; ACancelled: TIndexCancelled): TIndexStats;
var
  P, Text, H: string;
  St: TIndexStore;
  F: TIndexedFile;
begin
  Result.Parsed := 0;
  Result.Reused := 0;
  Result.Failed := 0;
  Result.Cancelled := False;
  for P in APaths do
  begin
    if (ACancelled <> nil) and ACancelled() then
    begin
      Result.Cancelled := True;
      Exit;
    end;
    try
      Text := AFs.ReadText(P);
    except
      on E: Exception do
      begin
        Result.Failed := Result.Failed + 1;
        Continue;
      end;
    end;
    AStores.MarkSeen(P);
    St := AStores.StoreFor(P);
    H := ContentHash(Text);
    F := St.Lookup(P, H);
    if F <> nil then
    begin
      AIndex.Add(F);
      Result.Reused := Result.Reused + 1;
      Continue;
    end;
    try
      AIndex.Update(P, Text);
    except
      on E: Exception do
      begin
        Result.Failed := Result.Failed + 1;
        Continue;
      end;
    end;
    St.Put(AIndex.FileAt(P));
    Result.Parsed := Result.Parsed + 1;
  end;
  AStores.Prune();
end;

function BuildIndex(APaths: TList<string>; AFs: IFileSystem; const AProjectDir, ACacheDir: string): TCodeIndex;
begin
  Result := BuildIndex(APaths, AFs, AProjectDir, ACacheDir, nil);
end;

function BuildIndex(APaths: TList<string>; AFs: IFileSystem; const AProjectDir, ACacheDir: string;
  ACancelled: TIndexCancelled): TCodeIndex;
var
  Stores: TIndexStores;
  P: string;
begin
  Result := TCodeIndex.Create();
  if ACacheDir <> '' then
  begin
    Stores := TIndexStores.Create(AFs, AProjectDir, ACacheDir);
    IndexFiles(Result, APaths, AFs, Stores, ACancelled);
    Stores.SaveAll();
    Exit;
  end;
  for P in APaths do
  begin
    if (ACancelled <> nil) and ACancelled() then
      Exit;
    try
      Result.Update(P, AFs.ReadText(P));
    except
      on E: Exception do
        ;
    end;
  end;
end;

function DefaultIndexCacheDir(): string;
var
  Base: string;
begin
  Base := GetEnvironmentVariable('XDG_CACHE_HOME');
  if Base = '' then
    Base := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + '.cache';
  Result := IncludeTrailingPathDelimiter(Base) + 'hexagram/index';
end;

end.
