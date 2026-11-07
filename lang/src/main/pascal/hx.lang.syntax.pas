{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Syntax kinds of the language engine (docs/plan.adoc, "Language engine"):
  trivia, tokens and tree nodes share one enumeration, as in Roslyn and
  rust-analyzer.  Keywords are Blaise's reserved words (the compiler's
  uLexer.MapKeyword); words such as `property`, `private` or `static` are
  contextual and lex as identifiers. }

unit hx.lang.syntax;

interface

type
  TSyntaxKind = (
    skEOF,
    { Trivia: kept in the tree, ignored by the grammar. }
    skWhitespace, skNewline, skComment, skDirective,
    { Source in an inactive conditional branch ($IFDEF ... $ENDIF). }
    skDisabled,
    { Tokens. }
    skIdent, skNumber, skString, skTextBlock, skUnknown,
    skPlus, skMinus, skStar, skSlash, skAssign, skEq, skNotEq, skLt, skGt, skLe, skGe,
    skArrow, skColon, skLParen, skRParen, skLBracket, skRBracket, skComma, skSemi,
    skDot, skDotDot, skCaret, skAt, skAmp, skStarStar, skAtAt,
    skKwAnd, skKwArray, skKwAs, skKwAsm, skKwBegin, skKwBreak, skKwCase, skKwClass,
    skKwConst, skKwConstructor, skKwContinue, skKwDestructor, skKwDiv, skKwDo,
    skKwDownto, skKwElse, skKwEnd, skKwExcept, skKwExit, skKwExternal, skKwFinalization,
    skKwFinally, skKwFor, skKwFunction, skKwIf, skKwImplementation, skKwIn,
    skKwInherited, skKwInitialization, skKwInterface, skKwIs, skKwMod, skKwNil,
    skKwNot, skKwOf, skKwOr, skKwOut, skKwOverride, skKwPacked, skKwProcedure,
    skKwProgram, skKwRaise, skKwRecord, skKwRepeat, skKwSar, skKwSet, skKwShl,
    skKwShr, skKwThen, skKwThreadVar, skKwTo, skKwTry, skKwType, skKwUnit,
    skKwUntil, skKwUses, skKwVar, skKwVirtual, skKwWhile, skKwXor,
    { Nodes. }
    skSourceFile, skError,
    skUnitHeader, skProgramHeader, skUsesClause, skInterfaceSection,
    skImplementationSection, skInitializationSection, skFinalizationSection,
    skTypeSection, skConstSection, skVarSection,
    skTypeDecl, skConstDecl, skVarDecl,
    skClassType, skRecordType, skInterfaceType, skVisibilitySection,
    skFieldDecl, skMethodDecl, skPropertyDecl,
    skRoutineDecl, skRoutineHeader, skParamList, skAttribute,
    skBlock, skCompoundStatement, skTypeRef,
    skAssignment, skExpressionStatement, skIfStatement, skWhileStatement, skRepeatStatement,
    skForStatement, skCaseStatement, skCaseBranch, skTryStatement, skExceptHandler,
    skRaiseStatement, skExitStatement, skVarStatement, skAsmStatement,
    skNameRef, skLiteral, skParenExpr, skBinaryExpr, skUnaryExpr, skCallExpr, skArgList,
    skIndexExpr, skMemberExpr, skDerefExpr, skGenericRef, skTypeArgs, skSetLiteral,
    skAnonMethod, skLambda, skInheritedExpr);

