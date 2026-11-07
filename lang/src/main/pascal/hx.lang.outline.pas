{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ A file's declarations in order, for the File Structure popup and the
  Structure tool window: types (with the members of classes, records and
  interfaces one level down), routines, constants and variables, each with
  the offset of its name and a short signature. }

unit hx.lang.outline;

interface

uses
  Generics.Collections, hx.lang.tree;

type
  TOutlineKind = (okClass, okRecord, okInterface, okType, okConstructor, okDestructor,
    okProcedure, okFunction, okOperator, okProperty, okField, okConst, okVar);

  TOutlineItem = record
    Kind: TOutlineKind;
    Name: string;
    { A signature: '(const A: Int): Boolean', ': string', '(TObject)'. }
    Detail: string;
    { The offset of the name in the source. }
    Offset: Int;
    { 0 for a top-level declaration, 1 for a member. }
    Depth: Int;
    { The whole declaration's range. }
    DeclStart, DeclEnd: Int;
  end;

  { One step of a navigation path: what it shows, and where it goes. }
  TCrumb = record
    Text: string;
    Offset: Int;
  end;

function Outline(ARoot: TGreen): TList<TOutlineItem>;
function OutlineKindName(AKind: TOutlineKind): string;
{ The unit's or program's name, as its header writes it; '' when none. }
function UnitNameOf(ARoot: TGreen): string;
{ The navigation path at AOffset (breadcrumbs): the unit, then each
  declaration of AItems (ARoot's outline) around it, outermost first; a
  method's body (TShape.Area) gives its type and its name. }
function Breadcrumbs(ARoot: TGreen; AItems: TList<TOutlineItem>; AOffset: Int): TList<TCrumb>;

implementation

uses
  SysUtils, hx.lang.syntax;

function OutlineKindName(AKind: TOutlineKind): string;
begin
  case AKind of
    okClass: Result := 'class';
    okRecord: Result := 'record';
    okInterface: Result := 'interface';
    okType: Result := 'type';
    okConstructor: Result := 'constructor';
    okDestructor: Result := 'destructor';
    okProcedure: Result := 'procedure';
    okFunction: Result := 'function';
    okOperator: Result := 'operator';
    okProperty: Result := 'property';
    okField: Result := 'field';
    okConst: Result := 'const';
  else
    Result := 'var';
  end;
end;

{ AText with each run of white space (and line breaks) made one space,
  and none at either end. }
function Collapse(const AText: string): string;
var
  I: Int;
  Space: Boolean;
begin
  Result := '';
  Space := False;
  for I := 0 to Length(AText) - 1 do
    if (AText[I] = 32) or (AText[I] = 9) or (AText[I] = 10) or (AText[I] = 13) then
      Space := Result <> ''
    else
    begin
      if Space then
        Result := Result + ' ';
      Space := False;
      Result := Result + Chr(AText[I]);
    end;
end;

{ The significant tokens of N, in order. }
function Tokens(N: TSyntaxNode): TList<TSyntaxNode>;
var
  C: TSyntaxNode;
  Sub: TList<TSyntaxNode>;
begin
  Result := TList<TSyntaxNode>.Create();
  for C in N.Children() do
    if C.IsToken() then
    begin
      if not IsTrivia(C.Kind()) then
        Result.Add(C);
    end
    else
    begin
      Sub := Tokens(C);
      Result.AddRange(Sub);
    end;
end;

type
  TOutliner = class
  private
    FItems: TList<TOutlineItem>;
    procedure Add(AKind: TOutlineKind; const AName, ADetail: string; AOffset, ADepth: Int;
      ANode: TSyntaxNode);
    procedure Section(N: TSyntaxNode; ADepth: Int);
    procedure TypeDecl(N: TSyntaxNode; ADepth: Int);
    procedure Members(N: TSyntaxNode);
    procedure Routine(N: TSyntaxNode; ADepth: Int);
    procedure Fields(N: TSyntaxNode; AKind: TOutlineKind; ADepth: Int);
    procedure Property_(N: TSyntaxNode);
  public
    constructor Create();
    procedure Walk(N: TSyntaxNode);
    property Items: TList<TOutlineItem> read FItems;
  end;

constructor TOutliner.Create();
begin
  FItems := TList<TOutlineItem>.Create();
end;

procedure TOutliner.Add(AKind: TOutlineKind; const AName, ADetail: string; AOffset, ADepth: Int;
  ANode: TSyntaxNode);
var
  It: TOutlineItem;
begin
  It.DeclStart := ANode.Start();
  It.DeclEnd := ANode.EndOffset();
  It.Kind := AKind;
  It.Name := AName;
  It.Detail := ADetail;
  It.Offset := AOffset;
  It.Depth := ADepth;
  FItems.Add(It);
end;

procedure TOutliner.Walk(N: TSyntaxNode);
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    if not C.IsToken() then
      case C.Kind() of
        skInterfaceSection, skImplementationSection: Walk(C);
      else
        Section(C, 0);
      end;
end;

procedure TOutliner.Section(N: TSyntaxNode; ADepth: Int);
var
  C: TSyntaxNode;
begin
  case N.Kind() of
    skTypeSection:
      for C in N.Children() do
        if C.Kind() = skTypeDecl then
          TypeDecl(C, ADepth);
    skConstSection:
      for C in N.Children() do
        if C.Kind() = skConstDecl then
          Fields(C, okConst, ADepth);
    skVarSection:
      for C in N.Children() do
        if C.Kind() = skVarDecl then
          Fields(C, okVar, ADepth);
    skRoutineDecl, skMethodDecl: Routine(N, ADepth);
  end;
end;

procedure TOutliner.TypeDecl(N: TSyntaxNode; ADepth: Int);
var
  Name, Struct: TSyntaxNode;
  T: TList<TSyntaxNode>;
  Kind: TOutlineKind;
  Detail: string;
  I: Int;
begin
  Name := N.TokenOf(skIdent);
  if Name = nil then
    Exit;
  Struct := N.Child(skClassType);
  Kind := okClass;
  if Struct = nil then
  begin
    Struct := N.Child(skRecordType);
    Kind := okRecord;
  end;
  if Struct = nil then
  begin
    Struct := N.Child(skInterfaceType);
    Kind := okInterface;
  end;
  if Struct = nil then
  begin
    Add(okType, Name.Text(), '', Name.Start(), ADepth, N);
    Exit;
  end;
  { The heritage list, as written. }
  Detail := '';
  T := Tokens(Struct);
  if (T.Count > 1) and (T[1].Kind() = skLParen) then
    for I := 1 to T.Count - 1 do
    begin
      Detail := Detail + T[I].Text();
      if T[I].Kind() = skRParen then
        Break;
    end;
  Add(Kind, Name.Text(), Detail, Name.Start(), ADepth, N);
  Members(Struct);
end;

procedure TOutliner.Members(N: TSyntaxNode);
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    case C.Kind() of
      skFieldDecl: Fields(C, okField, 1);
      skPropertyDecl: Property_(C);
      skMethodDecl: Routine(C, 1);
      skVarSection, skConstSection, skTypeSection: Section(C, 1);
    end;
end;

{ One item per name: A, B: Int gives A and B. }
procedure TOutliner.Fields(N: TSyntaxNode; AKind: TOutlineKind; ADepth: Int);
var
  C, TypeRef: TSyntaxNode;
  Detail: string;
  Names: TList<TSyntaxNode>;
  Seen: Boolean;
  I: Int;
begin
  TypeRef := N.Child(skTypeRef);
  Detail := '';
  if (TypeRef <> nil) and (AKind <> okConst) then
    Detail := ': ' + Collapse(TypeRef.Text());
  Names := TList<TSyntaxNode>.Create();
  Seen := False;
  for C in N.Children() do
    if C.IsToken() and not Seen then
    begin
      if C.Kind() = skIdent then
        Names.Add(C)
      else if (C.Kind() = skColon) or (C.Kind() = skEq) then
        Seen := True;
    end;
  for I := 0 to Names.Count - 1 do
    Add(AKind, Names[I].Text(), Detail, Names[I].Start(), ADepth, N);
end;

procedure TOutliner.Property_(N: TSyntaxNode);
var
  T: TList<TSyntaxNode>;
  I, NameAt: Int;
  Detail, W: string;
begin
  T := Tokens(N);
  NameAt := -1;
  for I := 0 to T.Count - 1 do
    if (T[I].Kind() = skIdent) and SameText(T[I].Text(), 'property') then
    begin
      NameAt := I + 1;
      Break;
    end;
  if (NameAt < 0) or (NameAt >= T.Count) then
    Exit;
  Detail := '';
  I := NameAt + 1;
  { An indexed property's parameters, then the type, up to the accessors. }
  while I < T.Count do
  begin
    W := LowerCase(T[I].Text());
    if (T[I].Kind() = skSemi) or (W = 'read') or (W = 'write') or (W = 'index') or (W = 'default') or
      (W = 'stored') or (W = 'implements') then
      Break;
    if T[I].Kind() = skColon then
      Detail := Detail + ': '
    else if (T[I].Kind() = skComma) or (T[I].Kind() = skSemi) then
      Detail := Detail + T[I].Text() + ' '
    else
      Detail := Detail + T[I].Text();
    I := I + 1;
  end;
  Add(okProperty, T[NameAt].Text(), Detail, T[NameAt].Start(), 1, N);
end;

procedure TOutliner.Routine(N: TSyntaxNode; ADepth: Int);
var
  H, C, Params, Ret: TSyntaxNode;
  Kind: TOutlineKind;
  Name, Detail: string;
  NameAt: Int;
  T: TList<TSyntaxNode>;
  I: Int;
begin
  H := N.Child(skRoutineHeader);
  if H = nil then
    Exit;
  T := Tokens(H);
  Kind := okProcedure;
  I := 0;
  while I < T.Count do
  begin
    case T[I].Kind() of
      skKwProcedure: Kind := okProcedure;
      skKwFunction: Kind := okFunction;
      skKwConstructor: Kind := okConstructor;
      skKwDestructor: Kind := okDestructor;
    else
      if SameText(T[I].Text(), 'operator') then
        Kind := okOperator
      else
      begin
        I := I + 1;
        Continue;
      end;
    end;
    Break;
  end;
  { The name: everything up to the parameters, the result or the ';'. }
  I := I + 1;
  Name := '';
  NameAt := -1;
  while (I < T.Count) and (T[I].Kind() <> skLParen) and (T[I].Kind() <> skColon) and (T[I].Kind() <> skSemi) do
  begin
    if NameAt < 0 then
      NameAt := T[I].Start();
    Name := Name + T[I].Text();
    I := I + 1;
  end;
  if NameAt < 0 then
    Exit;
  Params := H.Child(skParamList);
  Detail := '';
  if Params <> nil then
    Detail := Collapse(Params.Text());
  Ret := nil;
  for C in H.Children() do
    if C.Kind() = skTypeRef then
      Ret := C;
  if Ret <> nil then
    Detail := Detail + ': ' + Collapse(Ret.Text());
  Add(Kind, Name, Detail, NameAt, ADepth, N);
end;

function Outline(ARoot: TGreen): TList<TOutlineItem>;
var
  O: TOutliner;
begin
  O := TOutliner.Create();
  O.Walk(TSyntaxNode.Create(ARoot, 0, nil));
  Result := O.Items;
end;

function UnitNameOf(ARoot: TGreen): string;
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

function Crumb(const AText: string; AOffset: Int): TCrumb;
begin
  Result.Text := AText;
  Result.Offset := AOffset;
end;

function Breadcrumbs(ARoot: TGreen; AItems: TList<TOutlineItem>; AOffset: Int): TList<TCrumb>;
var
  I, J, Dot, TypeAt: Int;
  It: TOutlineItem;
  Name: string;
begin
  Result := TList<TCrumb>.Create();
  Name := UnitNameOf(ARoot);
  if Name <> '' then
    Result.Add(Crumb(Name, 0));
  for I := 0 to AItems.Count - 1 do
  begin
    It := AItems[I];
    if (AOffset < It.DeclStart) or (AOffset >= It.DeclEnd) then
      Continue;
    Dot := Pos('.', It.Name);
    if Dot >= 0 then
    begin
      { The type's step goes to its declaration, when this file has it. }
      Name := Copy(It.Name, 0, Dot);
      TypeAt := It.Offset;
      for J := 0 to AItems.Count - 1 do
        if (AItems[J].Depth = 0) and (AItems[J].Kind in [okClass, okRecord, okInterface, okType]) and
          SameText(AItems[J].Name, Name) then
          TypeAt := AItems[J].Offset;
      Result.Add(Crumb(Name, TypeAt));
      Result.Add(Crumb(Copy(It.Name, Dot + 1, Length(It.Name) - Dot - 1), It.Offset));
    end
    else
      Result.Add(Crumb(It.Name, It.Offset));
  end;
end;

end.
