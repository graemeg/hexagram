{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Source edits the IDE's intentions and refactorings make, as text
  replacements computed from the syntax tree. }
unit hx.lang.edits;

interface

uses
  Generics.Collections, hx.lang.tree;

type
  { Replace Length bytes at Offset with Text. }
  TSourceEdit = record
    Offset, Length: Int;
    Text: string;
  end;

function SourceEdit(AOffset, ALength: Int; const AText: string): TSourceEdit;
function ApplyEdit(const AText: string; const AEdit: TSourceEdit): string;
{ AText with every edit applied; the edits' offsets are AText's, and they
  do not overlap. }
function ApplyEdits(const AText: string; AEdits: TList<TSourceEdit>): string;

{ The edit that adds AUnit to the uses clause the code at AtOffset sees: a
  program's, a unit's interface clause (AtOffset in the interface) or its
  implementation clause (after it); a clause is made when there is none.
  False when AUnit is already visible there. }
function AddUnitToUses(ARoot: TGreen; const AText, AUnit: string; AtOffset: Int; out AEdit: TSourceEdit): Boolean;

implementation

uses
  SysUtils, Generics.Collections, hx.lang.syntax;

const
  RightMargin = 100;

function SourceEdit(AOffset, ALength: Int; const AText: string): TSourceEdit;
begin
  Result.Offset := AOffset;
  Result.Length := ALength;
  Result.Text := AText;
end;

function ApplyEdit(const AText: string; const AEdit: TSourceEdit): string;
begin
  Result := Copy(AText, 0, AEdit.Offset) + AEdit.Text +
    Copy(AText, AEdit.Offset + AEdit.Length, Length(AText) - AEdit.Offset - AEdit.Length);
end;

function ApplyEdits(const AText: string; AEdits: TList<TSourceEdit>): string;
var
  Order: TList<Int>;
  I, J, K: Int;
begin
  { From the last offset to the first, so each edit's offset still holds;
    of two at one offset, the later first, so they stay in list order. }
  Order := TList<Int>.Create();
  for I := 0 to AEdits.Count - 1 do
  begin
    J := 0;
    while (J < Order.Count) and (AEdits[Order[J]].Offset > AEdits[I].Offset) do
      J := J + 1;
    Order.Insert(J, I);
  end;
  Result := AText;
  for K := 0 to Order.Count - 1 do
    Result := ApplyEdit(Result, AEdits[Order[K]]);
end;

{ The unit names of a uses clause. }
function ClauseUnits(AClause: TSyntaxNode): TList<string>;
var
  Tok: TSyntaxNode;
  Name: string;
begin
  Result := TList<string>.Create();
  Name := '';
  for Tok in AClause.Children() do
  begin
    if not Tok.IsToken() or IsTrivia(Tok.Kind()) or (Tok.Kind() = skKwUses) then
      Continue;
    if (Tok.Kind() = skComma) or (Tok.Kind() = skSemi) then
    begin
      if Name <> '' then
        Result.Add(Name);
      Name := '';
    end
    else if Tok.Kind() = skDot then
      Name := Name + '.'
    else
      Name := Name + Tok.Text();
  end;
  if Name <> '' then
    Result.Add(Name);
end;

function Lists(AClause: TSyntaxNode; const AUnit: string): Boolean;
var
  N: string;
begin
  Result := False;
  if AClause = nil then
    Exit;
  for N in ClauseUnits(AClause) do
    if SameText(N, AUnit) then
      Exit(True);
end;

{ The end of the last token of N that is not trivia. }
function CodeEnd(N: TSyntaxNode): Int;
var
  C: TSyntaxNode;
begin
  Result := -1;
  if N.IsToken() then
  begin
    if not IsTrivia(N.Kind()) then
      Result := N.EndOffset();
    Exit;
  end;
  for C in N.Children() do
    if CodeEnd(C) >= 0 then
      Result := CodeEnd(C);
end;

{ A uses clause of its own after AAfter's code. }
function NewClause(AAfter: TSyntaxNode; const AUnit: string): TSourceEdit;
begin
  Result := SourceEdit(CodeEnd(AAfter), 0, #10 + #10 + 'uses' + #10 + '  ' + AUnit + ';');
end;

{ AUnit at the end of AClause: after its last name, on that name's line
  unless it would pass the right margin. }
function AppendTo(AClause: TSyntaxNode; const AText, AUnit: string): TSourceEdit;
var
  C, Last: TSyntaxNode;
  At, LineStart, I: Int;
  Indent: string;
begin
  Last := nil;
  for C in AClause.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) and (C.Kind() <> skSemi) then
      Last := C;
  At := Last.EndOffset();
  LineStart := At;
  while (LineStart > 0) and (AText[LineStart - 1] <> 10) do
    LineStart := LineStart - 1;
  if At - LineStart + 2 + Length(AUnit) + 1 <= RightMargin then
    Exit(SourceEdit(At, 0, ', ' + AUnit));
  I := LineStart;
  while (I < At) and ((AText[I] = 32) or (AText[I] = 9)) do
    I := I + 1;
  Indent := Copy(AText, LineStart, I - LineStart);
  if (Indent = '') or (Copy(AText, I, 4) = 'uses') then
    Indent := '  ';
  Result := SourceEdit(At, 0, ',' + #10 + Indent + AUnit);
end;

function AddUnitToUses(ARoot: TGreen; const AText, AUnit: string; AtOffset: Int; out AEdit: TSourceEdit): Boolean;
var
  Root, C, Header, Intf, Impl, IntfUses, ImplUses, RootUses: TSyntaxNode;
begin
  Result := False;
  AEdit := SourceEdit(0, 0, '');
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  Header := nil;
  Intf := nil;
  Impl := nil;
  RootUses := nil;
  for C in Root.Children() do
    case C.Kind() of
      skProgramHeader, skUnitHeader: Header := C;
      skUsesClause: RootUses := C;
      skInterfaceSection: Intf := C;
      skImplementationSection: Impl := C;
    end;
  if Intf = nil then
  begin
    { A program (or library): its one clause. }
    if Lists(RootUses, AUnit) then
      Exit;
    if RootUses <> nil then
      AEdit := AppendTo(RootUses, AText, AUnit)
    else if Header <> nil then
      AEdit := NewClause(Header, AUnit)
    else
      Exit;
    Exit(True);
  end;
  IntfUses := Intf.Child(skUsesClause);
  if Lists(IntfUses, AUnit) then
    Exit;
  if (Impl = nil) or (AtOffset < Impl.Start()) then
  begin
    if IntfUses <> nil then
      AEdit := AppendTo(IntfUses, AText, AUnit)
    else
      AEdit := NewClause(Intf.TokenOf(skKwInterface), AUnit);
    Exit(True);
  end;
  ImplUses := Impl.Child(skUsesClause);
  if Lists(ImplUses, AUnit) then
    Exit;
  if ImplUses <> nil then
    AEdit := AppendTo(ImplUses, AText, AUnit)
  else
    AEdit := NewClause(Impl.TokenOf(skKwImplementation), AUnit);
  Result := True;
end;

end.
