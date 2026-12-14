{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The resolver (docs/plan.adoc, "Language engine"): the declaration an
  identifier refers to, for Go to Declaration.

  A plain name is looked up through the enclosing routines (parameters,
  locals, nested routines; Result), inline var and for var statements,
  the class of a method's implementation and its ancestors, the unit's
  own declarations, and then the used units' interfaces, last unit first
  (the uses clause's last-wins rule).

  A member A.B is looked up in the type of the expression A.  Expressions
  have types: a name's declared (or, for var X := E, inferred) type; a
  call's result (a constructor's is its class, a call of a type is a
  typecast); an index's element (an array's, or the type's default
  property's); P^'s target; X as T is T.  Types are followed through
  aliases (TItems = TList<TItem>), and a generic type's arguments are
  bound to its parameters, so TList<TItem>[0] is a TItem.  A call picks
  the overload whose parameter types take its arguments (exact types
  before conversions: an Int before a Double, a class before its
  ancestor), then one whose parameters fit the number of arguments.

  A name that cannot be resolved this way is reported as not found, never
  guessed. }

unit hx.lang.resolve;

interface

uses
  Generics.Collections, hx.lang.tree;

type
  TDeclTarget = record
    Found: Boolean;
    Path: string;
    { The offset of the declared name. }
    Offset: Int;
  end;

  { The source of a unit AFromPath uses, by name: as the compiler finds it
    for that file (its own module's units before another module's). }
  TUnitSourceFunc = reference to function(const AFromPath, AUnitName: string; out APath, AText: string): Boolean;

