{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.parser.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.lang.syntax, hx.lang.tree, hx.lang.parser, hx.lang.lexer, hx.lang.outline;

type
  TParserTests = class(TTestCase)
  private
    procedure Valid(const ASource: string);
  published
    procedure TestUnitSkeleton;
    procedure TestClassMembers;
    procedure TestRoutinesAndBodies;
    procedure TestRecordsInterfacesAndOtherTypes;
    procedure TestProgram;
    procedure TestConstAndVar;
    procedure TestRoundTripsBrokenInput;
    procedure TestRecoversAfterAnError;
    procedure TestRedTree;
    procedure TestKeywordsInDottedNames;
    procedure TestPublicBeforeAMember;
    procedure TestConditionalCompilation;
    procedure TestDeletingAnyTokenStillRoundTrips;
    procedure TestUnclosedBracketStaysInItsDeclaration;
    procedure TestInlineMethodBodies;
  end;

implementation

const
  Sample =
    'unit demo.shapes;' + #10 +
    '{ Shapes. }' + #10 +
    'interface' + #10 +
    #10 +
    'uses' + #10 +
    '  SysUtils, Generics.Collections;' + #10 +
    #10 +
    'type' + #10 +
    '  TShape = class' + #10 +
    '  private' + #10 +
    '    FName: string;' + #10 +
    '    [Weak] FOwner: TShape;' + #10 +
    '  public' + #10 +
    '    constructor Create(const AName: string);' + #10 +
    '    function Area(): Float64; virtual; abstract;' + #10 +
    '    static function Unit_(): TShape;' + #10 +
    '    class operator Equal(const A, B: TShape): Boolean;' + #10 +
    '    property Name: string read FName write FName;' + #10 +
    '  end;' + #10 +
    #10 +
    '  TList<T> = class(TObject)' + #10 +
    '  end;' + #10 +
    #10 +
    'implementation' + #10 +
    #10 +
    'constructor TShape.Create(const AName: string);' + #10 +
    'var' + #10 +
    '  I: Int;' + #10 +
    '  procedure Nested();' + #10 +
    '  begin' + #10 +
    '  end;' + #10 +
    'begin' + #10 +
    '  FName := AName;' + #10 +
    '  case I of' + #10 +
    '    1: try X(); finally Y(); end;' + #10 +
    '  end;' + #10 +
    '  F := procedure () begin Z(); end;' + #10 +
    'end;' + #10 +
    #10 +
    'class operator TShape.Equal(const A, B: TShape): Boolean;' + #10 +
    'begin' + #10 +
    '  Result := A.FName = B.FName;' + #10 +
    'end;' + #10 +
    #10 +
    'initialization' + #10 +
    '  Setup();' + #10 +
    'finalization' + #10 +
    '  TearDown();' + #10 +
    'end.' + #10;

procedure TParserTests.Valid(const ASource: string);
var
  G: TGreen;
begin
  G := Parse(ASource);
  AssertEquals('round trip', ASource, GreenText(G));
  AssertEquals('no errors in ' + DumpTree(G), 0, ErrorCount(G));
end;

function Has(const ADump, APart: string): Boolean;
begin
  Result := Pos(APart, ADump) >= 0;
end;

procedure TParserTests.TestUnitSkeleton;
var
  D: string;
begin
  Valid(Sample);
  D := DumpTree(Parse(Sample));
  AssertTrue(D, Has(D, '(SourceFile (UnitHeader unit demo . shapes ;) (InterfaceSection interface (UsesClause uses SysUtils , Generics . Collections ;)'));
  AssertTrue(D, Has(D, '(ImplementationSection implementation'));
  AssertTrue(D, Has(D, '(InitializationSection initialization (ExpressionStatement (CallExpr (NameRef Setup) (ArgList ( )))) ;)'));
  AssertTrue(D, Has(D, '(FinalizationSection finalization (ExpressionStatement (CallExpr (NameRef TearDown) (ArgList ( )))) ;) end .)'));
end;

procedure TParserTests.TestClassMembers;
var
  D: string;
begin
  D := DumpTree(Parse(Sample));
  AssertTrue(D, Has(D, '(TypeDecl TShape = (ClassType class (VisibilitySection private) (FieldDecl FName : (TypeRef string) ;)'));
  AssertTrue(D, Has(D, '(FieldDecl (Attribute [ Weak ]) FOwner : (TypeRef TShape) ;)'));
  AssertTrue(D, Has(D, '(MethodDecl (RoutineHeader constructor Create (ParamList ( const AName : string )) ;))'));
  AssertTrue(D, Has(D, '(MethodDecl (RoutineHeader function Area (ParamList ( )) : (TypeRef Float64) ;) virtual ; abstract ;)'));
  AssertTrue(D, Has(D, '(MethodDecl (RoutineHeader static function Unit_'));
  AssertTrue(D, Has(D, '(MethodDecl (RoutineHeader class operator Equal'));
  AssertTrue(D, Has(D, '(PropertyDecl property Name : string read FName write FName ;)'));
  AssertTrue(D, Has(D, '(TypeDecl TList < T > = (ClassType class ( TObject ) end) ;)'));
end;

procedure TParserTests.TestRoutinesAndBodies;
var
  D: string;
begin
  D := DumpTree(Parse(Sample));
  AssertTrue(D, Has(D, '(RoutineDecl (RoutineHeader constructor TShape . Create'));
  AssertTrue(D, Has(D, '(Block (VarSection var (VarDecl I : (TypeRef Int) ;)) (RoutineDecl (RoutineHeader procedure Nested (ParamList ( )) ;) (Block (CompoundStatement begin end)) ;) (CompoundStatement begin'));
  AssertTrue(D, Has(D, '(ExpressionStatement (CallExpr (NameRef Z) (ArgList ( )))) ; end)))) ; end)) ;)'));
  AssertTrue(D, Has(D, '(RoutineDecl (RoutineHeader class operator TShape . Equal'));
end;

procedure TParserTests.TestRecordsInterfacesAndOtherTypes;
const
  Src =
    'unit t;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TPoint = packed record' + #10 +
    '    X, Y: Int;' + #10 +
    '    class operator Add(const A, B: TPoint): TPoint;' + #10 +
    '  end;' + #10 +
    '  IShape = interface' + #10 +
    '    function Area(): Float64;' + #10 +
    '  end;' + #10 +
    '  TColour = (cRed, cGreen);' + #10 +
    '  TProc = reference to procedure(A: Int);' + #10 +
    '  TFwd = class;' + #10 +
    '  TMeta = class of TObject;' + #10 +
    '  TNode = class' + #10 +
    '  strict private' + #10 +
    '    type TInner = Int;' + #10 +
    '    const Max = 10;' + #10 +
    '    class var Count: Int;' + #10 +
    '    FData: record A: Int; end;' + #10 +
    '  end;' + #10 +
    'function Make(): TPoint; external ''c'' name ''make'';' + #10 +
    'implementation' + #10 +
    'end.';
var
  D: string;
begin
  Valid(Src);
  D := DumpTree(Parse(Src));
  AssertTrue(D, Has(D, '(TypeDecl TPoint = packed (RecordType record (FieldDecl X , Y : (TypeRef Int) ;) (MethodDecl'));
  AssertTrue(D, Has(D, '(TypeDecl IShape = (InterfaceType interface (MethodDecl'));
  AssertTrue(D, Has(D, '(TypeDecl TColour = (TypeRef ( cRed , cGreen )) ;)'));
  AssertTrue(D, Has(D, '(TypeDecl TFwd = class ;)'));
  AssertTrue(D, Has(D, '(TypeDecl TMeta = (TypeRef class of TObject) ;)'));
  AssertTrue(D, Has(D, '(VisibilitySection strict private) (TypeSection type (TypeDecl TInner = (TypeRef Int) ;))'));
  { As in Delphi, a class var section runs on to the next visibility
    section or method. }
  AssertTrue(D, Has(D, '(VarSection class var (VarDecl Count : (TypeRef Int) ;) (VarDecl FData : (TypeRef record A : Int ; end) ;))'));
  AssertTrue(D, Has(D, '(RoutineDecl (RoutineHeader function Make (ParamList ( )) : (TypeRef TPoint) ;) external ''c'' name ''make'' ;)'));
end;

procedure TParserTests.TestProgram;
const
  Src =
    'program Hello;' + #10 +
    'uses SysUtils;' + #10 +
    'procedure Greet(); forward;' + #10 +
    'procedure Greet();' + #10 +
    'begin WriteLn(''hi''); end;' + #10 +
    'begin' + #10 +
    '  Greet();' + #10 +
    'end.' + #10;
var
  D: string;
begin
  Valid(Src);
  D := DumpTree(Parse(Src));
  AssertTrue(D, Has(D, '(SourceFile (ProgramHeader program Hello ;) (UsesClause uses SysUtils ;)'));
  AssertTrue('forward: no body', Has(D, '(RoutineDecl (RoutineHeader procedure Greet (ParamList ( )) ;) forward ;)'));
  AssertTrue(D, Has(D, '(Block (CompoundStatement begin (ExpressionStatement (CallExpr (NameRef Greet) (ArgList ( )))) ; end)) .)'));
end;

procedure TParserTests.TestConstAndVar;
const
  Src =
    'unit c;' + #10 +
    'interface' + #10 +
    'const' + #10 +
    '  Max = 10;' + #10 +
    '  Names: array[0..1] of string = (''a'', ''b'');' + #10 +
    'var' + #10 +
    '  A, B: Int;' + #10 +
    '  F: procedure(X: Int) of object = nil;' + #10 +
    'threadvar' + #10 +
    '  T: Int;' + #10 +
    'implementation' + #10 +
    'end.';
var
  D: string;
begin
  Valid(Src);
  D := DumpTree(Parse(Src));
  AssertTrue(D, Has(D, '(ConstSection const (ConstDecl Max = 10 ;) (ConstDecl Names : array [ 0 .. 1 ] of string = ( ''a'' , ''b'' ) ;))'));
  AssertTrue(D, Has(D, '(VarSection var (VarDecl A , B : (TypeRef Int) ;) (VarDecl F : (TypeRef procedure ( X : Int ) of object = nil) ;))'));
  AssertTrue(D, Has(D, '(VarSection threadvar (VarDecl T'));
end;

procedure TParserTests.TestRoundTripsBrokenInput;
var
  I: Int;
  S: string;
begin
  { Every prefix of the sample: half-typed code always gives a tree that
    accounts for every byte. }
  for I := 0 to Length(Sample) do
  begin
    S := Copy(Sample, 0, I);
    AssertEquals('prefix ' + IntToStr(I), S, GreenText(Parse(S)));
  end;
  S := 'unit x; interface type T = class procedure P; implementation procedure Q; begin end; end.';
  AssertEquals(S, GreenText(Parse(S)));
  S := ')))) end end begin ; ; uses';
  AssertEquals(S, GreenText(Parse(S)));
end;

procedure TParserTests.TestRecoversAfterAnError;
const
  Src =
    'unit x;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  T = class' + #10 +
    '    procedure P;' + #10 +
    '  @@@ junk' + #10 +
    '    procedure Q;' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'procedure T.P; begin end;' + #10 +
    'end.';
var
  G: TGreen;
  D: string;
begin
  G := Parse(Src);
  AssertEquals(Src, GreenText(G));
  AssertTrue('the junk is an error', ErrorCount(G) >= 1);
  D := DumpTree(G);
  AssertTrue('the next member is found', Has(D, '(MethodDecl (RoutineHeader procedure Q ;))'));
  AssertTrue('so is the implementation', Has(D, '(RoutineDecl (RoutineHeader procedure T . P ;)'));
end;

procedure TParserTests.TestRedTree;
var
  Root, Decl, Tok: TSyntaxNode;
  S: string;
begin
  S := 'unit a;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'end.';
  Root := TSyntaxNode.Create(Parse(S), 0, nil);
  Decl := Root.Child(skUnitHeader);
  AssertTrue(Decl <> nil);
  AssertEquals('a node starts at its first token', 0, Decl.Start());
  AssertEquals('unit a;', Decl.Text());
  Tok := Root.TokenAt(5);
  AssertTrue(Tok.Kind() = skIdent);
  AssertEquals('a', Tok.Text());
  AssertTrue('parents', Tok.Parent() = Decl);
  AssertEquals(8, Root.Child(skInterfaceSection).Start());
end;

procedure TParserTests.TestKeywordsInDottedNames;
begin
  Valid('unit runtime.set;' + #10 + 'interface' + #10 + 'uses cp.test.threadvar;' + #10 + 'implementation' + #10 + 'end.');
end;

procedure TParserTests.TestPublicBeforeAMember;
const
  Src = 'unit p; interface type T = class' + #10 +
    '    function A(): Int;' + #10 +
    '  public' + #10 +
    '    static function B(): Int;' + #10 +
    '  end;' + #10 +
    'procedure C; public name ''c_entry'';' + #10 +
    'implementation end.';
var
  D: string;
begin
  Valid(Src);
  D := DumpTree(Parse(Src));
  AssertTrue(D, Has(D, '(VisibilitySection public) (MethodDecl (RoutineHeader static function B'));
  AssertTrue(D, Has(D, ';) public name ''c_entry'' ;)'));
end;

procedure TParserTests.TestConditionalCompilation;
const
  Src =
    'unit c;' + #10 +
    'interface' + #10 +
    'uses' + #10 +
    '  {$IFDEF BLAISE}' + #10 +
    '  a.b;' + #10 +
    '  {$ELSE}' + #10 +
    '  c.d;' + #10 +
    '  {$ENDIF}' + #10 +
    '{$IFNDEF BLAISE} this is not Pascal {$ENDIF}' + #10 +
    '{$DEFINE MINE}' + #10 +
    '{$IFDEF MINE} const K = 1; {$ELSE} const K = 2; {$ENDIF}' + #10 +
    '{$IFDEF NOT_DEFINED} {$IFDEF BLAISE} nested junk {$ENDIF} {$ENDIF}' + #10 +
    'implementation' + #10 +
    'end.';
var
  D: string;
begin
  Valid(Src);
  D := DumpTree(Parse(Src));
  AssertTrue('the active uses clause', Has(D, '(UsesClause uses a . b ;)'));
  AssertTrue('the inactive one is trivia', not Has(D, 'c . d'));
  AssertTrue(D, Has(D, '(ConstDecl K = 1 ;)'));
  AssertTrue(D, not Has(D, '(ConstDecl K = 2 ;)'));
end;

procedure TParserTests.TestDeletingAnyTokenStillRoundTrips;
var
  T: TList<TLexToken>;
  I: Int;
  S: string;
begin
  T := Lex(Sample);
  for I := 0 to T.Count - 1 do
    if not IsTrivia(T[I].Kind) then
    begin
      S := Copy(Sample, 0, T[I].Start) + Copy(Sample, T[I].Start + T[I].Len, Length(Sample) - T[I].Start - T[I].Len);
      AssertEquals('without token ' + IntToStr(I), S, GreenText(Parse(S)));
    end;
end;

{ A '[' typed into a declaration is an attribute only when it closes
  there; otherwise it must not swallow the rest of the file (the fuzz
  check found this as a parse 26 times slower than the clean one). }
procedure TParserTests.TestUnclosedBracketStaysInItsDeclaration;
var
  Src: string;
  L: TList<TOutlineItem>;
  I: Int;
  Names: string;
begin
  Src := 'unit u;' + #10 + 'interface' + #10 + 'type' + #10 +
    '  T = record' + #10 + '    [ A: Int;' + #10 + '    B: Int;' + #10 + '  end;' + #10 +
    '  U = class' + #10 + '  end;' + #10 +
    'var' + #10 + '  [ X: Int;' + #10 + '  Y: Int;' + #10 +
    'implementation' + #10 + 'end.';
  AssertEquals('round trip', Src, GreenText(Parse(Src)));
  L := Outline(Parse(Src));
  Names := '';
  for I := 0 to L.Count - 1 do
    Names := Names + L[I].Name + ' ';
  AssertTrue('B is still a field: ' + Names, Pos('B ', Names) >= 0);
  AssertTrue('U is still a type: ' + Names, Pos('U ', Names) >= 0);
  AssertTrue('Y is still a variable: ' + Names, Pos('Y ', Names) >= 0);
end;

{ A method in a class may have its body there; a var, const or type after
  its heading opens the body only when a begin follows, as the compiler
  reads it, and otherwise the class's next section. }
procedure TParserTests.TestInlineMethodBodies;
var
  Src, D: string;
  G: TGreen;
begin
  Src := 'program p;' + #10 + 'type' + #10 + '  TBox = class' + #10 +
    '    procedure Grow();' + #10 + '  const' + #10 + '    Limit = 3;' + #10 +
    '  var' + #10 + '    FSize: Int;' + #10 +
    '    function Twice(): Int;' + #10 + '    type' + #10 + '      TPair = record A: Int; end;' + #10 +
    '    var' + #10 + '      R: TPair;' + #10 + '    begin' + #10 + '      Result := 2' + #10 + '    end;' + #10 +
    '    procedure Show();' + #10 + '    begin' + #10 + '    end;' + #10 +
    '  end;' + #10 + 'begin' + #10 + 'end.';
  G := Parse(Src);
  AssertEquals('round trip', Src, GreenText(G));
  AssertEquals('no errors: ' + DumpTree(G), 0, ErrorCount(G));
  D := DumpTree(G);
  AssertTrue('Limit is the class''s: ' + D, Has(D, '(RoutineHeader procedure Grow (ParamList ( )) ;)) (ConstSection const'));
  AssertTrue('Twice has a body: ' + D, Has(D, '(Block (TypeSection type'));
  AssertTrue('Show too: ' + D, Has(D, ';) (Block (CompoundStatement begin end)) ;)'));
  { An external routine has no body. }
  Src := 'unit u;' + #10 + 'interface' + #10 + 'implementation' + #10 +
    'function getpid(): Int32; cdecl; external ''c'' name ''getpid'';' + #10 +
    'procedure P();' + #10 + 'begin' + #10 + 'end;' + #10 + 'end.';
  G := Parse(Src);
  AssertEquals('external: no errors: ' + DumpTree(G), 0, ErrorCount(G));
end;

initialization
  RegisterTest(TParserTests);
end.
