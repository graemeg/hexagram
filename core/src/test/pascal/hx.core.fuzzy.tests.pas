{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.fuzzy.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.fuzzy;

type
  TFuzzyTests = class(TTestCase)
  private
    function Score(const APattern, AText: string): Int;
  published
    procedure TestEmptyPatternMatchesEverything;
    procedure TestTiersRankInOrder;
    procedure TestCaseInsensitive;
    procedure TestCamelHumps;
    procedure TestDottedUnitNames;
    procedure TestPositionsForHighlighting;
    procedure TestNoMatch;
    procedure TestShorterNamesWinWithinATier;
    procedure TestCouldMatch;
    procedure TestFuzzyBound;
  end;

implementation

function TFuzzyTests.Score(const APattern, AText: string): Int;
var
  P: TMatchPositions;
begin
  if not FuzzyMatch(APattern, AText, Result, P) then
    Result := -1;
end;

procedure TFuzzyTests.TestEmptyPatternMatchesEverything;
begin
  AssertTrue(Score('', 'anything.pas') >= 0);
end;

procedure TFuzzyTests.TestTiersRankInOrder;
var
  Exact, Prefix, Word, Sub, Seq: Int;
begin
  Exact := Score('main.pas', 'main.pas');
  Prefix := Score('mai', 'main.pas');
  Word := Score('mp', 'main.pas');
  Sub := Score('ain', 'main.pas');
  Seq := Score('mns', 'main.pas');
  AssertTrue('exact > prefix', Exact > Prefix);
  AssertTrue('prefix > word starts', Prefix > Word);
  AssertTrue('word starts > substring', Word > Sub);
  AssertTrue('substring > subsequence', Sub > Seq);
  AssertTrue('subsequence matches', Seq > 0);
end;

procedure TFuzzyTests.TestCaseInsensitive;
begin
  AssertTrue(Score('MAIN', 'main.pas') > 0);
  AssertTrue(Score('main', 'MAIN.PAS') > 0);
end;

procedure TFuzzyTests.TestCamelHumps;
begin
  AssertTrue('initials', Score('tce', 'TCodeEditor') >= Score('tce', 'xtcex'));
  AssertTrue('initials and more', Score('tcoded', 'TCodeEditor') > 0);
  AssertTrue('hump beats subsequence', Score('ce', 'TCodeEditor') > Score('ce', 'TColour'));
  { A capital before a lower-case letter starts a word after another
    capital too: TShape is T and Shape, HTMLParser HTML and Parser. }
  AssertTrue('after a type''s T', Score('sha', 'TShape') > Score('sha', 'MaxShapes'));
  AssertTrue('after an acronym', Score('parser', 'HTMLParser') > Score('parser', 'xparserx'));
end;

procedure TFuzzyTests.TestDottedUnitNames;
var
  S, P: Int;
begin
  S := Score('cwcode', 'cui.widgets.codeedit.pas');
  P := Score('cwcode', 'cxwxcxoxdxe.pas');
  AssertTrue('segment starts', S > P);
end;

procedure TFuzzyTests.TestPositionsForHighlighting;
var
  S: Int;
  P: TMatchPositions;
begin
  AssertTrue(FuzzyMatch('cwc', 'cui.widgets.codeedit', S, P));
  AssertEquals(3, Length(P));
  AssertEquals(0, P[0]);
  AssertEquals(4, P[1]);
  AssertEquals(12, P[2]);
  AssertTrue(FuzzyMatch('dge', 'widgets', S, P));
  AssertEquals('substring positions', 2, P[0]);
  AssertEquals(4, P[2]);
end;

procedure TFuzzyTests.TestNoMatch;
begin
  AssertEquals(-1, Score('xyz', 'main.pas'));
  AssertEquals(-1, Score('mainx', 'main'));
end;

procedure TFuzzyTests.TestShorterNamesWinWithinATier;
begin
  AssertTrue(Score('main', 'main.pas') > Score('main', 'main.form.long.name.pas'));
end;

{ The cheap test before scoring: the pattern's letters in order, in any
  case, with no allocation; whatever FuzzyMatch accepts passes it. }
procedure TFuzzyTests.TestCouldMatch;
const
  Texts: array[0..4] of string = ('TCodeIndex', 'cui.widgets.codeedit', 'FindSymbols', 'x', 'TList.Add');
  Patterns: array[0..6] of string = ('tci', 'cwcode', 'CODE', 'fs', 'x', 'tlist.add', 'zz');
var
  P, T: string;
  Score: Int;
  Positions: TMatchPositions;
begin
  AssertTrue(CouldMatch('tci', 'TCodeIndex'));
  AssertTrue(CouldMatch('', 'anything'));
  AssertFalse('order matters', CouldMatch('ict', 'TCodeIndex'));
  AssertFalse(CouldMatch('zz', 'TCodeIndex'));
  AssertFalse('longer than the text', CouldMatch('xx', 'x'));
  AssertTrue('across a type and its member', CouldMatchJoined('tlist.add', 'TList', 'Add'));
  AssertTrue(CouldMatchJoined('tl.a', 'TList', 'Add'));
  AssertFalse('the dot between them', CouldMatchJoined('tlistadd.', 'TList', 'Add'));
  AssertFalse(CouldMatchJoined('add.tlist', 'TList', 'Add'));
  for P in Patterns do
    for T in Texts do
      if FuzzyMatch(P, T, Score, Positions) then
        AssertTrue(P + ' in ' + T, CouldMatch(LowerCase(P), T));
end;

{ A score FuzzyMatch cannot beat, found without allocating: a search
  keeping the best hundred skips any text whose bound is below them. }
procedure TFuzzyTests.TestFuzzyBound;
const
  Texts: array[0..6] of string = ('TCodeIndex', 'cui.widgets.codeedit', 'T', 'tcode', 'Text', 'x', 'TList.Add');
  Patterns: array[0..6] of string = ('t', 'tc', 'TCode', 'cwcode', 'x', 'ext', 'tlist.add');
var
  P, T: string;
  Score: Int;
  Positions: TMatchPositions;
begin
  for P in Patterns do
    for T in Texts do
      if FuzzyMatch(P, T, Score, Positions) then
        AssertTrue(P + ' in ' + T, FuzzyBound(LowerCase(P), T) >= Score);
  FuzzyMatch('t', 'Text', Score, Positions);
  AssertEquals('a prefix is bounded by its own score', Score, FuzzyBound('t', 'Text'));
  FuzzyMatch('x', 'Text', Score, Positions);
  AssertTrue('not a prefix: below any prefix', FuzzyBound('x', 'Text') < FuzzyBound('t', 'Text'));
end;

initialization
  RegisterTest(TFuzzyTests);

end.
