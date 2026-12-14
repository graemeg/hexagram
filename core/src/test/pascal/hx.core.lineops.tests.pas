{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.lineops.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.lineops;

type
  TLineOpsTests = class(TTestCase)
  published
    procedure TestDuplicateLine;
    procedure TestDuplicateSelection;
    procedure TestDuplicateLinesOfASelection;
    procedure TestDeleteLine;
    procedure TestDeleteLastLine;
    procedure TestDeleteSelectedLines;
    procedure TestDeleteTheOnlyLine;
    procedure TestMoveLineUp;
    procedure TestMoveLineDown;
    procedure TestMoveSelectedLines;
    procedure TestMoveAtTheEdges;
    procedure TestSwapBlocks;
    procedure TestSwapBlocksMovesTheSemicolon;
  end;

implementation

const
  ABC = 'alpha' + #10 + 'beta' + #10 + 'gamma';

function P(ALine, ACol: Int): TLinePos;
begin
  Result.Line := ALine;
  Result.Col := ACol;
end;

{ The text after the edit, and the selection as anchor-caret. }
function Apply(const AText: string; const E: TLineEdit): string;
var
  L, R: TList<string>;
  I: Int;
begin
  L := TList<string>.Create();
  for I := 0 to Length(SplitText(AText)) - 1 do
    L.Add(SplitText(AText)[I]);
  R := TList<string>.Create();
  for I := 0 to E.First - 1 do
    R.Add(L[I]);
  for I := 0 to E.Lines.Count - 1 do
    R.Add(E.Lines[I]);
  for I := E.Last + 1 to L.Count - 1 do
    R.Add(L[I]);
  Result := '';
  for I := 0 to R.Count - 1 do
  begin
    if I > 0 then
      Result := Result + #10;
    Result := Result + R[I];
  end;
  Result := Result + ' [' + IntToStr(E.Anchor.Line) + ':' + IntToStr(E.Anchor.Col) + '-' +
    IntToStr(E.Caret.Line) + ':' + IntToStr(E.Caret.Col) + ']';
end;

procedure TLineOpsTests.TestDuplicateLine;
begin
  AssertEquals('alpha' + #10 + 'beta' + #10 + 'beta' + #10 + 'gamma [2:2-2:2]',
    Apply(ABC, DuplicateLines(ABC, P(1, 2), P(1, 2))));
end;

{ A selection within a line: the selected text again after it, selected. }
procedure TLineOpsTests.TestDuplicateSelection;
begin
  AssertEquals('alpha' + #10 + 'betaeta' + #10 + 'gamma [1:4-1:7]',
    Apply(ABC, DuplicateLines(ABC, P(1, 1), P(1, 4))));
end;

procedure TLineOpsTests.TestDuplicateLinesOfASelection;
begin
  AssertEquals('alpha' + #10 + 'beta' + #10 + 'alpha' + #10 + 'beta' + #10 + 'gamma [2:0-4:0]',
    Apply(ABC, DuplicateLines(ABC, P(0, 0), P(2, 0))));
end;

procedure TLineOpsTests.TestDeleteLine;
begin
  AssertEquals('alpha' + #10 + 'gamma [1:2-1:2]', Apply(ABC, DeleteLines(ABC, P(1, 2), P(1, 2))));
end;

procedure TLineOpsTests.TestDeleteLastLine;
begin
  AssertEquals('alpha' + #10 + 'beta [1:3-1:3]', Apply(ABC, DeleteLines(ABC, P(2, 3), P(2, 3))));
end;

{ A selection ending at a line's start does not take that line. }
procedure TLineOpsTests.TestDeleteSelectedLines;
begin
  AssertEquals('gamma [0:0-0:0]', Apply(ABC, DeleteLines(ABC, P(0, 3), P(2, 0))));
end;

procedure TLineOpsTests.TestDeleteTheOnlyLine;
begin
  AssertEquals(' [0:0-0:0]', Apply('only', DeleteLines('only', P(0, 2), P(0, 2))));
end;

procedure TLineOpsTests.TestMoveLineUp;
begin
  AssertEquals('beta' + #10 + 'alpha' + #10 + 'gamma [0:1-0:1]', Apply(ABC, MoveLines(ABC, P(1, 1), P(1, 1), True)));
end;

procedure TLineOpsTests.TestMoveLineDown;
begin
  AssertEquals('alpha' + #10 + 'gamma' + #10 + 'beta [2:1-2:1]', Apply(ABC, MoveLines(ABC, P(1, 1), P(1, 1), False)));
end;

procedure TLineOpsTests.TestMoveSelectedLines;
begin
  AssertEquals('gamma' + #10 + 'alpha' + #10 + 'beta [1:1-2:2]', Apply(ABC, MoveLines(ABC, P(0, 1), P(1, 2), False)));
end;

procedure TLineOpsTests.TestMoveAtTheEdges;
begin
  AssertFalse('the first line up', MoveLines(ABC, P(0, 1), P(0, 1), True).Changed);
  AssertFalse('the last line down', MoveLines(ABC, P(2, 1), P(2, 1), False).Changed);
  AssertTrue(MoveLines(ABC, P(0, 1), P(0, 1), False).Changed);
end;

{ Two blocks of lines change places; the lines between them stay. }
procedure TLineOpsTests.TestSwapBlocks;
const
  Src = 'a := 1;' + #10 + '' + #10 + 'b := 2;' + #10 + 'c := 3;' + #10 + 'd := 4;';
begin
  AssertEquals('b := 2;' + #10 + 'c := 3;' + #10 + '' + #10 + 'a := 1;' + #10 + 'd := 4; [0:1-0:1]',
    Apply(Src, SwapBlocks(Src, 0, 0, 2, 3, P(2, 1), P(2, 1))));
end;

{ A statement list's last statement may go without its semicolon: when
  it moves up, it takes the other's, and the other goes without. }
procedure TLineOpsTests.TestSwapBlocksMovesTheSemicolon;
const
  Src = '  A();' + #10 + '  B()  // last';
begin
  AssertEquals('  B();  // last' + #10 + '  A() [0:3-0:3]', Apply(Src, SwapBlocks(Src, 0, 0, 1, 1, P(1, 3), P(1, 3))));
end;

initialization
  RegisterTest(TLineOpsTests);

end.
