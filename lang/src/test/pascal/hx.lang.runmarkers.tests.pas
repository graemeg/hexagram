{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.runmarkers.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.tree, hx.lang.parser, hx.lang.runmarkers;

type
  TRunMarkerTests = class(TTestCase)
  published
    procedure TestProgram;
    procedure TestUnitHasNone;
    procedure TestTestCase;
    procedure TestTestCaseThroughABaseInTheFile;
    procedure TestNotATestCase;
    procedure TestTestCaseInAProgram;
  end;

implementation

{ The identifier starting at AOffset. }
function WordAt(const ASrc: string; AOffset: Int): string;
var
  I: Int;
begin
  I := AOffset;
  while (I < Length(ASrc)) and ((ASrc[I] = 95) or ((ASrc[I] >= 48) and (ASrc[I] <= 57)) or
    ((ASrc[I] >= 65) and (ASrc[I] <= 90)) or ((ASrc[I] >= 97) and (ASrc[I] <= 122))) do
    I := I + 1;
  Result := Copy(ASrc, AOffset, I - AOffset);
end;

function Describe(const ASrc: string): string;
var
  L: TList<TRunMarker>;
  M: TRunMarker;
begin
  Result := '';
  L := RunMarkers(Parse(ASrc));
  for M in L do
  begin
    case M.Kind of
      rmProgram: Result := Result + 'program ';
      rmTestClass: Result := Result + 'class ';
      rmTest: Result := Result + 'test ';
    end;
    Result := Result + M.Name + '@' + WordAt(ASrc, M.Offset) + ';';
  end;
end;

procedure TRunMarkerTests.TestProgram;
begin
  AssertEquals('program Demo@Demo;', Describe('program Demo;' + #10 + 'begin' + #10 + 'end.'));
end;

procedure TRunMarkerTests.TestUnitHasNone;
begin
  AssertEquals('', Describe('unit u;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.'));
end;

{ A class of TTestCase and its published procedures without parameters,
  as blaise.testing runs them; not its other sections or functions. }
procedure TRunMarkerTests.TestTestCase;
const
  Src =
    'unit app.tests;' + #10 +
    'interface' + #10 +
    'uses blaise.testing;' + #10 +
    'type' + #10 +
    '  TAppTests = class(TTestCase)' + #10 +
    '  private' + #10 +
    '    procedure Helper;' + #10 +
    '  published' + #10 +
    '    procedure TestOne;' + #10 +
    '    procedure TestTwo();' + #10 +
    '    procedure TakesOne(A: Int);' + #10 +
    '    function Value(): Int;' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'procedure TAppTests.Helper; begin end;' + #10 +
    'procedure TAppTests.TestOne; begin end;' + #10 +
    'end.';
begin
  AssertEquals('class TAppTests@TAppTests;test TAppTests.TestOne@TestOne;test TAppTests.TestTwo@TestTwo;',
    Describe(Src));
end;

procedure TRunMarkerTests.TestTestCaseThroughABaseInTheFile;
const
  Src =
    'unit app.tests;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TBaseTests = class(blaise.testing.TTestCase)' + #10 +
    '  end;' + #10 +
    '  TMoreTests = class(TBaseTests)' + #10 +
    '  published' + #10 +
    '    procedure TestThree;' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'end.';
begin
  AssertEquals('class TBaseTests@TBaseTests;class TMoreTests@TMoreTests;test TMoreTests.TestThree@TestThree;',
    Describe(Src));
end;

procedure TRunMarkerTests.TestNotATestCase;
const
  Src =
    'unit u;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class(TObject)' + #10 +
    '  published' + #10 +
    '    procedure Draw;' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'end.';
begin
  AssertEquals('', Describe(Src));
end;

{ A test program (the TestRunner pasbuild init writes) declares its test
  classes in the program itself: they have markers as well as the program. }
procedure TRunMarkerTests.TestTestCaseInAProgram;
const
  Src =
    'program TestRunner;' + #10 +
    'uses blaise.testing;' + #10 +
    'type' + #10 +
    '  TSampleTest = class(TTestCase)' + #10 +
    '  published' + #10 +
    '    procedure TestExample;' + #10 +
    '  end;' + #10 +
    'procedure TSampleTest.TestExample; begin end;' + #10 +
    'begin' + #10 +
    '  RegisterTest(TSampleTest);' + #10 +
    'end.';
begin
  AssertEquals('program TestRunner@TestRunner;class TSampleTest@TSampleTest;test TSampleTest.TestExample@TestExample;',
    Describe(Src));
end;

initialization
  RegisterTest(TRunMarkerTests);

end.
