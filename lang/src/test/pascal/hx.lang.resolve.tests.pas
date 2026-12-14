{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.resolve.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.parser, hx.lang.resolve;

type
  TResolveTests = class(TTestCase)
  private
    FUnits: TDictionary<string, string>;
    function Find(const AText, AAt: string; ADelta: Int = 0): TDeclTarget;
    function InItems(const AAt: string; ADelta: Int = 0): TDeclTarget;
    procedure AssertName(const AWhat, AAt: string);
  protected
    procedure SetUp; override;
  published
    procedure TestLocalsAndParameters;
    procedure TestNestedRoutineAndResult;
    procedure TestClassMembersFromAMethod;
    procedure TestInheritedMembers;
    procedure TestMemberChains;
    procedure TestUnitLevelAndUsedUnits;
    procedure TestLastUnitWins;
    procedure TestUnresolved;
    procedure TestProgramAndDottedUnit;
    procedure TestExpressionTypes;
    procedure TestGenerics;
    procedure TestInferredVariables;
    procedure TestOverloads;
    procedure TestOverloadsByArgumentType;
    procedure TestUnitInterfaceText;
    procedure TestForwardClassAndVisibility;
    procedure TestGenericInstances;
    procedure TestDeclIdentity;
    procedure TestFinderIdentityInAUsedUnit;
    procedure TestUsedUnitNames;
    procedure TestParsedUnitsFollowTheirText;
    procedure TestLambdasAndAnonymousMethods;
    procedure TestFinderReusesUnits;
    procedure TestUnitsAsTheUsingFileSeesThem;
    procedure TestHandlersLocalTypesAndOperators;
    procedure TestADeclaredNameIsItsOwnDeclaration;
    procedure TestSuperMethod;
  end;

implementation

const
  Main =
    'unit main;' + #10 +
    'interface' + #10 +
    'uses shapes, colours;' + #10 +
    'type' + #10 +
    '  TBase = class' + #10 +
    '    FId: Int;' + #10 +
    '  end;' + #10 +
    '  TWidget = class(TBase)' + #10 +
    '    FShape: TShape;' + #10 +
    '    FCount: Int;' + #10 +
    '    procedure Paint(ACanvas: Int);' + #10 +
    '    property Count: Int read FCount;' + #10 +
    '  end;' + #10 +
    'const' + #10 +
    '  Limit = 10;' + #10 +
    'implementation' + #10 +
    'procedure TWidget.Paint(ACanvas: Int);' + #10 +
    'var' + #10 +
    '  Total: Int;' + #10 +
    '  function Twice(N: Int): Int;' + #10 +
    '  begin' + #10 +
    '    Result := N * 2;' + #10 +
    '  end;' + #10 +
    'begin' + #10 +
    '  Total := Twice(ACanvas) + FCount + Limit + FId;' + #10 +
    '  FShape.Area();' + #10 +
    '  Self.FShape.Name := Red;' + #10 +
    '  shapes.MakeShape();' + #10 +
    '  Unknown := Mystery;' + #10 +
    'end;' + #10 +
    'end.';

  Shapes =
    'unit shapes;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TShape = class' + #10 +
    '    Name: string;' + #10 +
    '    function Area(): Float64;' + #10 +
    '  end;' + #10 +
    'const' + #10 +
    '  Red = 1;' + #10 +
    'function MakeShape(): TShape;' + #10 +
    'implementation' + #10 +
    'end.';

  Colours =
    'unit colours;' + #10 +
    'interface' + #10 +
    'const' + #10 +
    '  Red = 2;' + #10 +
    'implementation' + #10 +
    'end.';

procedure TResolveTests.SetUp;
begin
  FUnits := TDictionary<string, string>.Create();
  FUnits['shapes'] := Shapes;
  FUnits['colours'] := Colours;
end;

{ Resolve the identifier at the ADelta'th byte of the first AAt in AText. }
function TResolveTests.Find(const AText, AAt: string; ADelta: Int = 0): TDeclTarget;
var
  Units: TDictionary<string, string>;
begin
  Units := FUnits;
  Result := FindDeclaration('main.pas', AText, Pos(AAt, AText) + ADelta,
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Units.TryGetValue(LowerCase(AUnit), AText);
      APath := LowerCase(AUnit) + '.pas';
    end);
end;

procedure TResolveTests.TestLocalsAndParameters;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'Total := Twice');
  AssertTrue(T.Found);
  AssertEquals('main.pas', T.Path);
  AssertEquals('the local', Pos('Total: Int', Main), T.Offset);
  T := Find(Main, 'ACanvas) + FCount');
  AssertEquals('the parameter of the implementation', Pos('ACanvas: Int);' + #10 + 'var', Main), T.Offset);
end;

procedure TResolveTests.TestNestedRoutineAndResult;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'Twice(ACanvas)');
  AssertEquals('the nested function', Pos('Twice(N: Int)', Main), T.Offset);
  T := Find(Main, 'N * 2');
  AssertEquals('its parameter', Pos('N: Int): Int;', Main), T.Offset);
end;

procedure TResolveTests.TestClassMembersFromAMethod;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'FCount + Limit');
  AssertEquals('a field of the method''s class', Pos('FCount: Int;', Main), T.Offset);
  T := Find(Main, 'Limit + FId');
  AssertEquals('a unit constant', Pos('Limit = 10', Main), T.Offset);
end;

procedure TResolveTests.TestInheritedMembers;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'FId;' + #10 + '  FShape');
  AssertEquals('a field of the ancestor', Pos('FId: Int;', Main), T.Offset);
end;

procedure TResolveTests.TestMemberChains;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'Area();', 0);
  AssertTrue(T.Found);
  AssertEquals('through the field''s type, in another unit', 'shapes.pas', T.Path);
  AssertEquals(Pos('Area(): Float64', Shapes), T.Offset);
  T := Find(Main, 'Name := Red');
  AssertEquals('Self.FShape.Name', Pos('Name: string', Shapes), T.Offset);
  T := Find(Main, 'MakeShape();' + #10 + '  Unknown');
  AssertEquals('a unit-qualified routine', 'shapes.pas', T.Path);
  AssertEquals(Pos('MakeShape(): TShape', Shapes), T.Offset);
  T := Find(Main, 'TShape;' + #10 + '    FCount');
  AssertEquals('a type in a used unit', Pos('TShape = class', Shapes), T.Offset);
end;

procedure TResolveTests.TestUnitLevelAndUsedUnits;
var
  T: TDeclTarget;
begin
  T := Find(Main, 'shapes.MakeShape');
  AssertEquals('the unit name itself', 'shapes.pas', T.Path);
  AssertEquals(Pos('shapes;', Shapes), T.Offset);
end;

procedure TResolveTests.TestLastUnitWins;
var
  T: TDeclTarget;
begin
  { uses shapes, colours: both export Red; colours is later. }
  T := Find(Main, 'Red;' + #10 + '  shapes');
  AssertEquals('colours.pas', T.Path);
  AssertEquals(Pos('Red = 2', Colours), T.Offset);
end;

procedure TResolveTests.TestUnresolved;
begin
  AssertFalse('never guessed', Find(Main, 'Mystery').Found);
  AssertFalse(Find(Main, 'Unknown :=').Found);
  AssertFalse('not on a name', Find(Main, ':= Mystery').Found);
end;

procedure TResolveTests.TestProgramAndDottedUnit;
var
  Src: string;
  T: TDeclTarget;
begin
  FUnits['app.util'] := 'unit app.util;' + #10 + 'interface' + #10 + 'function Helper(): Int;' + #10 +
    'implementation' + #10 + 'function Helper(): Int; begin Result := 1; end;' + #10 + 'end.';
  Src := 'program App;' + #10 + 'uses app.util;' + #10 + 'var' + #10 + '  N: Int;' + #10 + 'begin' + #10 +
    '  N := Helper();' + #10 + 'end.';
  T := Find(Src, 'Helper()', 1);
  AssertTrue('found', T.Found);
  AssertEquals('app.util.pas', T.Path);
  T := Find(Src, 'N := ');
  AssertEquals('a program variable', Pos('N: Int', Src), T.Offset);
end;

const
  Coll =
    'unit coll;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TList<T> = class' + #10 +
    '  public' + #10 +
    '    function Get(I: Int): T;' + #10 +
    '    function First(): T;' + #10 +
    '    constructor Create();' + #10 +
    '    property Items[I: Int]: T read Get; default;' + #10 +
    '  end;' + #10 +
    '  TDict<K, V> = class' + #10 +
    '    function Value(const AKey: K): V;' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'end.';

  Items =
    'unit items;' + #10 +
    'interface' + #10 +
    'uses coll;' + #10 +
    'type' + #10 +
    '  TItem = class;' + #10 +
    '  TRec = record' + #10 +
    '    Size: Int;' + #10 +
    '  end;' + #10 +
    '  PRec = ^TRec;' + #10 +
    '  TItem = class' + #10 +
    '  private' + #10 +
    '    FHidden: Int;' + #10 +
    '  public' + #10 +
    '    Name: string;' + #10 +
    '    procedure Run(); overload;' + #10 +
    '    procedure Run(A: Int); overload;' + #10 +
    '    procedure Run(A, B: Int; C: Int = 0); overload;' + #10 +
    '  end;' + #10 +
    '  TItems = TList<TItem>;' + #10 +
    '  TItemArray = array of TItem;' + #10 +
    '  TItemList = class(TList<TItem>)' + #10 +
    '  end;' + #10 +
    'function MakeItem(): TItem;' + #10 +
    'function Pick(A: Int): TRec; overload;' + #10 +
    'function Pick(): TItem; overload;' + #10 +
    'implementation' + #10 +
    'procedure Go(L: TList<TItem>; A: TItemArray; P: PRec; D: TDict<string, TItem>;' + #10 +
    '  IL: TItemList; Al: TItems; O: TObject);' + #10 +
    'var' + #10 +
    '  Fixed: array[0..3] of TItem;' + #10 +
    'begin' + #10 +
    '  L[0].Name := ''index'';' + #10 +
    '  L.Items[1].Name := ''property'';' + #10 +
    '  L.Get(2).Name := ''call'';' + #10 +
    '  L.First().Name := ''call0'';' + #10 +
    '  A[0].Name := ''dynarray'';' + #10 +
    '  Fixed[1].Name := ''array'';' + #10 +
    '  P^.Size := 1;' + #10 +
    '  P.Size := 2;' + #10 +
    '  D.Value(''k'').Name := ''dict'';' + #10 +
    '  IL[3].Name := ''ancestor'';' + #10 +
    '  Al[4].Name := ''alias'';' + #10 +
    '  MakeItem().Name := ''function'';' + #10 +
    '  TItem(O).Name := ''cast'';' + #10 +
    '  (O as TItem).Name := ''as'';' + #10 +
    '  var X := MakeItem();' + #10 +
    '  X.Name := ''inferred'';' + #10 +
    '  var Y := TItem.Create();' + #10 +
    '  Y.Name := ''created'';' + #10 +
    '  for var Z in A do' + #10 +
    '    Z.Name := ''for-in'';' + #10 +
    '  for var W in L do' + #10 +
    '    W.Name := ''for-in list'';' + #10 +
    '  L[0].Run();' + #10 +
    '  L[0].Run(1);' + #10 +
    '  L[0].Run(1, 2);' + #10 +
    '  L[0].Run(1, 2, 3);' + #10 +
    '  Pick(1).Size := 3;' + #10 +
    '  Pick().Name := ''overloaded'';' + #10 +
    '  L[0].FHidden := 0;' + #10 +
    '  var G := TList<TItem>.Create();' + #10 +
    '  G[0].Name := ''generic create'';' + #10 +
    '  var H := TDict<string, TItem>.Create();' + #10 +
    '  H.Value(''k'').Name := ''inherited create'';' + #10 +
    'end;' + #10 +
    'end.';

{ The declaration of the name at AAt + ADelta in Items. }
function TResolveTests.InItems(const AAt: string; ADelta: Int = 0): TDeclTarget;
var
  Units: TDictionary<string, string>;
begin
  FUnits['coll'] := Coll;
  Units := FUnits;
  AssertTrue('in the source: ' + AAt, Pos(AAt, Items) >= 0);
  Result := FindDeclaration('items.pas', Items, Pos(AAt, Items) + ADelta,
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Units.TryGetValue(LowerCase(AUnit), AText);
      APath := LowerCase(AUnit) + '.pas';
    end);
end;

procedure TResolveTests.AssertName(const AWhat, AAt: string);
var
  T: TDeclTarget;
begin
  T := InItems(AAt);
  AssertTrue(AWhat + ': found', T.Found);
  AssertEquals(AWhat, Pos('Name: string', Items), T.Offset);
end;

procedure TResolveTests.TestExpressionTypes;
var
  T: TDeclTarget;
begin
  AssertName('an element of a dynamic array', 'Name := ''dynarray''');
  AssertName('an element of a fixed array', 'Name := ''array''');
  AssertName('a function''s result', 'Name := ''function''');
  AssertName('a typecast', 'Name := ''cast''');
  AssertName('as', 'Name := ''as''');
  T := InItems('Size := 1');
  AssertEquals('through a pointer', Pos('Size: Int', Items), T.Offset);
  T := InItems('Size := 2');
  AssertEquals('a pointer without ^', Pos('Size: Int', Items), T.Offset);
end;

procedure TResolveTests.TestGenerics;
begin
  AssertName('the default property of TList<TItem>', 'Name := ''index''');
  AssertName('an indexed property', 'Name := ''property''');
  AssertName('a method returning T', 'Name := ''call''');
  AssertName('a method with no arguments returning T', 'Name := ''call0''');
  AssertName('the second type argument', 'Name := ''dict''');
  AssertName('a generic ancestor', 'Name := ''ancestor''');
  AssertName('an alias of a generic type', 'Name := ''alias''');
end;

procedure TResolveTests.TestInferredVariables;
var
  T: TDeclTarget;
begin
  AssertName('var X := MakeItem()', 'Name := ''inferred''');
  AssertName('var Y := TItem.Create()', 'Name := ''created''');
  AssertName('for var Z in an array', 'Name := ''for-in''');
  AssertName('for var W in a list', 'Name := ''for-in list''');
  T := InItems('X.Name');
  AssertEquals('the variable itself', Pos('X := MakeItem', Items), T.Offset);
end;

procedure TResolveTests.TestOverloads;
var
  T: TDeclTarget;
begin
  T := InItems('Run();' + #10 + '  L[0].Run(1)');
  AssertEquals('no arguments', Pos('Run(); overload', Items), T.Offset);
  T := InItems('Run(1);');
  AssertEquals('one', Pos('Run(A: Int)', Items), T.Offset);
  T := InItems('Run(1, 2);');
  AssertEquals('two, with a default for the third', Pos('Run(A, B: Int', Items), T.Offset);
  T := InItems('Run(1, 2, 3);');
  AssertEquals('three', Pos('Run(A, B: Int', Items), T.Offset);
  T := InItems('Size := 3');
  AssertEquals('the overload''s result type', Pos('Size: Int', Items), T.Offset);
  AssertName('the other overload''s', 'Name := ''overloaded''');
  T := InItems('Pick(1)');
  AssertEquals('a unit routine', Pos('Pick(A: Int)', Items), T.Offset);
  T := InItems('Pick().');
  AssertEquals(Pos('Pick(): TItem', Items), T.Offset);
end;

const
  Typed = '''
    unit typed;
    interface
    type
      TShape = class
      end;
      TCircle = class(TShape)
      end;
      TColour = (cRed, cGreen);
      TLog = class
        procedure Add(A: Int); overload;
        procedure Add(const A: string); overload;
      end;
    procedure Show(A: Int); overload;
    procedure Show(const A: string); overload;
    procedure Show(A: Double); overload;
    procedure Show(A: Boolean); overload;
    procedure Show(A: TShape); overload;
    procedure Show(A: TColour); overload;
    procedure Put(const A: string); overload;
    procedure Put(A: Double); overload;
    function Name(): string;
    implementation
    procedure Go(S: string; N: Int; C: TCircle; X: Double; L: TLog);
    var
      Flag: Boolean;
    begin
      Show('text');
      Show(42);
      Show(4.5);
      Show(True);
      Show(C);
      Show(cGreen);
      Show(S);
      Show(N);
      Show(X);
      Show(Flag);
      Show(nil);
      Show(N + 1);
      Show(S + 'x');
      Show(Name());
      Show(N > 1);
      Put(N);
      L.Add('line');
      L.Add(7);
    end;
    end.
    ''';

{ The overload whose parameter types take the arguments. }
procedure TResolveTests.TestOverloadsByArgumentType;

  procedure Check(const AWhat, ACall, ADecl: string);
  var
    T: TDeclTarget;
    Units: TDictionary<string, string>;
  begin
    Units := FUnits;
    AssertTrue('in the source: ' + ACall, Pos(ACall, Typed) >= 0);
    T := FindDeclaration('typed.pas', Typed, Pos(ACall, Typed),
      function (const AFrom, AUnit: string; out APath, AText: string): Boolean
      begin
        Result := Units.TryGetValue(LowerCase(AUnit), AText);
        APath := LowerCase(AUnit) + '.pas';
      end);
    AssertTrue(AWhat + ' found', T.Found);
    AssertEquals(AWhat, Pos(ADecl, Typed), T.Offset);
  end;

begin
  Check('a string literal', 'Show(''text'')', 'Show(const A: string)');
  Check('an integer literal', 'Show(42)', 'Show(A: Int)');
  Check('a real literal', 'Show(4.5)', 'Show(A: Double)');
  Check('True', 'Show(True)', 'Show(A: Boolean)');
  Check('a descendant class', 'Show(C)', 'Show(A: TShape)');
  Check('an enum member', 'Show(cGreen)', 'Show(A: TColour)');
  Check('a string variable', 'Show(S)', 'Show(const A: string)');
  Check('an Int variable', 'Show(N);', 'Show(A: Int)');
  Check('a Double variable', 'Show(X)', 'Show(A: Double)');
  Check('a Boolean variable', 'Show(Flag)', 'Show(A: Boolean)');
  Check('nil', 'Show(nil)', 'Show(A: TShape)');
  Check('an Int sum', 'Show(N + 1)', 'Show(A: Int)');
  Check('a string sum', 'Show(S + ''x'')', 'Show(const A: string)');
  Check('a function''s result', 'Show(Name())', 'Show(const A: string)');
  Check('a comparison', 'Show(N > 1)', 'Show(A: Boolean)');
  Check('an Int widened to Double', 'Put(N)', 'Put(A: Double)');
  Check('a method, by a string', 'Add(''line'')', 'Add(const A: string)');
  Check('a method, by an Int', 'Add(7)', 'Add(A: Int)');
end;

{ A used unit is read up to its implementation section only. }
procedure TResolveTests.TestUnitInterfaceText;
var
  U, Cut: string;
begin
  U := 'unit u;' + #10 +
    '{ the implementation section follows }' + #10 +
    'interface' + #10 +
    '// implementation notes' + #10 +
    '(* implementation *)' + #10 +
    'const' + #10 +
    '  S = ''it''''s implementation'';' + #10 +
    '  T = ''''''' + #10 + '    implementation' + #10 + '    '''''';' + #10 +
    'procedure Implementation2();' + #10 +
    'implementation' + #10 +
    'procedure Implementation2();' + #10 +
    'begin' + #10 +
    'end;' + #10 +
    'end.';
  Cut := UnitInterfaceText(U);
  AssertEquals('up to the keyword, then an end',
    Copy(U, 0, Pos(#10'implementation'#10, U) + 1) + 'end.', Cut);
  AssertEquals('a program is whole', 'program p; begin end.', UnitInterfaceText('program p; begin end.'));
  AssertEquals('a unit without one is whole', 'unit v; interface', UnitInterfaceText('unit v; interface'));
end;

procedure TResolveTests.TestGenericInstances;
var
  T: TDeclTarget;
begin
  AssertName('var G := TList<TItem>.Create()', 'Name := ''generic create''');
  AssertName('a constructor from an ancestor not at hand', 'Name := ''inherited create''');
  T := InItems('Create();' + #10 + '  G[0]');
  AssertTrue('the generic type''s constructor', T.Found);
  AssertEquals('coll.pas', T.Path);
  AssertEquals(Pos('constructor Create', Coll) + Length('constructor '), T.Offset);
end;

procedure TResolveTests.TestForwardClassAndVisibility;
var
  T: TDeclTarget;
begin
  T := InItems('FHidden := 0');
  AssertEquals('a member after private, of the full declaration', Pos('FHidden: Int', Items), T.Offset);
  T := InItems('TItem(O)');
  AssertEquals('the type: its full declaration, not the forward one', Pos('TItem = class' + #10, Items),
    T.Offset);
end;

function Identity(const AText, AAt: string; ADelta: Int; const AUse: string): string;
var
  D: TDeclIdentity;
begin
  D := DeclIdentity(AText, Pos(AAt, AText) + ADelta, AUse);
  Result := D.Kind + '|' + D.UnitName + '|' + D.Qualified;
end;

{ A declaration the finder found in a used unit: it has read that unit
  (its interface), so Identity needs no text. }
procedure TResolveTests.TestFinderIdentityInAUsedUnit;
var
  Units: TDictionary<string, string>;
  Finder: TDeclFinder;
  Src: string;
  T: TDeclTarget;
  D: TDeclIdentity;
begin
  Units := FUnits;
  Units['ua'] := '''
    unit ua;
    interface
    type
      TTok = record
        Kind: Int;
      end;
    function Lex(const S: string): TTok;
    implementation
    function Lex(const S: string): TTok;
    begin
      Result.Kind := 1;
    end;
    end.
    ''';
  Src := '''
    unit ub;
    interface
    uses
      ua;
    implementation
    procedure Go();
    var
      T: TTok;
    begin
      T := Lex('x');
      if T.Kind = 0 then
        Exit;
    end;
    end.
    ''';
  Finder := TDeclFinder.Create(
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Units.TryGetValue(LowerCase(AUnit), AText);
      APath := LowerCase(AUnit) + '.pas';
    end);
  T := Finder.Find('ub.pas', Src, Pos('Lex(', Src));
  AssertTrue('found', T.Found);
  D := Finder.Identity(T.Path, '', T.Offset, 'Lex');
  AssertEquals('a routine', 'global|ua|Lex', D.Kind + '|' + D.UnitName + '|' + D.Qualified);
  T := Finder.Find('ub.pas', Src, Pos('Kind = 0', Src));
  AssertTrue('found', T.Found);
  D := Finder.Identity(T.Path, '', T.Offset, 'Kind');
  AssertEquals('a field', 'member|ua|TTok.Kind', D.Kind + '|' + D.UnitName + '|' + D.Qualified);
end;

{ What a declaration is, as the compiler's cross-reference names it. }
procedure TResolveTests.TestDeclIdentity;
begin
  AssertEquals('a field', 'member|main|TBase.FId', Identity(Main, 'FId: Int', 0, 'FId'));
  AssertEquals('a method', 'member|main|TWidget.Paint', Identity(Main, 'Paint(ACanvas: Int);' + #10 + '    property', 0, 'Paint'));
  AssertEquals('its implementation', 'member|main|TWidget.Paint', Identity(Main, 'Paint(ACanvas: Int);' + #10 + 'var', 0, 'Paint'));
  AssertEquals('a property', 'member|main|TWidget.Count', Identity(Main, 'Count: Int read', 0, 'Count'));
  AssertEquals('a unit const', 'global|main|Limit', Identity(Main, 'Limit = 10', 0, 'Limit'));
  AssertEquals('a type', 'global|main|TBase', Identity(Main, 'TBase = class', 0, 'TBase'));
  AssertEquals('a local', 'local||Total', Identity(Main, 'Total: Int', 0, 'Total'));
  AssertEquals('a parameter', 'local||ACanvas', Identity(Main, 'ACanvas: Int);' + #10 + 'var', 0, 'ACanvas'));
  AssertEquals('a nested routine is local', 'local||Twice', Identity(Main, 'Twice(N: Int)', 0, 'Twice'));
  AssertEquals('Result: the function''s own', 'local||Result', Identity(Main, 'Twice(N: Int)', 0, 'Result'));
  AssertEquals('a class''s const', 'member|k|TK.Delay',
    Identity('unit k;' + #10 + 'interface' + #10 + 'type' + #10 + '  TK = class' + #10 +
      '    const Delay = 400;' + #10 + '  end;' + #10 + 'implementation' + #10 + 'end.', 'Delay', 0, 'Delay'));
  AssertEquals('a handler''s name in the main block is local', 'local||E',
    Identity('program h;' + #10 + 'begin' + #10 + '  try' + #10 + '  except' + #10 +
      '    on E: TObject do' + #10 + '      WriteLn(E.ClassName());' + #10 + '  end;' + #10 + 'end.',
      'E: TObject', 0, 'E'));
  AssertEquals('an enum member', 'enum|e|TColour.cRed',
    Identity('unit e;' + #10 + 'interface' + #10 + 'type' + #10 + '  TColour = (cRed, cBlue);' + #10 +
      'implementation' + #10 + 'end.', 'cRed', 0, 'cRed'));
end;

{ on E: T do binds E; a routine's own types; an operator's result. }
procedure TResolveTests.TestHandlersLocalTypesAndOperators;
const
  Src = 'program p;' + #10 +
    'type' + #10 +
    '  TPt = record' + #10 +
    '    X: Int;' + #10 +
    '    class operator Subtract(const A, B: TPt): TPt;' + #10 +
    '    function Len(): Int;' + #10 +
    '  end;' + #10 +
    '  EOops = class' + #10 +
    '    Note: string;' + #10 +
    '  end;' + #10 +
    'procedure Run(A, B: TPt);' + #10 +
    'type' + #10 +
    '  TPair = record' + #10 +
    '    Open: Int;' + #10 +
    '  end;' + #10 +
    'var' + #10 +
    '  Pairs: array of TPair;' + #10 +
    'begin' + #10 +
    '  Pairs[0].Open := 1;' + #10 +
    '  WriteLn((B - A).Len());' + #10 +
    '  try' + #10 +
    '  except' + #10 +
    '    on E: EOops do' + #10 +
    '      WriteLn(E.Note);' + #10 +
    '  end;' + #10 +
    'end;' + #10 +
    'begin' + #10 +
    'end.';
var
  T: TDeclTarget;
begin
  T := Find(Src, 'Open := 1');
  AssertEquals('a member of the routine''s own record', Pos('Open: Int', Src), T.Offset);
  T := Find(Src, 'Len());');
  AssertEquals('a method of the operator''s result', Pos('Len(): Int', Src), T.Offset);
  T := Find(Src, 'E.Note');
  AssertEquals('the handler''s name', Pos('E: EOops', Src), T.Offset);
  T := Find(Src, 'Note);');
  AssertEquals('a member through it', Pos('Note: string', Src), T.Offset);
end;

{ The name a field, variable, constant or type declares is that
  declaration, whatever else shares its spelling. }
procedure TResolveTests.TestADeclaredNameIsItsOwnDeclaration;
const
  Src = 'unit u;' + #10 + 'interface' + #10 + 'function Helper(): Int;' + #10 +
    'type' + #10 + '  TX = class' + #10 + '    Helper: Int;' + #10 + '  end;' + #10 +
    'var' + #10 + '  Count, Helper2: Int;' + #10 + 'implementation' + #10 +
    'function Helper(): Int; begin Result := 1; end;' + #10 + 'end.';
var
  T: TDeclTarget;
begin
  T := Find(Src, 'Helper: Int');
  AssertTrue(T.Found);
  AssertEquals('the field itself', Pos('Helper: Int', Src), T.Offset);
  T := Find(Src, 'Helper2');
  AssertEquals('a variable', Pos('Helper2', Src), T.Offset);
  T := Find(Src, 'TX = class');
  AssertEquals('a type', Pos('TX = class', Src), T.Offset);
end;

{ Go to Super Method: the declaration a method overrides, from its
  implementation or its declaration; none for a method of a root class. }
procedure TResolveTests.TestSuperMethod;
const
  Src = 'unit u;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  TBase = class' + #10 + '    procedure Draw(); virtual;' + #10 + '  end;' + #10 +
    '  TMid = class(TBase)' + #10 + '  end;' + #10 +
    '  TLeaf = class(TMid)' + #10 + '    procedure Draw(); override;' + #10 + '  end;' + #10 +
    'implementation' + #10 +
    'procedure TBase.Draw();' + #10 + 'begin' + #10 + 'end;' + #10 +
    'procedure TLeaf.Draw();' + #10 + 'begin' + #10 + '  inherited;' + #10 + 'end;' + #10 + 'end.';
var
  T: TDeclTarget;
  Units: TDictionary<string, string>;
begin
  Units := FUnits;
  T := SuperMethod('u.pas', Src, Pos('inherited', Src),
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Units.TryGetValue(LowerCase(AUnit), AText);
      APath := LowerCase(AUnit) + '.pas';
    end);
  AssertTrue('from the implementation', T.Found);
  AssertEquals('the ancestor''s declaration', Pos('Draw(); virtual', Src), T.Offset);
  T := SuperMethod('u.pas', Src, Pos('Draw(); override', Src), nil);
  AssertEquals('from the declaration', Pos('Draw(); virtual', Src), T.Offset);
  T := SuperMethod('u.pas', Src, Pos('Draw(); virtual', Src), nil);
  AssertFalse('a root class''s method overrides nothing', T.Found);
end;

procedure TResolveTests.TestFinderReusesUnits;
var
  Units: TDictionary<string, string>;
  Asked: Int;
  F: TDeclFinder;
  T: TDeclTarget;
begin
  Units := FUnits;
  Asked := 0;
  F := TDeclFinder.Create(
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Asked := Asked + 1;
      Result := Units.TryGetValue(LowerCase(AUnit), AText);
      APath := LowerCase(AUnit) + '.pas';
    end);
  T := F.Find('main.pas', Main, Pos('Area();', Main));
  AssertEquals('shapes.pas', T.Path);
  T := F.Find('main.pas', Main, Pos('MakeShape();' + #10, Main) + 1);
  AssertEquals('shapes.pas', T.Path);
  AssertEquals('each unit read once', 2, Asked);
end;

{ Two modules, each with its own unit win: a file uses its own module's.
  The look-up is told which file uses the unit; one finder serves both. }
procedure TResolveTests.TestUnitsAsTheUsingFileSeesThem;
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
    end.
    ''';
var
  F: TDeclFinder;
  T: TDeclTarget;
begin
  F := TDeclFinder.Create(
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := SameText(AUnit, 'win');
      APath := ExtractFileDir(AFrom) + '/win.pas';
      AText := Win;
    end);
  T := F.Find('/p/step1/app.pas', App, Pos('TWin;', App));
  AssertEquals('step1''s own', '/p/step1/win.pas', T.Path);
  T := F.Find('/p/step2/app.pas', App, Pos('TWin;', App));
  AssertEquals('step2''s own', '/p/step2/win.pas', T.Path);
end;

procedure TResolveTests.TestLambdasAndAnonymousMethods;
const
  Src =
    'program p;' + #10 +
    'begin' + #10 +
    '  Dirs.Sort((A, B) -> CompareText(A, B));' + #10 +
    '  F := function (X: Int): Boolean' + #10 +
    '    begin' + #10 +
    '      Result := X > 0;' + #10 +
    '    end;' + #10 +
    '  G := Y -> Y + 1;' + #10 +
    'end.';
var
  T: TDeclTarget;
begin
  T := Find(Src, 'A, B))', 0);
  AssertTrue('a lambda''s parameter', T.Found);
  AssertEquals(Pos('A, B) ->', Src), T.Offset);
  T := Find(Src, 'B));', 0);
  AssertEquals(Pos('B) ->', Src), T.Offset);
  T := Find(Src, 'Y + 1', 0);
  AssertEquals('one without brackets', Pos('Y ->', Src), T.Offset);
  T := Find(Src, 'Result :=', 0);
  AssertTrue('an anonymous function''s Result', T.Found);
  AssertEquals('local||A', Identity(Src, 'A, B) ->', 0, 'A'));
end;

{ The units a file uses at an offset: the implementation's only after it
  begins, dotted names whole. }
procedure TResolveTests.TestUsedUnitNames;
var
  Src: string;
  L: TList<string>;
begin
  Src := 'unit a;' + #10 + 'interface' + #10 + 'uses bui.toolkit.widget, SysUtils;' + #10 +
    'implementation' + #10 + 'uses numerics.money;' + #10 + 'end.';
  L := UsedUnitNames(Parse(Src), 10);
  AssertEquals(2, L.Count);
  AssertEquals('bui.toolkit.widget', L[0]);
  AssertEquals('SysUtils', L[1]);
  L := UsedUnitNames(Parse(Src), Length(Src) - 2);
  AssertEquals(3, L.Count);
  AssertEquals('numerics.money', L[2]);
end;

{ Parsed units are kept between look-ups, but only while their text is
  the same: an edited unit is parsed again. }
procedure TResolveTests.TestParsedUnitsFollowTheirText;
const
  Main = '''
    program main;
    uses lib;
    begin
      Helper();
    end.
    ''';
var
  Lib: string;
  T: TDeclTarget;
  Units: TUnitSourceFunc;
begin
  Lib := 'unit lib;' + #10 + 'interface' + #10 + 'procedure Helper();' + #10 + 'implementation' + #10 +
    'procedure Helper(); begin end;' + #10 + 'end.';
  Units := function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      APath := '/w/lib.pas';
      AText := Lib;
      Result := SameText(AUnit, 'lib');
    end;
  T := FindDeclaration('/w/main.pas', Main, Pos('Helper', Main), Units);
  AssertTrue(T.Found);
  AssertEquals(Pos('Helper', Lib), T.Offset);
  Lib := 'unit lib;' + #10 + 'interface' + #10 + '{ moved }' + #10 + 'procedure Helper();' + #10 +
    'implementation' + #10 + 'procedure Helper(); begin end;' + #10 + 'end.';
  T := FindDeclaration('/w/main.pas', Main, Pos('Helper', Main), Units);
  AssertTrue(T.Found);
  AssertEquals('the edited text', Pos('Helper', Lib), T.Offset);
end;

initialization
  RegisterTest(TResolveTests);
end.
