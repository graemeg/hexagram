{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The code graph's in-memory index (docs/plan.adoc, "Code graph"): for each
  file, its unit name, its declarations ("stubs": kind, name, the type it
  is a member of, signature, position) and the identifiers it uses (name ->
  offsets).  References are not resolved here: Find Usages takes the files
  that mention a name and lets the resolver confirm each occurrence.

  An index belongs to one thread at a time: one is built on a worker and
  handed over, or updated where it is used. }

unit hx.index.code;

interface

uses
  Generics.Collections, hx.lang.tree, hx.lang.outline;

type
  TCodeSymbol = record
    Name: string;
    { The type it is a member of; '' for a top-level declaration. }
    Container: string;
    Kind: TOutlineKind;
    { A signature: '(const A: Int): Boolean', ': string'. }
    Detail: string;
    Path: string;
    UnitName: string;
    { The offset of its name in the file. }
    Offset: Int;
  end;

  TCodeSymbols = TList<TCodeSymbol>;

  TIndexedFile = class
  public
    Path: string;
    UnitName: string;
    { ContentHash of the text it was built from (hx.index.store). }
    Hash: string;
    Symbols: TCodeSymbols;
    { Lower-cased identifier -> the offsets where it is written. }
    Occurrences: TDictionary<string, TList<Int>>;
    constructor Create(const APath: string);
    { Each symbol's name, in order: a search tests these before copying a
      symbol (made on first use, as the entry does not change). }
    function Names(): TList<string>;
    { Each symbol's container, in order, likewise. }
    function Containers(): TList<string>;
  private
    FNames, FContainers: TList<string>;
  end;

  TCodeIndex = class
  private
    FFiles: TDictionary<string, TIndexedFile>;
    { By unit name, lower case: every file declaring it (modules may
      each have their own). }
    FUnits: TDictionary<string, TList<string>>;
    FSymbolCount: Int;
    function Build(const APath, AText: string; ARoot: TGreen): TIndexedFile;
  public
    constructor Create();
    { Index APath's text (parsed here), replacing what it had. }
    procedure Update(const APath, AText: string); overload;
    { The same with its tree, when the caller has parsed it already. }
    procedure Update(const APath, AText: string; ARoot: TGreen); overload;
    { Take AFile as its path's entry (one read back from a store). }
    procedure Add(AFile: TIndexedFile);
    procedure Remove(const APath: string);
    { The entry for APath; nil when it is not indexed. }
    function FileAt(const APath: string): TIndexedFile;
    function FileCount(): Int;
    function SymbolCount(): Int;
    function Paths(): TList<string>;
    { The file of the unit named AUnitName (any case) that AFromPath uses:
      of the files declaring it, the one whose directory shares the most
      directories with AFromPath's (its own module's), the first by path
      among equals; '' when none. }
    function UnitFile(const AFromPath, AUnitName: string): string;
    { Declarations matching APattern (fuzzy, as Go to File; a pattern with a
      dot matches Container.Name), best first, at most AMax; types only when
      ATypesOnly. }
    function FindSymbols(const APattern: string; ATypesOnly: Boolean; AMax: Int): TCodeSymbols;
    { A type's ancestors (the class or interfaces it names, a generic's
      arguments and a unit qualifier dropped), as written; empty when it is
      not indexed. }
    function Ancestors(const ATypeName: string): TList<string>;
    { The type named ATypeName (any case); False when it is not indexed. }
    function TypeSymbol(const ATypeName: string; out ASymbol: TCodeSymbol): Boolean;
    { The top-level declarations named AName (any case), types first. }
    function TopLevelNamed(const AName: string): TCodeSymbols;
    { The types that name ATypeName among their ancestors, by name. }
    function Subtypes(const ATypeName: string): TCodeSymbols;
    { The files that write AName as an identifier (any case). }
    function FilesMentioning(const AName: string): TList<string>;
    { Where APath writes AName; empty when it does not. }
    function OccurrencesIn(const APath, AName: string): TList<Int>;
  end;

function IsTypeKind(AKind: TOutlineKind): Boolean;
{ Go to Implementation for the declaration at AOffset of APath: a type's
  descendants (by name, through every level); a method's same-named
  methods in the descendants of its type (its overrides).  Empty for
  anything else, or a declaration the index does not hold. }
function Implementations(AIndex: TCodeIndex; const APath: string; AOffset: Int): TCodeSymbols;
{ The type names in a heritage list as the outline writes it:
  '(TList<TBase>,bui.IDraw)' gives TList and IDraw. }
function HeritageNames(const ADetail: string): TList<string>;
{ A key for a file's text: its length and 64-bit FNV-1a hash, in hex.  It
  tells an edited file from an unchanged one; it is not a cryptographic
  digest (SHA-256 would take most of a warm start's budget). }
function ContentHash(const AText: string): string;

implementation

uses
  SysUtils, hx.core.fuzzy, hx.core.paths, hx.lang.syntax, hx.lang.parser;

function IsTypeKind(AKind: TOutlineKind): Boolean;
begin
  Result := AKind in [okClass, okRecord, okInterface, okType];
end;

constructor TIndexedFile.Create(const APath: string);
begin
  Path := APath;
  Symbols := TCodeSymbols.Create();
  Occurrences := TDictionary<string, TList<Int>>.Create();
end;

constructor TCodeIndex.Create();
begin
  FFiles := TDictionary<string, TIndexedFile>.Create();
  FUnits := TDictionary<string, TList<string>>.Create();
end;

{ Each identifier token's offset under its lower-case name.  Walks the
  green tree, adding up widths: no red nodes are made (a 28,000-line unit
  has hundreds of thousands), so an edit's index update stays cheap. }
procedure AddOccurrences(N: TGreen; AOffset: Int; F: TIndexedFile);
var
  C: TGreen;
  At: Int;
  Key: string;
  L: TList<Int>;
begin
  if N.IsToken() then
  begin
    if N.Kind = skIdent then
    begin
      Key := LowerCase(N.Text);
      if not F.Occurrences.TryGetValue(Key, L) then
      begin
        L := TList<Int>.Create();
        F.Occurrences[Key] := L;
      end;
      L.Add(AOffset);
    end;
    Exit;
  end;
  At := AOffset;
  for C in N.Children do
  begin
    AddOccurrences(C, At, F);
    At := At + C.Width;
  end;
end;

function TCodeIndex.Build(const APath, AText: string; ARoot: TGreen): TIndexedFile;
var
  Items: TList<TOutlineItem>;
  I: Int;
  It: TOutlineItem;
  S: TCodeSymbol;
  Container: string;
  Seen: TDictionary<string, Boolean>;
begin
  Result := TIndexedFile.Create(APath);
  Result.UnitName := UnitNameOf(ARoot);
  Result.Hash := ContentHash(AText);
  Items := Outline(ARoot);
  Seen := TDictionary<string, Boolean>.Create();
  Container := '';
  for I := 0 to Items.Count - 1 do
  begin
    It := Items[I];
    if It.Depth = 0 then
    begin
      Container := '';
      if IsTypeKind(It.Kind) then
        Container := It.Name;
      { A method's implementation (TShape.Area) is not another symbol, nor
        is the body of a routine declared in the interface. }
      if Pos('.', It.Name) >= 0 then
        Continue;
      if (It.Kind in [okProcedure, okFunction, okConstructor, okDestructor, okOperator]) and
        Seen.ContainsKey(LowerCase(It.Name + It.Detail)) then
        Continue;
      Seen[LowerCase(It.Name + It.Detail)] := True;
    end;
    S.Name := It.Name;
    if It.Depth = 0 then
      S.Container := ''
    else
      S.Container := Container;
    S.Kind := It.Kind;
    S.Detail := It.Detail;
    S.Path := APath;
    S.UnitName := Result.UnitName;
    S.Offset := It.Offset;
    Result.Symbols.Add(S);
  end;
  AddOccurrences(ARoot, 0, Result);
end;

procedure TCodeIndex.Update(const APath, AText: string);
begin
  Update(APath, AText, Parse(AText));
end;

procedure TCodeIndex.Update(const APath, AText: string; ARoot: TGreen);
begin
  Add(Build(APath, AText, ARoot));
end;

procedure TCodeIndex.Add(AFile: TIndexedFile);
var
  Paths_: TList<string>;
begin
  Remove(AFile.Path);
  FFiles[AFile.Path] := AFile;
  FSymbolCount := FSymbolCount + AFile.Symbols.Count;
  if AFile.UnitName <> '' then
  begin
    if not FUnits.TryGetValue(LowerCase(AFile.UnitName), Paths_) then
    begin
      Paths_ := TList<string>.Create();
      FUnits[LowerCase(AFile.UnitName)] := Paths_;
    end;
    Paths_.Add(AFile.Path);
  end;
end;

function TCodeIndex.FileAt(const APath: string): TIndexedFile;
begin
  if not FFiles.TryGetValue(APath, Result) then
    Result := nil;
end;

function ContentHash(const AText: string): string;
const
  Digits = '0123456789abcdef';
var
  H: UInt64;
  I: Int;
begin
  H := 14695981039346656037;
  for I := 0 to Length(AText) - 1 do
    H := (H xor AText[I]) * 1099511628211;
  Result := '';
  for I := 0 to 15 do
  begin
    Result := Copy(Digits, Int(H and 15), 1) + Result;
    H := H shr 4;
  end;
  Result := IntToStr(Length(AText)) + '-' + Result;
end;

procedure TCodeIndex.Remove(const APath: string);
var
  F: TIndexedFile;
  P: TList<string>;
  I: Int;
begin
  if not FFiles.TryGetValue(APath, F) then
    Exit;
  FSymbolCount := FSymbolCount - F.Symbols.Count;
  if (F.UnitName <> '') and FUnits.TryGetValue(LowerCase(F.UnitName), P) then
  begin
    I := P.IndexOf(APath);
    if I >= 0 then
      P.Delete(I);
    if P.Count = 0 then
      FUnits.Remove(LowerCase(F.UnitName));
  end;
  FFiles.Remove(APath);
end;

function TCodeIndex.FileCount(): Int;
begin
  Result := FFiles.Count;
end;

function TCodeIndex.SymbolCount(): Int;
begin
  Result := FSymbolCount;
end;

function TCodeIndex.Paths(): TList<string>;
begin
  Result := FFiles.Keys();
end;

function TCodeIndex.UnitFile(const AFromPath, AUnitName: string): string;
var
  Paths_: TList<string>;
  P: string;
  Best, Shared: Int;
begin
  Result := '';
  if not FUnits.TryGetValue(LowerCase(AUnitName), Paths_) then
    Exit;
  Best := -1;
  for P in Paths_ do
  begin
    Shared := SharedDirs(P, AFromPath);
    if (Shared > Best) or ((Shared = Best) and (CompareStr(P, Result) < 0)) then
    begin
      Best := Shared;
      Result := P;
    end;
  end;
end;

{ A sorts after B among equal scores: by container, then name. }
function After(const A, B: TCodeSymbol): Boolean;
var
  C: Int;
begin
  C := CompareText(A.Container, B.Container);
  if C = 0 then
    C := CompareText(A.Name, B.Name);
  Result := C > 0;
end;

function TIndexedFile.Names(): TList<string>;
var
  I: Int;
begin
  if (FNames = nil) or (FNames.Count <> Symbols.Count) then
  begin
    FNames := TList<string>.Create();
    FContainers := TList<string>.Create();
    for I := 0 to Symbols.Count - 1 do
    begin
      FNames.Add(Symbols[I].Name);
      FContainers.Add(Symbols[I].Container);
    end;
  end;
  Result := FNames;
end;

function TIndexedFile.Containers(): TList<string>;
begin
  Names();
  Result := FContainers;
end;

function TCodeIndex.FindSymbols(const APattern: string; ATypesOnly: Boolean; AMax: Int): TCodeSymbols;
var
  F: TIndexedFile;
  S: TCodeSymbol;
  Scores: TList<Int>;
  Score, I, J: Int;
  Positions: TMatchPositions;
  Dotted: Boolean;
  Text, Lower, Before, After_: string;
  DotAt, K: Int;
  Names, Conts: TList<string>;
begin
  Result := TCodeSymbols.Create();
  Scores := TList<Int>.Create();
  Dotted := Pos('.', APattern) >= 0;
  Lower := LowerCase(APattern);
  { A pattern with one dot: what comes before and after it. }
  DotAt := Pos('.', Lower);
  if (DotAt >= 0) and (Pos('.', Copy(Lower, DotAt + 1, Length(Lower) - DotAt - 1)) >= 0) then
    DotAt := -1;
  if DotAt >= 0 then
  begin
    Before := Copy(Lower, 0, DotAt);
    After_ := Copy(Lower, DotAt + 1, Length(Lower) - DotAt - 1);
  end;
  for F in FFiles.Values() do
  begin
    Names := F.Names();
    Conts := F.Containers();
    for K := 0 to Names.Count - 1 do
    begin
      { A name that cannot match is passed over before its symbol is
        copied: by itself, or with its container for a dotted pattern. }
      if not Dotted or (Conts[K] = '') then
      begin
        if not CouldMatch(Lower, Names[K]) then
          Continue;
      end
      else if (DotAt >= 0) and (Pos('.', Conts[K]) < 0) then
      begin
        { One dot, none in the container: the pattern's dot is the one
          between them, so each side matches its own part. }
        if not (CouldMatch(After_, Names[K]) and CouldMatch(Before, Conts[K])) then
          Continue;
      end
      else if not CouldMatchJoined(Lower, Conts[K], Names[K]) then
        Continue;
      S := F.Symbols[K];
      if ATypesOnly and not IsTypeKind(S.Kind) then
        Continue;
      if Dotted and (S.Container <> '') then
        Text := S.Container + '.' + S.Name
      else
        Text := S.Name;
      { Full, and this text cannot score as well as the last kept. }
      if (Result.Count >= AMax) and (APattern <> '') and (FuzzyBound(Lower, Text) < Scores[Result.Count - 1]) then
        Continue;
      if (APattern <> '') and not FuzzyMatch(APattern, Text, Score, Positions) then
        Continue;
      if APattern = '' then
        Score := 0;
      { Full, and no better than the last: nothing to do. }
      if (Result.Count >= AMax) and (Score < Scores[Result.Count - 1]) then
        Continue;
      { Insert in order: best score, then by container, then name. }
      I := Result.Count;
      while (I > 0) and ((Scores[I - 1] < Score) or ((Scores[I - 1] = Score) and
        (After(Result[I - 1], S)))) do
        I := I - 1;
      if I >= AMax then
        Continue;
      Result.Insert(I, S);
      Scores.Insert(I, Score);
      if Result.Count > AMax then
      begin
        J := Result.Count - 1;
        Result.Delete(J);
        Scores.Delete(J);
      end;
    end;
  end;
end;

function HeritageNames(const ADetail: string): TList<string>;
var
  I, Depth: Int;
  Cur: string;

  procedure Flush();
  var
    Dot: Int;
  begin
    Cur := Trim(Cur);
    Dot := Length(Cur) - 1;
    while (Dot >= 0) and (Cur[Dot] <> Ord('.')) do
      Dot := Dot - 1;
    if Dot >= 0 then
      Cur := Copy(Cur, Dot + 1, Length(Cur) - Dot - 1);
    if Cur <> '' then
      Result.Add(Cur);
    Cur := '';
  end;

begin
  Result := TList<string>.Create();
  if (Length(ADetail) < 2) or (ADetail[0] <> Ord('(')) then
    Exit;
  Depth := 0;
  Cur := '';
  for I := 1 to Length(ADetail) - 1 do
    case ADetail[I] of
      60: Depth := Depth + 1;   { < }
      62: Depth := Depth - 1;   { > }
      44: if Depth = 0 then Flush();   { , }
      41: if Depth = 0 then             { ) }
          begin
            Flush();
            Break;
          end;
    else
      if Depth = 0 then
        Cur := Cur + Copy(ADetail, I, 1);
    end;
end;

function TCodeIndex.TypeSymbol(const ATypeName: string; out ASymbol: TCodeSymbol): Boolean;
var
  F: TIndexedFile;
  S: TCodeSymbol;
begin
  for F in FFiles.Values() do
    for S in F.Symbols do
      if IsTypeKind(S.Kind) and (S.Container = '') and SameText(S.Name, ATypeName) then
      begin
        ASymbol := S;
        Exit(True);
      end;
  Result := False;
end;

function TCodeIndex.TopLevelNamed(const AName: string): TCodeSymbols;
var
  F: TIndexedFile;
  S: TCodeSymbol;
  Others: TCodeSymbols;
begin
  Result := TCodeSymbols.Create();
  Others := TCodeSymbols.Create();
  for F in FFiles.Values() do
    for S in F.Symbols do
      if (S.Container = '') and SameText(S.Name, AName) then
        if IsTypeKind(S.Kind) then
          Result.Add(S)
        else
          Others.Add(S);
  Result.AddRange(Others);
end;

function TCodeIndex.Ancestors(const ATypeName: string): TList<string>;
var
  F: TIndexedFile;
  S: TCodeSymbol;
begin
  for F in FFiles.Values() do
    for S in F.Symbols do
      if IsTypeKind(S.Kind) and (S.Container = '') and SameText(S.Name, ATypeName) then
        Exit(HeritageNames(S.Detail));
  Result := TList<string>.Create();
end;

function IsMethodKind(AKind: TOutlineKind): Boolean;
begin
  Result := AKind in [okConstructor, okDestructor, okProcedure, okFunction];
end;

{ Every type below ATypeName, nearest first. }
function Descendants(AIndex: TCodeIndex; const ATypeName: string): TCodeSymbols;
var
  Seen: TDictionary<string, Boolean>;
  I: Int;
  S: TCodeSymbol;
begin
  Result := TCodeSymbols.Create();
  Seen := TDictionary<string, Boolean>.Create();
  Seen[LowerCase(ATypeName)] := True;
  for S in AIndex.Subtypes(ATypeName) do
    if not Seen.ContainsKey(LowerCase(S.Name)) then
    begin
      Seen[LowerCase(S.Name)] := True;
      Result.Add(S);
    end;
  I := 0;
  while I < Result.Count do
  begin
    for S in AIndex.Subtypes(Result[I].Name) do
      if not Seen.ContainsKey(LowerCase(S.Name)) then
      begin
        Seen[LowerCase(S.Name)] := True;
        Result.Add(S);
      end;
    I := I + 1;
  end;
end;

function Implementations(AIndex: TCodeIndex; const APath: string; AOffset: Int): TCodeSymbols;
var
  F, DF: TIndexedFile;
  S, Decl, D, M: TCodeSymbol;
  Found: Boolean;
begin
  Result := TCodeSymbols.Create();
  F := AIndex.FileAt(APath);
  if F = nil then
    Exit;
  Found := False;
  for S in F.Symbols do
    if S.Offset = AOffset then
    begin
      Decl := S;
      Found := True;
      Break;
    end;
  if not Found then
    Exit;
  if IsTypeKind(Decl.Kind) and (Decl.Container = '') then
    Exit(Descendants(AIndex, Decl.Name));
  if not IsMethodKind(Decl.Kind) or (Decl.Container = '') then
    Exit;
  for D in Descendants(AIndex, Decl.Container) do
  begin
    DF := AIndex.FileAt(D.Path);
    if DF = nil then
      Continue;
    for M in DF.Symbols do
      if SameText(M.Container, D.Name) and SameText(M.Name, Decl.Name) and IsMethodKind(M.Kind) then
        Result.Add(M);
  end;
end;

function TCodeIndex.Subtypes(const ATypeName: string): TCodeSymbols;
var
  F: TIndexedFile;
  S: TCodeSymbol;
  A: string;
begin
  Result := TCodeSymbols.Create();
  for F in FFiles.Values() do
    for S in F.Symbols do
      if IsTypeKind(S.Kind) and (S.Container = '') then
        for A in HeritageNames(S.Detail) do
          if SameText(A, ATypeName) then
          begin
            Result.Add(S);
            Break;
          end;
end;

function TCodeIndex.FilesMentioning(const AName: string): TList<string>;
var
  F: TIndexedFile;
  Key: string;
begin
  Result := TList<string>.Create();
  Key := LowerCase(AName);
  for F in FFiles.Values() do
    if F.Occurrences.ContainsKey(Key) then
      Result.Add(F.Path);
end;

function TCodeIndex.OccurrencesIn(const APath, AName: string): TList<Int>;
var
  F: TIndexedFile;
begin
  if FFiles.TryGetValue(APath, F) and F.Occurrences.TryGetValue(LowerCase(AName), Result) then
    Exit;
  Result := TList<Int>.Create();
end;

end.