function FindDeclaration(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
{ For the name of a method declared in a class or an interface, the
  declarations a rename must keep it in step with: the method it
  overrides (when it is an override) and the interface methods of the
  same name it implements (the class's own interfaces).  AIsMethod is
  False when the offset is not a method's name in its declaration. }
function MethodRelations(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  out AIsMethod: Boolean): TList<TDeclTarget>;
{ Go to Super Method: for an offset in a method (its declaration in a class,
  or its implementation), the declaration of the method it overrides in an
  ancestor; not Found when there is none. }
function SuperMethod(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
{ The units the file uses as seen from AtOffset: the program's or
  interface's uses, and the implementation's from where it begins. }
function UsedUnitNames(ARoot: TGreen; AtOffset: Int): TList<string>;

{ A unit's source up to its implementation section, closed with end.;
  any other source whole.  A used unit is consulted for its interface
  only, and the rest of a large unit is most of its parse. }
function UnitInterfaceText(const AText: string): string;

type
  { What a visible name is, for completion. }
  TNameKind = (nkLocal, nkParameter, nkField, nkMethod, nkProperty, nkType, nkConstant, nkVariable,
    nkRoutine, nkEnumMember, nkUnit, nkKeyword);

  TNameItem = record
    Name: string;
    { Its type (': Int'), or a routine's parameters and result ('(A: Int):
      string'), or what a type is ('class'). }
    Detail: string;
    Kind: TNameKind;
    { A routine that takes arguments. }
    Params: Boolean;
  end;

  TNameItems = TList<TNameItem>;

{ The names the identifier at AOffset of AText could be, nearest first
  (as the resolver looks them up: parameters and locals, a method's class,
  the unit's declarations, the used units' interfaces, the used units'
  names); after a dot (AMembers) the members of what is before it: a
  type's (its ancestors' too) or a unit's interface.  nil when AOffset is
  not in an identifier (a comment, a string). }
function VisibleNames(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  out AMembers: Boolean): TNameItems;
{ The same with AText's tree, ARoot, made already. }
function VisibleNamesIn(const APath, AText: string; ARoot: TGreen; AOffset: Int; AUnits: TUnitSourceFunc;
  out AMembers: Boolean): TNameItems;
{ Smart completion: of the names VisibleNamesIn gives (not types, units or
  keywords), those whose value fits the type expected at AOffset (an
  assignment's target's, a parameter's, a condition's, the routine's
  result for Exit, a comparison's other side), each name once: the same
  type first, then what converts (a descendant class, an integer for a
  float); then True and False for a Boolean, nil for a class or pointer.
  AExpected names the type.  nil, with AExpected '', when nothing is
  expected there. }
function FittingNamesIn(const APath, AText: string; ARoot: TGreen; AOffset: Int; AUnits: TUnitSourceFunc;
  out AMembers: Boolean; out AExpected: string): TNameItems;

type
  { An inlay hint: a parameter's name, shown before its argument. }
  TParameterHint = record
    { Where the argument starts. }
    Offset: Int;
    Name: string;
  end;

{ Parameter name hints for the calls in AText that overlap AFrom..ATo
  (offsets) and whose routine the resolver finds: the parameter's name
  before each argument that is a literal (a number, possibly signed, a
  string, True, False or nil).  For a routine of one parameter only when
  the literal is True, False or nil; never for a typecast.  In order. }
function ParameterHints(const APath, AText: string; AFrom, ATo: Int; AUnits: TUnitSourceFunc): TList<TParameterHint>;
{ The same with AText's tree, ARoot, made already. }
function ParameterHintsIn(const APath, AText: string; ARoot: TGreen; AFrom, ATo: Int;
  AUnits: TUnitSourceFunc): TList<TParameterHint>;

type
  { A routine's signature for Parameter Info: each parameter as written
    (const AValue: Int, AMin: Int = 0), and its result type ('' for a
    procedure). }
  TSignature = record
    Name: string;
    Params: TList<string>;
    ResultType: string;
  end;

  TParameterInfo = record
    { False outside a call's argument list, or when the routine called is
      not found. }
    Ok: Boolean;
    { The routine and its overloads (declared beside it). }
    Signatures: TList<TSignature>;
    { The overload that fits the arguments written, and the argument the
      offset is in. }
    Active, Argument: Int;
    { The argument list's parentheses (Close is -1 when it has none). }
    Open, Close: Int;
  end;

  { Quick Documentation: the declaration of the name at an offset, as
    written, where it is, and the comment before it. }
  TDocumentation = record
    Ok: Boolean;
    Declaration: string;
    { The unit (TBox in shapes for a member, Work in shapes for a local). }
    Location: string;
    { The comment's lines, its markers and indentation removed. }
    Comment: string;
    Path: string;
    Offset: Int;
  end;

{ Parameter Info (Ctrl+P) for the innermost call whose argument list holds
  AOffset. }
function ParameterInfoAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TParameterInfo;
{ Quick Documentation for the name at AOffset. }
function DocumentationAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDocumentation;

type
  { Quick Definition: the source of the declaration of the name at an
    offset; a routine declared apart from its body, the body. }
  TDefinition = record
    Ok: Boolean;
    Path: string;
    { Its lines as written, the indentation they share removed. }
    Text: string;
    { The line of its first line in Path (0-based). }
    FirstLine: Int;
  end;

{ Quick Definition for the name at AOffset. }
function DefinitionAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDefinition;

type
  { A method as declared: one to override or implement (Generate). }
  TMethodSig = record
    { procedure, function, constructor, destructor; class procedure ... }
    Kind: string;
    Name: string;
    { Each parameter as written: 'const AValue: Int', 'AY: Int = 0'. }
    Params: TList<string>;
    { '' for a procedure. }
    ResultType: string;
    Abstract: Boolean;
    { The class or interface declaring it. }
    Owner: string;
    { The section it is in: private, protected, public or published. }
    Visibility: string;
  end;

{ The class declaration (a type declaration) around AOffset: the offset is
  in it, or in the body of one of its methods; nil when there is none. }
function ClassDeclAt(ARoot: TSyntaxNode; AOffset: Int): TSyntaxNode;
{ A method declaration (or a routine's, AOwner '') as a TMethodSig. }
function MethodSigOf(AMethod: TSyntaxNode; const AOwner, AVisibility: string): TMethodSig;
{ The methods the class at AOffset may override: those its ancestors
  declare virtual, dynamic or abstract (or override) and it does not, the
  nearest ancestor's first, each in declaration order.  A private one is
  left out unless declared in APath. }
function OverridableMethods(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TList<TMethodSig>;
{ The methods of the interfaces the class at AOffset names (and theirs)
  that neither it nor an ancestor declares. }
function UnimplementedMethods(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TList<TMethodSig>;
{ The routine name in a header, and the qualifier before it (TFoo in
  TFoo.Bar), or nil. }
function HeaderName(AHeader: TSyntaxNode; out AQualifier: string): TSyntaxNode;
{ How many arguments a header takes: at least AMin, at most AMax. }
procedure Arity(AHeader: TSyntaxNode; out AMin, AMax: Int);
{ Tokens as source text, spaced as written in declarations. }
function JoinTokens(AToks: TList<TSyntaxNode>): string;

type
  { What a declaration is, as Blaise's --emit-xref names it: Kind is
    local, global, member or enum; UnitName the declaring unit or program
    ('' for a local); Qualified the name with its type (TBox.FSize). }
  TDeclIdentity = record
    Kind, UnitName, Qualified: string;
  end;

{ The identity of the declaration whose name is at AOffset of AText, for a
  use written AUse (Result and Self name a routine's own). }
function DeclIdentity(const AText: string; AOffset: Int; const AUse: string): TDeclIdentity;

type
  { Many look-ups over the same sources: units are read and parsed once. }
  TDeclFinder = class
  private
    FResolver: TObject;
  public
    constructor Create(AUnits: TUnitSourceFunc);
    function Find(const APath, AText: string; AOffset: Int): TDeclTarget;
    { DeclIdentity of a declaration in a file the finder has read (or
      AText when it has not). }
    function Identity(const APath, AText: string; AOffset: Int; const AUse: string): TDeclIdentity;
  end;

implementation

uses
  SysUtils, Classes, Generics.Collections, hx.lang.syntax, hx.lang.tree, hx.lang.parser, hx.lang.queries;

type
  TParsedFile = class
  public
    Path, Text: string;
    Root: TSyntaxNode;
  end;

  TTy = class;
  TBindings = TDictionary<string, TTy>;

  { A declaration found: where its name is, and what gives its type. }
  TFound = record
    Ok: Boolean;
    F: TParsedFile;
    Offset: Int;
    { A type declaration (members are looked up in Node) ... }
    IsType: Boolean;
    Node: TSyntaxNode;
    IsUnit: Boolean;
    { ... or a value whose type is written TypeToks (in F, with Bind for
      a generic type's parameters), ... }
    TypeToks: TList<TSyntaxNode>;
    Bind: TBindings;
    { ... inferred from an expression (var X := E), the element of one
      (for var X in E), or known already (a constructor's class). }
    Infer: TSyntaxNode;
    ElemOf: TSyntaxNode;
    Ty: TTy;
    { A property with parameters: Items[I]. }
    Indexed: Boolean;
    { ... or of a kind known already: an untyped constant's literal's. }
    ValueCat: string;
  end;

  TTyKind = (tyNamed, tyArray, tyPointer);

  { A type: a named one (with its generic arguments), an array or a
    pointer. }
  TTy = class
  public
    Kind: TTyKind;
    Decl: TFound;
    Args: TList<TTy>;
    Elem: TTy;
  end;

  TResolver = class
  private
    FUnits: TUnitSourceFunc;
    FFiles: TDictionary<string, TParsedFile>;
    { By unit name; nil for one that is not found. }
    FUnitFiles: TDictionary<string, TParsedFile>;
    FDepth: Int;
    { The call whose arguments choose among overloads (nil outside one),
      the file it is in, and its arguments' types once worked out. }
    FCall: TSyntaxNode;
    FCallF: TParsedFile;
    FArgCats: TList<string>;
    FArgTys: TList<TTy>;
    function FileOfUnit(const AFrom, AName: string): TParsedFile;
    function UsedUnits(F: TParsedFile; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
    function InSection(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
      out R: TFound): Boolean;
    function InSectionPass(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
      ALevel: Int; out R: TFound): Boolean;
    function InUnit(F: TParsedFile; const AName: string; AInterfaceOnly: Boolean; AArgs: Int;
      out R: TFound): Boolean;
    function InUsedUnits(F: TParsedFile; AOffset: Int; const AName: string; AArgs: Int; out R: TFound): Boolean;
    function TypeNamed(F: TParsedFile; AOffset: Int; const ATypeName: string; out R: TFound): Boolean;
    { Types. }
    function ParseTy(AToks: TList<TSyntaxNode>; var I: Int; F: TParsedFile; AOffset: Int;
      ABind: TBindings): TTy;
    function TyOfToks(AToks: TList<TSyntaxNode>; F: TParsedFile; AOffset: Int; ABind: TBindings): TTy;
    function Named(const ADecl: TFound; AArgs: TList<TTy>): TTy;
    function Bindings(ATy: TTy): TBindings;
    function ParentTy(ATy: TTy): TTy;
    function Member(ATy: TTy; const AName: string; AArgs: Int; out R: TFound): Boolean;
    function MemberPass(ATy: TTy; const AName: string; AArgs: Int; ALevel: Int; out R: TFound): Boolean;
    { Overloads by argument types. }
    function TyCategory(ATy: TTy): string;
    function TokCategory(AToks: TList<TSyntaxNode>; F: TParsedFile; AOffset: Int; ABind: TBindings;
      out ATy: TTy): string;
    function FoundCategory(const R: TFound; out ATy: TTy): string;
    function ExprCategory(F: TParsedFile; AExpr: TSyntaxNode; out ATy: TTy): string;
    function Descends(ATy, AAncestor: TTy): Boolean;
    function ArgsScore(AHeader: TSyntaxNode; F: TParsedFile; ABind: TBindings): Int;
    function TypedLevel(AArgs: Int): Boolean;
    function OfCall(F: TParsedFile; ACall, ACallee: TSyntaxNode; out R: TFound): Boolean;
    function OfInherited(F: TParsedFile; AExpr: TSyntaxNode; out R: TFound): Boolean;
    function DefaultProperty(ATy: TTy; out R: TFound): Boolean;
    function ElementTy(ATy: TTy): TTy;
    function IteratedTy(ATy: TTy): TTy;
    function ValueTy(const R: TFound): TTy;
    function TypeOfExpr(F: TParsedFile; AExpr: TSyntaxNode): TTy;
    { Names. }
    function Plain(F: TParsedFile; AAt: TSyntaxNode; const AName: string; AArgs: Int; out R: TFound): Boolean;
    function OfExpr(F: TParsedFile; AExpr: TSyntaxNode; AArgs: Int; out R: TFound): Boolean;
    { Completion. }
    FItems: TNameItems;
    FSeen: TDictionary<string, Boolean>;
    procedure AddName(const AName, ADetail: string; AKind: TNameKind; AParams: Boolean);
    procedure CollectSection(ASection: TSyntaxNode; ALocal: Boolean);
    procedure CollectUnit(F: TParsedFile; AInterfaceOnly: Boolean);
    procedure CollectInterface(F: TParsedFile);
    procedure CollectMembers(ATy: TTy);
    procedure CollectPlain(F: TParsedFile; AAt: TSyntaxNode);
    { Smart completion: the kind of value expected where AExpr is. }
    function ExpectedOf(F: TParsedFile; AExpr: TSyntaxNode; out ATy: TTy): string;
  public
    constructor Create(AUnits: TUnitSourceFunc);
    function Load(const APath, AText: string): TParsedFile;
    function LoadTree(const APath, AText: string; ARoot: TGreen): TParsedFile;
  end;

{ --- tree helpers ------------------------------------------------------- }

function NotFound(): TFound;
begin
  Result.Ok := False;
  Result.F := nil;
  Result.Offset := -1;
  Result.IsType := False;
  Result.Node := nil;
  Result.IsUnit := False;
  Result.TypeToks := nil;
  Result.Bind := nil;
  Result.Infer := nil;
  Result.ValueCat := '';
  Result.ElemOf := nil;
  Result.Ty := nil;
  Result.Indexed := False;
end;

function FoundAt(F: TParsedFile; AName: TSyntaxNode): TFound;
begin
  Result := NotFound();
  Result.Ok := True;
  Result.F := F;
  Result.Offset := AName.Start();
end;

{ The first identifier token directly in N, or nil. }
function FirstIdent(N: TSyntaxNode): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    if C.IsToken() and (C.Kind() = skIdent) then
      Exit(C);
  Result := nil;
end;

{ The tokens of N, trivia left out, nested nodes flattened. }
procedure AddTokens(N: TSyntaxNode; AList: TList<TSyntaxNode>);
var
  C: TSyntaxNode;
begin
  if N = nil then
    Exit;
  if N.IsToken() then
  begin
    if not IsTrivia(N.Kind()) then
      AList.Add(N);
    Exit;
  end;
  for C in N.Children() do
    AddTokens(C, AList);
end;

function Tokens(N: TSyntaxNode): TList<TSyntaxNode>;
begin
  Result := TList<TSyntaxNode>.Create();
  AddTokens(N, Result);
end;

{ N's own tokens (not those of its child nodes). }
function OwnTokens(N: TSyntaxNode): TList<TSyntaxNode>;
var
  C: TSyntaxNode;
begin
  Result := TList<TSyntaxNode>.Create();
  for C in N.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      Result.Add(C);
end;

{ The tokens of a type reference, or nil when there is none. }
function TypeTokens(ATypeRef: TSyntaxNode): TList<TSyntaxNode>;
begin
  Result := nil;
  if ATypeRef <> nil then
  begin
    Result := Tokens(ATypeRef);
    if Result.Count = 0 then
      Result := nil;
  end;
end;

function IsWord(N: TSyntaxNode; const AWord: string): Boolean;
begin
  Result := (N <> nil) and N.IsToken() and SameText(N.Text(), AWord);
end;

{ The name tokens of a field, var or const declaration (A, B: T). }
function DeclaredNames(N: TSyntaxNode): TList<TSyntaxNode>;
var
  C: TSyntaxNode;
begin
  Result := TList<TSyntaxNode>.Create();
  for C in N.Children() do
    if C.IsToken() then
    begin
      if C.Kind() = skIdent then
        Result.Add(C)
      else if (C.Kind() = skColon) or (C.Kind() = skEq) or (C.Kind() = skAssign) then
        Exit;
    end;
end;

{ A routine header's own name token (the last part of TFoo.Bar) and the
  qualifier (TFoo, or ''). }
function HeaderName(AHeader: TSyntaxNode; out AQualifier: string): TSyntaxNode;
var
  C: TSyntaxNode;
  Seen: Boolean;
begin
  Result := nil;
  AQualifier := '';
  Seen := False;
  for C in AHeader.Children() do
  begin
    if not C.IsToken() then
    begin
      if Seen then
        Exit;
      Continue;
    end;
    if IsTrivia(C.Kind()) then
      Continue;
    if not Seen then
    begin
      Seen := (C.Kind() in [skKwProcedure, skKwFunction, skKwConstructor, skKwDestructor]) or
        ((C.Kind() = skIdent) and SameText(C.Text(), 'operator'));
      Continue;
    end;
    if (C.Kind() = skIdent) or IsKeyword(C.Kind()) then
    begin
      if Result <> nil then
      begin
        if AQualifier <> '' then
          AQualifier := AQualifier + '.';
        AQualifier := AQualifier + Result.Text();
      end;
      Result := C;
    end
    else if C.Kind() <> skDot then
      Exit;
  end;
end;

function IsConstructor(AHeader: TSyntaxNode): Boolean;
var
  C: TSyntaxNode;
begin
  for C in AHeader.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      Exit(C.Kind() = skKwConstructor);
  Result := False;
end;

{ The name in a unit or program header: demo.shapes. }
function HeaderUnitName(AHeader: TSyntaxNode): string;
var
  C: TSyntaxNode;
begin
  Result := '';
  for C in AHeader.Children() do
    if C.IsToken() and not IsTrivia(C.Kind()) then
      if (C.Kind() = skKwUnit) or (C.Kind() = skKwProgram) then
        Continue
      else if (C.Kind() = skSemi) or (C.Kind() = skLParen) then
        Exit
      else
        Result := Result + C.Text();
end;

function LastDot(const S: string): Int;
var
  I: Int;
begin
  Result := -1;
  for I := 0 to Length(S) - 1 do
    if S[I] = Ord('.') then
      Result := I;
end;

{ The parameter named AName in a parameter list (const A, B: Int; var C:
  string), and its type's tokens (nil when untyped). }
function ParamNamed(AParams: TSyntaxNode; const AName: string; out AType: TList<TSyntaxNode>): TSyntaxNode;
var
  C: TSyntaxNode;
  Pending: TList<TSyntaxNode>;
  I: Int;
  InType: Boolean;
  Ty: TList<TSyntaxNode>;
begin
  Result := nil;
  AType := nil;
  if AParams = nil then
    Exit;
  Pending := TList<TSyntaxNode>.Create();
  Ty := TList<TSyntaxNode>.Create();
  InType := False;
  for C in Tokens(AParams) do
  begin
    if (C.Kind() = skSemi) or ((C.Kind() = skRParen) and (C.Parent() = AParams)) then
    begin
      for I := 0 to Pending.Count - 1 do
        if SameText(Pending[I].Text(), AName) then
        begin
          if Ty.Count > 0 then
            AType := Ty;
          Exit(Pending[I]);
        end;
      Pending.Clear();
      Ty := TList<TSyntaxNode>.Create();
      InType := False;
    end
    else if C.Kind() = skColon then
      InType := True
    else if InType then
    begin
      if C.Kind() = skEq then
        InType := False
      else
        Ty.Add(C);
    end
    else if C.Kind() = skIdent then
      Pending.Add(C);
  end;
end;

{ How many arguments a routine header takes: AMin without the defaulted
  ones. }
procedure Arity(AHeader: TSyntaxNode; out AMin, AMax: Int);
var
  C, Params: TSyntaxNode;
  Names: Int;
  InType, Defaulted: Boolean;
begin
  AMin := 0;
  AMax := 0;
  Params := AHeader.Child(skParamList);
  if Params = nil then
    Exit;
  Names := 0;
  InType := False;
  Defaulted := False;
  for C in OwnTokens(Params) do
  begin
    if (C.Kind() = skSemi) or (C.Kind() = skRParen) then
    begin
      AMax := AMax + Names;
      if not Defaulted then
        AMin := AMin + Names;
      Names := 0;
      InType := False;
      Defaulted := False;
    end
    else if C.Kind() = skColon then
      InType := True
    else if C.Kind() = skEq then
      Defaulted := True
    else if not InType and (C.Kind() = skIdent) then
      Names := Names + 1;
  end;
end;

function Fits(AHeader: TSyntaxNode; AArgs: Int): Boolean;
var
  Lo, Hi: Int;
begin
  if AArgs < 0 then
    Exit(True);
  Arity(AHeader, Lo, Hi);
  Result := (AArgs >= Lo) and (AArgs <= Hi);
end;

{ The arguments of a call. }
function ArgCount(ACall: TSyntaxNode): Int;
var
  L, C: TSyntaxNode;
begin
  Result := 0;
  L := ACall.Child(skArgList);
  if L = nil then
    Exit;
  for C in L.Children() do
    if not C.IsToken() then
      Result := Result + 1;
end;

{ The arguments of a call, in order. }
function ArgNodes(ACall: TSyntaxNode): TList<TSyntaxNode>;
var
  L, C: TSyntaxNode;
begin
  Result := TList<TSyntaxNode>.Create();
  L := ACall.Child(skArgList);
  if L = nil then
    Exit;
  for C in L.Children() do
    if not C.IsToken() then
      Result.Add(C);
end;

{ The kind of value a built-in type holds: 'int', 'float', 'string',
  'bool' or 'pointer'; '' for any other name. }
function BuiltinCategory(const AName: string): string;
var
  N: string;
begin
  N := LowerCase(AName);
  if (N = 'int') or (N = 'integer') or (N = 'int8') or (N = 'int16') or (N = 'int32') or (N = 'int64') or
    (N = 'uint') or (N = 'uint8') or (N = 'uint16') or (N = 'uint32') or (N = 'uint64') or (N = 'byte') or
    (N = 'word') or (N = 'cardinal') or (N = 'longint') or (N = 'longword') or (N = 'shortint') or
    (N = 'smallint') or (N = 'nativeint') or (N = 'nativeuint') or (N = 'sizeint') or (N = 'sizeuint') or
    (N = 'qword') then
    Exit('int');
  if (N = 'double') or (N = 'single') or (N = 'float32') or (N = 'float64') or (N = 'extended') or
    (N = 'real') or (N = 'currency') then
    Exit('float');
  if (N = 'string') or (N = 'ansistring') or (N = 'unicodestring') or (N = 'shortstring') or
    (N = 'rawbytestring') or (N = 'utf8string') or (N = 'char') or (N = 'ansichar') or (N = 'widechar') then
    Exit('string');
  if (N = 'boolean') or (N = 'bytebool') or (N = 'wordbool') or (N = 'longbool') then
    Exit('bool');
  if N = 'pointer' then
    Exit('pointer');
  Result := '';
end;

{ Each parameter's type, by position (nil when it has none: an untyped
  const or var). }
function ParamTypeList(AHeader: TSyntaxNode): TList<TList<TSyntaxNode>>;
var
  C, Params: TSyntaxNode;
  Names, I: Int;
  InType: Boolean;
  Ty: TList<TSyntaxNode>;
begin
  Result := TList<TList<TSyntaxNode>>.Create();
  Params := AHeader.Child(skParamList);
  if Params = nil then
    Exit;
  Names := 0;
  InType := False;
  Ty := TList<TSyntaxNode>.Create();
  for C in Tokens(Params) do
  begin
    if (C.Kind() = skSemi) or ((C.Kind() = skRParen) and (C.Parent() = Params)) then
    begin
      for I := 1 to Names do
        if Ty.Count > 0 then
          Result.Add(Ty)
        else
          Result.Add(nil);
      Names := 0;
      InType := False;
      Ty := TList<TSyntaxNode>.Create();
    end
    else if C.Kind() = skColon then
      InType := True
    else if InType then
    begin
      if C.Kind() = skEq then
        InType := False
      else
        Ty.Add(C);
    end
    else if C.Kind() = skIdent then
      Names := Names + 1;
  end;
end;

{ How well an argument of kind A (with type ATy) suits a parameter of
  kind P (PTy): 2 exactly, 1 by a conversion or when either is not known,
  -1 not at all. }
function Suits(const P: string; PTy: TTy; const A: string; ATy: TTy; ADescends: Boolean): Int;
begin
  if (P = '') or (A = '') then
    Exit(1);
  if P = 'named' then
  begin
    if A = 'nil' then
      Exit(1);
    if A <> 'named' then
      Exit(-1);
    if SameText(PTy.Decl.F.Path, ATy.Decl.F.Path) and (PTy.Decl.Offset = ATy.Decl.Offset) then
      Exit(2);
    { A class for its ancestor; an interface parameter is not followed. }
    if ADescends or (PTy.Decl.Node.Child(skInterfaceType) <> nil) then
      Exit(1);
    Exit(-1);
  end;
  if P = A then
    Exit(2);
  if (P = 'float') and (A = 'int') then
    Exit(1);
  if (P = 'pointer') and ((A = 'nil') or (A = 'named')) then
    Exit(1);
  Result := -1;
end;

{ A constant declaration's type, as written after a colon (nil when it
  has none); an untyped one's literal value's kind in ACat ('int',
  'float', 'string', 'bool'), else ''. }
function ConstType(ADecl: TSyntaxNode; out ACat: string): TList<TSyntaxNode>;
var
  Toks, Value: TList<TSyntaxNode>;
  I, Colon, Eq: Int;
  T: string;
begin
  Result := nil;
  ACat := '';
  Toks := OwnTokens(ADecl);
  Colon := -1;
  Eq := -1;
  for I := 0 to Toks.Count - 1 do
    if (Toks[I].Kind() = skColon) and (Colon < 0) and (Eq < 0) then
      Colon := I
    else if (Toks[I].Kind() = skEq) and (Eq < 0) then
      Eq := I;
  if (Colon >= 0) and (Eq > Colon + 1) then
  begin
    Result := TList<TSyntaxNode>.Create();
    for I := Colon + 1 to Eq - 1 do
      Result.Add(Toks[I]);
    Exit;
  end;
  if Eq < 0 then
    Exit;
  Value := TList<TSyntaxNode>.Create();
  for I := Eq + 1 to Toks.Count - 1 do
    if Toks[I].Kind() <> skSemi then
      Value.Add(Toks[I]);
  { A sign before a number. }
  if (Value.Count = 2) and (Value[0].Kind() in [skMinus, skPlus]) then
    Value.Delete(0);
  if Value.Count <> 1 then
    Exit;
  T := Value[0].Text();
  case Value[0].Kind() of
    skString, skTextBlock: ACat := 'string';
    skNumber:
      if (Pos('.', T) >= 0) or ((Length(T) > 0) and (T[0] <> Ord('$')) and
        ((Pos('e', T) >= 0) or (Pos('E', T) >= 0))) then
        ACat := 'float'
      else
        ACat := 'int';
  else
    if SameText(T, 'True') or SameText(T, 'False') then
      ACat := 'bool';
  end;
end;

{ The first child node (not a token) of N, or nil. }
function FirstNode(N: TSyntaxNode): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  for C in N.Children() do
    if not C.IsToken() then
      Exit(C);
  Result := nil;
end;

{ The structure (class, record, interface) a type declaration declares,
  or nil (an alias, a forward declaration). }
function StructOf(ADecl: TSyntaxNode): TSyntaxNode;
begin
  Result := nil;
  if ADecl = nil then
    Exit;
  Result := ADecl.Child(skClassType);
  if Result = nil then
    Result := ADecl.Child(skRecordType);
  if Result = nil then
    Result := ADecl.Child(skInterfaceType);
end;

{ TFoo = class; }
function IsForward(ADecl: TSyntaxNode): Boolean;
var
  T: TList<TSyntaxNode>;
begin
  T := OwnTokens(ADecl);
  Result := (StructOf(ADecl) = nil) and (ADecl.Child(skTypeRef) = nil) and (T.Count >= 3) and
    (T[2].Kind() in [skKwClass, skKwInterface]);
end;

{ A generic type's parameter names: K and V in TDict<K, V: class>. }
function TypeParams(ADecl: TSyntaxNode): TList<string>;
var
  T: TList<TSyntaxNode>;
  I: Int;
  InConstraint: Boolean;
begin
  Result := TList<string>.Create();
  T := OwnTokens(ADecl);
  if (T.Count < 2) or (T[1].Kind() <> skLt) then
    Exit;
  InConstraint := False;
  for I := 2 to T.Count - 1 do
    case T[I].Kind() of
      skGt: Exit;
      skComma, skSemi: InConstraint := False;
      skColon: InConstraint := True;
    else
      if not InConstraint and (T[I].Kind() = skIdent) then
        Result.Add(LowerCase(T[I].Text()));
    end;
end;

{ A property's name, whether it has parameters, and its type's tokens. }
function PropertyParts(AProp: TSyntaxNode; out AName: TSyntaxNode; out AIndexed: Boolean): TList<TSyntaxNode>;
var
  T: TList<TSyntaxNode>;
  I, Depth: Int;
begin
  Result := nil;
  AName := nil;
  AIndexed := False;
  T := Tokens(AProp);
  I := 0;
  while (I < T.Count) and not IsWord(T[I], 'property') do
    I := I + 1;
  if I + 1 >= T.Count then
    Exit;
  AName := T[I + 1];
  I := I + 2;
  Depth := 0;
  while I < T.Count do
  begin
    if T[I].Kind() = skLBracket then
    begin
      AIndexed := True;
      Depth := Depth + 1;
    end
    else if T[I].Kind() = skRBracket then
      Depth := Depth - 1
    else if (Depth = 0) and (T[I].Kind() = skColon) then
      Break
    else if (Depth = 0) and (T[I].Kind() = skSemi) then
      Exit;
    I := I + 1;
  end;
  Result := TList<TSyntaxNode>.Create();
  I := I + 1;
  while (I < T.Count) and (T[I].Kind() <> skSemi) and not IsWord(T[I], 'read') and
    not IsWord(T[I], 'write') and not IsWord(T[I], 'index') and not IsWord(T[I], 'stored') and
    not IsWord(T[I], 'default') and not IsWord(T[I], 'implements') do
  begin
    Result.Add(T[I]);
    I := I + 1;
  end;
  if Result.Count = 0 then
    Result := nil;
end;

function IsDefaultProperty(AProp: TSyntaxNode): Boolean;
var
  T: TList<TSyntaxNode>;
  I: Int;
begin
  T := Tokens(AProp);
  for I := 1 to T.Count - 1 do
    if IsWord(T[I], 'default') and (T[I - 1].Kind() = skSemi) then
      Exit(True);
  Result := False;
end;

{ --- the resolver ------------------------------------------------------- }

constructor TResolver.Create(AUnits: TUnitSourceFunc);
begin
  FUnits := AUnits;
  FFiles := TDictionary<string, TParsedFile>.Create();
  FUnitFiles := TDictionary<string, TParsedFile>.Create();
end;

{ Parsed units, kept between look-ups while their text is the same: Go
  to Declaration through a 20,000-line unit parsed it again every time.
  Trees are immutable, so one can be shared; the cache is filled at unit
  initialisation and locked, as look-ups may come from any thread.  When
  full, the unit used longest ago goes (emptying it all made a completion
  in a file using sixty units parse them again in a large project). }
type
  TParsedText = record
    Text: string;
    Tree: TGreen;
  end;

const
  ParseCacheSize = 256;

var
  GParsed: TDictionary<string, TParsedText>;
  { GParsed's keys, the one used longest ago first. }
  GParsedOrder: TList<string>;
  GParsedLock: TCriticalSection;

{ Key was used: it goes to the end of the order (the lock held). }
procedure Touch(const AKey: string);
var
  I: Int;
begin
  I := GParsedOrder.IndexOf(AKey);
  if I >= 0 then
    GParsedOrder.Delete(I);
  GParsedOrder.Add(AKey);
end;

function CachedParse(const APath, AText: string): TGreen;
var
  Key: string;
  E: TParsedText;
begin
  Key := LowerCase(APath);
  GParsedLock.Enter();
  try
    if GParsed.TryGetValue(Key, E) and (E.Text = AText) then
    begin
      Touch(Key);
      Exit(E.Tree);
    end;
  finally
    GParsedLock.Leave();
  end;
  E.Text := AText;
  E.Tree := Parse(AText);
  GParsedLock.Enter();
  try
    if not GParsed.ContainsKey(Key) and (GParsed.Count >= ParseCacheSize) then
    begin
      GParsed.Remove(GParsedOrder[0]);
      GParsedOrder.Delete(0);
    end;
    GParsed[Key] := E;
    Touch(Key);
  finally
    GParsedLock.Leave();
  end;
  Result := E.Tree;
end;

{ The offset of the implementation keyword that ends a unit's interface
  (not one in a comment, a string or a text block), or -1. }
function ImplementationOffset(const AText: string): Int;
var
  I, N, J: Int;
  B: Byte;

  function IsWordByte(AB: Byte): Boolean;
  begin
    Result := ((AB >= Ord('a')) and (AB <= Ord('z'))) or ((AB >= Ord('A')) and (AB <= Ord('Z'))) or
      ((AB >= Ord('0')) and (AB <= Ord('9'))) or (AB = Ord('_'));
  end;

begin
  Result := -1;
  N := Length(AText);
  I := 0;
  while I < N do
  begin
    B := AText[I];
    if B = Ord('{') then
    begin
      while (I < N) and (AText[I] <> Ord('}')) do
        I := I + 1;
      I := I + 1;
    end
    else if (B = Ord('(')) and (I + 1 < N) and (AText[I + 1] = Ord('*')) then
    begin
      I := I + 2;
      while (I + 1 < N) and not ((AText[I] = Ord('*')) and (AText[I + 1] = Ord(')'))) do
        I := I + 1;
      I := I + 2;
    end
    else if (B = Ord('/')) and (I + 1 < N) and (AText[I + 1] = Ord('/')) then
    begin
      while (I < N) and (AText[I] <> 10) do
        I := I + 1;
    end
    else if (B = Ord('''')) and (I + 2 < N) and (AText[I + 1] = Ord('''')) and (AText[I + 2] = Ord('''')) then
    begin
      { A text block: to its closing three quotes. }
      I := I + 3;
      while (I + 2 < N) and not ((AText[I] = Ord('''')) and (AText[I + 1] = Ord('''')) and
        (AText[I + 2] = Ord(''''))) do
        I := I + 1;
      I := I + 3;
    end
    else if B = Ord('''') then
    begin
      I := I + 1;
      while (I < N) and (AText[I] <> Ord('''')) and (AText[I] <> 10) do
        I := I + 1;
      I := I + 1;
    end
    else if IsWordByte(B) then
    begin
      J := I;
      while (J < N) and IsWordByte(AText[J]) do
        J := J + 1;
      if (J - I = 14) and SameText(Copy(AText, I, 14), 'implementation') then
        Exit(I);
      I := J;
    end
    else
      I := I + 1;
  end;
end;

function UnitInterfaceText(const AText: string): string;
var
  At: Int;
begin
  Result := AText;
  At := ImplementationOffset(AText);
  if At >= 0 then
    Result := Copy(AText, 0, At) + 'end.';
end;

function TResolver.Load(const APath, AText: string): TParsedFile;
begin
  if FFiles.TryGetValue(LowerCase(APath), Result) then
    Exit;
  Result := TParsedFile.Create();
  Result.Path := APath;
  Result.Text := AText;
  Result.Root := TSyntaxNode.Create(CachedParse(APath, AText), 0, nil);
  FFiles[LowerCase(APath)] := Result;
end;

function TResolver.LoadTree(const APath, AText: string; ARoot: TGreen): TParsedFile;
begin
  Result := TParsedFile.Create();
  Result.Path := APath;
  Result.Text := AText;
  Result.Root := TSyntaxNode.Create(ARoot, 0, nil);
  FFiles[LowerCase(APath)] := Result;
end;

{ The unit AName as the file AFrom sees it.  Files in one directory see
  the same units. }
function TResolver.FileOfUnit(const AFrom, AName: string): TParsedFile;
var
  P, T, Key: string;
begin
  Key := LowerCase(ExtractFileDir(AFrom)) + '|' + LowerCase(AName);
  if FUnitFiles.TryGetValue(Key, Result) then
    Exit;
  Result := nil;
  if (FUnits <> nil) and FUnits(AFrom, AName, P, T) then
  begin
    { Its interface: what a unit using it sees.  The file the resolver
      was asked about is whole. }
    if not FFiles.TryGetValue(LowerCase(P), Result) and
      not FFiles.TryGetValue(LowerCase(P) + '#interface', Result) then
    begin
      Result := TParsedFile.Create();
      Result.Path := P;
      Result.Text := T;
      Result.Root := TSyntaxNode.Create(CachedParse(P + '#interface', UnitInterfaceText(T)), 0, nil);
      FFiles[LowerCase(P) + '#interface'] := Result;
    end;
  end;
  FUnitFiles[Key] := Result;
end;

{ The units F uses (the interface's, and the implementation's when
  AIncludeImpl and AtOffset lies after it). }
function UsedUnitsOf(ARoot: TSyntaxNode; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
var
  Sec, C: TSyntaxNode;
  Name: string;

  procedure FromClause(AClause: TSyntaxNode);
  var
    Tok: TSyntaxNode;
  begin
    Name := '';
    for Tok in AClause.Children() do
    begin
      if not Tok.IsToken() or IsTrivia(Tok.Kind()) then
        Continue;
      if (Tok.Kind() = skComma) or (Tok.Kind() = skSemi) then
      begin
        if Name <> '' then
          Result.Add(Name);
        Name := '';
      end
      else if (Tok.Kind() = skIdent) or IsKeyword(Tok.Kind()) and (Tok.Kind() <> skKwUses) then
        Name := Name + Tok.Text()
      else if (Tok.Kind() = skDot) and (Name <> '') then
        Name := Name + '.';
    end;
  end;

begin
  Result := TList<string>.Create();
  for Sec in ARoot.Children() do
  begin
    if Sec.Kind() = skUsesClause then
      FromClause(Sec)
    else if (Sec.Kind() = skInterfaceSection) or
      ((Sec.Kind() = skImplementationSection) and AIncludeImpl and (AtOffset >= Sec.Start())) then
      for C in Sec.Children() do
        if C.Kind() = skUsesClause then
          FromClause(C);
  end;
end;


function UsedUnitNames(ARoot: TGreen; AtOffset: Int): TList<string>;
begin
  Result := UsedUnitsOf(TSyntaxNode.Create(ARoot, 0, nil), True, AtOffset);
end;

function TResolver.UsedUnits(F: TParsedFile; AIncludeImpl: Boolean; AtOffset: Int): TList<string>;
begin
  Result := UsedUnitsOf(F.Root, AIncludeImpl, AtOffset);
end;

{ A declaration named AName directly in a section (type, const, var,
  routine), or among the enum members of its types.  For a call
  (AArgs >= 0) a routine whose parameters fit comes first. }
{ Three passes for a call: an overload whose parameter types take the
  arguments (level 2), one that takes as many (1), any of the name (0). }
function TResolver.InSection(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
  out R: TFound): Boolean;
begin
  if TypedLevel(AArgs) and InSectionPass(F, ASection, AName, AArgs, 2, R) then
    Exit(True);
  Result := InSectionPass(F, ASection, AName, AArgs, 1, R);
  if not Result and (AArgs >= 0) then
    Result := InSectionPass(F, ASection, AName, AArgs, 0, R);
end;

function TResolver.InSectionPass(F: TParsedFile; ASection: TSyntaxNode; const AName: string; AArgs: Int;
  ALevel: Int; out R: TFound): Boolean;
var
  C, D, N, H, TR: TSyntaxNode;
  Q: string;
  Names: TList<TSyntaxNode>;
  Forward, Best: TFound;
  Score, BestScore: Int;
begin
  R := NotFound();
  Forward := NotFound();
  Best := NotFound();
  BestScore := -1;
  for C in ASection.Children() do
  begin
    case C.Kind() of
      skTypeSection:
        for D in C.Children() do
          if D.Kind() = skTypeDecl then
          begin
            N := FirstIdent(D);
            if (N <> nil) and SameText(N.Text(), AName) then
            begin
              R := FoundAt(F, N);
              R.IsType := True;
              R.Node := D;
              { TFoo = class; then the full declaration. }
              if not IsForward(D) then
                Exit(True);
              if not Forward.Ok then
                Forward := R;
              R := NotFound();
            end;
            { An enum's members: TColour = (cRed, cGreen). }
            TR := D.Child(skTypeRef);
            if (TR <> nil) and (N <> nil) and (FirstNode(TR) = nil) then
              for H in TR.Children() do
                if H.IsToken() and (H.Kind() = skIdent) and SameText(H.Text(), AName) and
                  (OwnTokens(TR).Count > 0) and (OwnTokens(TR)[0].Kind() = skLParen) then
                begin
                  R := FoundAt(F, H);
                  R.TypeToks := TList<TSyntaxNode>.Create();
                  R.TypeToks.Add(N);
                  Exit(True);
                end;
          end;
      skConstSection, skVarSection:
        for D in C.Children() do
          if (D.Kind() = skConstDecl) or (D.Kind() = skVarDecl) then
          begin
            Names := DeclaredNames(D);
            for N in Names do
              if SameText(N.Text(), AName) then
              begin
                R := FoundAt(F, N);
                R.TypeToks := TypeTokens(D.Child(skTypeRef));
                if D.Kind() = skConstDecl then
                  R.TypeToks := ConstType(D, R.ValueCat);
                Exit(True);
              end;
          end;
      skRoutineDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and (Q = '') and SameText(N.Text(), AName) and ((ALevel = 0) or Fits(H, AArgs)) then
            begin
              R := FoundAt(F, N);
              R.TypeToks := TypeTokens(H.Child(skTypeRef));
              if ALevel < 2 then
                Exit(True);
              { The overload the arguments suit best; the first of equals. }
              Score := ArgsScore(H, F, nil);
              if Score > BestScore then
              begin
                Best := R;
                BestScore := Score;
              end;
              R := NotFound();
            end;
          end;
        end;
    end;
  end;
  if Best.Ok then
  begin
    R := Best;
    Exit(True);
  end;
  R := Forward;
  Result := R.Ok;
end;

{ A declaration of the unit F: its interface, then (unless
  AInterfaceOnly) its implementation; a program's top level. }
function TResolver.InUnit(F: TParsedFile; const AName: string; AInterfaceOnly: Boolean; AArgs: Int;
  out R: TFound): Boolean;
var
  Sec, H: TSyntaxNode;
begin
  R := NotFound();
  H := F.Root.Child(skUnitHeader);
  if H = nil then
    H := F.Root.Child(skProgramHeader);
  { The unit's own name. }
  if H <> nil then
  begin
    Sec := FirstIdent(H);
    if (Sec <> nil) and SameText(HeaderUnitName(H), AName) then
    begin
      R := FoundAt(F, Sec);
      R.IsUnit := True;
      Exit(True);
    end;
  end;
  Sec := F.Root.Child(skInterfaceSection);
  if (Sec <> nil) and InSection(F, Sec, AName, AArgs, R) then
    Exit(True);
  if AInterfaceOnly then
    Exit(False);
  Sec := F.Root.Child(skImplementationSection);
  if (Sec <> nil) and InSection(F, Sec, AName, AArgs, R) then
    Exit(True);
  { A program's declarations sit at the top level. }
  Result := InSection(F, F.Root, AName, AArgs, R);
end;

function TResolver.InUsedUnits(F: TParsedFile; AOffset: Int; const AName: string; AArgs: Int;
  out R: TFound): Boolean;
var
  Units: TList<string>;
  I: Int;
  U: TParsedFile;
begin
  R := NotFound();
  Units := UsedUnits(F, True, AOffset);
  { Last in uses wins. }
  for I := Units.Count - 1 downto 0 do
  begin
    U := FileOfUnit(F.Path, Units[I]);
    if (U <> nil) and InUnit(U, AName, True, AArgs, R) then
      Exit(True);
  end;
  Result := False;
end;

{ The type ATypeName as seen from AOffset in F. }
function TResolver.TypeNamed(F: TParsedFile; AOffset: Int; const ATypeName: string; out R: TFound): Boolean;
var
  Dot: Int;
  U: TParsedFile;
  N: TSyntaxNode;
begin
  R := NotFound();
  if ATypeName = '' then
    Exit(False);
  Dot := LastDot(ATypeName);
  if Dot >= 0 then
  begin
    U := FileOfUnit(F.Path, Copy(ATypeName, 0, Dot));
    Result := (U <> nil) and InUnit(U, Copy(ATypeName, Dot + 1, Length(ATypeName) - Dot - 1), True, -1, R) and
      R.IsType;
    Exit;
  end;
  { A type declared in a routine around AOffset. }
  N := F.Root.TokenAt(AOffset);
  while N <> nil do
  begin
    if (N.Kind() in [skRoutineDecl, skAnonMethod]) and (N.Child(skBlock) <> nil) and
      InSection(F, N.Child(skBlock), ATypeName, -1, R) and R.IsType then
      Exit(True);
    N := N.Parent();
  end;
  Result := (InUnit(F, ATypeName, False, -1, R) and R.IsType) or
    (InUsedUnits(F, AOffset, ATypeName, -1, R) and R.IsType);
end;

{ --- types --------------------------------------------------------------- }

{ The type written at AToks[I] (I moves past it): ^T, array [...] of T,
  a name with generic arguments; a name in ABind is that binding.  nil
  when it is not one that has members (a set, a procedure type) or is not
  found. }
function TResolver.ParseTy(AToks: TList<TSyntaxNode>; var I: Int; F: TParsedFile; AOffset: Int;
  ABind: TBindings): TTy;
var
  T: TSyntaxNode;
  Name: string;
  Args: TList<TTy>;
  Depth: Int;
  D: TFound;
begin
  Result := nil;
  if (AToks = nil) or (I >= AToks.Count) or (FDepth > 48) then
    Exit;
  T := AToks[I];
  if T.Kind() = skCaret then
  begin
    I := I + 1;
    Result := TTy.Create();
    Result.Kind := tyPointer;
    Result.Elem := ParseTy(AToks, I, F, AOffset, ABind);
    Exit;
  end;
  if T.Kind() = skKwArray then
  begin
    I := I + 1;
    if (I < AToks.Count) and (AToks[I].Kind() = skLBracket) then
    begin
      Depth := 0;
      while I < AToks.Count do
      begin
        if AToks[I].Kind() = skLBracket then
          Depth := Depth + 1
        else if AToks[I].Kind() = skRBracket then
        begin
          Depth := Depth - 1;
          if Depth = 0 then
            Break;
        end;
        I := I + 1;
      end;
      I := I + 1;
    end;
    if (I < AToks.Count) and (AToks[I].Kind() = skKwOf) then
      I := I + 1;
    Result := TTy.Create();
    Result.Kind := tyArray;
    Result.Elem := ParseTy(AToks, I, F, AOffset, ABind);
    Exit;
  end;
  if T.Kind() <> skIdent then
    Exit;
  Name := T.Text();
  I := I + 1;
  while (I + 1 < AToks.Count) and (AToks[I].Kind() = skDot) and (AToks[I + 1].Kind() = skIdent) do
  begin
    Name := Name + '.' + AToks[I + 1].Text();
    I := I + 2;
  end;
  Args := TList<TTy>.Create();
  if (I < AToks.Count) and (AToks[I].Kind() = skLt) then
  begin
    I := I + 1;
    while I < AToks.Count do
    begin
      Args.Add(ParseTy(AToks, I, F, AOffset, ABind));
      if (I < AToks.Count) and (AToks[I].Kind() = skComma) then
        I := I + 1
      else
      begin
        if (I < AToks.Count) and (AToks[I].Kind() = skGt) then
          I := I + 1;
        Break;
      end;
    end;
  end;
  if (ABind <> nil) and (LastDot(Name) < 0) and ABind.TryGetValue(LowerCase(Name), Result) then
    Exit;
  if TypeNamed(F, AOffset, Name, D) then
    Result := Named(D, Args);
end;

function TResolver.TyOfToks(AToks: TList<TSyntaxNode>; F: TParsedFile; AOffset: Int; ABind: TBindings): TTy;
var
  I: Int;
begin
  I := 0;
  Result := ParseTy(AToks, I, F, AOffset, ABind);
end;

{ The type ADecl declares with AArgs: an alias is followed (TItems =
  TList<TItem>, TArr = array of T), so a type is always its structure. }
function TResolver.Named(const ADecl: TFound; AArgs: TList<TTy>): TTy;
var
  TR: TSyntaxNode;
  Toks: TList<TSyntaxNode>;
  Probe: TTy;
begin
  Result := TTy.Create();
  Result.Kind := tyNamed;
  Result.Decl := ADecl;
  Result.Args := AArgs;
  if Result.Args = nil then
    Result.Args := TList<TTy>.Create();
  TR := ADecl.Node.Child(skTypeRef);
  if (StructOf(ADecl.Node) <> nil) or (TR = nil) then
    Exit;
  Toks := Tokens(TR);
  if (Toks.Count = 0) or not (Toks[0].Kind() in [skIdent, skCaret, skKwArray]) then
    Exit;
  FDepth := FDepth + 1;
  try
    Probe := TyOfToks(Toks, ADecl.F, ADecl.Offset, Bindings(Result));
  finally
    FDepth := FDepth - 1;
  end;
  if Probe <> nil then
    Result := Probe;
end;

{ A generic type's parameters, bound to its arguments. }
function TResolver.Bindings(ATy: TTy): TBindings;
var
  P: TList<string>;
  I: Int;
begin
  Result := nil;
  if (ATy = nil) or (ATy.Kind <> tyNamed) or (ATy.Args.Count = 0) then
    Exit;
  P := TypeParams(ATy.Decl.Node);
  Result := TBindings.Create();
  for I := 0 to P.Count - 1 do
    if (I < ATy.Args.Count) and (ATy.Args[I] <> nil) then
      Result[P[I]] := ATy.Args[I];
end;

{ The ancestor of a class or interface: class(TList<TItem>, IFoo). }
function TResolver.ParentTy(ATy: TTy): TTy;
var
  Struct: TSyntaxNode;
  T: TList<TSyntaxNode>;
  I: Int;
begin
  Result := nil;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  T := OwnTokens(Struct);
  if (T.Count < 3) or (T[1].Kind() <> skLParen) then
    Exit;
  { The ancestor's tokens, nested nodes included. }
  T := Tokens(Struct);
  I := 2;
  Result := ParseTy(T, I, ATy.Decl.F, ATy.Decl.Offset, Bindings(ATy));
end;

{ A member of the type ATy (a pointer's target), or of its ancestors.  A
  call's overload whose parameters fit comes first. }
function TResolver.Member(ATy: TTy; const AName: string; AArgs: Int; out R: TFound): Boolean;
begin
  if TypedLevel(AArgs) and MemberPass(ATy, AName, AArgs, 2, R) then
    Exit(True);
  Result := MemberPass(ATy, AName, AArgs, 1, R);
  if not Result and (AArgs >= 0) then
    Result := MemberPass(ATy, AName, AArgs, 0, R);
end;

function TResolver.MemberPass(ATy: TTy; const AName: string; AArgs: Int; ALevel: Int;
  out R: TFound): Boolean;
var
  Struct, C, N, H: TSyntaxNode;
  Names: TList<TSyntaxNode>;
  Q: string;
  B: TBindings;
  Indexed: Boolean;
  PropTy: TList<TSyntaxNode>;
  Parent: TTy;
  Best: TFound;
  Score, BestScore: Int;
begin
  R := NotFound();
  Result := False;
  Best := NotFound();
  BestScore := -1;
  if (ATy = nil) or (FDepth > 32) then
    Exit;
  if ATy.Kind = tyPointer then
    Exit(MemberPass(ATy.Elem, AName, AArgs, ALevel, R));
  if ATy.Kind <> tyNamed then
    Exit;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  B := Bindings(ATy);
  for C in Struct.Children() do
    case C.Kind() of
      skFieldDecl:
        begin
          Names := DeclaredNames(C);
          for N in Names do
            if SameText(N.Text(), AName) then
            begin
              R := FoundAt(ATy.Decl.F, N);
              R.TypeToks := TypeTokens(C.Child(skTypeRef));
              R.Bind := B;
              Exit(True);
            end;
        end;
      skMethodDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and SameText(N.Text(), AName) and ((ALevel = 0) or Fits(H, AArgs)) then
            begin
              R := FoundAt(ATy.Decl.F, N);
              R.TypeToks := TypeTokens(H.Child(skTypeRef));
              R.Bind := B;
              if IsConstructor(H) then
                R.Ty := ATy;
              if ALevel < 2 then
                Exit(True);
              Score := ArgsScore(H, ATy.Decl.F, B);
              if Score > BestScore then
              begin
                Best := R;
                BestScore := Score;
              end;
              R := NotFound();
            end;
          end;
        end;
      skPropertyDecl:
        begin
          PropTy := PropertyParts(C, N, Indexed);
          if (N <> nil) and SameText(N.Text(), AName) then
          begin
            R := FoundAt(ATy.Decl.F, N);
            R.TypeToks := PropTy;
            R.Bind := B;
            R.Indexed := Indexed;
            Exit(True);
          end;
        end;
      skVarSection, skConstSection, skTypeSection:
        if InSection(ATy.Decl.F, Struct, AName, AArgs, R) then
          Exit(True);
    end;
  if Best.Ok then
  begin
    R := Best;
    Exit(True);
  end;
  Parent := ParentTy(ATy);
  if Parent <> nil then
  begin
    FDepth := FDepth + 1;
    try
      Result := MemberPass(Parent, AName, AArgs, ALevel, R);
    finally
      FDepth := FDepth - 1;
    end;
  end;
end;

{ The default property of ATy or its ancestors: property Items[...]: T
  ...; default; }
function TResolver.DefaultProperty(ATy: TTy; out R: TFound): Boolean;
var
  Struct, C, N: TSyntaxNode;
  Indexed: Boolean;
  PropTy: TList<TSyntaxNode>;
  Parent: TTy;
begin
  R := NotFound();
  Result := False;
  if (ATy = nil) or (ATy.Kind <> tyNamed) or (FDepth > 32) then
    Exit;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  for C in Struct.Children() do
    if (C.Kind() = skPropertyDecl) and IsDefaultProperty(C) then
    begin
      PropTy := PropertyParts(C, N, Indexed);
      if N <> nil then
      begin
        R := FoundAt(ATy.Decl.F, N);
        R.TypeToks := PropTy;
        R.Bind := Bindings(ATy);
        R.Indexed := Indexed;
        Exit(True);
      end;
    end;
  Parent := ParentTy(ATy);
  if Parent <> nil then
  begin
    FDepth := FDepth + 1;
    try
      Result := DefaultProperty(Parent, R);
    finally
      FDepth := FDepth - 1;
    end;
  end;
end;

{ What X[I] is when X is an ATy. }
function TResolver.ElementTy(ATy: TTy): TTy;
var
  R: TFound;
begin
  Result := nil;
  if ATy = nil then
    Exit;
  case ATy.Kind of
    tyArray, tyPointer: Result := ATy.Elem;
  else
    if DefaultProperty(ATy, R) then
      Result := ValueTy(R);
  end;
end;

{ What for X in E gives when E is an ATy: an array's element, the
  enumerator's Current, or the default property's type. }
function TResolver.IteratedTy(ATy: TTy): TTy;
var
  R, Cur: TFound;
  En: TTy;
begin
  Result := nil;
  if ATy = nil then
    Exit;
  if ATy.Kind = tyArray then
    Exit(ATy.Elem);
  if Member(ATy, 'GetEnumerator', 0, R) then
  begin
    En := ValueTy(R);
    if (En <> nil) and Member(En, 'Current', -1, Cur) then
    begin
      Result := ValueTy(Cur);
      if Result <> nil then
        Exit;
    end;
  end;
  Result := ElementTy(ATy);
end;

{ The type of a declaration's value (a type's is itself). }
function TResolver.ValueTy(const R: TFound): TTy;
begin
  Result := nil;
  if not R.Ok or R.IsUnit or (FDepth > 48) then
    Exit;
  if R.Ty <> nil then
    Exit(R.Ty);
  if R.IsType then
    Exit(Named(R, nil));
  FDepth := FDepth + 1;
  try
    if R.TypeToks <> nil then
      Result := TyOfToks(R.TypeToks, R.F, R.Offset, R.Bind)
    else if R.Infer <> nil then
      Result := TypeOfExpr(R.F, R.Infer)
    else if R.ElemOf <> nil then
      Result := IteratedTy(TypeOfExpr(R.F, R.ElemOf));
  finally
    FDepth := FDepth - 1;
  end;
end;

{ The type of an expression, or nil. }
{ The class operator an arithmetic token calls. }
function OperatorName(AKind: TSyntaxKind): string;
begin
  case AKind of
    skPlus: Result := 'Add';
    skMinus: Result := 'Subtract';
    skStar: Result := 'Multiply';
  else
    Result := 'Divide';
  end;
end;

function TResolver.TypeOfExpr(F: TParsedFile; AExpr: TSyntaxNode): TTy;
var
  Callee, Inner, Right, C: TSyntaxNode;
  R, Owner: TFound;
  OwnerTy: TTy;
  Toks: TList<TSyntaxNode>;
  I: Int;
  SavedCall: TSyntaxNode;
  SavedF: TParsedFile;
  SavedCats: TList<string>;
  SavedTys: TList<TTy>;
begin
  Result := nil;
  if (AExpr = nil) or (FDepth > 48) then
    Exit;
  { An expression's own calls choose their own overloads. }
  SavedCall := FCall;
  SavedF := FCallF;
  SavedCats := FArgCats;
  SavedTys := FArgTys;
  FCall := nil;
  FDepth := FDepth + 1;
  try
    case AExpr.Kind() of
      skNameRef, skMemberExpr:
        if OfExpr(F, AExpr, -1, R) then
          Result := ValueTy(R);
      skGenericRef:
        begin
          { TList<TItem> written in an expression. }
          Toks := Tokens(AExpr);
          I := 0;
          Result := ParseTy(Toks, I, F, AExpr.Start(), nil);
        end;
      skCallExpr:
        begin
          Callee := FirstNode(AExpr);
          if Callee = nil then
            Exit;
          if OfCall(F, AExpr, Callee, R) then
            Result := ValueTy(R)
          else if (Callee.Kind() = skMemberExpr) and IsWord(Callee.TokenOf(skIdent), 'Create') then
          begin
            { TFoo.Create() with the constructor inherited from a class
              whose source is not at hand: a TFoo all the same. }
            Inner := FirstNode(Callee);
            if (Inner <> nil) and OfExpr(F, Inner, -1, Owner) and Owner.IsType then
              Result := TypeOfExpr(F, Inner);
          end;
        end;
      skIndexExpr:
        begin
          Inner := FirstNode(AExpr);
          if Inner = nil then
            Exit;
          { Items[I] of an indexed property is the property's type. }
          if (Inner.Kind() in [skNameRef, skMemberExpr]) and OfExpr(F, Inner, -1, R) and R.Indexed then
            Result := ValueTy(R)
          else
            Result := ElementTy(TypeOfExpr(F, Inner));
        end;
      skDerefExpr:
        begin
          OwnerTy := TypeOfExpr(F, FirstNode(AExpr));
          if (OwnerTy <> nil) and (OwnerTy.Kind = tyPointer) then
            Result := OwnerTy.Elem;
        end;
      skParenExpr:
        Result := TypeOfExpr(F, FirstNode(AExpr));
      skInheritedExpr:
        if OfInherited(F, AExpr, R) then
          Result := ValueTy(R);
      skBinaryExpr:
        begin
          Toks := OwnTokens(AExpr);
          Right := nil;
          for C in AExpr.Children() do
            if not C.IsToken() then
              Right := C;
          { X as T }
          if (Toks.Count > 0) and (Toks[0].Kind() = skKwAs) then
          begin
            if (Right <> nil) and OfExpr(F, Right, -1, R) and R.IsType then
              Result := ValueTy(R);
          end
          { A - B on records: the class operator's result. }
          else if (Toks.Count > 0) and (Toks[0].Kind() in [skPlus, skMinus, skStar, skSlash]) then
          begin
            OwnerTy := TypeOfExpr(F, FirstNode(AExpr));
            if (OwnerTy <> nil) and (OwnerTy.Kind = tyNamed) and
              Member(OwnerTy, OperatorName(Toks[0].Kind()), 2, R) then
              Result := ValueTy(R);
          end;
        end;
    end;
  finally
    FDepth := FDepth - 1;
    FCall := SavedCall;
    FCallF := SavedF;
    FArgCats := SavedCats;
    FArgTys := SavedTys;
  end;
end;

{ --- overloads by argument types ------------------------------------------ }

function TResolver.TypedLevel(AArgs: Int): Boolean;
begin
  Result := (FCall <> nil) and (AArgs >= 0) and (AArgs = ArgCount(FCall));
end;

{ What the call ACall (of ACallee) designates, its arguments choosing
  among overloads. }
function TResolver.OfCall(F: TParsedFile; ACall, ACallee: TSyntaxNode; out R: TFound): Boolean;
var
  SavedCall: TSyntaxNode;
  SavedF: TParsedFile;
  SavedCats: TList<string>;
  SavedTys: TList<TTy>;
begin
  SavedCall := FCall;
  SavedF := FCallF;
  SavedCats := FArgCats;
  SavedTys := FArgTys;
  FCall := ACall;
  FCallF := F;
  FArgCats := nil;
  FArgTys := nil;
  try
    Result := OfExpr(F, ACallee, ArgCount(ACall), R);
  finally
    FCall := SavedCall;
    FCallF := SavedF;
    FArgCats := SavedCats;
    FArgTys := SavedTys;
  end;
end;

{ The kind of value of a type: a built-in's, an alias's of a built-in, or
  'named' (a class, record, interface or enumeration). }
function TResolver.TyCategory(ATy: TTy): string;
var
  TR: TSyntaxNode;
  Toks: TList<TSyntaxNode>;
begin
  Result := '';
  if (ATy = nil) or (ATy.Kind <> tyNamed) or (ATy.Decl.Node = nil) then
    Exit;
  TR := ATy.Decl.Node.Child(skTypeRef);
  if (StructOf(ATy.Decl.Node) = nil) and (TR <> nil) then
  begin
    Toks := Tokens(TR);
    if (Toks.Count = 1) and (BuiltinCategory(Toks[0].Text()) <> '') then
      Exit(BuiltinCategory(Toks[0].Text()));
  end;
  Result := 'named';
end;

function TResolver.TokCategory(AToks: TList<TSyntaxNode>; F: TParsedFile; AOffset: Int; ABind: TBindings;
  out ATy: TTy): string;
begin
  ATy := nil;
  Result := '';
  if (AToks = nil) or (AToks.Count = 0) then
    Exit;
  if (AToks.Count = 1) and (BuiltinCategory(AToks[0].Text()) <> '') then
    Exit(BuiltinCategory(AToks[0].Text()));
  ATy := TyOfToks(AToks, F, AOffset, ABind);
  Result := TyCategory(ATy);
end;

{ The kind of value a declaration found holds. }
function TResolver.FoundCategory(const R: TFound; out ATy: TTy): string;
begin
  ATy := nil;
  Result := '';
  if not R.Ok or R.IsUnit then
    Exit;
  if R.ValueCat <> '' then
    Exit(R.ValueCat);
  if R.TypeToks <> nil then
    Exit(TokCategory(R.TypeToks, R.F, R.Offset, R.Bind, ATy));
  if R.IsType or (R.Ty <> nil) then
  begin
    ATy := ValueTy(R);
    Exit(TyCategory(ATy));
  end;
  if R.Infer <> nil then
    Exit(ExprCategory(R.F, R.Infer, ATy));
  ATy := ValueTy(R);
  Result := TyCategory(ATy);
end;

{ The kind of value an argument is: a literal's, an operator's result,
  or what the names and calls in it are declared as. }
function TResolver.ExprCategory(F: TParsedFile; AExpr: TSyntaxNode; out ATy: TTy): string;
var
  Toks: TList<TSyntaxNode>;
  T, Left, Right, C, Callee: TSyntaxNode;
  R: TFound;
  L, Rt: string;
  LTy, RTy: TTy;
begin
  ATy := nil;
  Result := '';
  if (AExpr = nil) or (FDepth > 48) then
    Exit;
  FDepth := FDepth + 1;
  try
    case AExpr.Kind() of
      skLiteral:
        begin
          Toks := OwnTokens(AExpr);
          if Toks.Count = 0 then
            Exit;
          T := Toks[0];
          case T.Kind() of
            skString, skTextBlock: Result := 'string';
            skKwNil: Result := 'nil';
            skNumber:
              if (Pos('.', T.Text()) >= 0) or
                ((Length(T.Text()) > 0) and (T.Text()[0] <> Ord('$')) and
                ((Pos('e', T.Text()) >= 0) or (Pos('E', T.Text()) >= 0))) then
                Result := 'float'
              else
                Result := 'int';
          end;
        end;
      skParenExpr:
        Result := ExprCategory(F, FirstNode(AExpr), ATy);
      skUnaryExpr:
        begin
          Toks := OwnTokens(AExpr);
          if (Toks.Count > 0) and (Toks[0].Kind() = skAt) then
            Exit('pointer');
          Result := ExprCategory(F, FirstNode(AExpr), ATy);
        end;
      skBinaryExpr:
        begin
          Toks := OwnTokens(AExpr);
          if Toks.Count = 0 then
            Exit;
          case Toks[0].Kind() of
            skEq, skNotEq, skLt, skGt, skLe, skGe, skKwIn, skKwIs:
              Exit('bool');
            skKwAs:
              begin
                ATy := TypeOfExpr(F, AExpr);
                Exit(TyCategory(ATy));
              end;
            skSlash:
              Exit('float');
            skKwDiv, skKwMod, skKwShl, skKwShr, skKwSar:
              Exit('int');
          end;
          Left := nil;
          Right := nil;
          for C in AExpr.Children() do
            if not C.IsToken() then
            begin
              if Left = nil then
                Left := C
              else
                Right := C;
            end;
          L := ExprCategory(F, Left, LTy);
          Rt := ExprCategory(F, Right, RTy);
          if (L = 'named') or (Rt = 'named') then
          begin
            { A record's class operator. }
            ATy := TypeOfExpr(F, AExpr);
            Exit(TyCategory(ATy));
          end;
          if (L = 'string') or (Rt = 'string') then
            Exit('string');
          if (L = 'float') or (Rt = 'float') then
            Exit('float');
          if (L = Rt) then
            Exit(L);
          if L = '' then
            Exit(Rt);
          Result := L;
        end;
      skNameRef:
        if OfExpr(F, AExpr, -1, R) then
          Result := FoundCategory(R, ATy)
        else if (FirstIdent(AExpr) <> nil) and
          (SameText(FirstIdent(AExpr).Text(), 'True') or SameText(FirstIdent(AExpr).Text(), 'False')) then
          Result := 'bool';
      skMemberExpr:
        if OfExpr(F, AExpr, -1, R) then
          Result := FoundCategory(R, ATy);
      skCallExpr:
        begin
          Callee := FirstNode(AExpr);
          if Callee = nil then
            Exit;
          if OfCall(F, AExpr, Callee, R) then
            Result := FoundCategory(R, ATy)
          else if (Callee.Kind() = skNameRef) and (FirstIdent(Callee) <> nil) then
            { A typecast to a built-in type: Int(X). }
            Result := BuiltinCategory(FirstIdent(Callee).Text());
          { A typecast to a declared type is that type. }
          if R.Ok and R.IsType then
          begin
            ATy := ValueTy(R);
            Result := TyCategory(ATy);
          end;
        end;
      skIndexExpr, skDerefExpr:
        begin
          ATy := TypeOfExpr(F, AExpr);
          Result := TyCategory(ATy);
        end;
    end;
  finally
    FDepth := FDepth - 1;
  end;
end;

{ Whether ATy is AAncestor or descends from it. }
function TResolver.Descends(ATy, AAncestor: TTy): Boolean;
var
  T: TTy;
  Steps: Int;
begin
  Result := False;
  T := ATy;
  Steps := 0;
  while (T <> nil) and (T.Kind = tyNamed) and (Steps < 32) do
  begin
    if SameText(T.Decl.F.Path, AAncestor.Decl.F.Path) and (T.Decl.Offset = AAncestor.Decl.Offset) then
      Exit(True);
    T := ParentTy(T);
    Steps := Steps + 1;
  end;
end;

{ How well the current call's arguments suit AHeader's parameters (in F,
  with ABind for a generic type's): the sum of each argument's Suits, or
  -1 when one cannot be passed. }
function TResolver.ArgsScore(AHeader: TSyntaxNode; F: TParsedFile; ABind: TBindings): Int;
var
  Args: TList<TSyntaxNode>;
  Params: TList<TList<TSyntaxNode>>;
  I, One: Int;
  Cat, PCat: string;
  Ty, PTy: TTy;
  Call: TSyntaxNode;
  CallF: TParsedFile;
begin
  Result := 0;
  if (FCall = nil) or (FDepth > 40) then
    Exit;
  Call := FCall;
  CallF := FCallF;
  { The arguments' kinds, once per call; worked out outside it. }
  if FArgCats = nil then
  begin
    FArgCats := TList<string>.Create();
    FArgTys := TList<TTy>.Create();
    Args := ArgNodes(Call);
    FCall := nil;
    try
      for I := 0 to Args.Count - 1 do
      begin
        Cat := ExprCategory(CallF, Args[I], Ty);
        FArgCats.Add(Cat);
        FArgTys.Add(Ty);
      end;
    finally
      FCall := Call;
    end;
  end;
  Params := ParamTypeList(AHeader);
  FCall := nil;
  try
    for I := 0 to FArgCats.Count - 1 do
    begin
      if I >= Params.Count then
        Exit(-1);
      PCat := TokCategory(Params[I], F, AHeader.Start(), ABind, PTy);
      One := Suits(PCat, PTy, FArgCats[I], FArgTys[I],
        (PCat = 'named') and (FArgCats[I] = 'named') and Descends(FArgTys[I], PTy));
      if One < 0 then
        Exit(-1);
      Result := Result + One;
    end;
  finally
    FCall := Call;
  end;
end;

{ inherited Name(...) in a method: the member of the method's class's
  ancestor (the method's own name when none is written), its arguments
  choosing the overload. }
function TResolver.OfInherited(F: TParsedFile; AExpr: TSyntaxNode; out R: TFound): Boolean;
var
  N, H, Nm, Tok: TSyntaxNode;
  Q, Name: string;
  Cls: TFound;
  Parent: TTy;
  SavedCall: TSyntaxNode;
  SavedF: TParsedFile;
  SavedCats: TList<string>;
  SavedTys: TList<TTy>;
  Args: Int;
begin
  R := NotFound();
  Result := False;
  N := AExpr.Parent();
  Q := '';
  Nm := nil;
  while (N <> nil) and (Q = '') do
  begin
    if N.Kind() = skRoutineDecl then
    begin
      H := N.Child(skRoutineHeader);
      if H <> nil then
        Nm := HeaderName(H, Q);
    end;
    N := N.Parent();
  end;
  if (Q = '') or (Nm = nil) or not TypeNamed(F, AExpr.Start(), Q, Cls) then
    Exit;
  Tok := AExpr.TokenOf(skIdent);
  if Tok <> nil then
    Name := Tok.Text()
  else
    Name := Nm.Text();
  Parent := ParentTy(Named(Cls, nil));
  if Parent = nil then
    Exit;
  Args := -1;
  if AExpr.Child(skArgList) <> nil then
    Args := ArgCount(AExpr);
  SavedCall := FCall;
  SavedF := FCallF;
  SavedCats := FArgCats;
  SavedTys := FArgTys;
  if Args >= 0 then
  begin
    FCall := AExpr;
    FCallF := F;
    FArgCats := nil;
    FArgTys := nil;
  end;
  try
    Result := Member(Parent, Name, Args, R);
  finally
    FCall := SavedCall;
    FCallF := SavedF;
    FArgCats := SavedCats;
    FArgTys := SavedTys;
  end;
end;

{ --- names ---------------------------------------------------------------- }

{ The declaration a name refers to at node AAt; AArgs is the number of
  arguments when it is called (-1 when it is not). }
function TResolver.Plain(F: TParsedFile; AAt: TSyntaxNode; const AName: string; AArgs: Int;
  out R: TFound): Boolean;
var
  N, Block, C, D, H, Nm, E: TSyntaxNode;
  Q: string;
  Ty: TList<TSyntaxNode>;
  Names, Toks: TList<TSyntaxNode>;
  Cls: TFound;
  I: Int;
begin
  R := NotFound();
  N := AAt;
  while N <> nil do
  begin
    if (N.Kind() = skRoutineDecl) or (N.Kind() = skAnonMethod) then
    begin
      H := N.Child(skRoutineHeader);
      { Parameters. }
      if H <> nil then
        D := ParamNamed(H.Child(skParamList), AName, Ty)
      else
        D := ParamNamed(N.Child(skParamList), AName, Ty);
      if D <> nil then
      begin
        R := FoundAt(F, D);
        R.TypeToks := Ty;
        Exit(True);
      end;
      { Locals and nested routines. }
      Block := N.Child(skBlock);
      if (Block <> nil) and InSection(F, Block, AName, AArgs, R) then
        Exit(True);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        { Result, and the routine itself. }
        if SameText(AName, 'Result') and (H.Child(skTypeRef) <> nil) then
        begin
          R := FoundAt(F, Nm);
          R.TypeToks := TypeTokens(H.Child(skTypeRef));
          Exit(True);
        end;
        if (Nm <> nil) and (Q = '') and SameText(Nm.Text(), AName) then
        begin
          R := FoundAt(F, Nm);
          R.TypeToks := TypeTokens(H.Child(skTypeRef));
          Exit(True);
        end;
        { A method's class: Self, and its members. }
        if (Q <> '') and TypeNamed(F, N.Start(), Q, Cls) then
        begin
          if SameText(AName, 'Self') then
          begin
            R := Cls;
            Exit(True);
          end;
          if Member(Named(Cls, nil), AName, AArgs, R) then
            Exit(True);
        end;
      end;
    end;
    { A lambda's parameters: (A, B) -> ..., or X -> ... }
    if N.Kind() = skLambda then
    begin
      for C in N.Children() do
      begin
        if C.IsToken() and (C.Kind() = skArrow) then
          Break;
        if C.IsToken() and (C.Kind() = skIdent) and SameText(C.Text(), AName) then
        begin
          R := FoundAt(F, C);
          Exit(True);
        end;
        if (C.Kind() = skNameRef) and (FirstIdent(C) <> nil) and SameText(FirstIdent(C).Text(), AName) then
        begin
          R := FoundAt(F, FirstIdent(C));
          Exit(True);
        end;
      end;
    end;
    { An anonymous function's Result. }
    if (N.Kind() = skAnonMethod) and SameText(AName, 'Result') and (N.Child(skTypeRef) <> nil) then
    begin
      R := FoundAt(F, OwnTokens(N)[0]);
      R.TypeToks := TypeTokens(N.Child(skTypeRef));
      Exit(True);
    end;
    { Inline var statements earlier in a compound statement. }
    if N.Kind() = skCompoundStatement then
      for C in N.Children() do
        if (C.Kind() = skVarStatement) and (C.Start() < AAt.Start()) then
        begin
          Names := DeclaredNames(C);
          for D in Names do
            if SameText(D.Text(), AName) then
            begin
              R := FoundAt(F, D);
              R.TypeToks := TypeTokens(C.Child(skTypeRef));
              if R.TypeToks = nil then
                for E in C.Children() do
                  if not E.IsToken() and (E.Kind() <> skTypeRef) then
                    R.Infer := E;
              Exit(True);
            end;
        end;
    { on E: T do }
    if N.Kind() = skExceptHandler then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 2) and (Toks[2].Kind() = skColon) and SameText(Toks[1].Text(), AName) then
      begin
        R := FoundAt(F, Toks[1]);
        for C in N.Children() do
          if not C.IsToken() then
          begin
            R.TypeToks := Tokens(C);
            Break;
          end;
        Exit(True);
      end;
    end;
    { for var X in E, for var I := A to B. }
    if N.Kind() = skForStatement then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 2) and (Toks[1].Kind() = skKwVar) and SameText(Toks[2].Text(), AName) then
      begin
        R := FoundAt(F, Toks[2]);
        R.TypeToks := TypeTokens(N.Child(skTypeRef));
        if (R.TypeToks = nil) and (Toks.Count > 3) and (Toks[3].Kind() = skKwIn) then
          for I := 0 to N.Children().Count - 1 do
            if not N.Children()[I].IsToken() and (N.Children()[I].Start() > Toks[3].Start()) then
            begin
              R.ElemOf := N.Children()[I];
              Break;
            end;
        Exit(True);
      end;
    end;
    N := N.Parent();
  end;
  if InUnit(F, AName, False, AArgs, R) then
    Exit(True);
  { A used unit's declarations, then a unit's own name. }
  Result := InUsedUnits(F, AAt.Start(), AName, AArgs, R);
  if not Result then
  begin
    if FileOfUnit(F.Path, AName) <> nil then
      Result := InUnit(FileOfUnit(F.Path, AName), AName, True, -1, R) and R.IsUnit;
  end;
end;

{ What an expression designates: a name, or a member chain. }
function TResolver.OfExpr(F: TParsedFile; AExpr: TSyntaxNode; AArgs: Int; out R: TFound): Boolean;
var
  Inner, NameTok, C: TSyntaxNode;
  Owner: TFound;
begin
  R := NotFound();
  case AExpr.Kind() of
    skNameRef:
      Exit(Plain(F, AExpr, FirstIdent(AExpr).Text(), AArgs, R));
    skGenericRef:
      Exit((FirstIdent(AExpr) <> nil) and Plain(F, AExpr, FirstIdent(AExpr).Text(), -1, R));
    skCallExpr:
      begin
        Inner := FirstNode(AExpr);
        Exit((Inner <> nil) and OfCall(F, AExpr, Inner, R));
      end;
    skParenExpr, skIndexExpr, skDerefExpr:
      begin
        Inner := FirstNode(AExpr);
        Exit((Inner <> nil) and OfExpr(F, Inner, -1, R));
      end;
    skInheritedExpr:
      Exit(OfInherited(F, AExpr, R));
    skMemberExpr:
      begin
        Inner := nil;
        NameTok := nil;
        for C in AExpr.Children() do
          if not C.IsToken() and (Inner = nil) then
            Inner := C
          else if C.IsToken() and ((C.Kind() = skIdent) or IsKeyword(C.Kind())) then
            NameTok := C;
        if (Inner = nil) or (NameTok = nil) then
          Exit(False);
        { unit.Name }
        if (Inner.Kind() in [skNameRef, skMemberExpr]) and OfExpr(F, Inner, -1, Owner) and Owner.IsUnit then
          Exit(InUnit(Owner.F, NameTok.Text(), True, AArgs, R));
        Exit(Member(TypeOfExpr(F, Inner), NameTok.Text(), AArgs, R));
      end;
  end;
  Result := False;
end;

function FindWith(Rs: TResolver; const APath, AText: string; AOffset: Int): TDeclTarget;
var
  F: TParsedFile;
  Tok, P, Up: TSyntaxNode;
  R: TFound;
  Ok: Boolean;
  Args: Int;
  Q: string;
  TD: TSyntaxNode;
  Cls: TFound;
begin
  Result.Found := False;
  Result.Path := '';
  Result.Offset := -1;
  F := Rs.Load(APath, AText);
  Tok := F.Root.TokenAt(AOffset);
  if ((Tok = nil) or (Tok.Kind() <> skIdent)) and (AOffset > 0) then
    Tok := F.Root.TokenAt(AOffset - 1);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit;
  P := Tok.Parent();
  if P = nil then
    Exit;
  if P.Kind() = skInheritedExpr then
    Ok := Rs.OfExpr(F, P, -1, R)
  else if (P.Kind() = skNameRef) or (P.Kind() = skMemberExpr) then
  begin
    { A called name: the overload for its arguments. }
    Args := -1;
    Up := P.Parent();
    if (Up <> nil) and (Up.Kind() = skCallExpr) and (FirstNode(Up) = P) then
      Ok := Rs.OfCall(F, Up, P, R)
    else
      Ok := Rs.OfExpr(F, P, Args, R);
  end
  else if ((P.Kind() in [skFieldDecl, skVarDecl, skConstDecl, skTypeDecl, skPropertyDecl, skVarStatement]) and
    (DeclaredNames(P).IndexOf(Tok) >= 0)) or
    ((P.Kind() = skRoutineHeader) and (P.Parent() <> nil) and (P.Parent().Kind() = skMethodDecl) and
    (HeaderName(P, Q) <> nil) and (HeaderName(P, Q).Start() = Tok.Start())) then
  begin
    { The name a declaration declares is that declaration. }
    Result.Found := True;
    Result.Path := F.Path;
    Result.Offset := Tok.Start();
    Exit;
  end
  else
  begin
    Ok := False;
    { A property's accessors (read FCount write SetCount): members of its
      class. }
    if P.Kind() = skPropertyDecl then
    begin
      TD := P.Parent();
      while (TD <> nil) and (TD.Kind() <> skTypeDecl) do
        TD := TD.Parent();
      if (TD <> nil) and (FirstIdent(TD) <> nil) and Rs.TypeNamed(F, TD.Start(), FirstIdent(TD).Text(), Cls) then
        Ok := Rs.Member(Rs.Named(Cls, nil), Tok.Text(), -1, R);
    end;
    { A name in a declaration, a type reference, a uses clause. }
    if not Ok then
      Ok := Rs.Plain(F, Tok, Tok.Text(), -1, R);
  end;
  if Ok and R.Ok then
  begin
    Result.Found := True;
    Result.Path := R.F.Path;
    Result.Offset := R.Offset;
  end;
end;

{ --- completion ------------------------------------------------------------ }

function IsWordToken(N: TSyntaxNode): Boolean;
begin
  Result := (N.Kind() = skIdent) or IsKeyword(N.Kind());
end;

{ Tokens as code is written: a space between words, after , ; : and
  around =. }
function JoinTokens(AToks: TList<TSyntaxNode>): string;
var
  I: Int;
  K: TSyntaxKind;
begin
  Result := '';
  if AToks = nil then
    Exit;
  for I := 0 to AToks.Count - 1 do
  begin
    K := AToks[I].Kind();
    if I > 0 then
      if (IsWordToken(AToks[I - 1]) and IsWordToken(AToks[I])) or
        (AToks[I - 1].Kind() in [skComma, skSemi, skColon, skEq]) or (K = skEq) then
        Result := Result + ' ';
    Result := Result + AToks[I].Text();
  end;
end;

{ A routine header's parameters and result: (A: Int): string. }
function RoutineDetail(AHeader: TSyntaxNode): string;
begin
  Result := '';
  if AHeader.Child(skParamList) <> nil then
    Result := JoinTokens(Tokens(AHeader.Child(skParamList)));
  if AHeader.Child(skTypeRef) <> nil then
    Result := Result + ': ' + JoinTokens(Tokens(AHeader.Child(skTypeRef)));
end;

function TakesArgs(AHeader: TSyntaxNode): Boolean;
var
  Lo, Hi: Int;
begin
  Arity(AHeader, Lo, Hi);
  Result := Hi > 0;
end;

function TypeDetail(ADecl: TSyntaxNode): string;
var
  TR: TSyntaxNode;
begin
  if ADecl.Child(skClassType) <> nil then
    Exit('class');
  if ADecl.Child(skRecordType) <> nil then
    Exit('record');
  if ADecl.Child(skInterfaceType) <> nil then
    Exit('interface');
  TR := ADecl.Child(skTypeRef);
  if TR = nil then
    Exit('');
  Result := '= ' + JoinTokens(Tokens(TR));
  if Length(Result) > 60 then
    Result := Copy(Result, 0, 57) + '...';
end;

function TypeSuffix(ATypeRef: TSyntaxNode): string;
begin
  Result := '';
  if (ATypeRef <> nil) and (Tokens(ATypeRef).Count > 0) then
    Result := ': ' + JoinTokens(Tokens(ATypeRef));
end;

procedure TResolver.AddName(const AName, ADetail: string; AKind: TNameKind; AParams: Boolean);
var
  Key: string;
  It: TNameItem;
begin
  if AName = '' then
    Exit;
  Key := LowerCase(AName) + '|' + ADetail;
  if FSeen.ContainsKey(Key) then
    Exit;
  FSeen[Key] := True;
  It.Name := AName;
  It.Detail := ADetail;
  It.Kind := AKind;
  It.Params := AParams;
  FItems.Add(It);
end;

{ A section's declarations (as InSectionPass looks them up); vars are
  locals when ALocal. }
procedure TResolver.CollectSection(ASection: TSyntaxNode; ALocal: Boolean);
var
  C, D, N, H, TR: TSyntaxNode;
  Q: string;
begin
  for C in ASection.Children() do
    case C.Kind() of
      skTypeSection:
        for D in C.Children() do
          if (D.Kind() = skTypeDecl) and not IsForward(D) then
          begin
            N := FirstIdent(D);
            if N = nil then
              Continue;
            AddName(N.Text(), TypeDetail(D), nkType, False);
            TR := D.Child(skTypeRef);
            if (TR <> nil) and (FirstNode(TR) = nil) and (OwnTokens(TR).Count > 0) and
              (OwnTokens(TR)[0].Kind() = skLParen) then
              for H in TR.Children() do
                if H.IsToken() and (H.Kind() = skIdent) then
                  AddName(H.Text(), ': ' + N.Text(), nkEnumMember, False);
          end;
      skConstSection:
        for D in C.Children() do
          if D.Kind() = skConstDecl then
            for N in DeclaredNames(D) do
              AddName(N.Text(), TypeSuffix(D.Child(skTypeRef)), nkConstant, False);
      skVarSection:
        for D in C.Children() do
          if D.Kind() = skVarDecl then
            for N in DeclaredNames(D) do
              if ALocal then
                AddName(N.Text(), TypeSuffix(D.Child(skTypeRef)), nkLocal, False)
              else
                AddName(N.Text(), TypeSuffix(D.Child(skTypeRef)), nkVariable, False);
      skRoutineDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if (N <> nil) and (Q = '') then
              AddName(N.Text(), RoutineDetail(H), nkRoutine, TakesArgs(H));
          end;
        end;
    end;
end;

procedure TResolver.CollectUnit(F: TParsedFile; AInterfaceOnly: Boolean);
var
  Sec: TSyntaxNode;
begin
  Sec := F.Root.Child(skInterfaceSection);
  if Sec <> nil then
    CollectSection(Sec, False);
  if AInterfaceOnly then
    Exit;
  Sec := F.Root.Child(skImplementationSection);
  if Sec <> nil then
    CollectSection(Sec, False);
  CollectSection(F.Root, False);
end;

{ A used unit's interface names, kept with its tree (trees are immutable
  and parsed units are kept while their text is the same): completion in
  a file that uses sixty units walks them once. }
type
  TUnitNames = record
    Tree: TGreen;
    Items: TNameItems;
  end;

var
  GUnitNames: TDictionary<string, TUnitNames>;

procedure TResolver.CollectInterface(F: TParsedFile);
var
  Key: string;
  E: TUnitNames;
  Items, SavedItems: TNameItems;
  SavedSeen: TDictionary<string, Boolean>;
  It: TNameItem;
begin
  Key := LowerCase(F.Path);
  Items := nil;
  GParsedLock.Enter();
  try
    if GUnitNames.TryGetValue(Key, E) and (E.Tree = F.Root.Green) then
      Items := E.Items;
  finally
    GParsedLock.Leave();
  end;
  if Items = nil then
  begin
    SavedItems := FItems;
    SavedSeen := FSeen;
    FItems := TNameItems.Create();
    FSeen := TDictionary<string, Boolean>.Create();
    try
      CollectUnit(F, True);
      Items := FItems;
    finally
      FItems := SavedItems;
      FSeen := SavedSeen;
    end;
    E.Tree := F.Root.Green;
    E.Items := Items;
    GParsedLock.Enter();
    try
      { One entry for each parsed unit at most. }
      if GUnitNames.Count > ParseCacheSize then
        GUnitNames.Clear();
      GUnitNames[Key] := E;
    finally
      GParsedLock.Leave();
    end;
  end;
  for It in Items do
    AddName(It.Name, It.Detail, It.Kind, It.Params);
end;

{ The members of ATy and its ancestors (as MemberPass looks them up). }
procedure TResolver.CollectMembers(ATy: TTy);
var
  Struct, C, N, H: TSyntaxNode;
  Q: string;
  Indexed: Boolean;
  PropTy: TList<TSyntaxNode>;
  Parent: TTy;
begin
  if (ATy = nil) or (FDepth > 32) then
    Exit;
  if ATy.Kind = tyPointer then
  begin
    CollectMembers(ATy.Elem);
    Exit;
  end;
  if ATy.Kind <> tyNamed then
    Exit;
  Struct := StructOf(ATy.Decl.Node);
  if Struct = nil then
    Exit;
  for C in Struct.Children() do
    case C.Kind() of
      skFieldDecl:
        for N in DeclaredNames(C) do
          AddName(N.Text(), TypeSuffix(C.Child(skTypeRef)), nkField, False);
      skMethodDecl:
        begin
          H := C.Child(skRoutineHeader);
          if H <> nil then
          begin
            N := HeaderName(H, Q);
            if N <> nil then
              AddName(N.Text(), RoutineDetail(H), nkMethod, TakesArgs(H));
          end;
        end;
      skPropertyDecl:
        begin
          PropTy := PropertyParts(C, N, Indexed);
          if N <> nil then
          begin
            if PropTy <> nil then
              AddName(N.Text(), ': ' + JoinTokens(PropTy), nkProperty, False)
            else
              AddName(N.Text(), '', nkProperty, False);
          end;
        end;
      skVarSection, skConstSection, skTypeSection:
        CollectSection(Struct, False);
    end;
  Parent := ParentTy(ATy);
  if Parent <> nil then
  begin
    FDepth := FDepth + 1;
    try
      CollectMembers(Parent);
    finally
      FDepth := FDepth - 1;
    end;
  end;
end;

{ A parameter list's names with their types' text. }
procedure CollectParams(Rs: TResolver; AParams: TSyntaxNode);
var
  C: TSyntaxNode;
  Pending, Ty: TList<TSyntaxNode>;
  InType: Boolean;
  I: Int;
begin
  if AParams = nil then
    Exit;
  Pending := TList<TSyntaxNode>.Create();
  Ty := TList<TSyntaxNode>.Create();
  InType := False;
  for C in Tokens(AParams) do
  begin
    if (C.Kind() = skSemi) or ((C.Kind() = skRParen) and (C.Parent() = AParams)) then
    begin
      for I := 0 to Pending.Count - 1 do
        if Ty.Count > 0 then
          Rs.AddName(Pending[I].Text(), ': ' + JoinTokens(Ty), nkParameter, False)
        else
          Rs.AddName(Pending[I].Text(), '', nkParameter, False);
      Pending.Clear();
      Ty := TList<TSyntaxNode>.Create();
      InType := False;
    end
    else if C.Kind() = skColon then
      InType := True
    else if InType then
    begin
      if C.Kind() = skEq then
        InType := False
      else
        Ty.Add(C);
    end
    else if C.Kind() = skIdent then
      Pending.Add(C);
  end;
end;

{ The names a plain identifier at AAt could be (as Plain looks them up). }
procedure TResolver.CollectPlain(F: TParsedFile; AAt: TSyntaxNode);
var
  N, Block, C, D, H, Nm: TSyntaxNode;
  Q, U: string;
  Cls: TFound;
  Toks: TList<TSyntaxNode>;
  Units: TList<string>;
  I: Int;
  Uf: TParsedFile;
begin
  N := AAt;
  while N <> nil do
  begin
    if (N.Kind() = skRoutineDecl) or (N.Kind() = skAnonMethod) then
    begin
      H := N.Child(skRoutineHeader);
      if H <> nil then
        CollectParams(Self, H.Child(skParamList))
      else
        CollectParams(Self, N.Child(skParamList));
      Block := N.Child(skBlock);
      if Block <> nil then
        CollectSection(Block, True);
      if (H <> nil) and (H.Child(skTypeRef) <> nil) then
        AddName('Result', TypeSuffix(H.Child(skTypeRef)), nkLocal, False);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        if (Q <> '') and TypeNamed(F, N.Start(), Q, Cls) then
        begin
          AddName('Self', ': ' + Q, nkLocal, False);
          CollectMembers(Named(Cls, nil));
        end;
      end;
    end;
    if N.Kind() = skLambda then
      for C in N.Children() do
      begin
        if C.IsToken() and (C.Kind() = skArrow) then
          Break;
        if C.IsToken() and (C.Kind() = skIdent) then
          AddName(C.Text(), '', nkParameter, False)
        else if (C.Kind() = skNameRef) and (FirstIdent(C) <> nil) then
          AddName(FirstIdent(C).Text(), '', nkParameter, False);
      end;
    if N.Kind() = skCompoundStatement then
      for C in N.Children() do
        if (C.Kind() = skVarStatement) and (C.Start() < AAt.Start()) then
          for D in DeclaredNames(C) do
            AddName(D.Text(), TypeSuffix(C.Child(skTypeRef)), nkLocal, False);
    if N.Kind() = skExceptHandler then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 2) and (Toks[2].Kind() = skColon) then
        AddName(Toks[1].Text(), '', nkLocal, False);
    end;
    if N.Kind() = skForStatement then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 2) and (Toks[1].Kind() = skKwVar) then
        AddName(Toks[2].Text(), TypeSuffix(N.Child(skTypeRef)), nkLocal, False);
    end;
    N := N.Parent();
  end;
  CollectUnit(F, False);
  Units := UsedUnits(F, True, AAt.Start());
  for I := Units.Count - 1 downto 0 do
  begin
    Uf := FileOfUnit(F.Path, Units[I]);
    if Uf <> nil then
      CollectInterface(Uf);
  end;
  for U in Units do
    AddName(U, '', nkUnit, False);
end;

function VisibleNames(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  out AMembers: Boolean): TNameItems;
begin
  Result := VisibleNamesIn(APath, AText, CachedParse(APath, AText), AOffset, AUnits, AMembers);
end;

function VisibleNamesIn(const APath, AText: string; ARoot: TGreen; AOffset: Int; AUnits: TUnitSourceFunc;
  out AMembers: Boolean): TNameItems;
var
  Rs: TResolver;
  F: TParsedFile;
  Tok, P, Inner, C: TSyntaxNode;
  Owner: TFound;
begin
  AMembers := False;
  Result := nil;
  Rs := TResolver.Create(AUnits);
  F := Rs.LoadTree(APath, AText, ARoot);
  Tok := F.Root.TokenAt(AOffset);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit;
  Rs.FItems := TNameItems.Create();
  Rs.FSeen := TDictionary<string, Boolean>.Create();
  Result := Rs.FItems;
  P := Tok.Parent();
  if (P <> nil) and (P.Kind() = skMemberExpr) then
  begin
    Inner := nil;
    for C in P.Children() do
      if not C.IsToken() then
      begin
        Inner := C;
        Break;
      end;
    if (Inner <> nil) and (Inner.EndOffset() <= Tok.Start()) then
    begin
      AMembers := True;
      if (Inner.Kind() in [skNameRef, skMemberExpr]) and Rs.OfExpr(F, Inner, -1, Owner) and Owner.IsUnit then
        Rs.CollectInterface(Owner.F)
      else
        Rs.CollectMembers(Rs.TypeOfExpr(F, Inner));
      Exit;
    end;
  end;
  Rs.CollectPlain(F, Tok);
end;

{ --- Smart completion ------------------------------------------------------------ }

{ The last child node (not a token) of N, or nil. }
function LastNode(N: TSyntaxNode): TSyntaxNode;
var
  C: TSyntaxNode;
begin
  Result := nil;
  for C in N.Children() do
    if not C.IsToken() then
      Result := C;
end;

function TResolver.ExpectedOf(F: TParsedFile; AExpr: TSyntaxNode; out ATy: TTy): string;
var
  P, Other, C, N, H, Call, Callee: TSyntaxNode;
  Toks: TList<TSyntaxNode>;
  Params: TList<TList<TSyntaxNode>>;
  R: TFound;
  I: Int;
begin
  ATy := nil;
  Result := '';
  P := AExpr.Parent();
  if (P = nil) or (FDepth > 16) then
    Exit;
  case P.Kind() of
    skAssignment:
      if FirstNode(P) <> AExpr then
        Result := ExprCategory(F, FirstNode(P), ATy);
    skVarStatement:
      if P.Child(skTypeRef) <> nil then
        Result := TokCategory(TypeTokens(P.Child(skTypeRef)), F, P.Start(), nil, ATy);
    skIfStatement, skWhileStatement:
      if FirstNode(P) = AExpr then
        Result := 'bool';
    skRepeatStatement:
      if LastNode(P) = AExpr then
        Result := 'bool';
    skParenExpr:
      begin
        FDepth := FDepth + 1;
        try
          Result := ExpectedOf(F, P, ATy);
        finally
          FDepth := FDepth - 1;
        end;
      end;
    skUnaryExpr:
      begin
        Toks := OwnTokens(P);
        if (Toks.Count > 0) and (Toks[0].Kind() = skKwNot) then
        begin
          FDepth := FDepth + 1;
          try
            Result := ExpectedOf(F, P, ATy);
          finally
            FDepth := FDepth - 1;
          end;
          if Result = '' then
            Result := 'bool';
        end;
      end;
    skBinaryExpr:
      begin
        { The other side's type, as a comparison or arithmetic takes. }
        Toks := OwnTokens(P);
        if (Toks.Count = 0) or (Toks[0].Kind() in [skKwIn, skKwIs, skKwAs, skKwShl, skKwShr]) then
          Exit;
        Other := nil;
        for C in P.Children() do
          if not C.IsToken() and (C <> AExpr) then
            Other := C;
        if Other <> nil then
          Result := ExprCategory(F, Other, ATy);
      end;
    skExitStatement:
      begin
        N := P.Parent();
        while (N <> nil) and (N.Kind() <> skRoutineDecl) and (N.Kind() <> skAnonMethod) do
          N := N.Parent();
        if N = nil then
          Exit;
        H := N.Child(skRoutineHeader);
        if H = nil then
          H := N;
        if H.Child(skTypeRef) <> nil then
          Result := TokCategory(TypeTokens(H.Child(skTypeRef)), F, H.Start(), nil, ATy);
      end;
    skArgList:
      begin
        Call := P.Parent();
        if (Call = nil) or (Call.Kind() <> skCallExpr) then
          Exit;
        I := ArgNodes(Call).IndexOf(AExpr);
        Callee := FirstNode(Call);
        if (I < 0) or (Callee = nil) or not OfCall(F, Call, Callee, R) or (R.F = nil) then
          Exit;
        H := R.F.Root.TokenAt(R.Offset);
        while (H <> nil) and (H.Kind() <> skRoutineHeader) do
          H := H.Parent();
        if H = nil then
          Exit;
        Params := ParamTypeList(H);
        if (I < Params.Count) and (Params[I] <> nil) then
          Result := TokCategory(Params[I], R.F, H.Start(), R.Bind, ATy);
      end;
  end;
end;

{ How smart completion names the type expected. }
function ExpectedText(const ACat: string; ATy: TTy): string;
var
  T: TSyntaxNode;
begin
  if (ATy <> nil) and (ATy.Kind = tyNamed) and ATy.Decl.Ok and (ATy.Decl.F <> nil) then
  begin
    T := ATy.Decl.F.Root.TokenAt(ATy.Decl.Offset);
    if (T <> nil) and (T.Kind() = skIdent) then
      Exit(T.Text());
  end;
  if ACat = 'int' then
    Result := 'Int'
  else if ACat = 'float' then
    Result := 'Float64'
  else if ACat = 'bool' then
    Result := 'Boolean'
  else if ACat = 'pointer' then
    Result := 'Pointer'
  else
    Result := ACat;
end;

function NamedItem(const AName: string; AKind: TNameKind): TNameItem;
begin
  Result.Name := AName;
  Result.Detail := '';
  Result.Kind := AKind;
  Result.Params := False;
end;

function FittingNamesIn(const APath, AText: string; ARoot: TGreen; AOffset: Int; AUnits: TUnitSourceFunc;
  out AMembers: Boolean; out AExpected: string): TNameItems;
var
  Rs: TResolver;
  F: TParsedFile;
  Tok, Expr, Inner, C: TSyntaxNode;
  Owner, R: TFound;
  OwnerTy, ExpTy, Ty: TTy;
  ExpCat, Cat: string;
  All, Near: TNameItems;
  It: TNameItem;
  Seen: TDictionary<string, Boolean>;
  Found: Boolean;
  Score: Int;
begin
  AMembers := False;
  AExpected := '';
  Result := nil;
  Rs := TResolver.Create(AUnits);
  F := Rs.LoadTree(APath, AText, ARoot);
  Tok := F.Root.TokenAt(AOffset);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit;
  Rs.FItems := TNameItems.Create();
  Rs.FSeen := TDictionary<string, Boolean>.Create();
  Expr := Tok.Parent();
  if Expr = nil then
    Exit;
  OwnerTy := nil;
  if Expr.Kind() = skMemberExpr then
  begin
    Inner := FirstNode(Expr);
    if (Inner = nil) or (Inner.EndOffset() > Tok.Start()) then
      Exit;
    AMembers := True;
    if (Inner.Kind() in [skNameRef, skMemberExpr]) and Rs.OfExpr(F, Inner, -1, Owner) and Owner.IsUnit then
      Rs.CollectInterface(Owner.F)
    else
    begin
      OwnerTy := Rs.TypeOfExpr(F, Inner);
      Rs.CollectMembers(OwnerTy);
    end;
  end
  else
    Rs.CollectPlain(F, Tok);
  ExpCat := Rs.ExpectedOf(F, Expr, ExpTy);
  if (ExpCat = '') or ((ExpCat = 'named') and (ExpTy = nil)) then
    Exit;
  AExpected := ExpectedText(ExpCat, ExpTy);
  All := Rs.FItems;
  Result := TNameItems.Create();
  Near := TNameItems.Create();
  Seen := TDictionary<string, Boolean>.Create();
  for It in All do
  begin
    if (It.Kind in [nkKeyword, nkType, nkUnit]) or Seen.ContainsKey(LowerCase(It.Name)) then
      Continue;
    if OwnerTy <> nil then
      Found := Rs.Member(OwnerTy, It.Name, -1, R)
    else if AMembers then
      Found := Rs.InUnit(Owner.F, It.Name, True, -1, R)
    else
      Found := Rs.Plain(F, Tok, It.Name, -1, R);
    if not Found or R.IsType or R.IsUnit then
      Continue;
    Cat := Rs.FoundCategory(R, Ty);
    if (Cat = '') or ((Cat = 'named') and (Ty = nil)) then
      Continue;
    Score := Suits(ExpCat, ExpTy, Cat, Ty, (ExpCat = 'named') and (Cat = 'named') and Rs.Descends(Ty, ExpTy));
    if Score < 1 then
      Continue;
    Seen[LowerCase(It.Name)] := True;
    if Score >= 2 then
      Result.Add(It)
    else
      Near.Add(It);
  end;
  Result.AddRange(Near);
  if AMembers then
    Exit;
  if ExpCat = 'bool' then
  begin
    Result.Add(NamedItem('True', nkConstant));
    Result.Add(NamedItem('False', nkConstant));
  end
  else if (ExpCat = 'pointer') or ((ExpCat = 'named') and (ExpTy.Decl.Node <> nil) and
    ((ExpTy.Decl.Node.Child(skClassType) <> nil) or (ExpTy.Decl.Node.Child(skInterfaceType) <> nil))) then
    Result.Add(NamedItem('nil', nkKeyword));
end;

{ --- Parameter Info and Quick Documentation ------------------------------------ }

{ A parameter list's parameters, one by one, as written. }
function ParamTexts(AParams: TSyntaxNode): TList<string>;
var
  T, G, Names, Ty, Def: TList<TSyntaxNode>;
  Groups: TList<TList<TSyntaxNode>>;
  I, J, Last: Int;
  Modifier, P: string;
  Stage: Int;
begin
  Result := TList<string>.Create();
  if AParams = nil then
    Exit;
  T := Tokens(AParams);
  { Without the outer parentheses, in groups split at semicolons. }
  Groups := TList<TList<TSyntaxNode>>.Create();
  G := TList<TSyntaxNode>.Create();
  Last := T.Count - 1;
  if (Last >= 0) and (T[Last].Kind() = skRParen) then
    Last := Last - 1;
  I := 0;
  if (T.Count > 0) and (T[0].Kind() = skLParen) then
    I := 1;
  while I <= Last do
  begin
    if T[I].Kind() = skSemi then
    begin
      Groups.Add(G);
      G := TList<TSyntaxNode>.Create();
    end
    else
      G.Add(T[I]);
    I := I + 1;
  end;
  Groups.Add(G);
  for G in Groups do
  begin
    if G.Count = 0 then
      Continue;
    Modifier := '';
    Names := TList<TSyntaxNode>.Create();
    Ty := TList<TSyntaxNode>.Create();
    Def := TList<TSyntaxNode>.Create();
    Stage := 0;
    for J := 0 to G.Count - 1 do
      if (J = 0) and ((G[J].Kind() in [skKwConst, skKwVar, skKwOut]) or IsWord(G[J], 'constref')) then
        Modifier := G[J].Text() + ' '
      else if (Stage = 0) and (G[J].Kind() = skColon) then
        Stage := 1
      else if (Stage <= 1) and (G[J].Kind() = skEq) then
        Stage := 2
      else if Stage = 0 then
      begin
        if G[J].Kind() = skIdent then
          Names.Add(G[J]);
      end
      else if Stage = 1 then
        Ty.Add(G[J])
      else
        Def.Add(G[J]);
    for J := 0 to Names.Count - 1 do
    begin
      P := Modifier + Names[J].Text();
      if Ty.Count > 0 then
        P := P + ': ' + JoinTokens(Ty);
      if Def.Count > 0 then
        P := P + ' = ' + JoinTokens(Def);
      Result.Add(P);
    end;
  end;
end;

function SignatureOf(AHeader: TSyntaxNode): TSignature;
var
  Q: string;
  N: TSyntaxNode;
begin
  N := HeaderName(AHeader, Q);
  Result.Name := '';
  if N <> nil then
    Result.Name := N.Text();
  Result.Params := ParamTexts(AHeader.Child(skParamList));
  Result.ResultType := '';
  if AHeader.Child(skTypeRef) <> nil then
    Result.ResultType := JoinTokens(Tokens(AHeader.Child(skTypeRef)));
end;

{ The routine header whose name is at AOffset in F, or nil. }
function HeaderAt(F: TParsedFile; AOffset: Int): TSyntaxNode;
begin
  Result := F.Root.TokenAt(AOffset);
  while (Result <> nil) and (Result.Kind() <> skRoutineHeader) do
  begin
    if Result.Kind() in [skBlock, skParamList, skTypeDecl, skVarDecl, skConstDecl] then
      Exit(nil);
    Result := Result.Parent();
  end;
end;

{ --- Inlay hints ----------------------------------------------------------------- }

{ 0 not a literal; 1 a number or string; 2 True, False or nil. }
function LiteralKind(AArg: TSyntaxNode): Int;
var
  Toks: TList<TSyntaxNode>;
  N: TSyntaxNode;
begin
  Result := 0;
  case AArg.Kind() of
    skLiteral:
      begin
        Toks := OwnTokens(AArg);
        if (Toks.Count > 0) and (Toks[0].Kind() = skKwNil) then
          Result := 2
        else
          Result := 1;
      end;
    skUnaryExpr:
      begin
        Toks := OwnTokens(AArg);
        N := FirstNode(AArg);
        if (Toks.Count > 0) and ((Toks[0].Kind() = skMinus) or (Toks[0].Kind() = skPlus)) and (N <> nil) and
          (N.Kind() = skLiteral) then
          Result := 1;
      end;
    skNameRef:
      begin
        N := FirstIdent(AArg);
        if (N <> nil) and (SameText(N.Text(), 'True') or SameText(N.Text(), 'False')) then
          Result := 2;
      end;
  end;
end;

{ The name of a parameter written 'const AName: T = D'. }
function ParamName(const AParam: string): string;
var
  S: string;
  I: Int;
begin
  S := AParam;
  I := Pos(' ', S);
  if (I >= 0) and (Pos(':', S) > I) then
    S := Copy(S, I + 1, Length(S) - I - 1);
  I := 0;
  while (I < Length(S)) and (S[I] <> Ord(':')) and (S[I] <> Ord(' ')) and (S[I] <> Ord('=')) do
    I := I + 1;
  Result := Copy(S, 0, I);
end;

{ The calls in N that overlap AFrom..ATo, outer before inner. }
procedure CollectCalls(N: TSyntaxNode; AFrom, ATo: Int; ACalls: TList<TSyntaxNode>);
var
  C: TSyntaxNode;
begin
  if (N.EndOffset() <= AFrom) or (N.Start() >= ATo) then
    Exit;
  if N.Kind() = skCallExpr then
    ACalls.Add(N);
  for C in N.Children() do
    if not C.IsToken() then
      CollectCalls(C, AFrom, ATo, ACalls);
end;

function ParameterHints(const APath, AText: string; AFrom, ATo: Int; AUnits: TUnitSourceFunc): TList<TParameterHint>;
begin
  Result := ParameterHintsIn(APath, AText, CachedParse(APath, AText), AFrom, ATo, AUnits);
end;

function ParameterHintsIn(const APath, AText: string; ARoot: TGreen; AFrom, ATo: Int;
  AUnits: TUnitSourceFunc): TList<TParameterHint>;
var
  Rs: TResolver;
  F: TParsedFile;
  Calls, Args, Toks: TList<TSyntaxNode>;
  Call, Callee, H: TSyntaxNode;
  Kinds: TList<Int>;
  Params: TList<string>;
  R: TFound;
  I, K: Int;
  Any: Boolean;
  Hint: TParameterHint;
begin
  Result := TList<TParameterHint>.Create();
  Rs := TResolver.Create(AUnits);
  F := Rs.LoadTree(APath, AText, ARoot);
  Calls := TList<TSyntaxNode>.Create();
  CollectCalls(F.Root, AFrom, ATo, Calls);
  for Call in Calls do
  begin
    { Only a call with a literal argument is worth resolving. }
    Args := ArgNodes(Call);
    Kinds := TList<Int>.Create();
    Any := False;
    for I := 0 to Args.Count - 1 do
    begin
      K := LiteralKind(Args[I]);
      Kinds.Add(K);
      if K > 0 then
        Any := True;
    end;
    Callee := FirstNode(Call);
    if not Any or (Callee = nil) or not Rs.OfCall(F, Call, Callee, R) or (R.F = nil) or R.IsType then
      Continue;
    H := R.F.Root.TokenAt(R.Offset);
    while (H <> nil) and (H.Kind() <> skRoutineHeader) do
      H := H.Parent();
    if H = nil then
      Continue;
    Params := ParamTexts(H.Child(skParamList));
    for I := 0 to Args.Count - 1 do
      if (I < Params.Count) and ((Kinds[I] = 2) or ((Kinds[I] = 1) and (Params.Count > 1))) then
      begin
        { Where the argument's text starts, its leading trivia left out. }
        Toks := Tokens(Args[I]);
        Hint.Offset := Args[I].Start();
        if Toks.Count > 0 then
          Hint.Offset := Toks[0].Start();
        Hint.Name := ParamName(Params[I]);
        if Hint.Name <> '' then
          Result.Add(Hint);
      end;
  end;
end;

function ParameterInfoAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TParameterInfo;
var
  Rs: TResolver;
  F: TParsedFile;
  N, L, Call, Callee, H, C, CH: TSyntaxNode;
  Toks: TList<TSyntaxNode>;
  R: TFound;
  Name, Q, CQ: string;
  CN: TSyntaxNode;
  I, Args, Lo, Hi, Chosen, FirstFit: Int;
begin
  FirstFit := -1;
  Result.Ok := False;
  Result.Signatures := TList<TSignature>.Create();
  Result.Active := 0;
  Result.Argument := 0;
  Result.Open := -1;
  Result.Close := -1;
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  N := F.Root.TokenAt(AOffset);
  if (N = nil) and (AOffset > 0) then
    N := F.Root.TokenAt(AOffset - 1);
  L := nil;
  while N <> nil do
  begin
    if (N.Kind() = skArgList) and (N.Parent() <> nil) and (N.Parent().Kind() = skCallExpr) then
    begin
      Toks := OwnTokens(N);
      if (Toks.Count > 0) and (Toks[0].Kind() = skLParen) and (Toks[0].Start() < AOffset) and
        ((Toks[Toks.Count - 1].Kind() <> skRParen) or (AOffset <= Toks[Toks.Count - 1].Start())) then
      begin
        L := N;
        Break;
      end;
    end;
    N := N.Parent();
  end;
  if L = nil then
    Exit;
  Toks := OwnTokens(L);
  Result.Open := Toks[0].Start();
  if Toks[Toks.Count - 1].Kind() = skRParen then
    Result.Close := Toks[Toks.Count - 1].Start();
  for C in Toks do
    if (C.Kind() = skComma) and (C.Start() < AOffset) then
      Result.Argument := Result.Argument + 1;
  Call := L.Parent();
  Callee := FirstNode(Call);
  if (Callee = nil) or (Callee = L) then
    Exit;
  Args := ArgCount(Call);
  if Result.Argument + 1 > Args then
    Args := Result.Argument + 1;
  if not Rs.OfCall(F, Call, Callee, R) or not R.Ok then
    Exit;
  H := HeaderAt(R.F, R.Offset);
  if H = nil then
    Exit;
  N := HeaderName(H, Q);
  Name := N.Text();
  { The overloads: same-named routines beside it. }
  for C in H.Parent().Parent().Children() do
    if C.Kind() in [skRoutineDecl, skMethodDecl] then
    begin
      CH := C.Child(skRoutineHeader);
      if CH = nil then
        Continue;
      CN := HeaderName(CH, CQ);
      if (CN <> nil) and SameText(CN.Text(), Name) and SameText(CQ, Q) then
        Result.Signatures.Add(SignatureOf(CH));
    end;
  if Result.Signatures.Count = 0 then
    Result.Signatures.Add(SignatureOf(H));
  { The overload the resolver chose for the arguments' types, when it
  takes as many as are written; else the first that does. }
  I := 0;
  Chosen := -1;
  for C in H.Parent().Parent().Children() do
    if C.Kind() in [skRoutineDecl, skMethodDecl] then
    begin
      CH := C.Child(skRoutineHeader);
      if CH = nil then
        Continue;
      CN := HeaderName(CH, CQ);
      if (CN = nil) or not SameText(CN.Text(), Name) or not SameText(CQ, Q) then
        Continue;
      Arity(CH, Lo, Hi);
      if (CH = H) and (Args >= Lo) and (Args <= Hi) then
        Chosen := I;
      if (Args >= Lo) and (Args <= Hi) and (FirstFit < 0) then
        FirstFit := I;
      I := I + 1;
    end;
  if Chosen >= 0 then
    Result.Active := Chosen
  else if FirstFit >= 0 then
    Result.Active := FirstFit;
  Result.Ok := True;
end;

{ The comment just before AStart in AText (at most one line break between),
  its lines without markers or indentation. }
function CommentBefore(const AText: string; AStart: Int): string;
var
  I, E, S, Breaks, LineStart: Int;
  Lines: TList<string>;
  Body, Line: string;
  K: Int;

  function Trimmed(const X: string): string;
  begin
    Result := Trim(X);
  end;

begin
  Result := '';
  I := AStart - 1;
  Breaks := 0;
  while (I >= 0) and ((AText[I] = 32) or (AText[I] = 9) or (AText[I] = 10) or (AText[I] = 13)) do
  begin
    if AText[I] = 10 then
      Breaks := Breaks + 1;
    I := I - 1;
  end;
  if (I < 0) or (Breaks > 1) then
    Exit;
  Lines := TList<string>.Create();
  if AText[I] = Ord('}') then
  begin
    E := I;
    S := E;
    while (S >= 0) and (AText[S] <> Ord('{')) do
      S := S - 1;
    if S < 0 then
      Exit;
    Body := Copy(AText, S + 1, E - S - 1);
    K := 0;
    LineStart := 0;
    while K <= Length(Body) do
    begin
      if (K = Length(Body)) or (Body[K] = 10) then
      begin
        Lines.Add(Trimmed(Copy(Body, LineStart, K - LineStart)));
        LineStart := K + 1;
      end;
      K := K + 1;
    end;
  end
  else
  begin
    { Line comments: each line above, while it is one. }
    E := I;
    while E >= 0 do
    begin
      LineStart := E;
      while (LineStart > 0) and (AText[LineStart - 1] <> 10) do
        LineStart := LineStart - 1;
      Line := Trimmed(Copy(AText, LineStart, E - LineStart + 1));
      if Copy(Line, 0, 2) <> '//' then
        Break;
      Lines.Insert(0, Trimmed(Copy(Line, 2, Length(Line) - 2)));
      E := LineStart - 2;
    end;
  end;
  while (Lines.Count > 0) and (Lines[0] = '') do
    Lines.Delete(0);
  while (Lines.Count > 0) and (Lines[Lines.Count - 1] = '') do
    Lines.Delete(Lines.Count - 1);
  for K := 0 to Lines.Count - 1 do
  begin
    if K > 0 then
      Result := Result + #10;
    Result := Result + Lines[K];
  end;
end;

{ The tokens of a declaration as it is written, without a routine's body,
  a structure's members or a variable's semicolon. }
function DeclarationText(ADecl: TSyntaxNode): string;
var
  Toks, Own: TList<TSyntaxNode>;
  C, Struct: TSyntaxNode;
  I: Int;
begin
  Toks := TList<TSyntaxNode>.Create();
  if ADecl.Kind() = skTypeDecl then
  begin
    Struct := StructOf(ADecl);
    for C in ADecl.Children() do
    begin
      if C = Struct then
      begin
        Own := OwnTokens(Struct);
        Toks.Add(Own[0]);
        if (Own.Count > 1) and (Own[1].Kind() = skLParen) then
          for I := 1 to Own.Count - 1 do
          begin
            Toks.Add(Own[I]);
            if Own[I].Kind() = skRParen then
              Break;
          end;
        Break;
      end;
      AddTokens(C, Toks);
    end;
  end
  else
    for C in ADecl.Children() do
    begin
      if C.Kind() = skBlock then
        Break;
      AddTokens(C, Toks);
    end;
  if (ADecl.Kind() in [skVarDecl, skConstDecl, skFieldDecl, skTypeDecl]) and (Toks.Count > 0) and
    (Toks[Toks.Count - 1].Kind() = skSemi) then
    Toks.Delete(Toks.Count - 1);
  Result := JoinTokens(Toks);
end;

{ The declaration a declared name's token is in; nil for a parameter's
  (or anything else). }
function DeclNodeOf(ATok: TSyntaxNode): TSyntaxNode;
var
  N: TSyntaxNode;
begin
  Result := nil;
  N := ATok.Parent();
  while N <> nil do
  begin
    if N.Kind() in [skRoutineDecl, skMethodDecl, skTypeDecl, skVarDecl, skConstDecl, skFieldDecl, skPropertyDecl,
      skVarStatement] then
      Exit(N);
    if N.Kind() = skParamList then
      Exit;
    N := N.Parent();
  end;
end;

function DocumentationAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDocumentation;
var
  Rs: TResolver;
  T: TDeclTarget;
  F: TParsedFile;
  Tok, N, Decl, H, Nm: TSyntaxNode;
  Owner, Q, UnitName: string;
  First: TList<TSyntaxNode>;
begin
  Result.Ok := False;
  Result.Declaration := '';
  Result.Location := '';
  Result.Comment := '';
  Result.Path := '';
  Result.Offset := -1;
  Rs := TResolver.Create(AUnits);
  T := FindWith(Rs, APath, AText, AOffset);
  if not T.Found or (not Rs.FFiles.TryGetValue(LowerCase(T.Path), F) and
    not Rs.FFiles.TryGetValue(LowerCase(T.Path) + '#interface', F)) then
    Exit;
  Tok := F.Root.TokenAt(T.Offset);
  if Tok = nil then
    Exit;
  Decl := DeclNodeOf(Tok);
  Result.Path := T.Path;
  Result.Offset := T.Offset;
  if Decl = nil then
    Result.Declaration := Tok.Text()
  else
    Result.Declaration := DeclarationText(Decl);
  { Where: the type or routine around it, in its unit. }
  UnitName := '';
  H := F.Root.Child(skUnitHeader);
  if H = nil then
    H := F.Root.Child(skProgramHeader);
  if H <> nil then
    UnitName := HeaderUnitName(H);
  Owner := '';
  if Decl <> nil then
    N := Decl.Parent()
  else
    N := Tok.Parent();
  while (N <> nil) and (Owner = '') do
  begin
    if (N.Kind() = skTypeDecl) and (FirstIdent(N) <> nil) then
      Owner := FirstIdent(N).Text()
    else if (N.Kind() in [skRoutineDecl, skAnonMethod]) and (N.Child(skRoutineHeader) <> nil) then
    begin
      Nm := HeaderName(N.Child(skRoutineHeader), Q);
      if Nm <> nil then
        Owner := Nm.Text();
    end;
    N := N.Parent();
  end;
  if Owner <> '' then
    Result.Location := Owner + ' in ' + UnitName
  else
    Result.Location := UnitName;
  if Decl <> nil then
  begin
    First := Tokens(Decl);
    if First.Count > 0 then
      Result.Comment := CommentBefore(F.Text, First[0].Start());
  end;
  Result.Ok := True;
end;

{ The lines of AText holding AStart..AEnd, the indentation they share
  removed, without a final line break. }
function LinesOf(const AText: string; AStart, AEnd: Int; out AFirstLine: Int): string;
var
  I, S, E, Indent, W: Int;
  Lines: TList<string>;
  L: string;
begin
  S := AStart;
  while (S > 0) and (AText[S - 1] <> 10) do
    S := S - 1;
  E := AEnd;
  while (E < Length(AText)) and (AText[E] <> 10) do
    E := E + 1;
  AFirstLine := 0;
  for I := 0 to S - 1 do
    if AText[I] = 10 then
      AFirstLine := AFirstLine + 1;
  Lines := TList<string>.Create();
  I := S;
  while I <= E do
  begin
    W := I;
    while (W < E) and (AText[W] <> 10) do
      W := W + 1;
    L := Copy(AText, I, W - I);
    if (Length(L) > 0) and (L[Length(L) - 1] = 13) then
      L := Copy(L, 0, Length(L) - 1);
    Lines.Add(L);
    I := W + 1;
  end;
  Indent := -1;
  for L in Lines do
  begin
    W := 0;
    while (W < Length(L)) and ((L[W] = 32) or (L[W] = 9)) do
      W := W + 1;
    if (W < Length(L)) and ((Indent < 0) or (W < Indent)) then
      Indent := W;
  end;
  if Indent < 0 then
    Indent := 0;
  Result := '';
  for I := 0 to Lines.Count - 1 do
  begin
    if I > 0 then
      Result := Result + #10;
    if Length(Lines[I]) > Indent then
      Result := Result + Copy(Lines[I], Indent, Length(Lines[I]) - Indent);
  end;
end;

function DefinitionAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDefinition;
var
  Rs: TResolver;
  T: TDeclTarget;
  F: TParsedFile;
  Root: TGreen;
  Whole, Tok, Decl, C: TSyntaxNode;
  Toks: TList<TSyntaxNode>;
  Body, First: Int;
begin
  Result.Ok := False;
  Result.Path := '';
  Result.Text := '';
  Result.FirstLine := -1;
  Rs := TResolver.Create(AUnits);
  T := FindWith(Rs, APath, AText, AOffset);
  if not T.Found or (not Rs.FFiles.TryGetValue(LowerCase(T.Path), F) and
    not Rs.FFiles.TryGetValue(LowerCase(T.Path) + '#interface', F)) then
    Exit;
  { The whole file: a used unit was read up to its implementation. }
  Root := CachedParse(T.Path, F.Text);
  Whole := TSyntaxNode.Create(Root, 0, nil);
  Tok := Whole.TokenAt(T.Offset);
  if Tok = nil then
    Exit;
  Decl := DeclNodeOf(Tok);
  { A method or an interface routine: its body. }
  if (Decl <> nil) and ((Decl.Kind() = skMethodDecl) or
    ((Decl.Kind() = skRoutineDecl) and (Decl.Child(skBlock) = nil))) then
  begin
    Body := Counterpart(Root, T.Offset);
    if (Body >= 0) and (Whole.TokenAt(Body) <> nil) and (DeclNodeOf(Whole.TokenAt(Body)) <> nil) then
      Decl := DeclNodeOf(Whole.TokenAt(Body));
  end;
  if Decl = nil then
    Result.Text := LinesOf(F.Text, Tok.Start(), Tok.EndOffset(), First)
  else
  begin
    { From its first token to its last: not the trivia around them. }
    Toks := TList<TSyntaxNode>.Create();
    for C in Tokens(Decl) do
      if not IsTrivia(C.Kind()) then
        Toks.Add(C);
    if Toks.Count = 0 then
      Exit;
    Result.Text := LinesOf(F.Text, Toks[0].Start(), Toks[Toks.Count - 1].EndOffset(), First);
  end;
  Result.FirstLine := First;
  Result.Path := T.Path;
  Result.Ok := True;
end;

function MethodRelations(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  out AIsMethod: Boolean): TList<TDeclTarget>;
var
  Rs: TResolver;
  F: TParsedFile;
  Tok, M, H, Nm, TD, Struct, C: TSyntaxNode;
  Q: string;
  Cls, R: TFound;
  Own, Parent, Ty: TTy;
  Toks: TList<TSyntaxNode>;
  I, Lo, Hi: Int;
  Override_: Boolean;

  procedure AddFound(const AR: TFound);
  var
    T: TDeclTarget;
  begin
    T.Found := True;
    T.Path := AR.F.Path;
    T.Offset := AR.Offset;
    Result.Add(T);
  end;

begin
  Result := TList<TDeclTarget>.Create();
  AIsMethod := False;
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  Tok := F.Root.TokenAt(AOffset);
  if (Tok = nil) or (Tok.Kind() <> skIdent) then
    Exit;
  M := Tok.Parent();
  while (M <> nil) and (M.Kind() <> skMethodDecl) do
  begin
    if M.Kind() in [skParamList, skTypeDecl, skBlock] then
      Exit;
    M := M.Parent();
  end;
  if M = nil then
    Exit;
  H := M.Child(skRoutineHeader);
  if H = nil then
    Exit;
  Nm := HeaderName(H, Q);
  if (Nm = nil) or (Nm.Start() <> Tok.Start()) then
    Exit;
  TD := M.Parent();
  while (TD <> nil) and (TD.Kind() <> skTypeDecl) do
    TD := TD.Parent();
  if (TD = nil) or (FirstIdent(TD) = nil) then
    Exit;
  AIsMethod := True;
  if not Rs.TypeNamed(F, TD.Start(), FirstIdent(TD).Text(), Cls) then
    Exit;
  Own := Rs.Named(Cls, nil);
  Arity(H, Lo, Hi);
  { The method it overrides. }
  Override_ := False;
  for C in Tokens(M) do
    if C.Kind() = skKwOverride then
      Override_ := True;
  if Override_ then
  begin
    Parent := Rs.ParentTy(Own);
    if (Parent <> nil) and Rs.Member(Parent, Nm.Text(), Hi, R) and R.Ok then
      AddFound(R);
  end;
  { The interfaces the class names: class(TBase, IFoo, IBar). }
  Struct := StructOf(TD);
  if (Struct = nil) or (Struct.Kind() <> skClassType) then
    Exit;
  Toks := Tokens(Struct);
  if (Toks.Count < 3) or (Toks[1].Kind() <> skLParen) then
    Exit;
  I := 2;
  while I < Toks.Count do
  begin
    Ty := Rs.ParseTy(Toks, I, F, TD.Start(), nil);
    if (Ty <> nil) and (Ty.Kind = tyNamed) and (Ty.Decl.Node <> nil) and
      (Ty.Decl.Node.Child(skInterfaceType) <> nil) and Rs.Member(Ty, Nm.Text(), Hi, R) and R.Ok then
      AddFound(R);
    if (I < Toks.Count) and (Toks[I].Kind() = skComma) then
      I := I + 1
    else
      Break;
  end;
end;

{ The type declaration named AName in ARoot's type sections (its
  interface, implementation or top level), or nil. }
function TypeDeclNamed(ARoot: TSyntaxNode; const AName: string): TSyntaxNode;
var
  Sec, C, D: TSyntaxNode;
  Secs: TList<TSyntaxNode>;
begin
  Result := nil;
  Secs := TList<TSyntaxNode>.Create();
  Secs.Add(ARoot);
  if ARoot.Child(skInterfaceSection) <> nil then
    Secs.Add(ARoot.Child(skInterfaceSection));
  if ARoot.Child(skImplementationSection) <> nil then
    Secs.Add(ARoot.Child(skImplementationSection));
  for Sec in Secs do
    for C in Sec.Children() do
      if C.Kind() = skTypeSection then
        for D in C.Children() do
          if (D.Kind() = skTypeDecl) and (FirstIdent(D) <> nil) and SameText(FirstIdent(D).Text(), AName) and
            (D.Child(skClassType) <> nil) then
            Exit(D);
end;

function ClassDeclAt(ARoot: TSyntaxNode; AOffset: Int): TSyntaxNode;
var
  N, H, Nm: TSyntaxNode;
  Q: string;
begin
  Result := nil;
  N := ARoot.TokenAt(AOffset);
  while N <> nil do
  begin
    if (N.Kind() = skTypeDecl) and (N.Child(skClassType) <> nil) then
      Exit(N);
    if (N.Kind() = skTypeDecl) then
      Exit(nil);
    if N.Kind() = skRoutineDecl then
    begin
      H := N.Child(skRoutineHeader);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        if (Nm <> nil) and (Q <> '') then
        begin
          if Pos('.', Q) >= 0 then
            Q := Copy(Q, LastDot(Q) + 1, Length(Q) - LastDot(Q) - 1);
          Exit(TypeDeclNamed(ARoot, Q));
        end;
      end;
    end;
    N := N.Parent();
  end;
end;

function MethodSigOf(AMethod: TSyntaxNode; const AOwner, AVisibility: string): TMethodSig;
var
  H, Nm, C: TSyntaxNode;
  Q: string;
  Sig: TSignature;
begin
  Result.Kind := '';
  Result.Name := '';
  Result.Params := TList<string>.Create();
  Result.ResultType := '';
  Result.Abstract := False;
  Result.Owner := AOwner;
  Result.Visibility := AVisibility;
  H := AMethod.Child(skRoutineHeader);
  if H = nil then
    Exit;
  Nm := HeaderName(H, Q);
  for C in Tokens(H) do
  begin
    if C = Nm then
      Break;
    if IsTrivia(C.Kind()) or (C.Kind() = skDot) or ((Q <> '') and (C.Kind() = skIdent)) then
      Continue;
    if Result.Kind <> '' then
      Result.Kind := Result.Kind + ' ';
    Result.Kind := Result.Kind + LowerCase(C.Text());
  end;
  Sig := SignatureOf(H);
  Result.Name := Sig.Name;
  Result.Params := Sig.Params;
  Result.ResultType := Sig.ResultType;
  for C in Tokens(AMethod) do
    if (C.Kind() = skIdent) and SameText(C.Text(), 'abstract') and (C.Parent() = AMethod) then
      Result.Abstract := True;
end;

{ A method's own directives (after its header) say it may be overridden. }
function IsOverridable(AMethod: TSyntaxNode): Boolean;
var
  C: TSyntaxNode;
begin
  Result := False;
  for C in OwnTokens(AMethod) do
    if (C.Kind() in [skKwVirtual, skKwOverride]) or ((C.Kind() = skIdent) and
      (SameText(C.Text(), 'dynamic') or SameText(C.Text(), 'abstract'))) then
      Exit(True);
end;

{ The visibility section's word: private (strict too), protected, public,
  published. }
function SectionWord(ASection: TSyntaxNode): string;
var
  C: TSyntaxNode;
begin
  Result := '';
  for C in OwnTokens(ASection) do
    if not SameText(C.Text(), 'strict') then
      Result := LowerCase(C.Text());
end;

{ The key two declarations of a method share: its name and how many
  arguments it takes at most. }
function MethodKey(AMethod: TSyntaxNode): string;
var
  H, Nm: TSyntaxNode;
  Q: string;
  Lo, Hi: Int;
begin
  Result := '';
  H := AMethod.Child(skRoutineHeader);
  if H = nil then
    Exit;
  Nm := HeaderName(H, Q);
  if Nm = nil then
    Exit;
  Arity(H, Lo, Hi);
  Result := LowerCase(Nm.Text()) + '/' + IntToStr(Hi);
end;

{ The class declared at AOffset of APath, as a type, or nil. }
function ClassTyAt(Rs: TResolver; F: TParsedFile; AOffset: Int; out ATD: TSyntaxNode): TTy;
var
  Cls: TFound;
begin
  Result := nil;
  ATD := ClassDeclAt(F.Root, AOffset);
  if (ATD = nil) or (FirstIdent(ATD) = nil) then
    Exit;
  if Rs.TypeNamed(F, ATD.Start(), FirstIdent(ATD).Text(), Cls) then
    Result := Rs.Named(Cls, nil);
end;

function OverridableMethods(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TList<TMethodSig>;
var
  Rs: TResolver;
  F: TParsedFile;
  TD, Struct, C: TSyntaxNode;
  Own, P: TTy;
  Seen: TList<string>;
  Vis, Key: string;
  Depth: Int;
begin
  Result := TList<TMethodSig>.Create();
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  Own := ClassTyAt(Rs, F, AOffset, TD);
  if Own = nil then
    Exit;
  Seen := TList<string>.Create();
  for C in TD.Child(skClassType).Children() do
    if C.Kind() = skMethodDecl then
      Seen.Add(MethodKey(C));
  P := Rs.ParentTy(Own);
  Depth := 0;
  while (P <> nil) and (Depth < 32) do
  begin
    Depth := Depth + 1;
    if (P.Kind = tyNamed) and (P.Decl.Node <> nil) and (P.Decl.Node.Child(skClassType) <> nil) then
    begin
      Struct := P.Decl.Node.Child(skClassType);
      Vis := 'public';
      for C in Struct.Children() do
        if C.Kind() = skVisibilitySection then
          Vis := SectionWord(C)
        else if C.Kind() = skMethodDecl then
        begin
          Key := MethodKey(C);
          if Seen.IndexOf(Key) >= 0 then
            Continue;
          Seen.Add(Key);
          if not IsOverridable(C) or ((Vis = 'private') and (P.Decl.F.Path <> APath)) then
            Continue;
          Result.Add(MethodSigOf(C, FirstIdent(P.Decl.Node).Text(), Vis));
        end;
    end;
    P := Rs.ParentTy(P);
  end;
end;

function UnimplementedMethods(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TList<TMethodSig>;
var
  Rs: TResolver;
  F: TParsedFile;
  TD, C: TSyntaxNode;
  Own, P, Ty: TTy;
  Has, Seen: TList<string>;
  Toks: TList<TSyntaxNode>;
  Intfs: TList<TTy>;
  I, Depth: Int;
  Key: string;
begin
  Result := TList<TMethodSig>.Create();
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  Own := ClassTyAt(Rs, F, AOffset, TD);
  if Own = nil then
    Exit;
  { What the class and its ancestors declare. }
  Has := TList<string>.Create();
  P := Own;
  Depth := 0;
  while (P <> nil) and (Depth < 32) do
  begin
    Depth := Depth + 1;
    if (P.Kind = tyNamed) and (P.Decl.Node <> nil) and (P.Decl.Node.Child(skClassType) <> nil) then
      for C in P.Decl.Node.Child(skClassType).Children() do
        if C.Kind() = skMethodDecl then
          Has.Add(MethodKey(C));
    P := Rs.ParentTy(P);
  end;
  { The interfaces it names, then theirs. }
  Intfs := TList<TTy>.Create();
  Toks := Tokens(TD.Child(skClassType));
  if (Toks.Count >= 3) and (Toks[1].Kind() = skLParen) then
  begin
    I := 2;
    while I < Toks.Count do
    begin
      Ty := Rs.ParseTy(Toks, I, F, TD.Start(), nil);
      Depth := 0;
      while (Ty <> nil) and (Ty.Kind = tyNamed) and (Ty.Decl.Node <> nil) and
        (Ty.Decl.Node.Child(skInterfaceType) <> nil) and (Depth < 32) do
      begin
        Intfs.Add(Ty);
        Ty := Rs.ParentTy(Ty);
        Depth := Depth + 1;
      end;
      if (I < Toks.Count) and (Toks[I].Kind() = skComma) then
        I := I + 1
      else
        Break;
    end;
  end;
  Seen := TList<string>.Create();
  for Ty in Intfs do
    for C in Ty.Decl.Node.Child(skInterfaceType).Children() do
      if C.Kind() = skMethodDecl then
      begin
        Key := MethodKey(C);
        if (Has.IndexOf(Key) >= 0) or (Seen.IndexOf(Key) >= 0) then
          Continue;
        Seen.Add(Key);
        Result.Add(MethodSigOf(C, FirstIdent(Ty.Decl.Node).Text(), 'public'));
      end;
end;

function SuperMethod(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
var
  Rs: TResolver;
  F: TParsedFile;
  N, H, Nm, TD: TSyntaxNode;
  Q, Name: string;
  Cls, R: TFound;
  Parent: TTy;
begin
  Result.Found := False;
  Result.Path := '';
  Result.Offset := -1;
  Rs := TResolver.Create(AUnits);
  F := Rs.Load(APath, AText);
  N := F.Root.TokenAt(AOffset);
  Q := '';
  Name := '';
  while N <> nil do
  begin
    if N.Kind() = skRoutineDecl then
    begin
      H := N.Child(skRoutineHeader);
      if H <> nil then
      begin
        Nm := HeaderName(H, Q);
        if (Nm <> nil) and (Q <> '') then
        begin
          Name := Nm.Text();
          Break;
        end;
      end;
    end
    else if N.Kind() = skMethodDecl then
    begin
      H := N.Child(skRoutineHeader);
      TD := N.Parent();
      while (TD <> nil) and (TD.Kind() <> skTypeDecl) do
        TD := TD.Parent();
      if (H <> nil) and (TD <> nil) and (FirstIdent(TD) <> nil) then
      begin
        Nm := HeaderName(H, Q);
        Q := FirstIdent(TD).Text();
        if Nm <> nil then
          Name := Nm.Text();
        Break;
      end;
    end;
    N := N.Parent();
  end;
  if (Name = '') or (Q = '') or not Rs.TypeNamed(F, AOffset, Q, Cls) then
    Exit;
  Parent := Rs.ParentTy(Rs.Named(Cls, nil));
  if (Parent <> nil) and Rs.Member(Parent, Name, -1, R) and R.Ok then
  begin
    Result.Found := True;
    Result.Path := R.F.Path;
    Result.Offset := R.Offset;
  end;
end;

function FindDeclaration(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc): TDeclTarget;
begin
  Result := FindWith(TResolver.Create(AUnits), APath, AText, AOffset);
end;

{ --- declaration identity ---------------------------------------------------- }

function IdentityIn(ARoot: TSyntaxNode; AOffset: Int; const AUse: string): TDeclIdentity;
var
  Tok, N, H, Nm, Owner: TSyntaxNode;
  Q, UnitName_, Name: string;
  InRoutine: Boolean;
begin
  Result.Kind := '';
  Result.UnitName := '';
  Result.Qualified := '';
  UnitName_ := '';
  H := ARoot.Child(skUnitHeader);
  if H = nil then
    H := ARoot.Child(skProgramHeader);
  if H <> nil then
    UnitName_ := HeaderUnitName(H);
  Tok := ARoot.TokenAt(AOffset);
  if (Tok = nil) or not ((Tok.Kind() = skIdent) or IsKeyword(Tok.Kind())) then
    Exit;
  Name := Tok.Text();
  { Result and Self are a routine's own. }
  if SameText(AUse, 'Result') or SameText(AUse, 'Self') then
  begin
    Result.Kind := 'local';
    Result.Qualified := AUse;
    Exit;
  end;
  Owner := nil;
  N := Tok.Parent();
  while N <> nil do
  begin
    case N.Kind() of
      skParamList, skVarStatement, skForStatement, skAnonMethod, skLambda, skExceptHandler:
        begin
          Result.Kind := 'local';
          Result.Qualified := Name;
          Exit;
        end;
      skFieldDecl, skMethodDecl, skPropertyDecl, skConstDecl, skVarDecl:
        if Owner = nil then
          Owner := N;
      skTypeDecl:
        begin
          if (Owner <> nil) and (StructOf(N) <> nil) then
          begin
            Result.Kind := 'member';
            Result.UnitName := UnitName_;
            Result.Qualified := FirstIdent(N).Text() + '.' + Name;
            Exit;
          end;
          if (FirstIdent(N) <> Tok) and (N.Child(skTypeRef) <> nil) and
             (Tok.Parent() = N.Child(skTypeRef)) then
          begin
            Result.Kind := 'enum';
            Result.UnitName := UnitName_;
            Result.Qualified := FirstIdent(N).Text() + '.' + Name;
            Exit;
          end;
        end;
      skRoutineDecl:
        begin
          H := N.Child(skRoutineHeader);
          Nm := nil;
          if H <> nil then
            Nm := HeaderName(H, Q);
          if Nm = Tok then
          begin
            { A routine's own name: a method's implementation, or a routine
              (local when nested in another). }
            if Q <> '' then
            begin
              if LastDot(Q) >= 0 then
                Q := Copy(Q, LastDot(Q) + 1, Length(Q) - LastDot(Q) - 1);
              Result.Kind := 'member';
              Result.UnitName := UnitName_;
              Result.Qualified := Q + '.' + Name;
              Exit;
            end;
            InRoutine := False;
            H := N.Parent();
            while H <> nil do
            begin
              if H.Kind() = skRoutineDecl then
                InRoutine := True;
              H := H.Parent();
            end;
          end
          else
            InRoutine := True;
          if InRoutine then
          begin
            Result.Kind := 'local';
            Result.Qualified := Name;
          end
          else
          begin
            Result.Kind := 'global';
            Result.UnitName := UnitName_;
            Result.Qualified := Name;
          end;
          Exit;
        end;
    end;
    N := N.Parent();
  end;
  Result.Kind := 'global';
  Result.UnitName := UnitName_;
  Result.Qualified := Name;
end;

function DeclIdentity(const AText: string; AOffset: Int; const AUse: string): TDeclIdentity;
begin
  Result := IdentityIn(TSyntaxNode.Create(Parse(AText), 0, nil), AOffset, AUse);
end;

constructor TDeclFinder.Create(AUnits: TUnitSourceFunc);
begin
  FResolver := TResolver.Create(AUnits);
end;

function TDeclFinder.Find(const APath, AText: string; AOffset: Int): TDeclTarget;
begin
  Result := FindWith(TResolver(FResolver), APath, AText, AOffset);
end;

function TDeclFinder.Identity(const APath, AText: string; AOffset: Int; const AUse: string): TDeclIdentity;
var
  Rs: TResolver;
  F: TParsedFile;
begin
  Rs := TResolver(FResolver);
  { A used unit the finder has read holds only its interface, where its
    declarations are; the offsets are the whole file's. }
  if (AText = '') and not Rs.FFiles.TryGetValue(LowerCase(APath), F) and
    Rs.FFiles.TryGetValue(LowerCase(APath) + '#interface', F) then
    Exit(IdentityIn(F.Root, AOffset, AUse));
  Result := IdentityIn(Rs.Load(APath, AText).Root, AOffset, AUse);
end;

initialization
  GParsed := TDictionary<string, TParsedText>.Create();
  GParsedOrder := TList<string>.Create();
  GUnitNames := TDictionary<string, TUnitNames>.Create();
  GParsedLock := TCriticalSection.Create();
end.
