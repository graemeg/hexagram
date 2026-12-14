{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.completion.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.tree, hx.lang.parser, hx.lang.resolve,
  hx.lang.completion;

type
  TCompletionTests = class(TTestCase)
  published
    procedure TestPrefixAndStart;
    procedure TestLocalsFirst;
    procedure TestMembersAfterADot;
    procedure TestMembersOfAUsedUnitsClass;
    procedure TestUnitQualified;
    procedure TestOwnClassInAMethod;
    procedure TestNotInCommentsOrStrings;
    procedure TestDetails;
    procedure TestKeywordsAndBuiltins;
    procedure TestUsedUnitNames;
    procedure TestInlineVarsBeforeOnly;
    procedure TestMembersOfAProgramsClass;
    procedure TestFromTheEditorsTree;
    { Smart completion (Ctrl+Shift+Space): only what fits the type expected
      where the caret is. }
    procedure TestSmartAssignment;
    procedure TestSmartNumbers;
    procedure TestSmartCondition;
    procedure TestSmartArguments;
    procedure TestSmartExitAndResult;
    procedure TestSmartComparison;
    procedure TestSmartMembers;
    procedure TestSmartEnumeration;
    procedure TestSmartNothingExpected;
    { A typed constant is its type's (the declaration is tokens only). }
    procedure TestMembersOfATypedConstant;
  end;

implementation

const
  ShapesUnit = '''
    unit shapes;
    interface
    type
      TShape = class
      public
        Name: string;
        function Area(): Int; virtual;
      end;
      TBox = class(TShape)
      private
        FSize: Int;
      public
        constructor Create(ASize: Int);
        function Area(): Int; override;
        property Size: Int read FSize;
      end;
    function MakeBox(ASize: Int): TBox;
    const
      DefaultSize = 3;
    implementation
    function Hidden(): Int;
    begin
      Result := 1;
    end;
    function MakeBox(ASize: Int): TBox;
    begin
      Result := TBox.Create(ASize);
    end;
    constructor TBox.Create(ASize: Int);
    begin
      FSize := ASize;
    end;
    function TShape.Area(): Int;
    begin
      Result := 0;
    end;
    function TBox.Area(): Int;
    begin
      Result := FSize * FSize;
    end;
    end.
    ''';

function Units(): TUnitSourceFunc;
begin
  Result := function (const AFrom, AUnitName: string; out APath, AText: string): Boolean
    begin
      Result := SameText(AUnitName, 'shapes');
      if Result then
      begin
        APath := '/p/shapes.pas';
        AText := ShapesUnit;
      end;
    end;
end;

{ The completion at the | in ASrc (the bar removed). }
function At(const ASrc: string): TCompletion;
var
  P: Int;
begin
  P := Pos('|', ASrc);
  Result := CompletionAt('/p/main.pas', Copy(ASrc, 0, P) + Copy(ASrc, P + 1, Length(ASrc) - P - 1), P, Units());
end;

{ The names starting with APrefix (any case), in order, comma separated. }
function Names(const C: TCompletion; const APrefix: string): string;
var
  It: TNameItem;
begin
  Result := '';
  for It in C.Items do
    if (APrefix = '') or (Pos(LowerCase(APrefix), LowerCase(It.Name)) = 0) then
    begin
      if Result <> '' then
        Result := Result + ',';
      Result := Result + It.Name;
    end;
end;

function Find(const C: TCompletion; const AName: string; out AItem: TNameItem): Boolean;
var
  It: TNameItem;
begin
  for It in C.Items do
    if It.Name = AName then
    begin
      AItem := It;
      Exit(True);
    end;
  Result := False;
end;

procedure TCompletionTests.TestPrefixAndStart;
var
  C: TCompletion;
begin
  C := At('program P;' + #10 + 'var Value: Int;' + #10 + 'begin' + #10 + '  Va|' + #10 + 'end.');
  AssertTrue(C.Ok);
  AssertEquals('Va', C.Prefix);
  AssertEquals(Pos('Va' + #10, 'program P;' + #10 + 'var Value: Int;' + #10 + 'begin' + #10 + '  Va' + #10), C.Start);
  AssertFalse(C.Members);
  AssertEquals('the variable, then the keyword', 'Value,var', Names(C, 'Va'));
end;

{ The nearest declarations first: parameters and locals, then the unit's,
  then the used units'. }
procedure TCompletionTests.TestLocalsFirst;
var
  C: TCompletion;
begin
  C := At('''
    program P;
    uses shapes;
    var
      Alpha: Int;
    procedure Work(AValue: Int);
    var
      Area2: Int;
    begin
      A|
    end;
    begin
    end.
    ''');
  AssertEquals('AValue,Area2,Alpha', Copy(Names(C, 'A'), 0, Length('AValue,Area2,Alpha')));
  AssertTrue('a used unit''s name', Pos('MakeBox', Names(C, 'M')) >= 0);
  AssertTrue('not its implementation''s', Pos('Hidden', Names(C, 'H')) < 0);
end;

procedure TCompletionTests.TestMembersAfterADot;
var
  C: TCompletion;
begin
  C := At('''
    program P;
    uses shapes;
    var
      B: TBox;
    begin
      B.|
    end.
    ''');
  AssertTrue(C.Ok);
  AssertTrue(C.Members);
  AssertEquals('', C.Prefix);
  AssertTrue(Names(C, ''), Pos('FSize', Names(C, '')) >= 0);
  AssertTrue('the ancestor''s', Pos('Name', Names(C, '')) >= 0);
  AssertTrue(Pos('Size', Names(C, '')) >= 0);
  AssertTrue('no keywords', Pos('begin', Names(C, '')) < 0);
  AssertEquals('one Area (the override)', 'Area', Names(C, 'Ar'));
end;

procedure TCompletionTests.TestMembersOfAUsedUnitsClass;
var
  C: TCompletion;
begin
  C := At('''
    program P;
    uses shapes;
    begin
      MakeBox(2).Si|
    end.
    ''');
  AssertEquals('Si', C.Prefix);
  AssertEquals('Size', Names(C, 'Si'));
end;

procedure TCompletionTests.TestUnitQualified;
var
  C: TCompletion;
begin
  C := At('''
    program P;
    uses shapes;
    begin
      shapes.|
    end.
    ''');
  AssertTrue(C.Members);
  AssertTrue(Pos('MakeBox', Names(C, '')) >= 0);
  AssertTrue(Pos('DefaultSize', Names(C, '')) >= 0);
  AssertTrue(Pos('Hidden', Names(C, '')) < 0);
end;

procedure TCompletionTests.TestOwnClassInAMethod;
var
  C: TCompletion;
begin
  C := At('''
    unit boxes;
    interface
    type
      TCounter = class
      private
        FCount: Int;
      public
        procedure Bump();
      end;
    implementation
    procedure TCounter.Bump();
    begin
      FC|
    end;
    end.
    ''');
  AssertEquals('FCount', Names(C, 'FC'));
end;

procedure TCompletionTests.TestNotInCommentsOrStrings;
begin
  AssertFalse('comment', At('program P;' + #10 + 'begin' + #10 + '  // Va|' + #10 + 'end.').Ok);
  AssertFalse('string', At('program P;' + #10 + 'begin' + #10 + '  WriteLn(''Va|'');' + #10 + 'end.').Ok);
end;

procedure TCompletionTests.TestDetails;
var
  C: TCompletion;
  It: TNameItem;
begin
  C := At('''
    program P;
    uses shapes;
    var
      B: TBox;
    begin
      B.|
    end.
    ''');
  AssertTrue(Find(C, 'Area', It));
  AssertEquals('(): Int', It.Detail);
  AssertTrue(It.Kind = nkMethod);
  AssertFalse('no parameters', It.Params);
  AssertTrue(Find(C, 'FSize', It));
  AssertEquals(': Int', It.Detail);
  AssertTrue(It.Kind = nkField);
  AssertTrue(Find(C, 'Size', It));
  AssertTrue(It.Kind = nkProperty);
  AssertTrue(Find(C, 'Create', It));
  AssertEquals('(ASize: Int)', It.Detail);
  AssertTrue(It.Params);
end;

procedure TCompletionTests.TestKeywordsAndBuiltins;
var
  C: TCompletion;
  It: TNameItem;
begin
  C := At('program P;' + #10 + 'begin' + #10 + '  |' + #10 + 'end.');
  AssertTrue(Find(C, 'begin', It));
  AssertTrue(It.Kind = nkKeyword);
  AssertTrue(Find(C, 'WriteLn', It));
  AssertTrue(It.Kind = nkRoutine);
  AssertTrue(Find(C, 'Length', It));
end;

procedure TCompletionTests.TestUsedUnitNames;
var
  C: TCompletion;
  It: TNameItem;
begin
  C := At('program P;' + #10 + 'uses shapes;' + #10 + 'begin' + #10 + '  sh|' + #10 + 'end.');
  AssertTrue(Find(C, 'shapes', It));
  AssertTrue(It.Kind = nkUnit);
end;

procedure TCompletionTests.TestInlineVarsBeforeOnly;
var
  C: TCompletion;
begin
  C := At('''
    program P;
    begin
      var Early := 1;
      Ea|
      var Earlier := 2;
    end.
    ''');
  AssertEquals('Early', Names(C, 'Earl'));
end;

procedure TCompletionTests.TestMembersOfAProgramsClass;
var
  C: TCompletion;
begin
  C := At('''
    program main8;
    type
      TBox = class
        Width, Height: Int;
        function Area(): Int;
        procedure Grow(ABy: Int);
      end;
    var
      Counter, Count2: Int;
      Box: TBox;
    function TBox.Area(): Int; begin Result := Width * Height; end;
    procedure TBox.Grow(ABy: Int); begin Width := Width + ABy; end;
    procedure Work(AValue: Int);
    begin
    end;
    begin
      Box.|
    end.
    ''');
  AssertTrue(C.Ok);
  AssertTrue(C.Members);
  AssertEquals('Width,Height,Area,Grow', Names(C, ''));
end;

{ With the editor's tree of the text, only the routine around the caret
  is parsed again; the names are the same. }
procedure TCompletionTests.TestFromTheEditorsTree;
var
  Src, Text: string;
  P: Int;
  A, B: TCompletion;
begin
  Src := '''
    program P;
    uses shapes;
    var
      Box: TBox;
    procedure Work(AValue: Int);
    var
      Area2: Int;
    begin
      Box.|
    end;
    begin
    end.
    ''';
  P := Pos('|', Src);
  Text := Copy(Src, 0, P) + Copy(Src, P + 1, Length(Src) - P - 1);
  A := CompletionAt('/p/main.pas', Text, P, Units());
  B := CompletionAt('/p/main.pas', Text, P, Units(), Parse(Text));
  AssertTrue(B.Ok);
  AssertTrue(B.Members);
  AssertEquals(Names(A, ''), Names(B, ''));
  AssertTrue(Pos('FSize', Names(B, '')) >= 0);
end;

const
  SmartProgram = '''
    program P;
    uses shapes;
    type
      TColour = (cRed, cGreen);
    var
      B: TBox;
      S: TShape;
      N: Int;
      Ratio: Double;
      Title: string;
      Ok: Boolean;
      Colour: TColour;
    procedure Report(AShape: TShape; ACount: Int);
    begin
    end;
    function Named(): string;
    begin
      $
    end;
    begin
      #
    end.
    ''';

{ Smart completion at the | of AStatement, put in SmartProgram's main
  block (or, with AInFunction, in Named's body). }
function Smart(const AStatement: string; AInFunction: Boolean = False): TCompletion;
var
  Src, Mark, Other: string;
  P: Int;
begin
  Mark := '#';
  Other := '$';
  if AInFunction then
  begin
    Mark := '$';
    Other := '#';
  end;
  Src := SmartProgram;
  P := Pos(Mark, Src);
  Src := Copy(Src, 0, P) + AStatement + Copy(Src, P + 1, Length(Src) - P - 1);
  P := Pos(Other, Src);
  Src := Copy(Src, 0, P) + Copy(Src, P + 1, Length(Src) - P - 1);
  P := Pos('|', Src);
  Result := SmartCompletionAt('/p/main.pas', Copy(Src, 0, P) + Copy(Src, P + 1, Length(Src) - P - 1), P, Units());
end;

procedure TCompletionTests.TestSmartAssignment;
var
  C: TCompletion;
begin
  C := Smart('S := |');
  AssertTrue(C.Ok);
  AssertEquals('TShape', C.Expected);
  AssertEquals('the same type first, then descendants', 'S,B,MakeBox,nil', Names(C, ''));
end;

procedure TCompletionTests.TestSmartNumbers;
var
  C: TCompletion;
begin
  C := Smart('N := |');
  AssertEquals('Int', C.Expected);
  AssertEquals('N,DefaultSize', Names(C, ''));
  C := Smart('Ratio := |');
  AssertEquals('integers convert', 'Ratio,N,DefaultSize', Names(C, ''));
end;

procedure TCompletionTests.TestSmartCondition;
begin
  AssertEquals('Ok,True,False', Names(Smart('if | then'), ''));
  AssertEquals('Ok,True,False', Names(Smart('while not | do'), ''));
  AssertEquals('Ok,True,False', Names(Smart('repeat until |'), ''));
end;

procedure TCompletionTests.TestSmartArguments;
begin
  AssertEquals('S,B,MakeBox,nil', Names(Smart('Report(|)'), ''));
  AssertEquals('N,DefaultSize', Names(Smart('Report(S, |)'), ''));
  AssertEquals('Title,Named', Names(Smart('WriteLn(Title); Title := |'), ''));
end;

procedure TCompletionTests.TestSmartExitAndResult;
begin
  AssertEquals('Result,Title,Named', Names(Smart('Exit(|)', True), ''));
  AssertEquals('Result,Title,Named', Names(Smart('Result := |', True), ''));
end;

procedure TCompletionTests.TestSmartComparison;
begin
  AssertEquals('N,DefaultSize', Names(Smart('if N > | then'), ''));
end;

procedure TCompletionTests.TestSmartMembers;
var
  C: TCompletion;
begin
  C := Smart('N := B.|');
  AssertTrue(C.Members);
  AssertEquals('the class''s and its ancestor''s', 'FSize,Area,Size', Names(C, ''));
end;

procedure TCompletionTests.TestSmartEnumeration;
begin
  AssertEquals('cRed,cGreen,Colour', Names(Smart('Colour := |'), ''));
end;

procedure TCompletionTests.TestSmartNothingExpected;
var
  C: TCompletion;
begin
  C := Smart('|');
  AssertFalse('a statement expects no type', C.Ok);
  AssertEquals('', C.Expected);
end;

procedure TCompletionTests.TestMembersOfATypedConstant;
var
  C: TCompletion;
begin
  C := At('''
    program P;
    uses shapes;
    const
      Origin: TBox = nil;
    begin
      Origin.Si|
    end.
    ''');
  AssertTrue(C.Members);
  AssertEquals('Size', Names(C, 'Si'));
end;

initialization
  RegisterTest(TCompletionTests);
end.
