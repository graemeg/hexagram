{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.highlighters.tests;

interface

uses
  SysUtils, blaise.testing, bui.widgets.codeedit, hx.ui.highlighters;

type
  THighlighterTests = class(TTestCase)
  private
    FEnd: Int32;
    { The coloured spans of ALine (plain text left out) as "K(text)" items:
      K keyword, C comment, S string, N number, Y symbol, D directive; the
      end state goes to FEnd. }
    function Show(AH: IHighlighter; const ALine: string; AState: Int32 = 0): string;
  published
    procedure TestHighlighterForPath;
    procedure TestEveryCharacterIsCovered;
    procedure TestXmlTags;
    procedure TestXmlCommentsAcrossLines;
    procedure TestXmlTagAcrossLines;
    procedure TestXmlDeclarationCDataAndEntities;
    procedure TestMarkdownHeadingsAndLists;
    procedure TestMarkdownInline;
    procedure TestMarkdownFencedCode;
    procedure TestMarkdownHtmlComment;
    procedure TestAsciiDocTitlesAndAttributes;
    procedure TestAsciiDocComments;
    procedure TestAsciiDocListingBlock;
    procedure TestAsciiDocInline;
  end;

implementation

function KindLetter(AKind: TTokenKind): string;
begin
  case AKind of
    tkKeyword: Result := 'K';
    tkComment: Result := 'C';
    tkString: Result := 'S';
    tkNumber: Result := 'N';
    tkSymbol: Result := 'Y';
    tkDirective: Result := 'D';
  else
    Result := 'T';
  end;
end;

function THighlighterTests.Show(AH: IHighlighter; const ALine: string; AState: Int32 = 0): string;
var
  Spans: TTokenSpans;
  I: Int;
begin
  Spans := AH.Highlight(ALine, AState, FEnd);
  Result := '';
  for I := 0 to Length(Spans) - 1 do
  begin
    if Spans[I].Kind = tkText then
      Continue;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + KindLetter(Spans[I].Kind) + '(' + Copy(ALine, Spans[I].Start, Spans[I].Length) + ')';
  end;
end;

procedure THighlighterTests.TestHighlighterForPath;
begin
  AssertTrue('pascal', HighlighterFor('/a/b.pas') is TPascalHighlighter);
  AssertTrue('xml', HighlighterFor('/a/project.XML') is TXmlHighlighter);
  AssertTrue('xsd', HighlighterFor('s.xsd') is TXmlHighlighter);
  AssertTrue('markdown', HighlighterFor('CLAUDE.md') is TMarkdownHighlighter);
  AssertTrue('asciidoc', HighlighterFor('docs/plan.adoc') is TAsciiDocHighlighter);
  AssertTrue('asciidoc long', HighlighterFor('x.asciidoc') is TAsciiDocHighlighter);
  AssertTrue('none', HighlighterFor('Makefile') = nil);
  AssertTrue('backup', HighlighterFor('project.xml~') = nil);
end;

{ The editor draws only the text inside spans, so plain text needs one too. }
procedure THighlighterTests.TestEveryCharacterIsCovered;

  procedure Check(AH: IHighlighter; const ALine: string);
  var
    Spans: TTokenSpans;
    I, K: Int;
    Covered: Boolean;
    E: Int32;
  begin
    Spans := AH.Highlight(ALine, 0, E);
    for I := 0 to Length(ALine) - 1 do
      if ALine[I] > 32 then
      begin
        Covered := False;
        for K := 0 to Length(Spans) - 1 do
          if (I >= Spans[K].Start) and (I < Spans[K].Start + Spans[K].Length) then
            Covered := True;
        AssertTrue('byte ' + IntToStr(I) + ' of "' + ALine + '"', Covered);
      end;
    for K := 1 to Length(Spans) - 1 do
      AssertTrue('in order: "' + ALine + '"', Spans[K].Start >= Spans[K - 1].Start + Spans[K - 1].Length);
  end;

begin
  Check(TXmlHighlighter.Create(), '  <name>Hexagram &amp; co</name> tail');
  Check(TMarkdownHighlighter.Create(), '- Some **bold** and `code` and [a link](http://x.org).');
  Check(TMarkdownHighlighter.Create(), '> quoted | a | b');
  Check(TAsciiDocHighlighter.Create(), 'Run `x`, see <<p,the plan>> and https://x.org[X] {a}.');
  Check(TAsciiDocHighlighter.Create(), ':toc: left');
  Check(TAsciiDocHighlighter.Create(), 'NOTE: read this');
end;

procedure THighlighterTests.TestXmlTags;
var
  H: IHighlighter;
begin
  H := TXmlHighlighter.Create();
  AssertEquals('Y(<) K(module) Y(=) S("a") Y(>) Y(</) K(module) Y(>)',
    Show(H, '<module id="a">x</module>'));
  AssertEquals(0, FEnd);
  AssertEquals('Y(<) K(br) Y(/>)', Show(H, '<br/>'));
  AssertEquals('Y(<) K(a:b) Y(=) S(''1'') Y(>)', Show(H, '<a:b x=''1''>'));
  AssertEquals('plain text', '', Show(H, 'just text'));
end;

procedure THighlighterTests.TestXmlCommentsAcrossLines;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TXmlHighlighter.Create();
  AssertEquals('Y(<) K(a) Y(>) C(<!-- one)', Show(H, '<a><!-- one'));
  AssertTrue('in a comment', FEnd <> 0);
  S := FEnd;
  AssertEquals('C(two)', Show(H, 'two', S));
  AssertEquals(S, FEnd);
  AssertEquals('C(end -->) Y(<) K(b) Y(>)', Show(H, 'end --><b>', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestXmlTagAcrossLines;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TXmlHighlighter.Create();
  AssertEquals('Y(<) K(project) Y(=) S("x")', Show(H, '<project xmlns="x"'));
  AssertTrue('in a tag', FEnd <> 0);
  S := FEnd;
  AssertEquals('Y(=) S("1") Y(>)', Show(H, '    version="1">', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestXmlDeclarationCDataAndEntities;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TXmlHighlighter.Create();
  AssertEquals('D(<?xml version="1.0"?>)', Show(H, '<?xml version="1.0"?>'));
  AssertEquals('D(<!DOCTYPE html>)', Show(H, '<!DOCTYPE html>'));
  AssertEquals('a &lt; b &#38; c', 'N(&lt;) N(&#38;)', Show(H, 'a &lt; b &#38; c'));
  AssertEquals('S(<![CDATA[ x <y>)', Show(H, '<![CDATA[ x <y>'));
  S := FEnd;
  AssertTrue('in CDATA', S <> 0);
  AssertEquals('S(z]]>) Y(<) K(a) Y(>)', Show(H, 'z]]><a>', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestMarkdownHeadingsAndLists;
var
  H: IHighlighter;
begin
  H := TMarkdownHighlighter.Create();
  AssertEquals('K(# Title)', Show(H, '# Title'));
  AssertEquals('K(### Sub `x`)', Show(H, '### Sub `x`'));
  AssertEquals('not a heading', '', Show(H, '#hashtag'));
  AssertEquals('Y(-) S(`a`)', Show(H, '- `a`'));
  AssertEquals('Y(*)', Show(H, '  * item'));
  AssertEquals('Y(12.)', Show(H, '12. item'));
  AssertEquals('Y(>)', Show(H, '> quoted'));
  AssertEquals('Y(---)', Show(H, '---'));
  AssertEquals('Y(|) Y(|)', Show(H, '| a |'));
end;

procedure THighlighterTests.TestMarkdownInline;
var
  H: IHighlighter;
begin
  H := TMarkdownHighlighter.Create();
  AssertEquals('Y(**) Y(**)', Show(H, 'a **bold** b'));
  AssertEquals('S(`x * y`)', Show(H, 'run `x * y` now'));
  AssertEquals('S(``a`b``)', Show(H, '``a`b``'));
  AssertEquals('Y([) Y(]) D((http://x.org))', Show(H, 'see [docs](http://x.org).'));
  AssertEquals('Y(![) Y(]) D((i.png))', Show(H, '![alt](i.png)'));
  AssertEquals('D(<https://x.org>)', Show(H, '<https://x.org>'));
  AssertEquals('a lone star', '', Show(H, '2 * 3'));
end;

procedure THighlighterTests.TestMarkdownFencedCode;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TMarkdownHighlighter.Create();
  AssertEquals('D(```sh)', Show(H, '```sh'));
  S := FEnd;
  AssertTrue('in a fence', S <> 0);
  AssertEquals('S(# not a heading)', Show(H, '# not a heading', S));
  AssertEquals(S, FEnd);
  AssertEquals('a tilde fence does not close it', 'S(~~~)', Show(H, '~~~', S));
  AssertEquals('D(```)', Show(H, '```', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestMarkdownHtmlComment;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TMarkdownHighlighter.Create();
  AssertEquals('C(<!-- x)', Show(H, '<!-- x'));
  S := FEnd;
  AssertTrue(S <> 0);
  AssertEquals('C(y -->) S(`z`)', Show(H, 'y --> `z`', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestAsciiDocTitlesAndAttributes;
var
  H: IHighlighter;
begin
  H := TAsciiDocHighlighter.Create();
  AssertEquals('K(= Hexagram)', Show(H, '= Hexagram'));
  AssertEquals('K(=== Index)', Show(H, '=== Index'));
  AssertEquals('Y(====)', Show(H, '===='));
  AssertEquals('D(:toc:) D({x})', Show(H, ':toc: left {x}'));
  AssertEquals('D([source,pascal])', Show(H, '[source,pascal]'));
  AssertEquals('D([[anchor]])', Show(H, '[[anchor]]'));
  AssertEquals('K(.A block title)', Show(H, '.A block title'));
  AssertEquals('K(NOTE:)', Show(H, 'NOTE: read this'));
  AssertEquals('Y(*)', Show(H, '* item'));
  AssertEquals('Y(..)', Show(H, '.. nested'));
  AssertEquals('Y(|===)', Show(H, '|==='));
  AssertEquals('Y(|) Y(|)', Show(H, '| a | b'));
  AssertEquals('D(include::other.adoc[])', Show(H, 'include::other.adoc[]'));
  AssertEquals('Y(+)', Show(H, '+'));
end;

procedure THighlighterTests.TestAsciiDocComments;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TAsciiDocHighlighter.Create();
  AssertEquals('C(// note)', Show(H, '// note'));
  AssertEquals(0, FEnd);
  AssertEquals('C(////)', Show(H, '////'));
  S := FEnd;
  AssertTrue('in a comment block', S <> 0);
  AssertEquals('C(= not a title)', Show(H, '= not a title', S));
  AssertEquals('C(////)', Show(H, '////', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestAsciiDocListingBlock;
var
  H: IHighlighter;
  S: Int32;
begin
  H := TAsciiDocHighlighter.Create();
  AssertEquals('Y(----)', Show(H, '----'));
  S := FEnd;
  AssertTrue('in a listing', S <> 0);
  AssertEquals('S(* not a list)', Show(H, '* not a list', S));
  AssertEquals('a longer delimiter does not close it', 'S(------)', Show(H, '------', S));
  AssertEquals('Y(----)', Show(H, '----', S));
  AssertEquals(0, FEnd);
  AssertEquals('Y(....)', Show(H, '....'));
  S := FEnd;
  AssertEquals('S(----)', Show(H, '----', S));
  AssertEquals('Y(....)', Show(H, '....', S));
  AssertEquals(0, FEnd);
end;

procedure THighlighterTests.TestAsciiDocInline;
var
  H: IHighlighter;
begin
  H := TAsciiDocHighlighter.Create();
  AssertEquals('S(`pasbuild test`)', Show(H, 'Run `pasbuild test` first.'));
  AssertEquals('D(<<plan,the plan>>)', Show(H, 'See <<plan,the plan>>.'));
  AssertEquals('D(https://x.org[X])', Show(H, 'At https://x.org[X] now'));
  AssertEquals('D(link:a.html[A])', Show(H, 'A link:a.html[A].'));
  AssertEquals('D({attr})', Show(H, 'Value {attr} here'));
end;

initialization
  RegisterTest(THighlighterTests);
end.
