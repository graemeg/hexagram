{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.lang.lexer.tests;

interface

uses
  SysUtils, Classes, Generics.Collections, blaise.testing, hx.lang.syntax, hx.lang.lexer;

type
  TLexerTests = class(TTestCase)
  private
    { 'kind:text' for each token, joined by spaces, trivia left out. }
    function Show(const ASource: string): string;
    function RoundTrip(const ASource: string): string;
  published
    procedure TestKeywordsAndIdentifiers;
    procedure TestNumbers;
    procedure TestStrings;
    procedure TestTextBlock;
    procedure TestCommentsAndDirectives;
    procedure TestPunctuation;
    procedure TestTrivia;
    procedure TestBrokenInputStillCoversEveryByte;
    procedure TestKeywordsOnTwoThreadsAtOnce;
  end;

  { Looks keywords up in a loop, counting the ones not recognised. }
  TKeywordHammer = class(TThread)
  public
    Misses: Int;
  protected
    procedure Execute; override;
  end;

implementation

function TLexerTests.Show(const ASource: string): string;
var
  T: TList<TLexToken>;
  I: Int;
begin
  T := Lex(ASource);
  Result := '';
  for I := 0 to T.Count - 1 do
    if not IsTrivia(T[I].Kind) then
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + KindName(T[I].Kind) + ':' + Copy(ASource, T[I].Start, T[I].Len);
    end;
end;

function TLexerTests.RoundTrip(const ASource: string): string;
var
  T: TList<TLexToken>;
  I, At: Int;
begin
  T := Lex(ASource);
  Result := '';
  At := 0;
  for I := 0 to T.Count - 1 do
  begin
    AssertEquals('contiguous', At, T[I].Start);
    AssertTrue('not empty', T[I].Len > 0);
    Result := Result + Copy(ASource, T[I].Start, T[I].Len);
    At := At + T[I].Len;
  end;
end;

procedure TLexerTests.TestKeywordsAndIdentifiers;
begin
  AssertEquals('begin:Begin ident:Foo end:END', Show('Begin Foo END'));
  AssertEquals('contextual words are identifiers', 'ident:property ident:private ident:static',
    Show('property private static'));
  AssertEquals('exit:Exit ident:_x1', Show('Exit _x1'));
  AssertEquals('reserved, as the compiler has it', 'external:external virtual:virtual', Show('external virtual'));
end;

procedure TLexerTests.TestNumbers;
begin
  AssertEquals('number:42 number:1_000 number:$FF number:%101 number:&17 number:3.14e-2',
    Show('42 1_000 $FF %101 &17 3.14e-2'));
  AssertEquals('a range is not a fraction', 'number:1 ..:.. number:2', Show('1..2'));
end;

procedure TLexerTests.TestStrings;
begin
  AssertEquals('string:''it''''s''', Show('''it''''s'''));
  AssertEquals('codes join a string', 'string:''a''#10''b''#$0D', Show('''a''#10''b''#$0D'));
  AssertEquals('an unterminated string stops at the line end', 'string:''abc ident:x',
    Show('''abc' + #10 + 'x'));
end;

procedure TLexerTests.TestTextBlock;
begin
  AssertEquals('textblock:''''''' + #10 + '  two ''lines''' + #10 + '''''''',
    Show('''''''' + #10 + '  two ''lines''' + #10 + ''''''''));
end;

procedure TLexerTests.TestCommentsAndDirectives;
var
  T: TList<TLexToken>;
begin
  T := Lex('{ c } {$IFDEF X} (* d *) (*$I f*) // e');
  AssertTrue(T[0].Kind = skComment);
  AssertTrue(T[2].Kind = skDirective);
  AssertTrue(T[4].Kind = skComment);
  AssertTrue(T[6].Kind = skDirective);
  AssertTrue(T[8].Kind = skComment);
  AssertEquals('// e', Copy('{ c } {$IFDEF X} (* d *) (*$I f*) // e', T[8].Start, T[8].Len));
end;

procedure TLexerTests.TestPunctuation;
begin
  AssertEquals(':=::= <=:<= >=:>= <>:<> ->:-> ^:^ @:@ [:[ ]:] .:. ;:;',
    Show(':= <= >= <> -> ^ @ [ ] . ;'));
end;

procedure TLexerTests.TestTrivia;
var
  T: TList<TLexToken>;
begin
  T := Lex('a' + #13#10 + #9' b');
  AssertEquals(4, T.Count);
  AssertTrue(T[1].Kind = skNewline);
  AssertEquals('CR LF is one line break', 2, T[1].Len);
  AssertTrue(T[2].Kind = skWhitespace);
end;

procedure TLexerTests.TestBrokenInputStillCoversEveryByte;
const
  Src = 'unit x; { never closed' + #10 + 'begin ''also open';
begin
  AssertEquals(Src, RoundTrip(Src));
  AssertEquals('é§ ≠', RoundTrip('é§ ≠'));
  AssertEquals('', RoundTrip(''));
end;

procedure TKeywordHammer.Execute;
var
  I: Int;
begin
  Misses := 0;
  for I := 1 to 200000 do
    if (KeywordKind(Copy('xunitx', 1, 4)) <> skKwUnit) or (KeywordKind(LowerCase('BEGIN')) <> skKwBegin) or
      (KeywordKind(Copy('Moneybags', 0, 5)) <> skIdent) then
      Misses := Misses + 1;
end;

{ The index is built on a worker thread while the editors lex on the UI
  thread: the keyword table is shared and must stay intact. }
procedure TLexerTests.TestKeywordsOnTwoThreadsAtOnce;
var
  A, B: TKeywordHammer;
begin
  A := TKeywordHammer.Create(False);
  B := TKeywordHammer.Create(False);
  A.WaitFor();
  B.WaitFor();
  AssertEquals('first thread', 0, A.Misses);
  AssertEquals('second thread', 0, B.Misses);
  AssertEquals('afterwards', Ord(skKwUnit), Ord(KeywordKind('unit')));
end;

initialization
  RegisterTest(TLexerTests);
end.