function IsTrivia(AKind: TSyntaxKind): Boolean;
function IsKeyword(AKind: TSyntaxKind): Boolean;
{ The keyword spelt AWord (any case), or skIdent. }
function KeywordKind(const AWord: string): TSyntaxKind;
{ A short name: a keyword's spelling, a punctuator's text, 'ident',
  'number' and so on, or the node's name. }
function KindName(AKind: TSyntaxKind): string;

implementation

uses
  SysUtils, Generics.Collections;

var
  Keywords: TDictionary<string, TSyntaxKind>;

const
  KeywordText: array[skKwAnd..skKwXor] of string = (
    'and', 'array', 'as', 'asm', 'begin', 'break', 'case', 'class',
    'const', 'constructor', 'continue', 'destructor', 'div', 'do',
    'downto', 'else', 'end', 'except', 'exit', 'external', 'finalization',
    'finally', 'for', 'function', 'if', 'implementation', 'in',
    'inherited', 'initialization', 'interface', 'is', 'mod', 'nil',
    'not', 'of', 'or', 'out', 'override', 'packed', 'procedure',
    'program', 'raise', 'record', 'repeat', 'sar', 'set', 'shl',
    'shr', 'then', 'threadvar', 'to', 'try', 'type', 'unit',
    'until', 'uses', 'var', 'virtual', 'while', 'xor');

  PunctText: array[skPlus..skAtAt] of string = (
    '+', '-', '*', '/', ':=', '=', '<>', '<', '>', '<=', '>=',
    '->', ':', '(', ')', '[', ']', ',', ';',
    '.', '..', '^', '@', '&', '**', '@@');

  NodeText: array[skSourceFile..skInheritedExpr] of string = (
    'SourceFile', 'Error',
    'UnitHeader', 'ProgramHeader', 'UsesClause', 'InterfaceSection',
    'ImplementationSection', 'InitializationSection', 'FinalizationSection',
    'TypeSection', 'ConstSection', 'VarSection',
    'TypeDecl', 'ConstDecl', 'VarDecl',
    'ClassType', 'RecordType', 'InterfaceType', 'VisibilitySection',
    'FieldDecl', 'MethodDecl', 'PropertyDecl',
    'RoutineDecl', 'RoutineHeader', 'ParamList', 'Attribute',
    'Block', 'CompoundStatement', 'TypeRef',
    'Assignment', 'ExpressionStatement', 'IfStatement', 'WhileStatement', 'RepeatStatement',
    'ForStatement', 'CaseStatement', 'CaseBranch', 'TryStatement', 'ExceptHandler',
    'RaiseStatement', 'ExitStatement', 'VarStatement', 'AsmStatement',
    'NameRef', 'Literal', 'ParenExpr', 'BinaryExpr', 'UnaryExpr', 'CallExpr', 'ArgList',
    'IndexExpr', 'MemberExpr', 'DerefExpr', 'GenericRef', 'TypeArgs', 'SetLiteral',
    'AnonMethod', 'Lambda', 'InheritedExpr');

function IsTrivia(AKind: TSyntaxKind): Boolean;
begin
  Result := (AKind >= skWhitespace) and (AKind <= skDisabled);
end;

function IsKeyword(AKind: TSyntaxKind): Boolean;
begin
  Result := (AKind >= skKwAnd) and (AKind <= skKwXor);
end;

function KeywordKind(const AWord: string): TSyntaxKind;
begin
  if not Keywords.TryGetValue(UpperCase(AWord), Result) then
    Result := skIdent;
end;

function KindName(AKind: TSyntaxKind): string;
begin
  case AKind of
    skEOF: Result := 'eof';
    skWhitespace: Result := 'whitespace';
    skNewline: Result := 'newline';
    skComment: Result := 'comment';
    skDirective: Result := 'directive';
    skDisabled: Result := 'disabled';
    skIdent: Result := 'ident';
    skNumber: Result := 'number';
    skString: Result := 'string';
    skTextBlock: Result := 'textblock';
    skUnknown: Result := 'unknown';
  else
    if IsKeyword(AKind) then
      Result := KeywordText[AKind]
    else if (AKind >= skPlus) and (AKind <= skAtAt) then
      Result := PunctText[AKind]
    else
      Result := NodeText[AKind];
  end;
end;

{ The keyword table is filled here, once, before any thread can lex: the
  index is built on a worker thread while the editors lex on the UI
  thread, and filling it lazily let both threads create and assign it at
  once (the loser freed under the other's feet; a crash).  It is freed by
  this unit's finalisation, so no thread may lex after the program ends
  (the app stops its background work first). }
procedure FillKeywords();
var
  K: TSyntaxKind;
begin
  Keywords := TDictionary<string, TSyntaxKind>.Create();
  for K := skKwAnd to skKwXor do
    Keywords[UpperCase(KeywordText[K])] := K;
end;

initialization
  FillKeywords();
end.
