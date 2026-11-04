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

initialization
  RegisterTest(TFuzzyTests);

end.
