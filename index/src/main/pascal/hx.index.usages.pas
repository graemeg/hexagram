{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Find Usages (docs/plan.adoc, "Code graph"): the files that write a
  declaration's name, from the occurrence index, then each occurrence
  confirmed by the resolver -- a usage is a name that resolves to that
  declaration, so a same-named one elsewhere is not one, nor is the name in
  a comment or a string (they are not identifiers).  The declaration itself
  is not a usage. }

unit hx.index.usages;

interface

uses
  Generics.Collections, hx.core.search, hx.lang.resolve, hx.index.code;

type
  { The text of APath (an open editor's, else the file's). }
  TFileTextFunc = reference to function(const APath: string; out AText: string): Boolean;

{ The usages of ATarget, written AName: by file (in path order), then in
  file order.  AAlso (or nil) are other declarations of the same thing (a
  routine's implementation): each is a usage, and so is a name that
  resolves to one. }
function FindUsages(AIndex: TCodeIndex; const ATarget: TDeclTarget; AAlso: TList<TDeclTarget>;
  const AName: string; ATextOf: TFileTextFunc): TList<TSearchHit>;

implementation

uses
  SysUtils;

function Same(const T: TDeclTarget; const APath: string; AOffset: Int): Boolean;
begin
  Result := (T.Path = APath) and (T.Offset = AOffset);
end;

function FindUsages(AIndex: TCodeIndex; const ATarget: TDeclTarget; AAlso: TList<TDeclTarget>;
  const AName: string; ATextOf: TFileTextFunc): TList<TSearchHit>;
var
  Finder: TDeclFinder;
  Files: TList<string>;
  Path, Text: string;
  Off, I, J, LineStart, LineEnd, Line: Int;
  T, A: TDeclTarget;
  H: TSearchHit;
  Hit: Boolean;
begin
  Result := TList<TSearchHit>.Create();
  Finder := TDeclFinder.Create(
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      APath := AIndex.UnitFile(AUnit);
      Result := (APath <> '') and ATextOf(APath, AText);
    end);
  Files := AIndex.FilesMentioning(AName);
  { Path order: an insertion sort (a handful of files). }
  for I := 1 to Files.Count - 1 do
  begin
    Path := Files[I];
    J := I - 1;
    while (J >= 0) and (CompareStr(Files[J], Path) > 0) do
    begin
      Files[J + 1] := Files[J];
      J := J - 1;
    end;
    Files[J + 1] := Path;
  end;
  for Path in Files do
  begin
    if not ATextOf(Path, Text) then
      Continue;
    Line := 0;
    LineStart := 0;
    for Off in AIndex.OccurrencesIn(Path, AName) do
    begin
      if Same(ATarget, Path, Off) then
        Continue;
      Hit := False;
      if AAlso <> nil then
        for A in AAlso do
          if Same(A, Path, Off) then
            Hit := True;
      if not Hit then
      begin
        T := Finder.Find(Path, Text, Off);
        Hit := T.Found and Same(ATarget, T.Path, T.Offset);
        if T.Found and (AAlso <> nil) then
          for A in AAlso do
            if Same(A, T.Path, T.Offset) then
              Hit := True;
      end;
      if not Hit then
        Continue;
      { Offsets come in order: the line only moves on. }
      for I := LineStart to Off - 1 do
        if Text[I] = 10 then
        begin
          Line := Line + 1;
          LineStart := I + 1;
        end;
      LineEnd := LineStart;
      while (LineEnd < Length(Text)) and (Text[LineEnd] <> 10) do
        LineEnd := LineEnd + 1;
      H.Path := Path;
      H.Line := Line;
      H.Col := Off - LineStart;
      H.Length := Length(AName);
      H.LineText := Copy(Text, LineStart, LineEnd - LineStart);
      Result.Add(H);
    end;
  end;
end;

end.
