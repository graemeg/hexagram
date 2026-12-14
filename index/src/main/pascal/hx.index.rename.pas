{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Rename (docs/plan.adoc, Phase 5): every place a declaration's name is
  written, found as Find Usages finds them, made into one plan that a
  preview shows and then applies.

  A declaration is renamed with what has to keep its name in step: a
  routine's implementation, the methods an override overrides and the
  other overrides of those, and an interface method with the class methods
  that implement it.  Sources outside the project are never changed: a
  declaration in one is refused, and so is a plan that would write in one. }

unit hx.index.rename;

interface

uses
  Generics.Collections, hx.core.search, hx.lang.resolve, hx.index.code, hx.index.usages;

type
  { True for a path that must not be changed (a library's or the
    toolchain's source). }
  TPathPredicate = reference to function(const APath: string): Boolean;

  TRenamePlan = record
    Ok: Boolean;
    { Why there is no plan, for the status bar or a dialog. }
    Problem: string;
    OldName, NewName: string;
    { Each place the name is written, by file (path order) then in file
      order: the preview's rows. }
    Hits: TList<TSearchHit>;
    { The same places as offsets, by path, in file order. }
    Offsets: TDictionary<string, TList<Int>>;
  end;

{ The plan to rename what the name at AOffset in APath (text AText)
  declares, or refers to, to ANewName.  ATextOf gives any file's text (an
  open editor's first); AReadOnly says which paths are not the project's. }
function PlanRename(AIndex: TCodeIndex; const APath, AText: string; AOffset: Int; const ANewName: string;
  ATextOf: TFileTextFunc; AReadOnly: TPathPredicate): TRenamePlan;

{ What a rename at AOffset would rename: '' with its name (AName) and
  kind ('method', 'class', ...; '' when not known) when it can be, else
  why not (nothing found there, or declared outside the project). }
function RenameSubject(AIndex: TCodeIndex; const APath, AText: string; AOffset: Int; ATextOf: TFileTextFunc;
  AReadOnly: TPathPredicate; out AName, AKind: string): string;

{ AText (APath's text) with the plan's renames in it. }
function RenamedText(const AText: string; const APlan: TRenamePlan; const APath: string): string;

{ '' when AName can be a declaration's name, else why not. }
function IdentifierProblem(const AName: string): string;

implementation

uses
  SysUtils, hx.lang.syntax, hx.lang.parser, hx.lang.queries, hx.lang.outline;

function IsWordByte(B: Byte): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or ((B >= Ord('A')) and (B <= Ord('Z'))) or
    ((B >= Ord('0')) and (B <= Ord('9'))) or (B = Ord('_'));
end;

function IdentifierProblem(const AName: string): string;
var
  I: Int;
begin
  Result := '';
  if (AName = '') or ((AName[0] >= Ord('0')) and (AName[0] <= Ord('9'))) then
    Exit('''' + AName + ''' is not an identifier');
  for I := 0 to Length(AName) - 1 do
    if not IsWordByte(AName[I]) then
      Exit('''' + AName + ''' is not an identifier');
  if KeywordKind(AName) <> skIdent then
    Result := '''' + AName + ''' is a keyword';
end;

{ The word at AOffset in AText (the caret may sit just after it). }
function WordAt(const AText: string; AOffset: Int; out AStart: Int): string;
var
  E: Int;
begin
  AStart := AOffset;
  if (AStart > Length(AText)) then
    AStart := Length(AText);
  while (AStart > 0) and IsWordByte(AText[AStart - 1]) do
    AStart := AStart - 1;
  E := AOffset;
  while (E < Length(AText)) and IsWordByte(AText[E]) do
    E := E + 1;
  Result := Copy(AText, AStart, E - AStart);
end;

function SameTarget(const A, B: TDeclTarget): Boolean;
begin
  Result := (A.Path = B.Path) and (A.Offset = B.Offset);
end;

function Contains(AList: TList<TDeclTarget>; const T: TDeclTarget): Boolean;
var
  X: TDeclTarget;
begin
  for X in AList do
    if SameTarget(X, T) then
      Exit(True);
  Result := False;
end;

{ The offset of the last name of a qualified one at AOffset
  (TShape.Area: Area's). }
function LastNameAt(const AText: string; AOffset: Int): Int;
var
  I: Int;
begin
  Result := AOffset;
  I := AOffset;
  while (I < Length(AText)) and IsWordByte(AText[I]) do
    I := I + 1;
  while (I + 1 < Length(AText)) and (AText[I] = Ord('.')) and IsWordByte(AText[I + 1]) do
  begin
    Result := I + 1;
    I := I + 1;
    while (I < Length(AText)) and IsWordByte(AText[I]) do
      I := I + 1;
  end;
end;

{ A hit for the name at AOffset in APath's text. }
function HitAt(const APath, AText: string; AOffset, ALength: Int): TSearchHit;
var
  I, LineStart, LineEnd, Line: Int;
begin
  Line := 0;
  LineStart := 0;
  for I := 0 to AOffset - 1 do
    if AText[I] = 10 then
    begin
      Line := Line + 1;
      LineStart := I + 1;
    end;
  LineEnd := AOffset;
  while (LineEnd < Length(AText)) and (AText[LineEnd] <> 10) do
    LineEnd := LineEnd + 1;
  Result.Path := APath;
  Result.Line := Line;
  Result.Col := AOffset - LineStart;
  Result.Length := ALength;
  Result.LineText := Copy(AText, LineStart, LineEnd - LineStart);
end;

{ The offset of a hit's line and column in AText. }
function OffsetOf(const AText: string; const H: TSearchHit): Int;
var
  I, Line: Int;
begin
  Line := 0;
  I := 0;
  while (I < Length(AText)) and (Line < H.Line) do
  begin
    if AText[I] = 10 then
      Line := Line + 1;
    I := I + 1;
  end;
  Result := I + H.Col;
end;

function UnitsOf(AIndex: TCodeIndex; ATextOf: TFileTextFunc): TUnitSourceFunc;
begin
  Result := function (const AFrom, AUnit: string; out AUnitPath, AUnitText: string): Boolean
    begin
      AUnitPath := AIndex.UnitFile(AFrom, AUnit);
      Result := (AUnitPath <> '') and ATextOf(AUnitPath, AUnitText);
    end;
end;

{ The kind of the declaration whose name is at AOffset. }
function KindAt(const AText: string; AOffset: Int): string;
var
  It: TOutlineItem;
begin
  Result := '';
  for It in Outline(Parse(AText)) do
    if It.Offset = AOffset then
    begin
      case It.Kind of
        okClass: Result := 'class';
        okRecord: Result := 'record';
        okInterface: Result := 'interface';
        okType: Result := 'type';
        okConstructor: Result := 'constructor';
        okDestructor: Result := 'destructor';
        okProcedure, okFunction, okOperator:
          if It.Depth > 0 then
            Result := 'method'
          else if It.Kind = okFunction then
            Result := 'function'
          else
            Result := 'procedure';
        okProperty: Result := 'property';
        okField: Result := 'field';
        okConst: Result := 'constant';
        okVar: Result := 'variable';
      end;
      Exit;
    end;
end;

function RenameSubject(AIndex: TCodeIndex; const APath, AText: string; AOffset: Int; ATextOf: TFileTextFunc;
  AReadOnly: TPathPredicate; out AName, AKind: string): string;
var
  T: TDeclTarget;
  DeclText: string;
  Start: Int;
begin
  AKind := '';
  AName := WordAt(AText, AOffset, Start);
  T := FindDeclaration(APath, AText, AOffset, UnitsOf(AIndex, ATextOf));
  if (AName = '') or not T.Found or not ATextOf(T.Path, DeclText) then
    Exit('Cannot find the declaration of ' + AName);
  AName := WordAt(DeclText, T.Offset, Start);
  AKind := KindAt(DeclText, T.Offset);
  if AReadOnly(T.Path) then
    Exit(AName + ' is declared in ' + T.Path + ', which is not part of the project');
  Result := '';
end;

function PlanRename(AIndex: TCodeIndex; const APath, AText: string; AOffset: Int; const ANewName: string;
  ATextOf: TFileTextFunc; AReadOnly: TPathPredicate): TRenamePlan;
var
  Units: TUnitSourceFunc;
  T, Impl, Link: TDeclTarget;
  Family, Pending, Also: TList<TDeclTarget>;
  Links: TList<TDeclTarget>;
  Candidates: TList<TDeclTarget>;
  CandidateLinks: TList<TList<TDeclTarget>>;
  Text, Path, Key, Name, Kind: string;
  I, Off: Int;
  IsMethod, Changed: Boolean;
  Seen: TDictionary<string, Boolean>;
  Hits: TList<TSearchHit>;
  H: TSearchHit;
  Sorted: TList<TSearchHit>;

  procedure AddHit(const AHit: TSearchHit);
  var
    K: string;
  begin
    K := AHit.Path + '#' + IntToStr(AHit.Line) + '#' + IntToStr(AHit.Col);
    if Seen.ContainsKey(K) then
      Exit;
    Seen[K] := True;
    Hits.Add(AHit);
  end;

  procedure AddDecl(const ADecl: TDeclTarget);
  var
    S: string;
  begin
    if ATextOf(ADecl.Path, S) then
      AddHit(HitAt(ADecl.Path, S, ADecl.Offset, Length(Name)));
  end;

begin
  Result.Ok := False;
  Result.Problem := '';
  Result.OldName := '';
  Result.NewName := ANewName;
  Result.Hits := TList<TSearchHit>.Create();
  Result.Offsets := TDictionary<string, TList<Int>>.Create();
  Units := UnitsOf(AIndex, ATextOf);
  Result.Problem := RenameSubject(AIndex, APath, AText, AOffset, ATextOf, AReadOnly, Name, Kind);
  if Result.Problem <> '' then
    Exit;
  Result.OldName := Name;
  T := FindDeclaration(APath, AText, AOffset, Units);
  Result.Problem := IdentifierProblem(ANewName);
  if Result.Problem <> '' then
    Exit;
  if ANewName = Name then
  begin
    Result.Problem := 'The new name is the old one';
    Exit;
  end;

  { The declarations renamed together: up from the one named (what it
    overrides or implements), then down (what overrides or implements one
    of them), until nothing more joins. }
  Family := TList<TDeclTarget>.Create();
  Family.Add(T);
  Pending := TList<TDeclTarget>.Create();
  Pending.Add(T);
  while Pending.Count > 0 do
  begin
    Link := Pending[Pending.Count - 1];
    Pending.Delete(Pending.Count - 1);
    if not ATextOf(Link.Path, Text) then
      Continue;
    Links := MethodRelations(Link.Path, Text, Link.Offset, Units, IsMethod);
    for I := 0 to Links.Count - 1 do
      if not Contains(Family, Links[I]) then
      begin
        Family.Add(Links[I]);
        Pending.Add(Links[I]);
      end;
  end;
  { Down: the methods of that name declared anywhere, each with what it
    overrides or implements. }
  Candidates := TList<TDeclTarget>.Create();
  CandidateLinks := TList<TList<TDeclTarget>>.Create();
  for Path in AIndex.FilesMentioning(Name) do
  begin
    if not ATextOf(Path, Text) then
      Continue;
    for Off in AIndex.OccurrencesIn(Path, Name) do
    begin
      Links := MethodRelations(Path, Text, Off, Units, IsMethod);
      if IsMethod and (Links.Count > 0) then
      begin
        Link.Found := True;
        Link.Path := Path;
        Link.Offset := Off;
        Candidates.Add(Link);
        CandidateLinks.Add(Links);
      end;
    end;
  end;
  repeat
    Changed := False;
    for I := 0 to Candidates.Count - 1 do
      if not Contains(Family, Candidates[I]) then
        for Link in CandidateLinks[I] do
          if Contains(Family, Link) and not Contains(Family, Candidates[I]) then
          begin
            Family.Add(Candidates[I]);
            Changed := True;
          end;
  until not Changed;

  { Each declaration, its implementation, and their usages. }
  Hits := TList<TSearchHit>.Create();
  Seen := TDictionary<string, Boolean>.Create();
  for Link in Family do
  begin
    if AReadOnly(Link.Path) then
    begin
      Result.Problem := Name + ' is declared in ' + Link.Path + ', which is not part of the project, too';
      Exit;
    end;
    AddDecl(Link);
    Also := TList<TDeclTarget>.Create();
    if ATextOf(Link.Path, Text) then
    begin
      Impl := Link;
      Impl.Offset := Counterpart(Parse(Text), Link.Offset);
      if Impl.Offset >= 0 then
      begin
        Impl.Offset := LastNameAt(Text, Impl.Offset);
        Also.Add(Impl);
        AddDecl(Impl);
      end;
    end;
    for H in FindUsages(AIndex, Link, Also, Name, ATextOf) do
      AddHit(H);
  end;

  { By path, then in file order. }
  Sorted := TList<TSearchHit>.Create();
  for H in Hits do
  begin
    I := Sorted.Count;
    while (I > 0) and ((CompareStr(Sorted[I - 1].Path, H.Path) > 0) or
      ((Sorted[I - 1].Path = H.Path) and ((Sorted[I - 1].Line > H.Line) or
      ((Sorted[I - 1].Line = H.Line) and (Sorted[I - 1].Col > H.Col))))) do
      I := I - 1;
    Sorted.Insert(I, H);
  end;
  for H in Sorted do
  begin
    if AReadOnly(H.Path) then
    begin
      Result.Problem := Name + ' is used in ' + H.Path + ', which is not part of the project';
      Exit;
    end;
    if not ATextOf(H.Path, Text) then
      Continue;
    Key := H.Path;
    if not Result.Offsets.ContainsKey(Key) then
      Result.Offsets[Key] := TList<Int>.Create();
    Result.Offsets[Key].Add(OffsetOf(Text, H));
    Result.Hits.Add(H);
  end;
  Result.Ok := True;
end;

function RenamedText(const AText: string; const APlan: TRenamePlan; const APath: string): string;
var
  Offs: TList<Int>;
  I, Len: Int;
begin
  Result := AText;
  if not APlan.Ok or not APlan.Offsets.TryGetValue(APath, Offs) then
    Exit;
  Len := Length(APlan.OldName);
  { From the end, so the earlier offsets stay where they are. }
  for I := Offs.Count - 1 downto 0 do
    Result := Copy(Result, 0, Offs[I]) + APlan.NewName + Copy(Result, Offs[I] + Len, Length(Result) - Offs[I] - Len);
end;

end.
