{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.generate.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.tree, hx.lang.parser, hx.lang.resolve, hx.lang.edits,
  hx.lang.generate;

type
  TGenerateTests = class(TTestCase)
  published
    procedure TestOverridableMethods;
    procedure TestUnimplementedMethods;
    procedure TestOverrideMethods;
    procedure TestImplementMethods;
    procedure TestOverrideInAProgram;
    procedure TestClassCompletion;
    procedure TestClassCompletionWithNothingToDo;
    procedure TestGenerateConstructorAndDestructor;
    procedure TestClassAt;
  end;

implementation

const
  Shapes = '''
    unit shapes;
    interface
    type
      IDrawable = interface
        procedure Draw(ACanvas: Int);
        function Bounds(): Int;
      end;
      TBase = class
      private
        FSecret: Int;
        procedure Hidden(); virtual;
      protected
        procedure Paint(ACanvas: Int; AY: Int = 0); virtual; abstract;
      public
        function Area(): Float64; virtual;
        procedure Reset(); virtual;
        procedure Plain();
      end;
      TShape = class(TBase, IDrawable)
      public
        procedure Reset(); override;
        procedure Draw(ACanvas: Int);
      end;
    implementation
    procedure TBase.Hidden();
    begin
    end;
    function TBase.Area(): Float64;
    begin
      Result := 0;
    end;
    procedure TBase.Reset();
    begin
    end;
    procedure TBase.Plain();
    begin
    end;
    procedure TShape.Reset();
    begin
    end;
    procedure TShape.Draw(ACanvas: Int);
    begin
    end;
    end.
    ''';

function NoUnits(): TUnitSourceFunc;
begin
  Result := function (const AFrom, AUnitName: string; out APath, AText: string): Boolean
    begin
      Result := False;
    end;
end;

function Names(L: TList<TMethodSig>): string;
var
  S: TMethodSig;
begin
  Result := '';
  for S in L do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + S.Name;
  end;
end;

function Find(L: TList<TMethodSig>; const AName: string): TMethodSig;
var
  S: TMethodSig;
begin
  for S in L do
    if S.Name = AName then
      Exit(S);
  raise Exception.Create('no ' + AName);
end;

function Edited(const AText: string; AEdits: TList<TSourceEdit>): string;
begin
  Result := ApplyEdits(AText, AEdits);
end;

procedure TGenerateTests.TestOverridableMethods;
var
  L: TList<TMethodSig>;
  S: TMethodSig;
begin
  L := OverridableMethods('/p/shapes.pas', Shapes, Pos('TShape = class', Shapes), NoUnits());
  AssertEquals('virtual, dynamic or abstract, not overridden yet, in declaration order', 'Hidden Paint Area',
    Names(L));
  S := Find(L, 'Paint');
  AssertTrue(S.Abstract);
  AssertEquals('procedure', S.Kind);
  AssertEquals('protected', S.Visibility);
  AssertEquals('TBase', S.Owner);
  AssertEquals(2, S.Params.Count);
  AssertEquals('AY: Int = 0', S.Params[1]);
  S := Find(L, 'Area');
  AssertFalse(S.Abstract);
  AssertEquals('function', S.Kind);
  AssertEquals('Float64', S.ResultType);
  AssertEquals('public', S.Visibility);
  AssertEquals('from a method''s body too', 'Hidden Paint Area',
    Names(OverridableMethods('/p/shapes.pas', Shapes, Pos('end;' + #10 + 'procedure TShape.Draw', Shapes), NoUnits())));
  AssertEquals('none outside a class', 0, OverridableMethods('/p/shapes.pas', Shapes, 0, NoUnits()).Count);
end;

procedure TGenerateTests.TestUnimplementedMethods;
var
  L: TList<TMethodSig>;
begin
  L := UnimplementedMethods('/p/shapes.pas', Shapes, Pos('TShape = class', Shapes), NoUnits());
  AssertEquals('Draw is declared', 'Bounds', Names(L));
  AssertEquals('IDrawable', L[0].Owner);
  AssertEquals('function', L[0].Kind);
end;

procedure TGenerateTests.TestOverrideMethods;
const
  Want = '''
    unit shapes;
    interface
    type
      IDrawable = interface
        procedure Draw(ACanvas: Int);
        function Bounds(): Int;
      end;
      TBase = class
      private
        FSecret: Int;
        procedure Hidden(); virtual;
      protected
        procedure Paint(ACanvas: Int; AY: Int = 0); virtual; abstract;
      public
        function Area(): Float64; virtual;
        procedure Reset(); virtual;
        procedure Plain();
      end;
      TShape = class(TBase, IDrawable)
      protected
        procedure Paint(ACanvas: Int; AY: Int = 0); override;
      public
        procedure Reset(); override;
        procedure Draw(ACanvas: Int);
        function Area(): Float64; override;
      end;
    implementation
    procedure TBase.Hidden();
    begin
    end;
    function TBase.Area(): Float64;
    begin
      Result := 0;
    end;
    procedure TBase.Reset();
    begin
    end;
    procedure TBase.Plain();
    begin
    end;
    procedure TShape.Reset();
    begin
    end;
    procedure TShape.Draw(ACanvas: Int);
    begin
    end;

    procedure TShape.Paint(ACanvas: Int; AY: Int);
    begin
    end;

    function TShape.Area(): Float64;
    begin
      Result := inherited Area();
    end;
    end.
    ''';
var
  L, Chosen: TList<TMethodSig>;
begin
  L := OverridableMethods('/p/shapes.pas', Shapes, Pos('TShape = class', Shapes), NoUnits());
  Chosen := TList<TMethodSig>.Create();
  Chosen.Add(Find(L, 'Paint'));
  Chosen.Add(Find(L, 'Area'));
  AssertEquals(Want, Edited(Shapes, OverrideMethods(Parse(Shapes), Shapes, Pos('TShape = class', Shapes), Chosen)));
end;

procedure TGenerateTests.TestImplementMethods;
var
  After: string;
begin
  After := Edited(Shapes, ImplementMethods(Parse(Shapes), Shapes, Pos('TShape = class', Shapes),
    UnimplementedMethods('/p/shapes.pas', Shapes, Pos('TShape = class', Shapes), NoUnits())));
  AssertTrue('declared public', Pos('    procedure Draw(ACanvas: Int);' + #10 + '    function Bounds(): Int;' + #10 +
    '  end;' + #10 + 'implementation', After) >= 0);
  AssertTrue('a body', Pos('procedure TShape.Draw(ACanvas: Int);' + #10 + 'begin' + #10 + 'end;' + #10 + #10 +
    'function TShape.Bounds(): Int;' + #10 + 'begin' + #10 + 'end;' + #10 + 'end.', After) >= 0);
end;

{ A program's methods go before its main block. }
procedure TGenerateTests.TestOverrideInAProgram;
const
  Src = '''
    program app;
    type
      TWin = class(TObject)
      end;
    begin
      TWin.Create();
    end.
    ''';
  Base = '''
    program app;
    type
      TBase = class
        procedure Paint(); virtual;
      end;
      TWin = class(TBase)
      end;
    procedure TBase.Paint();
    begin
    end;
    begin
    end.
    ''';
  Want = '''
    program app;
    type
      TBase = class
        procedure Paint(); virtual;
      end;
      TWin = class(TBase)
      public
        procedure Paint(); override;
      end;
    procedure TBase.Paint();
    begin
    end;

    procedure TWin.Paint();
    begin
      inherited Paint();
    end;
    begin
    end.
    ''';
var
  L: TList<TMethodSig>;
begin
  AssertEquals('TObject''s are not in source', 0, OverridableMethods('/p/app.pas', Src, Pos('TWin = class', Src),
    NoUnits()).Count);
  L := OverridableMethods('/p/app.pas', Base, Pos('TWin = class', Base), NoUnits());
  AssertEquals('Paint', Names(L));
  AssertEquals(Want, Edited(Base, OverrideMethods(Parse(Base), Base, Pos('TWin = class', Base), L)));
end;

procedure TGenerateTests.TestClassCompletion;
const
  Src = '''
    unit counters;
    interface
    type
      TCounter = class
      private
        FCount: Int;
      public
        procedure Increment();
        function Value(): Int;
        property Count: Int read FCount write SetCount;
        property Name: string read FName write FName;
      end;
    implementation
    function TCounter.Value(): Int;
    begin
      Result := FCount;
    end;
    procedure TCounter.Extra(A: Int);
    begin
    end;
    end.
    ''';
  Want = '''
    unit counters;
    interface
    type
      TCounter = class
      private
        FCount: Int;
        FName: string;
        procedure SetCount(const AValue: Int);
        procedure Extra(A: Int);
      public
        procedure Increment();
        function Value(): Int;
        property Count: Int read FCount write SetCount;
        property Name: string read FName write FName;
      end;
    implementation
    function TCounter.Value(): Int;
    begin
      Result := FCount;
    end;
    procedure TCounter.Extra(A: Int);
    begin
    end;

    procedure TCounter.Increment();
    begin
    end;

    procedure TCounter.SetCount(const AValue: Int);
    begin
      FCount := AValue;
    end;
    end.
    ''';
begin
  AssertEquals(Want, Edited(Src, ClassCompletion(Parse(Src), Src, Pos('Increment', Src))));
  AssertEquals('from a method''s body as well', Want, Edited(Src, ClassCompletion(Parse(Src), Src,
    Pos('Result := FCount', Src))));
end;

procedure TGenerateTests.TestClassCompletionWithNothingToDo;
begin
  AssertEquals(0, ClassCompletion(Parse(Shapes), Shapes, Pos('TShape = class', Shapes)).Count);
  AssertEquals('an abstract method has no body', 0, ClassCompletion(Parse(Shapes), Shapes,
    Pos('TBase = class', Shapes)).Count);
end;

procedure TGenerateTests.TestGenerateConstructorAndDestructor;
const
  Src = '''
    unit boxes;
    interface
    type
      TBox = class
      private
        FSize: Int;
      end;
    implementation
    end.
    ''';
  Want = '''
    unit boxes;
    interface
    type
      TBox = class
      private
        FSize: Int;
      public
        constructor Create();
        destructor Destroy(); override;
      end;
    implementation

    constructor TBox.Create();
    begin
      inherited Create();
    end;

    destructor TBox.Destroy();
    begin
      inherited Destroy();
    end;
    end.
    ''';
var
  After: string;
begin
  After := Edited(Src, GenerateConstructor(Parse(Src), Src, Pos('TBox', Src)));
  After := Edited(After, GenerateDestructor(Parse(After), After, Pos('TBox', After)));
  AssertEquals(Want, After);
  AssertEquals('there is one already', 0, GenerateConstructor(Parse(After), After, Pos('TBox', After)).Count);
  AssertEquals(0, GenerateDestructor(Parse(After), After, Pos('TBox', After)).Count);
end;

procedure TGenerateTests.TestClassAt;
var
  Root: TGreen;
begin
  Root := Parse(Shapes);
  AssertEquals('TShape', ClassNameAt(Root, Pos('procedure Draw(ACanvas: Int);' + #10 + '  end;', Shapes)));
  AssertEquals('TBase', ClassNameAt(Root, Pos('Result := 0', Shapes)));
  AssertEquals('an interface is not a class', '', ClassNameAt(Root, Pos('Bounds', Shapes)));
  AssertEquals('', ClassNameAt(Root, 0));
end;

initialization
  RegisterTest(TGenerateTests);
end.
