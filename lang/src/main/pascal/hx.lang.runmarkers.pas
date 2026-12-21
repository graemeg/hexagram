{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Where the editor's gutter offers to run something, as IntelliJ IDEA's
  run icons: a program's header (and the test classes it declares), a test class (a class of TTestCase, or of
  a test class declared in the same file) and each of its tests (the
  published procedures without parameters, which blaise.testing runs). }

unit hx.lang.runmarkers;

interface

uses
  Generics.Collections, hx.lang.tree;

type
  TRunMarkerKind = (rmProgram, rmTestClass, rmTest);

  TRunMarker = record
    Kind: TRunMarkerKind;
    { The program's name, the class's, or Class.Test: what the test
      runner's --suite filter takes. }
    Name: string;
    { The offset of the name in the source. }
    Offset: Int;
  end;

function RunMarkers(ARoot: TGreen): TList<TRunMarker>;

implementation

uses
  SysUtils, hx.lang.syntax, hx.lang.outline;

function Marker(AKind: TRunMarkerKind; const AName: string; AOffset: Int): TRunMarker;
begin
  Result.Kind := AKind;
  Result.Name := AName;
  Result.Offset := AOffset;
end;

{ The class a heritage list names first, without a unit qualifier:
  TTestCase for (blaise.testing.TTestCase, IFoo). }
function FirstAncestor(AClass: TSyntaxNode): string;
var
  C: TSyntaxNode;
  Open: Boolean;
begin
  Result := '';
  Open := False;
  for C in AClass.Children() do
  begin
    if not C.IsToken() then
    begin
      if Open then
        Exit;
      Continue;
    end;
    if C.Kind() = skLParen then
      Open := True
    else if not Open then
    begin
      if not IsTrivia(C.Kind()) and (C.Kind() <> skKwClass) then
        Exit;
    end
    else if (C.Kind() = skRParen) or (C.Kind() = skComma) then
      Exit
    else if C.Kind() = skIdent then
      Result := C.Text();
  end;
end;

{ A method declaration that is a procedure with no parameters: its name. }
function TestName(AMethod: TSyntaxNode): TSyntaxNode;
var
  Header, Params, C: TSyntaxNode;
begin
  Result := nil;
  Header := AMethod.Child(skRoutineHeader);
  if Header = nil then
    Header := AMethod;
  if Header.TokenOf(skKwProcedure) = nil then
    Exit;
  Params := Header.Child(skParamList);
  if Params <> nil then
    for C in Params.Children() do
      if C.IsToken() and (C.Kind() = skIdent) then
        Exit;
  Result := Header.TokenOf(skIdent);
end;

procedure TestClass(AName: TSyntaxNode; AClass: TSyntaxNode; AList: TList<TRunMarker>);
var
  C, V, N: TSyntaxNode;
  Published_: Boolean;
begin
  AList.Add(Marker(rmTestClass, AName.Text(), AName.Start()));
  Published_ := False;
  for C in AClass.Children() do
    if C.Kind() = skVisibilitySection then
    begin
      Published_ := False;
      for V in C.Children() do
        if V.IsToken() and SameText(V.Text(), 'published') then
          Published_ := True;
    end
    else if Published_ and (C.Kind() = skMethodDecl) then
    begin
      N := TestName(C);
      if N <> nil then
        AList.Add(Marker(rmTest, AName.Text() + '.' + N.Text(), N.Start()));
    end;
end;

procedure TypeSection(ASection: TSyntaxNode; ATests: TList<string>; AList: TList<TRunMarker>);
var
  D, Name, Cls: TSyntaxNode;
  Ancestor: string;
begin
  for D in ASection.Children() do
    if D.Kind() = skTypeDecl then
    begin
      Name := D.TokenOf(skIdent);
      Cls := D.Child(skClassType);
      if (Name = nil) or (Cls = nil) then
        Continue;
      Ancestor := FirstAncestor(Cls);
      if SameText(Ancestor, 'TTestCase') or (ATests.IndexOf(LowerCase(Ancestor)) >= 0) then
      begin
        ATests.Add(LowerCase(Name.Text()));
        TestClass(Name, Cls, AList);
      end;
    end;
end;

procedure Walk(N: TSyntaxNode; ATests: TList<string>; AList: TList<TRunMarker>);
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    case C.Kind() of
      skInterfaceSection, skImplementationSection: Walk(C, ATests, AList);
      skTypeSection: TypeSection(C, ATests, AList);
    end;
end;

function RunMarkers(ARoot: TGreen): TList<TRunMarker>;
var
  Root, H, Name: TSyntaxNode;
begin
  Result := TList<TRunMarker>.Create();
  Root := TSyntaxNode.Create(ARoot, 0, nil);
  H := Root.Child(skProgramHeader);
  if H <> nil then
  begin
    Name := H.TokenOf(skIdent);
    if Name <> nil then
      Result.Add(Marker(rmProgram, UnitNameOf(ARoot), Name.Start()));
  end;
  Walk(Root, TList<string>.Create(), Result);
end;

end.
