{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.templates.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.templates;

type
  TTemplateTests = class(TTestCase)
  published
    procedure TestParse;
    procedure TestBundled;
    procedure TestExpandAtTheCaret;
    procedure TestExpandWithoutVariables;
    procedure TestSurround;
    procedure TestSurroundIndentedLines;
    procedure TestSurroundAtTheTopLevel;
  end;

implementation

const
  Two = '''
    # A comment.

    template b begin ... end
    begin
      $SELECTION$$END$
    end;

    template fori for over an index
    for $I=I$ := 0 to $LAST=Count - 1$ do
    begin
      $SELECTION$$END$
    end;
    ''';

procedure TTemplateTests.TestParse;
var
  L: TList<TLiveTemplate>;
begin
  L := ParseTemplates(Two);
  AssertEquals(2, L.Count);
  AssertEquals('b', L[0].Abbreviation);
  AssertEquals('begin ... end', L[0].Description);
  AssertEquals('the blank line after it left out', 'begin' + #10 + '  $SELECTION$$END$' + #10 + 'end;', L[0].Body);
  AssertEquals('fori', L[1].Abbreviation);
  AssertTrue(L[1].Surrounds);
end;

procedure TTemplateTests.TestBundled;
var
  T: TLiveTemplate;
begin
  AssertTrue(PascalTemplates().Count >= 10);
  AssertTrue('found by its abbreviation', FindTemplate(PascalTemplates(), 'tryf', T));
  AssertEquals('try ... finally', T.Description);
  AssertFalse(FindTemplate(PascalTemplates(), 'nonesuch', T));
  AssertTrue(FindTemplate(PascalTemplates(), 'case', T));
  AssertFalse('case surrounds nothing', T.Surrounds);
end;

{ fori then Tab, on a line indented by two: the lines after the first
  take the line's indentation; the variables are the stops, then $END$. }
procedure TTemplateTests.TestExpandAtTheCaret;
var
  T: TLiveTemplate;
  X: TExpansion;
begin
  FindTemplate(ParseTemplates(Two), 'fori', T);
  X := ExpandTemplate(T, '  ', '');
  AssertEquals('for I := 0 to Count - 1 do' + #10 + '  begin' + #10 + '    ' + #10 + '  end;', X.Text);
  AssertEquals(3, X.Stops.Count);
  AssertEquals('I', Copy(X.Text, X.Stops[0].Offset, X.Stops[0].Length));
  AssertEquals('Count - 1', Copy(X.Text, X.Stops[1].Offset, X.Stops[1].Length));
  AssertEquals('$END$', Pos('  end;', X.Text) - 1, X.Stops[2].Offset);
  AssertEquals(0, X.Stops[2].Length);
end;

procedure TTemplateTests.TestExpandWithoutVariables;
var
  T: TLiveTemplate;
  X: TExpansion;
begin
  FindTemplate(PascalTemplates(), 'wl', T);
  X := ExpandTemplate(T, '', '');
  AssertEquals('WriteLn();', X.Text);
  AssertEquals(1, X.Stops.Count);
  AssertEquals(8, X.Stops[0].Offset);
end;

{ Surround With: the selection's lines in the template's place, indented
  by it, the first line's indentation for every line. }
procedure TTemplateTests.TestSurround;
var
  T: TLiveTemplate;
  X: TExpansion;
begin
  FindTemplate(PascalTemplates(), 'tryf', T);
  X := SurroundLines(T, '    A := 1;' + #10 + '    B := 2;');
  AssertEquals('    try' + #10 + '      A := 1;' + #10 + '      B := 2;' + #10 + '    finally' + #10 + '    end;', X.Text);
  AssertEquals('the caret after the selection', Pos('B := 2;', X.Text) + 7, X.Stops[0].Offset);
end;

{ A selection's lines keep their indentation relative to the first. }
procedure TTemplateTests.TestSurroundIndentedLines;
var
  T: TLiveTemplate;
  X: TExpansion;
begin
  FindTemplate(PascalTemplates(), 'if', T);
  X := SurroundLines(T, '  if A then' + #10 + '    B();');
  AssertEquals('  if True then' + #10 + '  begin' + #10 + '    if A then' + #10 + '      B();' + #10 + '  end;', X.Text);
  AssertEquals('the condition first', 'True', Copy(X.Text, X.Stops[0].Offset, X.Stops[0].Length));
end;

procedure TTemplateTests.TestSurroundAtTheTopLevel;
var
  T: TLiveTemplate;
begin
  FindTemplate(PascalTemplates(), 'b', T);
  AssertEquals('begin' + #10 + '  X();' + #10 + 'end;', SurroundLines(T, 'X();').Text);
end;

initialization
  RegisterTest(TTemplateTests);
end.
