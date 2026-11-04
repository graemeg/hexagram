{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.incremental.tests;

interface

uses
  SysUtils, blaise.testing, hx.lang.syntax, hx.lang.tree, hx.lang.parser, hx.lang.incremental;

type
  TIncrementalTests = class(TTestCase)
  private
    function Check(const AOld: string; AStart, AOldLength: Int; const AInserted: string): TReparse;
  published
    procedure TestTypingInABodyReusesTheRest;
    procedure TestInnermostBlock;
    procedure TestEditOutsideABodyParsesTheFile;
    procedure TestRoutineDeclarations;
    procedure TestTypeDeclarations;
    procedure TestBrokenDeclarationsFallBack;
    procedure TestTypingEndFallsBack;
    procedure TestUnclosedCommentFallsBack;
    procedure TestDirectiveFallsBack;
    procedure TestEditTouchingBeginFallsBack;
    procedure TestManyRandomEdits;
    procedure TestMergedEditsTakeTheOldTextToTheNew;
    procedure TestReparseAfterSeveralEdits;
  end;

implementation

{ The root's child of AKind. }
function Section(ARoot: TGreen; AKind: TSyntaxKind): TGreen;
var
  I: Int;
begin
  Result := nil;
  for I := 0 to ARoot.Children.Count - 1 do
    if ARoot.Children[I].Kind = AKind then
      Exit(ARoot.Children[I]);
end;

const
  Src =
    'unit u;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  T = class' + #10 +
    '    procedure Run();' + #10 +
    '  end;' + #10 +
    'implementation' + #10 +
    'procedure T.Run();' + #10 +
    'var' + #10 +
    '  I: Int;' + #10 +
    'begin' + #10 +
    '  for I := 0 to 9 do' + #10 +
    '  begin' + #10 +
    '    WriteLn(I);' + #10 +
    '  end;' + #10 +
    '  X := ''text'';' + #10 +
    'end;' + #10 +
    'procedure Other();' + #10 +
    'begin' + #10 +
    '  Y := 1;' + #10 +
    'end;' + #10 +
    'end.';

{ Re-parse after replacing AOldLength bytes at AStart with AInserted, and
  check the tree is the one a full parse gives. }
function TIncrementalTests.Check(const AOld: string; AStart, AOldLength: Int;
  const AInserted: string): TReparse;
var
  NewText: string;
begin
  NewText := Copy(AOld, 0, AStart) + AInserted + Copy(AOld, AStart + AOldLength, Length(AOld));
  Result := Reparse(Parse(AOld), NewText, AStart, AOldLength, Length(AInserted));
  AssertEquals('text', NewText, GreenText(Result.Tree));
  AssertTrue('the same tree as a full parse', SameGreen(Parse(NewText), Result.Tree));
end;

procedure TIncrementalTests.TestTypingInABodyReusesTheRest;
var
  R: TReparse;
  Old: TGreen;
  At: Int;
begin
  At := Pos('Y := 1', Src);
  R := Check(Src, At, 0, 'Z := 2; ');
  AssertTrue('only the body was parsed', R.Incremental);
  Old := Parse(Src);
  R := Reparse(Old, Copy(Src, 0, At) + 'Z' + Copy(Src, At, Length(Src)), At, 0, 1);
  AssertTrue('there is an interface section', Section(Old, skInterfaceSection) <> nil);
  AssertTrue('the interface section is the old one, shared',
    Section(R.Tree, skInterfaceSection) = Section(Old, skInterfaceSection));
  AssertTrue('and the implementation a new one',
    Section(R.Tree, skImplementationSection) <> Section(Old, skImplementationSection));
end;

procedure TIncrementalTests.TestInnermostBlock;
var
  R: TReparse;
begin
  R := Check(Src, Pos('WriteLn(I)', Src) + 8, 1, 'I + 1');
  AssertTrue(R.Incremental);
  AssertTrue('the for loop''s begin ... end, not the routine''s',
    R.ParsedLength < Length('begin' + #10 + '    WriteLn(I + 1);' + #10 + '  end') + 2);
end;

procedure TIncrementalTests.TestEditOutsideABodyParsesTheFile;
var
  R: TReparse;
begin
  R := Check(Src, Pos('unit u', Src) + 5, 1, 'v');
  AssertFalse('the unit header: the whole file', R.Incremental);
  R := Check(Src, Pos('implementation', Src), 0, 'var Z: Int; ');
  AssertFalse('between declarations: the whole file', R.Incremental);
end;

procedure TIncrementalTests.TestRoutineDeclarations;
var
  R: TReparse;
begin
  R := Check(Src, Pos('I: Int', Src) + 3, 3, 'Int64');
  AssertTrue('a local declaration: its routine', R.Incremental);
  AssertTrue('only the routine', R.ParsedLength < Pos('procedure Other', Src));
  R := Check(Src, Pos('Other()', Src) + 6, 0, 'A: Int');
  AssertTrue('a routine header', R.Incremental);
end;

procedure TIncrementalTests.TestTypeDeclarations;
var
  R: TReparse;
begin
  R := Check(Src, Pos('    procedure Run', Src), 0, '    FCount: Int;' + #10);
  AssertTrue('a class member: its type', R.Incremental);
  R := Check(Src, Pos('Run();' + #10 + '  end', Src) + 4, 0, 'A: Int');
  AssertTrue('a method''s parameters', R.Incremental);
end;

procedure TIncrementalTests.TestBrokenDeclarationsFallBack;
begin
  { No longer a declaration, or one that runs on into the next. }
  Check(Src, Pos('T = class', Src) + 2, 1, '');
  Check(Src, Pos('T = class', Src) + 2, 1, ':');
  Check(Src, Pos('procedure Other', Src), 9, 'proc');
  Check(Src, Pos('end;' + #10 + 'procedure Other', Src), 4, '');
  Check(Src, Pos('end;' + #10 + 'procedure Other', Src) + 3, 1, '');
  Check(Src, Pos('Run();' + #10 + '  end', Src) + 5, 1, '');
  Check(Src, Pos('  end;' + #10 + 'implementation', Src), 6, '');
end;

procedure TIncrementalTests.TestTypingEndFallsBack;
begin
  Check(Src, Pos('X := ', Src), 0, 'end; ');
  Check(Src, Pos('WriteLn', Src), 0, 'end.' + #10 + 'implementation ');
end;

procedure TIncrementalTests.TestUnclosedCommentFallsBack;
var
  R: TReparse;
begin
  R := Check(Src, Pos('WriteLn', Src), 0, '{ ');
  AssertFalse('the comment runs past the block', R.Incremental);
  Check(Src, Pos('WriteLn', Src), 0, '(* ');
  Check(Src, Pos('WriteLn', Src), 0, '''');
end;

procedure TIncrementalTests.TestDirectiveFallsBack;
var
  R: TReparse;
begin
  R := Check(Src, Pos('WriteLn', Src), 0, '{$IFDEF X} ');
  AssertFalse('a directive can change what follows', R.Incremental);
  Check(Src, Pos('WriteLn', Src), 0, '{$DEFINE X} ');
end;

procedure TIncrementalTests.TestEditTouchingBeginFallsBack;
begin
  Check(Src, Pos('begin' + #10 + '  Y', Src), 1, '');
  Check(Src, Pos('begin' + #10 + '  Y', Src) + 5, 0, 'x');
  Check(Src, Pos('end;' + #10 + 'end.', Src), 3, 'en');
end;

{ Every single-byte edit and a spread of token insertions agree with a
  full parse. }
procedure TIncrementalTests.TestManyRandomEdits;
const
  Pieces: array[0..9] of string = ('x', ';', 'begin ', 'end', '(', ')', '''', '{', '}', ' ');
var
  At, K: Int;
begin
  for At := 0 to Length(Src) - 1 do
  begin
    Check(Src, At, 1, '');
    for K := 0 to Length(Pieces) - 1 do
      Check(Src, At, 0, Pieces[K]);
  end;
end;

function Edited(const AText: string; AStart, AOldLength: Int; const AInserted: string): string;
begin
  Result := Copy(AText, 0, AStart) + AInserted + Copy(AText, AStart + AOldLength, Length(AText));
end;

{ However many edits happen between two parses, one merged edit takes the
  first text to the last. }
procedure TIncrementalTests.TestMergedEditsTakeTheOldTextToTheNew;
var
  Seed: UInt32;
  Round, K, At, Len: Int;
  Text, Now_: string;
  E: TPendingEdit;
begin
  Seed := 5;
  for Round := 1 to 200 do
  begin
    Text := 'abcdefghijklmnopqrstuvwxyz0123456789';
    Now_ := Text;
    E := NoEdit();
    for K := 1 to 1 + Int(Seed mod 6) do
    begin
      Seed := Seed * 1103515245 + 12345;
      At := Int((Seed shr 8) mod UInt32(Length(Now_) + 1));
      Seed := Seed * 1103515245 + 12345;
      Len := Int((Seed shr 8) mod 4);
      if At + Len > Length(Now_) then
        Len := Length(Now_) - At;
      Seed := Seed * 1103515245 + 12345;
      Now_ := Edited(Now_, At, Len, Copy('XYZ', 0, Int((Seed shr 8) mod 4)));
      MergeEdit(E, At, Len, Int((Seed shr 8) mod 4));
    end;
    AssertTrue(E.Valid);
    AssertEquals('round ' + IntToStr(Round), Now_,
      Copy(Text, 0, E.Start) + Copy(Now_, E.Start, E.NewLength) +
      Copy(Text, E.Start + E.OldLength, Length(Text)));
  end;
end;

procedure TIncrementalTests.TestReparseAfterSeveralEdits;
var
  E: TPendingEdit;
  Now_: string;
  At: Int;
  R: TReparse;
begin
  E := NoEdit();
  Now_ := Src;
  At := Pos('Y := 1', Now_);
  Now_ := Edited(Now_, At, 0, 'Z');
  MergeEdit(E, At, 0, 1);
  Now_ := Edited(Now_, At + 1, 0, 'Z');
  MergeEdit(E, At + 1, 0, 1);
  Now_ := Edited(Now_, At, 1, '');
  MergeEdit(E, At, 1, 0);
  R := Reparse(Parse(Src), Now_, E.Start, E.OldLength, E.NewLength);
  AssertTrue(R.Incremental);
  AssertTrue(SameGreen(Parse(Now_), R.Tree));
end;

initialization
  RegisterTest(TIncrementalTests);
end.
