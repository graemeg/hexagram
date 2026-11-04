{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The lossless syntax tree (docs/plan.adoc, "Language engine": a green/red
  tree as in Roslyn and rust-analyzer).

  Green elements are immutable once built: a token (kind and text) or a
  node (kind and children), each knowing its width, with no positions or
  parents, so a tree can be shared between threads and reused by an
  incremental re-parse.  Red nodes (TSyntaxNode) are made on demand over a
  green node, adding the absolute offset and the parent.

  Trivia are tokens like any other; the parser puts leading trivia before
  a node rather than inside it, so a node's range starts at its first real
  token. }

unit hx.lang.tree;

interface

uses
  Generics.Collections, hx.lang.syntax;

type
  TGreen = class
  public
    Kind: TSyntaxKind;
    { A token's text; '' for a node. }
    Text: string;
    { A node's children; nil for a token. }
    Children: TList<TGreen>;
    Width: Int;
    function IsToken(): Boolean;
  end;

  { Builds a green tree in document order: tokens between StartNode and
    FinishNode become that node's children. }
  TTreeBuilder = class
  private
    FStack: TList<TGreen>;
    FRoot: TGreen;
  public
    constructor Create();
    procedure StartNode(AKind: TSyntaxKind);
    procedure Token(AKind: TSyntaxKind; const AText: string);
    procedure FinishNode();
    { The current node's child count, and wrapping children from AMark on
      into a new node of AKind (for a node recognised after its start). }
    function Mark(): Int;
    procedure WrapFrom(AMark: Int; AKind: TSyntaxKind);
    function Finish(): TGreen;
  end;

  TSyntaxNode = class
  private
    FGreen: TGreen;
    FOffset: Int;
    [Weak] FParent: TSyntaxNode;
    FChildren: TList<TSyntaxNode>;
  public
    constructor Create(AGreen: TGreen; AOffset: Int; AParent: TSyntaxNode);
    function Kind(): TSyntaxKind;
    function IsToken(): Boolean;
    { Byte range in the source. }
    function Start(): Int;
    function Width(): Int;
    function EndOffset(): Int;
    function Text(): string;
    function Children(): TList<TSyntaxNode>;
    function Parent(): TSyntaxNode;
    { The first child node (not token) of AKind, or nil. }
    function Child(AKind: TSyntaxKind): TSyntaxNode;
    { The first non-trivia token of AKind among the direct children, or nil. }
    function TokenOf(AKind: TSyntaxKind): TSyntaxNode;
    { The innermost token covering AOffset (nil past the end). }
    function TokenAt(AOffset: Int): TSyntaxNode;
    property Green: TGreen read FGreen;
  end;

{ The text of a green element: concatenated tokens. }
function GreenText(AGreen: TGreen): string;
{ An S-expression of the nodes and non-trivia tokens, for tests. }
function DumpTree(AGreen: TGreen): string;
{ The number of skError nodes. }
function ErrorCount(AGreen: TGreen): Int;
{ The same kinds and texts all the way down. }
function SameGreen(A, B: TGreen): Boolean;

implementation

uses
  SysUtils, StrUtils;

function TGreen.IsToken(): Boolean;
begin
  Result := Children = nil;
end;

constructor TTreeBuilder.Create();
begin
  FStack := TList<TGreen>.Create();
end;

procedure TTreeBuilder.StartNode(AKind: TSyntaxKind);
var
  N: TGreen;
begin
  N := TGreen.Create();
  N.Kind := AKind;
  N.Children := TList<TGreen>.Create();
  FStack.Add(N);
end;

procedure TTreeBuilder.Token(AKind: TSyntaxKind; const AText: string);
var
  T: TGreen;
begin
  T := TGreen.Create();
  T.Kind := AKind;
  T.Text := AText;
  T.Width := Length(AText);
  FStack[FStack.Count - 1].Children.Add(T);
end;

procedure TTreeBuilder.FinishNode();
var
  N: TGreen;
  I: Int;
begin
  N := FStack[FStack.Count - 1];
  FStack.Delete(FStack.Count - 1);
  N.Width := 0;
  for I := 0 to N.Children.Count - 1 do
    N.Width := N.Width + N.Children[I].Width;
  if FStack.Count = 0 then
    FRoot := N
  else
    FStack[FStack.Count - 1].Children.Add(N);
end;

function TTreeBuilder.Mark(): Int;
begin
  Result := FStack[FStack.Count - 1].Children.Count;
end;

procedure TTreeBuilder.WrapFrom(AMark: Int; AKind: TSyntaxKind);
var
  Parent, N: TGreen;
  I: Int;
begin
  Parent := FStack[FStack.Count - 1];
  N := TGreen.Create();
  N.Kind := AKind;
  N.Children := TList<TGreen>.Create();
  for I := AMark to Parent.Children.Count - 1 do
  begin
    N.Children.Add(Parent.Children[I]);
    N.Width := N.Width + Parent.Children[I].Width;
  end;
  while Parent.Children.Count > AMark do
    Parent.Children.Delete(Parent.Children.Count - 1);
  Parent.Children.Add(N);
end;

function TTreeBuilder.Finish(): TGreen;
begin
  while FStack.Count > 0 do
    FinishNode();
  Result := FRoot;
end;

constructor TSyntaxNode.Create(AGreen: TGreen; AOffset: Int; AParent: TSyntaxNode);
begin
  FGreen := AGreen;
  FOffset := AOffset;
  FParent := AParent;
end;

function TSyntaxNode.Kind(): TSyntaxKind;
begin
  Result := FGreen.Kind;
end;

function TSyntaxNode.IsToken(): Boolean;
begin
  Result := FGreen.IsToken();
end;

function TSyntaxNode.Start(): Int;
begin
  Result := FOffset;
end;

function TSyntaxNode.Width(): Int;
begin
  Result := FGreen.Width;
end;

function TSyntaxNode.EndOffset(): Int;
begin
  Result := FOffset + FGreen.Width;
end;

function TSyntaxNode.Text(): string;
begin
  Result := GreenText(FGreen);
end;

function TSyntaxNode.Children(): TList<TSyntaxNode>;
var
  I, At: Int;
begin
  if FChildren = nil then
  begin
    FChildren := TList<TSyntaxNode>.Create();
    if not FGreen.IsToken() then
    begin
      At := FOffset;
      for I := 0 to FGreen.Children.Count - 1 do
      begin
        FChildren.Add(TSyntaxNode.Create(FGreen.Children[I], At, Self));
        At := At + FGreen.Children[I].Width;
      end;
    end;
  end;
  Result := FChildren;
end;

function TSyntaxNode.Parent(): TSyntaxNode;
begin
  Result := FParent;
end;

function TSyntaxNode.Child(AKind: TSyntaxKind): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  for C in Children() do
    if not C.IsToken() and (C.Kind() = AKind) then
      Exit(C);
  Result := nil;
end;

function TSyntaxNode.TokenOf(AKind: TSyntaxKind): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  for C in Children() do
    if C.IsToken() and (C.Kind() = AKind) then
      Exit(C);
  Result := nil;
end;

function TSyntaxNode.TokenAt(AOffset: Int): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  if (AOffset < FOffset) or (AOffset >= EndOffset()) then
    Exit(nil);
  if IsToken() then
    Exit(Self);
  for C in Children() do
    if (AOffset >= C.Start()) and (AOffset < C.EndOffset()) then
      Exit(C.TokenAt(AOffset));
  Result := nil;
end;

procedure AppendText(AGreen: TGreen; ASB: TStringBuilder);
var
  I: Int;
begin
  if AGreen.IsToken() then
    ASB.Append(AGreen.Text)
  else
    for I := 0 to AGreen.Children.Count - 1 do
      AppendText(AGreen.Children[I], ASB);
end;

function GreenText(AGreen: TGreen): string;
var
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create();
  AppendText(AGreen, SB);
  Result := SB.ToString();
end;

function DumpTree(AGreen: TGreen): string;
var
  I: Int;
  Part: string;
begin
  if AGreen.IsToken() then
    Exit(AGreen.Text);
  Result := '(' + KindName(AGreen.Kind);
  for I := 0 to AGreen.Children.Count - 1 do
    if not (AGreen.Children[I].IsToken() and IsTrivia(AGreen.Children[I].Kind)) then
    begin
      Part := DumpTree(AGreen.Children[I]);
      Result := Result + ' ' + Part;
    end;
  Result := Result + ')';
end;

function ErrorCount(AGreen: TGreen): Int;
var
  I: Int;
begin
  Result := 0;
  if AGreen.IsToken() then
    Exit;
  if AGreen.Kind = skError then
    Result := 1;
  for I := 0 to AGreen.Children.Count - 1 do
    Result := Result + ErrorCount(AGreen.Children[I]);
end;


function SameGreen(A, B: TGreen): Boolean;
var
  I: Int;
begin
  if A = B then
    Exit(True);
  if (A = nil) or (B = nil) or (A.Kind <> B.Kind) or (A.Width <> B.Width) or
    (A.IsToken() <> B.IsToken()) then
    Exit(False);
  if A.IsToken() then
    Exit(A.Text = B.Text);
  if A.Children.Count <> B.Children.Count then
    Exit(False);
  for I := 0 to A.Children.Count - 1 do
    if not SameGreen(A.Children[I], B.Children[I]) then
      Exit(False);
  Result := True;
end;

end.
