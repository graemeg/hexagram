{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.index.rename.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.search, hx.index.code, hx.index.rename;

type
  TRenameTests = class(TTestCase)
  private
    FTexts: TDictionary<string, string>;
    FIndex: TCodeIndex;
    FLibrary: string;
    procedure Add(const APath, AText: string);
    function Plan(const APath, AAt: string; ADelta: Int; const ANewName: string): TRenamePlan;
    function After(const APlan: TRenamePlan; const APath: string): string;
  protected
    procedure SetUp; override;
  published
    procedure TestAMethodFromItsDeclaration;
    procedure TestAMethodFromACall;
    procedure TestAFieldAPropertyReads;
    procedure TestAnOverrideAndItsBase;
    procedure TestAnInterfaceMethodAndItsImplementation;
    procedure TestAClass;
    procedure TestALocalVariable;
    procedure TestTheNewNameIsChecked;
    procedure TestALibraryDeclarationIsNotRenamed;
    procedure TestModulesWithTheSameUnit;
  end;

implementation

const
  Shapes = '''
    unit shapes;
    interface
    type
      IDrawable = interface
        procedure Draw();
      end;
      TShape = class(TObject, IDrawable)
      private
        FCount: Int;
      public
        function Area(): Float64; virtual;
        procedure Draw();
        property Count: Int read FCount write FCount;
      end;
      TSquare = class(TShape)
        function Area(): Float64; override;
      end;
    implementation
    function TShape.Area(): Float64;
    begin
      Result := FCount { Area }
    end;
    procedure TShape.Draw();
    begin
    end;
    function TSquare.Area(): Float64;
    begin
      Result := inherited Area() * 2
    end;
    end.
    ''';

  Main = '''
    program main;
    uses shapes;
    var
      S: TShape;
      Q: TSquare;
      D: IDrawable;
      Total: Float64;
    begin
      Total := S.Area() + Q.Area();
      WriteLn('Area', Total);
      D.Draw();
    end.
    ''';

  Other = '''
    program other;
    function Area(): Int;
    begin
      Result := 1
    end;
    begin
      WriteLn(Area())
    end.
    ''';

  Lib = '''
    unit lib;
    interface
    function Twice(N: Int): Int;
    implementation
    function Twice(N: Int): Int;
    begin
      Result := N * 2
    end;
    end.
    ''';

  User = '''
    program user;
    uses lib;
    begin
      WriteLn(Twice(2))
    end.
    ''';

procedure TRenameTests.SetUp;
begin
  FTexts := TDictionary<string, string>.Create();
  FIndex := TCodeIndex.Create();
  FLibrary := '/lib/lib.pas';
  Add('/w/shapes.pas', Shapes);
  Add('/w/main.pas', Main);
  Add('/w/other.pas', Other);
  Add(FLibrary, Lib);
  Add('/w/user.pas', User);
end;

procedure TRenameTests.Add(const APath, AText: string);
begin
  FTexts[APath] := AText;
  FIndex.Update(APath, AText);
end;

{ Rename the name at the ADelta'th byte of the first AAt in APath's text;
  only /w/ is the project's. }
function TRenameTests.Plan(const APath, AAt: string; ADelta: Int; const ANewName: string): TRenamePlan;
var
  Texts: TDictionary<string, string>;
  Text: string;
begin
  Texts := FTexts;
  Text := FTexts[APath];
  AssertTrue('in the source: ' + AAt, Pos(AAt, Text) >= 0);
  Result := PlanRename(FIndex, APath, Text, Pos(AAt, Text) + ADelta, ANewName,
    function (const P: string; out AText: string): Boolean
    begin
      Result := Texts.TryGetValue(P, AText);
    end,
    function (const P: string): Boolean
    begin
      Result := Pos('/w/', P) <> 0;
    end);
end;

function TRenameTests.After(const APlan: TRenamePlan; const APath: string): string;
begin
  Result := RenamedText(FTexts[APath], APlan, APath);
end;

procedure TRenameTests.TestAMethodFromItsDeclaration;
var
  P: TRenamePlan;
begin
  P := Plan('/w/shapes.pas', 'Area(): Float64; virtual', 0, 'Surface');
  AssertTrue(P.Problem, P.Ok);
  AssertEquals('Area', P.OldName);
  AssertTrue('the declarations, the overrides, the implementations',
    Pos('function Surface(): Float64; virtual;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('function Surface(): Float64; override;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('function TShape.Surface(): Float64;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('function TSquare.Surface(): Float64;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('an inherited call', Pos('inherited Surface()', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('not a comment', Pos('{ Area }', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('the calls', Pos('Total := S.Surface() + Q.Surface();', After(P, '/w/main.pas')) >= 0);
  AssertTrue('not a string', Pos('WriteLn(''Area'', Total);', After(P, '/w/main.pas')) >= 0);
  AssertEquals('not a same-named routine elsewhere', Other, After(P, '/w/other.pas'));
end;

procedure TRenameTests.TestAMethodFromACall;
var
  P: TRenamePlan;
begin
  P := Plan('/w/main.pas', 'S.Area', 2, 'Surface');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue(Pos('S.Surface() + Q.Surface()', After(P, '/w/main.pas')) >= 0);
  AssertTrue(Pos('function TShape.Surface(): Float64;', After(P, '/w/shapes.pas')) >= 0);
end;

procedure TRenameTests.TestAFieldAPropertyReads;
var
  P: TRenamePlan;
begin
  P := Plan('/w/shapes.pas', 'FCount: Int', 0, 'FTotal');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue(Pos('FTotal: Int;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('the property''s accessors', Pos('read FTotal write FTotal;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('a method''s use', Pos('Result := FTotal { Area }', After(P, '/w/shapes.pas')) >= 0);
end;

{ Renaming an override renames the method it overrides, and the base's
  other overrides. }
procedure TRenameTests.TestAnOverrideAndItsBase;
var
  P: TRenamePlan;
begin
  P := Plan('/w/shapes.pas', 'Area(): Float64; override', 0, 'Surface');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue(Pos('function Surface(): Float64; virtual;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('function TShape.Surface(): Float64;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('S.Surface() + Q.Surface()', After(P, '/w/main.pas')) >= 0);
end;

procedure TRenameTests.TestAnInterfaceMethodAndItsImplementation;
var
  P: TRenamePlan;
begin
  P := Plan('/w/shapes.pas', 'Draw();' + #10 + '  end;' + #10 + '  TShape', 0, 'Paint');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue('the interface''s', Pos('procedure Paint();' + #10 + '  end;' + #10 + '  TShape',
    After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('the class that implements it', Pos('    procedure Paint();' + #10 + '    property',
    After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('procedure TShape.Paint();', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue(Pos('D.Paint();', After(P, '/w/main.pas')) >= 0);
end;

procedure TRenameTests.TestAClass;
var
  P: TRenamePlan;
begin
  P := Plan('/w/shapes.pas', 'TShape = class', 0, 'TFigure');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue(Pos('TFigure = class(TObject, IDrawable)', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('an ancestor', Pos('TSquare = class(TFigure)', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('a method''s class', Pos('function TFigure.Area(): Float64;', After(P, '/w/shapes.pas')) >= 0);
  AssertTrue('a variable''s type', Pos('S: TFigure;', After(P, '/w/main.pas')) >= 0);
end;

procedure TRenameTests.TestALocalVariable;
var
  P: TRenamePlan;
begin
  P := Plan('/w/main.pas', 'Total: Float64', 0, 'Sum');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue(Pos('Sum: Float64;', After(P, '/w/main.pas')) >= 0);
  AssertTrue(Pos('Sum := S.Area() + Q.Area();', After(P, '/w/main.pas')) >= 0);
  AssertTrue(Pos('WriteLn(''Area'', Sum);', After(P, '/w/main.pas')) >= 0);
end;

procedure TRenameTests.TestTheNewNameIsChecked;
var
  P: TRenamePlan;
begin
  P := Plan('/w/main.pas', 'Total: Float64', 0, 'begin');
  AssertFalse('a keyword', P.Ok);
  AssertEquals('''begin'' is a keyword', P.Problem);
  P := Plan('/w/main.pas', 'Total: Float64', 0, '2nd');
  AssertFalse('not an identifier', P.Ok);
  AssertEquals('''2nd'' is not an identifier', P.Problem);
  P := Plan('/w/main.pas', 'Total: Float64', 0, 'Total');
  AssertFalse('the same name', P.Ok);
  P := Plan('/w/main.pas', 'WriteLn', 0, 'Print');
  AssertFalse('nothing to rename', P.Ok);
  AssertEquals('Cannot find the declaration of WriteLn', P.Problem);
end;

{ Sources outside the project (a library's, the toolchain's) are never
  changed. }
procedure TRenameTests.TestALibraryDeclarationIsNotRenamed;
var
  P: TRenamePlan;
begin
  P := Plan('/w/user.pas', 'Twice', 0, 'Double');
  AssertFalse(P.Ok);
  AssertEquals('Twice is declared in /lib/lib.pas, which is not part of the project', P.Problem);
end;

{ Two modules, each with its own unit win (a tutorial's steps): renaming
  one module's TWin leaves the other's alone. }
procedure TRenameTests.TestModulesWithTheSameUnit;
const
  Win = '''
    unit win;
    interface
    type
      TWin = class
      end;
    implementation
    end.
    ''';
  App = '''
    program app;
    uses
      win;
    var
      W: TWin;
    begin
      W := TWin.Create();
    end.
    ''';
var
  P: TRenamePlan;
begin
  Add('/w/s1/win.pas', Win);
  Add('/w/s1/app.pas', App);
  Add('/w/s2/win.pas', Win);
  Add('/w/s2/app.pas', App);
  P := Plan('/w/s2/app.pas', 'TWin;', 0, 'TFrame');
  AssertTrue(P.Problem, P.Ok);
  AssertTrue('its own unit', Pos('TFrame = class', After(P, '/w/s2/win.pas')) >= 0);
  AssertTrue('its own program', Pos('W := TFrame.Create();', After(P, '/w/s2/app.pas')) >= 0);
  AssertEquals('not the other module''s unit', Win, After(P, '/w/s1/win.pas'));
  AssertEquals('not the other module''s program', App, After(P, '/w/s1/app.pas'));
end;

initialization
  RegisterTest(TRenameTests);
end.
