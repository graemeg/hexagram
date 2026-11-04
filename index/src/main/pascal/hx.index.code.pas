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
    Symbols: TCodeSymbols;
    { Lower-cased identifier -> the offsets where it is written. }
    Occurrences: TDictionary<string, TList<Int>>;
    constructor Create(const APath: string);
  end;

  TCodeIndex = class
  private
    FFiles: TDictionary<string, TIndexedFile>;
    FUnits: TDictionary<string, string>;
    FSymbolCount: Int;
    function Build(const APath, AText: string; ARoot: TGreen): TIndexedFile;
  public
    constructor Create();
    { Index APath's text (parsed here), replacing what it had. }
    procedure Update(const APath, AText: string); overload;
    { The same with its tree, when the caller has parsed it already. }
    procedure Update(const APath, AText: string; ARoot: TGreen); overload;
    procedure Remove(const APath: string);
    function FileCount(): Int;
    function SymbolCount(): Int;
    function Paths(): TList<string>;
    { The file of the unit named AUnitName (any case); '' when none. }
    function UnitFile(const AUnitName: string): string;
    { Declarations matching APattern (fuzzy, as Go to File; a pattern with a
      dot matches Container.Name), best first, at most AMax; types only when
      ATypesOnly. }
    function FindSymbols(const APattern: string; ATypesOnly: Boolean; AMax: Int): TCodeSymbols;
    { The files that write AName as an identifier (any case). }
    function FilesMentioning(const AName: string): TList<string>;
    { Where APath writes AName; empty when it does not. }
    function OccurrencesIn(const APath, AName: string): TList<Int>;
  end;

function IsTypeKind(AKind: TOutlineKind): Boolean;

implementation

uses
  SysUtils, hx.core.fuzzy, hx.lang.syntax, hx.lang.parser;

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
  FUnits := TDictionary<string, string>.Create();
end;

{ The unit's or program's name, as its header writes it. }
function HeaderName(ARoot: TGreen): string;
var
  Root, H, C: TSyntaxNode;
begin
  Result := '';
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  H := Root.Child(skUnitHeader);
  if H = nil then
    H := Root.Child(skProgramHeader);
  if H = nil then
    Exit;
  for C in H.Children() do
    if C.IsToken() and ((C.Kind() = skIdent) or (C.Kind() = skDot) or (IsKeyword(C.Kind()) and (Result <> ''))) then
    begin
      if (C.Kind() <> skDot) and (Result <> '') and (Result[Length(Result) - 1] <> Ord('.')) then
        Break;
      Result := Result + C.Text();
    end
    else if C.IsToken() and (C.Kind() = skSemi) then
      Break;
end;

procedure AddOccurrences(N: TSyntaxNode; F: TIndexedFile);
var
  C: TSyntaxNode;
  Key: string;
  L: TList<Int>;
begin
  if N.IsToken() then
  begin
    if N.Kind() = skIdent then
    begin
      Key := LowerCase(N.Text());
      if not F.Occurrences.TryGetValue(Key, L) then
      begin
        L := TList<Int>.Create();
        F.Occurrences[Key] := L;
      end;
      L.Add(N.Start());
    end;
    Exit;
  end;
  for C in N.Children() do
    AddOccurrences(C, F);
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
  Result.UnitName := HeaderName(ARoot);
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
  AddOccurrences(TSyntaxNode.Create(ARoot, 0, nil), Result);
end;

procedure TCodeIndex.Update(const APath, AText: string);
begin
  Update(APath, AText, Parse(AText));
end;

procedure TCodeIndex.Update(const APath, AText: string; ARoot: TGreen);
var
  F: TIndexedFile;
begin
  Remove(APath);
  F := Build(APath, AText, ARoot);
  FFiles[APath] := F;
  FSymbolCount := FSymbolCount + F.Symbols.Count;
  if F.UnitName <> '' then
    FUnits[LowerCase(F.UnitName)] := APath;
end;

procedure TCodeIndex.Remove(const APath: string);
var
  F: TIndexedFile;
  P: string;
begin
  if not FFiles.TryGetValue(APath, F) then
    Exit;
  FSymbolCount := FSymbolCount - F.Symbols.Count;
  if (F.UnitName <> '') and FUnits.TryGetValue(LowerCase(F.UnitName), P) and (P = APath) then
    FUnits.Remove(LowerCase(F.UnitName));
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

function TCodeIndex.UnitFile(const AUnitName: string): string;
begin
  if not FUnits.TryGetValue(LowerCase(AUnitName), Result) then
    Result := '';
end;

function TCodeIndex.FindSymbols(const APattern: string; ATypesOnly: Boolean; AMax: Int): TCodeSymbols;
var
  F: TIndexedFile;
  S: TCodeSymbol;
  Scores: TList<Int>;
  Score, I, J: Int;
  Positions: TMatchPositions;
  Dotted: Boolean;
  Text: string;
begin
  Result := TCodeSymbols.Create();
  Scores := TList<Int>.Create();
  Dotted := Pos('.', APattern) >= 0;
  for F in FFiles.Values() do
    for S in F.Symbols do
    begin
      if ATypesOnly and not IsTypeKind(S.Kind) then
        Continue;
      Text := S.Name;
      if Dotted and (S.Container <> '') then
        Text := S.Container + '.' + S.Name;
      if (APattern <> '') and not FuzzyMatch(APattern, Text, Score, Positions) then
        Continue;
      if APattern = '' then
        Score := 0;
      { Insert in order: best score, then by name, then container. }
      I := Result.Count;
      while (I > 0) and ((Scores[I - 1] < Score) or ((Scores[I - 1] = Score) and
        (CompareText(Result[I - 1].Container + '.' + Result[I - 1].Name, S.Container + '.' + S.Name) > 0))) do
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
