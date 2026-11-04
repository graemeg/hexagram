{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.statements.tests;

interface

uses
  SysUtils, blaise.testing, hx.lang.tree, hx.lang.parser;

type
  TStatementTests = class(TTestCase)
  private
    { The dump of the program's main block for statements ABody. }
    function Body(const ABody: string): string;
  published
    procedure TestAssignmentsAndCalls;
    procedure TestPrecedence;
    procedure TestPostfixChains;
    procedure TestControlFlow;
    procedure TestCaseAndTry;
    procedure TestClosuresAndLambdas;
    procedure TestGenericsInExpressions;
    procedure TestInlineVarAndSets;
    procedure TestErrorsStayLocal;
  end;

implementation

function TStatementTests.Body(const ABody: string): string;
var
  Src, D: string;
  G: TGreen;
  I: Int;
begin
  Src := 'program p;' + #10 + 'begin' + #10 + ABody + #10 + 'end.';
  G := Parse(Src);
  AssertEquals('round trip', Src, GreenText(G));
  D := DumpTree(G);
  I := Pos('(CompoundStatement begin ', D);
  Result := Copy(D, I + 25, Length(D) - I - 25 - Length(' end)) .)'));
  if ErrorCount(G) > 0 then
    Result := Result + ' !errors';
end;

procedure TStatementTests.TestAssignmentsAndCalls;
begin
  AssertEquals('(Assignment (NameRef X) := (Literal 1)) ;', Body('X := 1;'));
  AssertEquals('(ExpressionStatement (CallExpr (NameRef WriteLn) (ArgList ( (Literal ''a'') , (NameRef B) ))))',
    Body('WriteLn(''a'', B)'));
  AssertEquals('(ExpressionStatement (NameRef Run)) ; (ExpressionStatement (InheritedExpr inherited Create (ArgList ( ))))',
    Body('Run; inherited Create()'));
end;

procedure TStatementTests.TestPrecedence;
begin
  AssertEquals('(Assignment (NameRef R) := (BinaryExpr (BinaryExpr (NameRef A) + (BinaryExpr (NameRef B) * (NameRef C))) = (UnaryExpr not (NameRef D))))',
    Body('R := A + B * C = not D'));
  AssertEquals('(Assignment (NameRef R) := (BinaryExpr (BinaryExpr (ParenExpr ( (BinaryExpr (NameRef A) or (NameRef B)) )) and (NameRef X)) in (NameRef S)))',
    Body('R := (A or B) and X in S'));
  AssertEquals('(Assignment (NameRef O) := (BinaryExpr (NameRef X) as (NameRef TFoo)))', Body('O := X as TFoo'));
end;

procedure TStatementTests.TestPostfixChains;
begin
  AssertEquals('(ExpressionStatement (CallExpr (MemberExpr (IndexExpr (MemberExpr (NameRef A) . B) [ (Literal 1) ]) . C) (ArgList ( ))))',
    Body('A.B[1].C()'));
  AssertEquals('(Assignment (DerefExpr (NameRef P) ^) := (UnaryExpr @ (NameRef X)))', Body('P^ := @X'));
end;

procedure TStatementTests.TestControlFlow;
begin
  AssertEquals('(IfStatement if (NameRef A) then (Assignment (NameRef X) := (Literal 1)) else (CompoundStatement begin (ExpressionStatement (NameRef Y)) ; end))',
    Body('if A then X := 1 else begin Y; end'));
  AssertEquals('(ForStatement for I := (Literal 1) to (CallExpr (NameRef Count) (ArgList ( ))) do (ExpressionStatement (NameRef Z)))',
    Body('for I := 1 to Count() do Z'));
  AssertEquals('(ForStatement for X in (NameRef L) do (ExpressionStatement (NameRef Z)))', Body('for X in L do Z'));
  AssertEquals('(WhileStatement while (NameRef A) do (ExitStatement break)) ; (RepeatStatement repeat (ExitStatement continue) ; until (NameRef B)) ; (ExitStatement exit ( (Literal 0) ))',
    Body('while A do break; repeat continue; until B; exit(0)'));
end;

procedure TStatementTests.TestCaseAndTry;
begin
  AssertEquals('(CaseStatement case (NameRef K) of (CaseBranch (Literal 1) , (BinaryExpr (Literal 2) .. (Literal 3)) : (ExpressionStatement (NameRef A))) ; else (ExpressionStatement (NameRef B)) ; end)',
    Body('case K of 1, 2..3: A; else B; end'));
  AssertEquals('(TryStatement try (ExpressionStatement (NameRef A)) ; except (ExceptHandler on E : (NameRef EFoo) do (RaiseStatement raise)) ; end)',
    Body('try A; except on E: EFoo do raise; end'));
  AssertEquals('(TryStatement try (ExpressionStatement (NameRef A)) finally (RaiseStatement raise (CallExpr (MemberExpr (NameRef E) . Create) (ArgList ( (Literal ''x'') )))) end)',
    Body('try A finally raise E.Create(''x'') end'));
end;

procedure TStatementTests.TestClosuresAndLambdas;
begin
  AssertEquals('(Assignment (NameRef F) := (AnonMethod procedure (Attribute [ Weak Self ]) (ParamList ( )) (Block (CompoundStatement begin (ExpressionStatement (NameRef A)) ; end))))',
    Body('F := procedure [Weak Self] () begin A; end'));
  AssertEquals('(Assignment (NameRef G) := (Lambda (NameRef X) -> (BinaryExpr (MemberExpr (NameRef X) . Age) >= (Literal 18))))',
    Body('G := X -> X.Age >= 18'));
  AssertEquals('(Assignment (NameRef G) := (Lambda ( A , B ) -> (BinaryExpr (NameRef A) + (NameRef B))))',
    Body('G := (A, B) -> A + B'));
end;

procedure TStatementTests.TestGenericsInExpressions;
begin
  AssertEquals('(Assignment (NameRef L) := (CallExpr (MemberExpr (GenericRef TList (TypeArgs < TPair < string , Int > >)) . Create) (ArgList ( ))))',
    Body('L := TList<TPair<string, Int>>.Create()'));
  AssertEquals('(IfStatement if (BinaryExpr (NameRef A) < (NameRef B)) then (ExpressionStatement (NameRef C)))',
    Body('if A < B then C'));
end;

procedure TStatementTests.TestInlineVarAndSets;
begin
  AssertEquals('(VarStatement var I : (TypeRef Int) := (Literal 0)) ; (Assignment (NameRef S) := (SetLiteral [ (NameRef A) , (BinaryExpr (NameRef B) .. (NameRef C)) ]))',
    Body('var I: Int := 0; S := [A, B..C]'));
  AssertEquals('the type inferred from the value',
    '(VarStatement var R := (CallExpr (MemberExpr (NameRef T) . Create) (ArgList ( ))))',
    Body('var R := T.Create()'));
end;

procedure TStatementTests.TestErrorsStayLocal;
var
  D: string;
begin
  D := Body('X := ; Y := 2');
  AssertTrue(D, Pos('!errors', D) >= 0);
  AssertTrue('the next statement is fine: ' + D, Pos('(Assignment (NameRef Y) := (Literal 2))', D) >= 0);
end;

initialization
  RegisterTest(TStatementTests);
end.
