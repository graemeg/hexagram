{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Incremental re-parse (docs/plan.adoc, "Language engine"): after an
  edit, only the innermost node around it that can be parsed alone is
  parsed again (a begin ... end block, a routine declaration or a type
  declaration), and the new node is spliced into a copy of the path from
  the root; every other green node is the old one, shared.

  Such a node parses the same wherever it stands, so the result is the
  tree a full parse gives, as long as the new text is still exactly one
  node of that kind: it starts as the parser starts one, it ends with its
  own end or ';' (no comment or string running out of it, no end typed
  that closes it early), and it holds no compiler directive
  (hx.lang.parser.ParseFragment checks).  When that does not hold for the
  innermost node, the next one out is tried, and then the whole file is
  parsed. }

unit hx.lang.incremental;

interface

uses
  hx.lang.tree;

type
  TReparse = record
    Tree: TGreen;
    { Only a block was parsed, not the file. }
    Incremental: Boolean;
    { The bytes parsed: the block's, or the whole text's. }
    ParsedLength: Int;
  end;

  { The edits since a tree was made, as one: OldLength bytes at Start in
    the tree's text became NewLength bytes. }
  TPendingEdit = record
    Valid: Boolean;
    Start, OldLength, NewLength: Int;
  end;

function NoEdit(): TPendingEdit;
{ Add an edit made after AEdit (ALength bytes at AStart in the text as
  AEdit leaves it became ANewLength bytes): AEdit then covers both. }
procedure MergeEdit(var AEdit: TPendingEdit; AStart, ALength, ANewLength: Int);

{ The tree of ANewText, which is AOld's text with AOldLength bytes at
  AStart replaced by ANewLength bytes.  AOld must be the tree of the old
  text (with the default conditional symbols). }
function Reparse(AOld: TGreen; const ANewText: string; AStart, AOldLength, ANewLength: Int): TReparse;

implementation

uses
  Generics.Collections, hx.lang.syntax, hx.lang.parser;

type
  TStep = record
    Node: TGreen;
    { The node's offset in the old text, and the child taken next. }
    Offset, Child: Int;
  end;

function HasDirective(AGreen: TGreen): Boolean;
var
  I: Int;
begin
  if AGreen.IsToken() then
    Exit(AGreen.Kind in [skDirective, skDisabled]);
  for I := 0 to AGreen.Children.Count - 1 do
    if HasDirective(AGreen.Children[I]) then
      Exit(True);
  Result := False;
end;

{ A copy of APath[ADepth] with its child APath[ADepth].Child replaced by
  AChild, AGrow bytes wider. }
function Respliced(const APath: TList<TStep>; ADepth: Int; AChild: TGreen; AGrow: Int): TGreen;
var
  Old: TGreen;
  I: Int;
begin
  Old := APath[ADepth].Node;
  Result := TGreen.Create();
  Result.Kind := Old.Kind;
  Result.Text := '';
  Result.Width := Old.Width + AGrow;
  Result.Children := TList<TGreen>.Create();
  for I := 0 to Old.Children.Count - 1 do
    if I = APath[ADepth].Child then
      Result.Children.Add(AChild)
    else
      Result.Children.Add(Old.Children[I]);
end;

function NoEdit(): TPendingEdit;
begin
  Result.Valid := False;
  Result.Start := 0;
  Result.OldLength := 0;
  Result.NewLength := 0;
end;

procedure MergeEdit(var AEdit: TPendingEdit; AStart, ALength, ANewLength: Int);
var
  S, E: Int;
begin
  if not AEdit.Valid then
  begin
    AEdit.Valid := True;
    AEdit.Start := AStart;
    AEdit.OldLength := ALength;
    AEdit.NewLength := ANewLength;
    Exit;
  end;
  { In the text between the two edits, the first one's bytes and the
    second's range, together. }
  S := AStart;
  if AEdit.Start < S then
    S := AEdit.Start;
  E := AStart + ALength;
  if AEdit.Start + AEdit.NewLength > E then
    E := AEdit.Start + AEdit.NewLength;
  AEdit.OldLength := E - (AEdit.NewLength - AEdit.OldLength) - S;
  AEdit.NewLength := E + (ANewLength - ALength) - S;
  AEdit.Start := S;
end;

function Reparse(AOld: TGreen; const ANewText: string; AStart, AOldLength, ANewLength: Int): TReparse;
var
  Path: TList<TStep>;
  Step: TStep;
  N, C, Node, Fresh: TGreen;
  Off, I, Depth, EditEnd, Grow: Int;
  Next, Impl: Boolean;
begin
  EditEnd := AStart + AOldLength;
  Grow := ANewLength - AOldLength;
  { The chain of nodes holding the edit, root first. }
  Path := TList<TStep>.Create();
  N := AOld;
  Off := 0;
  while (N <> nil) and not N.IsToken() do
  begin
    Step.Node := N;
    Step.Offset := Off;
    Step.Child := -1;
    Next := False;
    for I := 0 to N.Children.Count - 1 do
    begin
      C := N.Children[I];
      if (Off <= AStart) and (EditEnd <= Off + C.Width) and not C.IsToken() then
      begin
        Step.Child := I;
        Next := True;
        Break;
      end;
      Off := Off + C.Width;
    end;
    Path.Add(Step);
    if Next then
      N := N.Children[Step.Child]
    else
      N := nil;
  end;
  { The innermost node that can be parsed alone with the edit strictly
    inside it first, then the ones around it.  A routine is in an
    implementation unless it is in an interface section. }
  Impl := True;
  for Depth := 0 to Path.Count - 1 do
    if Path[Depth].Node.Kind = skInterfaceSection then
      Impl := False;
  for Depth := Path.Count - 1 downto 1 do
  begin
    Node := Path[Depth].Node;
    if (Node.Kind in [skCompoundStatement, skRoutineDecl, skTypeDecl]) and
      (Path[Depth].Offset < AStart) and (EditEnd < Path[Depth].Offset + Node.Width) and
      not HasDirective(Node) and
      ParseFragment(Copy(ANewText, Path[Depth].Offset, Node.Width + Grow), Node.Kind, Impl, Fresh) then
    begin
      for I := Depth - 1 downto 0 do
        Fresh := Respliced(Path, I, Fresh, Grow);
      Result.Tree := Fresh;
      Result.Incremental := True;
      Result.ParsedLength := Node.Width + Grow;
      Exit;
    end;
  end;
  Result.Tree := Parse(ANewText);
  Result.Incremental := False;
  Result.ParsedLength := Length(ANewText);
end;

end.
