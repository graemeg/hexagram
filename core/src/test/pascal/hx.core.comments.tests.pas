{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.comments.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.comments;

type
  TCommentTests = class(TTestCase)
  published
    procedure TestCommentLines;
    procedure TestUncommentLines;
    procedure TestMixedLinesAreCommented;
    procedure TestBlankLines;
    procedure TestBlockComment;
    procedure TestBlockWithABraceInside;
    procedure TestDirectiveIsNotAComment;
  end;

implementation

function Lines(const A: array of string): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 0 to Length(A) - 1 do
    Result.Add(A[I]);
end;

function Joined(L: TList<string>): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to L.Count - 1 do
  begin
    if I > 0 then
      Result := Result + '|';
    Result := Result + L[I];
  end;
end;

procedure TCommentTests.TestCommentLines;
begin
  AssertEquals('at the first column, as IntelliJ does', '//  X := 1;|//  Y := 2;',
    Joined(ToggleLineComments(Lines(['  X := 1;', '  Y := 2;']))));
end;

procedure TCommentTests.TestUncommentLines;
begin
  AssertEquals('  X := 1;|  Y := 2;',
    Joined(ToggleLineComments(Lines(['//  X := 1;', '//  Y := 2;']))));
  { Only the slashes go: a space after them may be the line's indentation
    (a line commented at the first column). }
  AssertEquals('after the indentation too', '  X := 1;|     Y := 2;',
    Joined(ToggleLineComments(Lines(['  //X := 1;', '    // Y := 2;']))));
end;

procedure TCommentTests.TestMixedLinesAreCommented;
begin
  AssertEquals('one line not commented: comment them all', '////  X := 1;|//  Y := 2;',
    Joined(ToggleLineComments(Lines(['//  X := 1;', '  Y := 2;']))));
end;

procedure TCommentTests.TestBlankLines;
begin
  AssertEquals('blank lines are left alone among others', '//  X;||//  Y;',
    Joined(ToggleLineComments(Lines(['  X;', '', '  Y;']))));
  AssertEquals('and do not stop uncommenting', '  X;||  Y;',
    Joined(ToggleLineComments(Lines(['//  X;', '', '//  Y;']))));
  AssertEquals('a blank line alone is commented', '//',
    Joined(ToggleLineComments(Lines(['']))));
end;

procedure TCommentTests.TestBlockComment;
begin
  AssertEquals('{X := 1}', ToggleBlockComment('X := 1'));
  AssertEquals('X := 1', ToggleBlockComment('{X := 1}'));
  AssertEquals('X := 1', ToggleBlockComment('(*X := 1*)'));
end;

procedure TCommentTests.TestBlockWithABraceInside;
begin
  AssertEquals('a } would end a brace comment', '(*A { b } C*)', ToggleBlockComment('A { b } C'));
end;

procedure TCommentTests.TestDirectiveIsNotAComment;
begin
  AssertEquals('(*{$IFDEF X}*)', ToggleBlockComment('{$IFDEF X}'));
end;

initialization
  RegisterTest(TCommentTests);
end.
