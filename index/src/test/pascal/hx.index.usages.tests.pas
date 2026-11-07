{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.index.usages.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.search, hx.lang.resolve, hx.index.code,
  hx.index.usages;

type
  TUsagesTests = class(TTestCase)
  published
    procedure TestUsagesOfAMethod;
    procedure TestSameNameElsewhereIsNotAUsage;
    procedure TestARoutinesImplementation;
    procedure TestCallers;
  end;

implementation

const
  Shapes =
    'unit shapes;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class' + #10 +
    '    function Area(): Float64;' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'function TShape.Area(): Float64;' + #10 +
    'begin' + #10 +
    '  Result := 0 { Area }' + #10 +
    'end;' + #10 +
    'end.';

  Main =
    'program main;' + #10 +
    'uses shapes;' + #10 +
    'var' + #10 +
    '  S: TShape;' + #10 +
    'begin' + #10 +
    '  WriteLn(S.Area());' + #10 +
    '  WriteLn(''Area'', S.Area())' + #10 +
    'end.';

  Other =
    'program other;' + #10 +
    'function Area(): Int;' + #10 +
    'begin' + #10 +
    '  Result := 1' + #10 +
    'end;' + #10 +
    'begin' + #10 +
    '  WriteLn(Area())' + #10 +
    'end.';

  U = 'unit u;' + #10 + 'interface' + #10 + 'function Helper(): Int;' + #10 + 'implementation' + #10 +
    'function Helper(): Int;' + #10 + 'begin' + #10 + '  Result := 1' + #10 + 'end;' + #10 +
    'function Twice(): Int;' + #10 + 'begin' + #10 + '  Result := Helper() * 2' + #10 + 'end;' + #10 + 'end.';

function Search(const ATargetPath: string; ATargetOffset: Int; const AName: string): TList<TSearchHit>;
var
  X: TCodeIndex;
  Texts: TDictionary<string, string>;
  T: TDeclTarget;
begin
  X := TCodeIndex.Create();
  Texts := TDictionary<string, string>.Create();
  Texts['/w/shapes.pas'] := Shapes;
  Texts['/w/main.pas'] := Main;
  Texts['/w/other.pas'] := Other;
  X.Update('/w/shapes.pas', Shapes);
  X.Update('/w/main.pas', Main);
  X.Update('/w/other.pas', Other);
  T.Found := True;
  T.Path := ATargetPath;
  T.Offset := ATargetOffset;
  Result := FindUsages(X, T, nil, AName,
    function (const APath: string; out AText: string): Boolean
    begin
      Result := Texts.TryGetValue(APath, AText);
    end);
end;

procedure TUsagesTests.TestUsagesOfAMethod;
var
  L: TList<TSearchHit>;
begin
  L := Search('/w/shapes.pas', Pos('Area(): Float64;' + #10 + '  end', Shapes), 'Area');
  AssertEquals('the implementation and two calls (not the string or the comment)', 3, L.Count);
  AssertEquals('by file', '/w/main.pas', L[0].Path);
  AssertEquals(5, L[0].Line);
  AssertEquals(12, L[0].Col);
  AssertEquals(4, L[0].Length);
  AssertEquals('  WriteLn(S.Area());', L[0].LineText);
  AssertEquals(6, L[1].Line);
  AssertEquals('/w/shapes.pas', L[2].Path);
  AssertEquals('the implementation''s header', 7, L[2].Line);
end;

procedure TUsagesTests.TestSameNameElsewhereIsNotAUsage;
var
  L: TList<TSearchHit>;
begin
  L := Search('/w/other.pas', Pos('Area(): Int', Other), 'Area');
  AssertEquals('only its own call', 1, L.Count);
  AssertEquals('/w/other.pas', L[0].Path);
  AssertEquals(6, L[0].Line);
end;

{ A routine declared in the interface: its implementation is a usage too,
  and so is a call that resolves to the implementation. }
procedure TUsagesTests.TestARoutinesImplementation;
var
  X: TCodeIndex;
  T, Impl: TDeclTarget;
  Also: TList<TDeclTarget>;
  L: TList<TSearchHit>;
begin
  X := TCodeIndex.Create();
  X.Update('/w/u.pas', U);
  T.Found := True;
  T.Path := '/w/u.pas';
  T.Offset := Pos('Helper(): Int;' + #10 + 'implementation', U);
  Impl := T;
  Impl.Offset := Pos('Helper(): Int;' + #10 + 'begin', U);
  Also := TList<TDeclTarget>.Create();
  Also.Add(Impl);
  L := FindUsages(X, T, Also, 'Helper',
    function (const APath: string; out AText: string): Boolean
    begin
      AText := U;
      Result := True;
    end);
  AssertEquals('the implementation and the call', 2, L.Count);
  AssertEquals(4, L[0].Line);
  AssertEquals(10, L[1].Line);
end;

{ Call Hierarchy: the routines calling a routine (a usage followed by its
  arguments' parenthesis), each with its calls; a program's main block
  is a caller too.  The declarations and a reference are not calls. }
procedure TUsagesTests.TestCallers;
const
  Lib = '''
    unit lib;
    interface
    function Helper(): Int;
    implementation
    function Helper(): Int;
    begin
      Result := 1;
    end;
    function Twice(): Int;
    var
      P: Pointer;
    begin
      P := @Helper;
      Result := Helper() * 2 + Helper ();
    end;
    procedure Log();
    begin
      WriteLn(Helper());
    end;
    end.
    ''';
  App = '''
    program app;
    uses lib;
    begin
      WriteLn(Helper());
    end.
    ''';
var
  X: TCodeIndex;
  T, Impl: TDeclTarget;
  Also: TList<TDeclTarget>;
  L: TList<TCaller>;
  Texts: TDictionary<string, string>;
begin
  X := TCodeIndex.Create();
  X.Update('/w/lib.pas', Lib);
  X.Update('/w/app.pas', App);
  Texts := TDictionary<string, string>.Create();
  Texts['/w/lib.pas'] := Lib;
  Texts['/w/app.pas'] := App;
  T.Found := True;
  T.Path := '/w/lib.pas';
  T.Offset := Pos('Helper(): Int;' + #10 + 'implementation', Lib);
  Impl := T;
  Impl.Offset := Pos('Helper(): Int;' + #10 + 'begin', Lib);
  Also := TList<TDeclTarget>.Create();
  Also.Add(Impl);
  L := CallersOf(X, T, Also, 'Helper',
    function (const APath: string; out AText: string): Boolean
    begin
      Result := Texts.TryGetValue(APath, AText);
    end);
  AssertEquals('the main block, Twice, Log', 3, L.Count);
  AssertEquals('app', L[0].Name);
  AssertEquals('a main block is not called', -1, L[0].Offset);
  AssertEquals(1, L[0].Calls.Count);
  AssertEquals('Twice', L[1].Name);
  AssertEquals('two calls, not the reference', 2, L[1].Calls.Count);
  AssertEquals(Pos('Twice(): Int;', Lib), L[1].Offset);
  AssertEquals(13, L[1].Calls[0].Line);
  AssertEquals('Log', L[2].Name);
  AssertEquals(1, L[2].Calls.Count);
end;

initialization
  RegisterTest(TUsagesTests);
end.
