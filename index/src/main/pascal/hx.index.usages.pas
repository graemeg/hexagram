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

type
  { A routine calling another (Call Hierarchy), with its calls. }
  TCaller = record
    { 'TShape.Area', 'Twice'; the unit or program for a main block. }
    Name: string;
    Path: string;
    { Where its name is (a method's own name, after its type): what
      resolves to it.  -1 for a main block, which nothing calls. }
    Offset: Int;
    Calls: TList<TSearchHit>;
  end;

{ The callers of ATarget (as FindUsages): each usage followed by an
  argument list's parenthesis, other than the declarations themselves,
  grouped by the routine around it, in path order then file order. }
function CallersOf(AIndex: TCodeIndex; const ATarget: TDeclTarget; AAlso: TList<TDeclTarget>;
  const AName: string; ATextOf: TFileTextFunc): TList<TCaller>;

implementation

uses
  SysUtils, hx.lang.tree, hx.lang.parser, hx.lang.outline;

function OffsetOfLine(const AText: string; ALine, ACol: Int): Int;
var
  L: Int;
begin
  Result := 0;
  L := 0;
  while (L < ALine) and (Result < Length(AText)) do
  begin
    if AText[Result] = 10 then
      L := L + 1;
    Result := Result + 1;
  end;
  Result := Result + ACol;
end;

{ A name at AOffset, ALength long, followed by '(' (spaces and line breaks
  between): a call, as Blaise writes every call. }
function IsCallAt(const AText: string; AOffset, ALength: Int): Boolean;
var
  I: Int;
begin
  I := AOffset + ALength;
  while (I < Length(AText)) and ((AText[I] = 32) or (AText[I] = 9) or (AText[I] = 10) or (AText[I] = 13)) do
    I := I + 1;
  Result := (I < Length(AText)) and (AText[I] = Ord('('));
end;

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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      APath := AIndex.UnitFile(AFrom, AUnit);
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

function CallersOf(AIndex: TCodeIndex; const ATarget: TDeclTarget; AAlso: TList<TDeclTarget>;
  const AName: string; ATextOf: TFileTextFunc): TList<TCaller>;
var
  Hits: TList<TSearchHit>;
  H: TSearchHit;
  Text, CurPath, Last, Key: string;
  Root: TGreen;
  Items: TList<TOutlineItem>;
  At, I, Best, Span, Dot: Int;
  Decl: TDeclTarget;
  Skip: Boolean;
  C: TCaller;
  ByKey: TDictionary<string, Int>;
begin
  Result := TList<TCaller>.Create();
  Hits := FindUsages(AIndex, ATarget, AAlso, AName, ATextOf);
  ByKey := TDictionary<string, Int>.Create();
  CurPath := '';
  Items := nil;
  Root := nil;
  for H in Hits do
  begin
    if H.Path <> CurPath then
    begin
      CurPath := H.Path;
      Items := nil;
      if ATextOf(H.Path, Text) then
      begin
        Root := Parse(Text);
        Items := Outline(Root);
      end;
    end;
    if Items = nil then
      Continue;
    At := OffsetOfLine(Text, H.Line, H.Col);
    Skip := Same(ATarget, H.Path, At);
    if AAlso <> nil then
      for Decl in AAlso do
        if Same(Decl, H.Path, At) then
          Skip := True;
    if Skip or not IsCallAt(Text, At, H.Length) then
      Continue;
    { The innermost routine around the call. }
    Best := -1;
    Span := MaxInt;
    for I := 0 to Items.Count - 1 do
      if (Items[I].Kind in [okConstructor, okDestructor, okProcedure, okFunction, okOperator]) and
        (Items[I].DeclStart <= At) and (At < Items[I].DeclEnd) and
        (Items[I].DeclEnd - Items[I].DeclStart < Span) then
      begin
        Best := I;
        Span := Items[I].DeclEnd - Items[I].DeclStart;
      end;
    if Best >= 0 then
    begin
      C.Name := Items[Best].Name;
      { A method's own name, after its type's. }
      Last := C.Name;
      Dot := Pos('.', Last);
      while Dot >= 0 do
      begin
        Last := Copy(Last, Dot + 1, Length(Last) - Dot - 1);
        Dot := Pos('.', Last);
      end;
      C.Offset := Items[Best].Offset + Pos(Last, Copy(Text, Items[Best].Offset, Length(Text) - Items[Best].Offset));
    end
    else
    begin
      C.Name := UnitNameOf(Root);
      C.Offset := -1;
    end;
    C.Path := H.Path;
    Key := C.Path + '#' + IntToStr(C.Offset) + '#' + C.Name;
    if ByKey.TryGetValue(Key, I) then
      Result[I].Calls.Add(H)
    else
    begin
      C.Calls := TList<TSearchHit>.Create();
      C.Calls.Add(H);
      ByKey[Key] := Result.Count;
      Result.Add(C);
    end;
  end;
end;

end.
