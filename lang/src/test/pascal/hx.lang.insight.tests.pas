{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.insight.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.resolve;

type
  TInsightTests = class(TTestCase)
  published
    procedure TestParameterInfo;
    procedure TestParameterInfoCurrentArgument;
    procedure TestParameterInfoOverloads;
    procedure TestParameterInfoOverloadByType;
    procedure TestParameterInfoMethod;
    procedure TestParameterInfoNested;
    procedure TestParameterInfoOutsideACall;
    procedure TestDocumentation;
    procedure TestDocumentationOfAMethod;
    procedure TestDocumentationLineComments;
    procedure TestDocumentationOfAVariable;
    procedure TestDefinitionOfAMethodIsItsBody;
    procedure TestDefinitionOfAType;
    procedure TestDefinitionOfALocal;
    procedure TestDefinitionOfNothing;
    { Inlay hints: the parameter's name before a literal argument. }
    procedure TestParameterHints;
    procedure TestParameterHintsOfAMethodAndOverloads;
    procedure TestParameterHintsInARange;
  end;

implementation

const
  MathUnit = '''
    unit mathx;
    interface
    type
      { A box with sides. }
      TBox = class
      public
        { Grows each side by ABy; never below AMin. }
        procedure Grow(ABy: Int; AMin: Int = 0);
      end;
    { The larger of A and B. }
    function Larger(A, B: Int): Int; overload;
    { The larger of three. }
    function Larger(A, B, C: Int): Int; overload;
    // Clamp AValue between ALow and AHigh.
    // Both ends included.
    function Clamp(const AValue: Int; ALow, AHigh: Int): Int;
    implementation
    function Larger(A, B: Int): Int; begin Result := A; end;
    function Larger(A, B, C: Int): Int; begin Result := A; end;
    function Clamp(const AValue: Int; ALow, AHigh: Int): Int; begin Result := AValue; end;
    procedure TBox.Grow(ABy: Int; AMin: Int = 0); begin end;
    end.
    ''';

function Units(): TUnitSourceFunc;
begin
  Result := function (const AFrom, AUnitName: string; out APath, AText: string): Boolean
    begin
      Result := SameText(AUnitName, 'mathx');
      if Result then
      begin
        APath := '/p/mathx.pas';
        AText := MathUnit;
      end;
    end;
end;

function Info(const ASrc: string): TParameterInfo;
var
  P: Int;
begin
  P := Pos('|', ASrc);
  Result := ParameterInfoAt('/p/main.pas', Copy(ASrc, 0, P) + Copy(ASrc, P + 1, Length(ASrc) - P - 1), P, Units());
end;

function Doc(const ASrc: string): TDocumentation;
var
  P: Int;
begin
  P := Pos('|', ASrc);
  Result := DocumentationAt('/p/main.pas', Copy(ASrc, 0, P) + Copy(ASrc, P + 1, Length(ASrc) - P - 1), P, Units());
end;

function Definition(const ASrc: string): TDefinition;
var
  P: Int;
begin
  P := Pos('|', ASrc);
  Result := DefinitionAt('/p/main.pas', Copy(ASrc, 0, P) + Copy(ASrc, P + 1, Length(ASrc) - P - 1), P, Units());
end;

function Joined(L: TList<string>): string;
var
  S: string;
begin
  Result := '';
  for S in L do
  begin
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + S;
  end;
end;

procedure TInsightTests.TestParameterInfo;
var
  I: TParameterInfo;
begin
  I := Info('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Clamp(|);' + #10 + 'end.');
  AssertTrue(I.Ok);
  AssertEquals(1, I.Signatures.Count);
  AssertEquals('Clamp', I.Signatures[0].Name);
  AssertEquals('const AValue: Int, ALow: Int, AHigh: Int', Joined(I.Signatures[0].Params));
  AssertEquals('Int', I.Signatures[0].ResultType);
  AssertEquals(0, I.Argument);
end;

procedure TInsightTests.TestParameterInfoCurrentArgument;
var
  I: TParameterInfo;
begin
  I := Info('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Clamp(1, Larger(2, 3), |4);' + #10 + 'end.');
  AssertEquals('Clamp', I.Signatures[0].Name);
  AssertEquals('the third', 2, I.Argument);
end;

{ Every overload, the one that fits the arguments written chosen. }
procedure TInsightTests.TestParameterInfoOverloads;
var
  I: TParameterInfo;
begin
  I := Info('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Larger(1, 2, |);' + #10 + 'end.');
  AssertEquals(2, I.Signatures.Count);
  AssertEquals('A: Int, B: Int', Joined(I.Signatures[0].Params));
  AssertEquals('A: Int, B: Int, C: Int', Joined(I.Signatures[1].Params));
  AssertEquals('three arguments: the second', 1, I.Active);
end;

{ Of overloads that take as many arguments, the one whose types fit. }
procedure TInsightTests.TestParameterInfoOverloadByType;
var
  I: TParameterInfo;
begin
  I := Info('program P;' + #10 +
    'procedure Show(A: Int); overload; begin end;' + #10 +
    'procedure Show(const A: string); overload; begin end;' + #10 +
    'begin' + #10 + '  Show(''x|'');' + #10 + 'end.');
  AssertEquals(2, I.Signatures.Count);
  AssertEquals('a string: the second', 1, I.Active);
end;

procedure TInsightTests.TestParameterInfoMethod;
var
  I: TParameterInfo;
begin
  I := Info('program P;' + #10 + 'uses mathx;' + #10 + 'var B: TBox;' + #10 + 'begin' + #10 + '  B.Grow(2, |);' + #10 +
    'end.');
  AssertTrue(I.Ok);
  AssertEquals('Grow', I.Signatures[0].Name);
  AssertEquals('ABy: Int, AMin: Int = 0', Joined(I.Signatures[0].Params));
  AssertEquals('', I.Signatures[0].ResultType);
  AssertEquals(1, I.Argument);
end;

{ In a call within an argument: the inner call's. }
procedure TInsightTests.TestParameterInfoNested;
var
  I: TParameterInfo;
begin
  I := Info('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Clamp(Larger(1, |), 2, 3);' + #10 + 'end.');
  AssertEquals('Larger', I.Signatures[0].Name);
  AssertEquals(1, I.Argument);
end;

procedure TInsightTests.TestParameterInfoOutsideACall;
begin
  AssertFalse(Info('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Clamp|(1, 2, 3);' + #10 +
    'end.').Ok);
end;

procedure TInsightTests.TestDocumentation;
var
  D: TDocumentation;
begin
  D := Doc('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Larger(1, 2|);' + #10 + 'end.');
  AssertFalse('not on a name', D.Ok);
  D := Doc('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Lar|ger(1, 2);' + #10 + 'end.');
  AssertTrue(D.Ok);
  AssertEquals('function Larger(A, B: Int): Int; overload;', D.Declaration);
  AssertEquals('mathx', D.Location);
  AssertEquals('The larger of A and B.', D.Comment);
  AssertEquals('/p/mathx.pas', D.Path);
end;

procedure TInsightTests.TestDocumentationOfAMethod;
var
  D: TDocumentation;
begin
  D := Doc('program P;' + #10 + 'uses mathx;' + #10 + 'var B: TBox;' + #10 + 'begin' + #10 + '  B.Gr|ow(1);' + #10 +
    'end.');
  AssertEquals('procedure Grow(ABy: Int; AMin: Int = 0);', D.Declaration);
  AssertEquals('TBox in mathx', D.Location);
  AssertEquals('Grows each side by ABy; never below AMin.', D.Comment);
  D := Doc('program P;' + #10 + 'uses mathx;' + #10 + 'var B: TB|ox;' + #10 + 'begin' + #10 + 'end.');
  AssertEquals('TBox = class', D.Declaration);
  AssertEquals('A box with sides.', D.Comment);
end;

procedure TInsightTests.TestDocumentationLineComments;
var
  D: TDocumentation;
begin
  D := Doc('program P;' + #10 + 'uses mathx;' + #10 + 'begin' + #10 + '  Cla|mp(1, 2, 3);' + #10 + 'end.');
  AssertEquals('Clamp AValue between ALow and AHigh.' + #10 + 'Both ends included.', D.Comment);
end;

procedure TInsightTests.TestDocumentationOfAVariable;
var
  D: TDocumentation;
begin
  D := Doc('''
    program P;
    var
      { How many. }
      Count: Int;
    begin
      Cou|nt := 1;
    end.
    ''');
  AssertTrue(D.Ok);
  AssertEquals('Count: Int', D.Declaration);
  AssertEquals('P', D.Location);
  AssertEquals('How many.', D.Comment);
  D := Doc('program P;' + #10 + 'function Twice(A: Int): Int; begin Result := A * 2; end;' + #10 + 'begin' + #10 +
    '  Tw|ice(2);' + #10 + 'end.');
  AssertEquals('a body: its header', 'function Twice(A: Int): Int;', D.Declaration);
end;

{ Quick Definition of a method: its implementation, as written. }
procedure TInsightTests.TestDefinitionOfAMethodIsItsBody;
var
  D: TDefinition;
begin
  D := Definition('''
    program P;
    uses mathx;
    var
      B: TBox;
    begin
      B.Gr|ow(1);
    end.
    ''');
  AssertTrue(D.Ok);
  AssertEquals('/p/mathx.pas', D.Path);
  AssertEquals('procedure TBox.Grow(ABy: Int; AMin: Int = 0); begin end;', D.Text);
  AssertEquals('its line in the unit', 20, D.FirstLine);
end;

{ A type: its whole declaration, the indentation the lines share removed. }
procedure TInsightTests.TestDefinitionOfAType;
var
  D: TDefinition;
begin
  D := Definition('''
    program P;
    uses mathx;
    var
      B: TB|ox;
    begin
    end.
    ''');
  AssertTrue(D.Ok);
  AssertEquals('TBox = class' + #10 + 'public' + #10 + '  { Grows each side by ABy; never below AMin. }' + #10 +
    '  procedure Grow(ABy: Int; AMin: Int = 0);' + #10 + 'end;', D.Text);
  AssertEquals(4, D.FirstLine);
end;

procedure TInsightTests.TestDefinitionOfALocal;
var
  D: TDefinition;
begin
  D := Definition('''
    program P;
    procedure Work();
    var
      Count: Int;
    begin
      Co|unt := 1;
    end;
    begin
    end.
    ''');
  AssertTrue(D.Ok);
  AssertEquals('/p/main.pas', D.Path);
  AssertEquals('Count: Int;', D.Text);
  AssertEquals(3, D.FirstLine);
end;

procedure TInsightTests.TestDefinitionOfNothing;
begin
  AssertFalse('a keyword', Definition('program P;' + #10 + 'be|gin' + #10 + 'end.').Ok);
  AssertFalse('unknown', Definition('program P;' + #10 + 'begin' + #10 + '  Mys|tery();' + #10 + 'end.').Ok);
end;

{ The hints in ASrc as 'name@offset' (the offset counted in ASrc). }
function Hints(const ASrc: string; AFrom: Int = 0; ATo: Int = MaxInt): string;
var
  H: TParameterHint;
begin
  Result := '';
  for H in ParameterHints('/p/main.pas', ASrc, AFrom, ATo, Units()) do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + H.Name + '@' + IntToStr(H.Offset);
  end;
end;

procedure TInsightTests.TestParameterHints;
var
  Src: string;
begin
  Src := '''
    program P;
    uses mathx;
    procedure Show(const AText: string; ACount: Int; AFlag: Boolean);
    begin
    end;
    procedure One(AValue: Int);
    begin
    end;
    procedure Flag(AOn: Boolean);
    begin
    end;
    var
      N: Int;
    begin
      Show('hi', -3, True);
      Show('x', N, False);
      One(5);
      Flag(True);
      Clamp(N, 0, 10);
      WriteLn(1, 2);
    end.
    ''';
  AssertEquals('AText@' + IntToStr(Pos('''hi''', Src)) + ' ACount@' + IntToStr(Pos('-3', Src)) +
    ' AFlag@' + IntToStr(Pos('True);', Src)) +
    ' AText@' + IntToStr(Pos('''x''', Src)) + ' AFlag@' + IntToStr(Pos('False', Src)) +
    ' AOn@' + IntToStr(Pos('True);' + #10 + '  Clamp', Src)) +
    ' ALow@' + IntToStr(Pos('0, 10', Src)) + ' AHigh@' + IntToStr(Pos('10)', Src)),
    Hints(Src));
end;

procedure TInsightTests.TestParameterHintsOfAMethodAndOverloads;
var
  Src: string;
begin
  Src := '''
    program P;
    uses mathx;
    var
      B: TBox;
    begin
      B.Grow(2, 1);
      Larger(1, 2, 3);
    end.
    ''';
  AssertEquals('ABy@' + IntToStr(Pos('2, 1', Src)) + ' AMin@' + IntToStr(Pos('1);', Src)) +
    ' A@' + IntToStr(Pos('1, 2, 3', Src)) + ' B@' + IntToStr(Pos('2, 3', Src)) + ' C@' + IntToStr(Pos('3)', Src)),
    Hints(Src));
end;

procedure TInsightTests.TestParameterHintsInARange;
var
  Src: string;
  At: Int;
begin
  Src := '''
    program P;
    uses mathx;
    begin
      Larger(1, 2);
      Larger(3, 4);
    end.
    ''';
  At := Pos('Larger(3', Src);
  AssertEquals('A@' + IntToStr(Pos('3, 4', Src)) + ' B@' + IntToStr(Pos('4)', Src)), Hints(Src, At, Length(Src)));
end;

initialization
  RegisterTest(TInsightTests);
end.
