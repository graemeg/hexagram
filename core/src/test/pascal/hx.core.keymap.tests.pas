{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.keymap.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.keys, hx.core.keymap;

type
  TKeyTests = class(TTestCase)
  published
    procedure TestParseStroke;
    procedure TestParseNormalisesNamesAndOrder;
    procedure TestParseChordAndDoubleModifier;
    procedure TestParseRejectsNonsense;
  end;

  TKeymapTests = class(TTestCase)
  private
    function Map(const AText: string): TKeymap;
    function Key(const AKey: string; AMods: TKeyMods; ATime: Int64 = 0): TKeyInput;
    function Up(const AKey: string; ATime: Int64): TKeyInput;
  published
    procedure TestLoadAndLookUp;
    procedure TestParentAndOverride;
    procedure TestEmptyBindingUnbinds;
    procedure TestActionForStroke;
    procedure TestDispatchSingleStroke;
    procedure TestDispatchChord;
    procedure TestChordMismatchIsConsumed;
    procedure TestDoubleShift;
    procedure TestDoubleShiftNeedsCleanTaps;
    procedure TestDoubleShiftTimesOut;
    procedure TestBundledKeymapsLoad;
    procedure TestHexagramKeymapOverridesIntelliJ;
    { Ctrl+Q (Windows/Linux) and Cmd+Q (macOS) quit Hexagram. }
    procedure TestQuitShortcut;
    { Alt+Insert (Cmd+N on macOS) is New, as in IntelliJ IDEA's Project view. }
    procedure TestNewShortcut;
  end;

implementation

{ TKeyTests }

procedure TKeyTests.TestParseStroke;
var
  B: TKeyBinding;
begin
  AssertTrue(ParseBinding('Ctrl+Shift+N', B));
  AssertTrue(B.Kind = kbStroke);
  AssertEquals('N', B.First.Key);
  AssertTrue(B.First.Mods = [kmCtrl, kmShift]);
  AssertEquals('Ctrl+Shift+N', B.ToText());
end;

procedure TKeyTests.TestParseNormalisesNamesAndOrder;
var
  B: TKeyBinding;
begin
  AssertTrue(ParseBinding('shift+cmd+esc', B));
  AssertEquals('Shift+Meta+Escape', B.ToText());
  AssertTrue(ParseBinding('Alt+Ctrl+f12', B));
  AssertEquals('Ctrl+Alt+F12', B.ToText());
  AssertTrue(ParseBinding('Ctrl+[', B));
  AssertEquals('[', B.First.Key);
  AssertTrue(ParseBinding('Ctrl+=', B));
  AssertEquals('=', B.First.Key);
end;

procedure TKeyTests.TestParseChordAndDoubleModifier;
var
  B: TKeyBinding;
begin
  AssertTrue(ParseBinding('Ctrl+K Ctrl+B', B));
  AssertTrue(B.Kind = kbChord);
  AssertEquals('B', B.Second.Key);
  AssertEquals('Ctrl+K Ctrl+B', B.ToText());
  AssertTrue(ParseBinding('Shift Shift', B));
  AssertTrue(B.Kind = kbDoubleModifier);
  AssertEquals('Shift', B.First.Key);
  AssertEquals('Shift Shift', B.ToText());
end;

procedure TKeyTests.TestParseRejectsNonsense;
var
  B: TKeyBinding;
begin
  AssertFalse('empty', ParseBinding('', B));
  AssertFalse('modifier then stroke', ParseBinding('Ctrl Ctrl+Up', B));
  AssertFalse('three strokes', ParseBinding('A B C', B));
  AssertFalse('two keys', ParseBinding('A+B', B));
end;

{ TKeymapTests }

function TKeymapTests.Map(const AText: string): TKeymap;
begin
  Result := LoadKeymap('test', AText, nil);
end;

function TKeymapTests.Key(const AKey: string; AMods: TKeyMods; ATime: Int64 = 0): TKeyInput;
begin
  Result := KeyInput(AKey, AMods, True, ATime);
end;

function TKeymapTests.Up(const AKey: string; ATime: Int64): TKeyInput;
begin
  Result := KeyInput(AKey, [], False, ATime);
end;

procedure TKeymapTests.TestLoadAndLookUp;
var
  M: TKeymap;
begin
  M := Map('# comment' + #10 + 'name: Test' + #10 + 'a.one = Ctrl+N | F7' + #10 + #10 + 'a.two = Alt+F7');
  AssertEquals('Test', M.Name);
  AssertEquals(2, M.BindingsOf('a.one').Count);
  AssertEquals('F7', M.BindingsOf('a.one')[1].ToText());
  AssertEquals(0, M.BindingsOf('missing').Count);
end;

procedure TKeymapTests.TestParentAndOverride;
var
  P, C: TKeymap;
begin
  P := Map('a.one = Ctrl+N' + #10 + 'a.two = Ctrl+E');
  C := LoadKeymap('child', 'a.two = Alt+E', P);
  AssertEquals('inherited', 'Ctrl+N', C.BindingsOf('a.one')[0].ToText());
  AssertEquals('overridden', 'Alt+E', C.BindingsOf('a.two')[0].ToText());
  AssertEquals(1, C.BindingsOf('a.two').Count);
end;

procedure TKeymapTests.TestEmptyBindingUnbinds;
var
  P, C: TKeymap;
begin
  P := Map('a.one = Ctrl+N');
  C := LoadKeymap('child', 'a.one =', P);
  AssertEquals(0, C.BindingsOf('a.one').Count);
  AssertEquals('', C.ActionFor(Key('N', [kmCtrl]).Stroke));
end;

procedure TKeymapTests.TestActionForStroke;
var
  M: TKeymap;
begin
  M := Map('a.one = Ctrl+N' + #10 + 'a.two = Ctrl+Shift+N');
  AssertEquals('a.one', M.ActionFor(Key('N', [kmCtrl]).Stroke));
  AssertEquals('a.two', M.ActionFor(Key('N', [kmCtrl, kmShift]).Stroke));
  AssertEquals('', M.ActionFor(Key('N', [kmAlt]).Stroke));
end;

procedure TKeymapTests.TestDispatchSingleStroke;
var
  D: TKeyDispatcher;
  R: TKeyResult;
begin
  D := TKeyDispatcher.Create(Map('a.one = Ctrl+N'));
  R := D.Feed(Key('N', [kmCtrl]));
  AssertTrue(R.Kind = krAction);
  AssertEquals('a.one', R.Action);
  AssertTrue('unbound passes through', D.Feed(Key('X', [])).Kind = krNone);
end;

procedure TKeymapTests.TestDispatchChord;
var
  D: TKeyDispatcher;
  R: TKeyResult;
begin
  D := TKeyDispatcher.Create(Map('a.chord = Ctrl+K Ctrl+B'));
  R := D.Feed(Key('K', [kmCtrl]));
  AssertTrue('first stroke waits', R.Kind = krPending);
  AssertTrue(D.Pending());
  AssertTrue('modifier presses do not break the chord', D.Feed(Key('Ctrl', [kmCtrl])).Kind = krNone);
  R := D.Feed(Key('B', [kmCtrl]));
  AssertTrue(R.Kind = krAction);
  AssertEquals('a.chord', R.Action);
  AssertFalse(D.Pending());
end;

procedure TKeymapTests.TestChordMismatchIsConsumed;
var
  D: TKeyDispatcher;
begin
  D := TKeyDispatcher.Create(Map('a.chord = Ctrl+K Ctrl+B'));
  D.Feed(Key('K', [kmCtrl]));
  AssertTrue('a wrong second stroke is swallowed', D.Feed(Key('X', [])).Kind = krConsumed);
  AssertFalse(D.Pending());
end;

procedure TKeymapTests.TestDoubleShift;
var
  D: TKeyDispatcher;
  R: TKeyResult;
begin
  D := TKeyDispatcher.Create(Map('search.everywhere = Shift Shift'));
  AssertTrue(D.Feed(Key('Shift', [kmShift], 0)).Kind = krNone);
  AssertTrue(D.Feed(Up('Shift', 80)).Kind = krNone);
  R := D.Feed(Key('Shift', [kmShift], 200));
  AssertTrue(R.Kind = krAction);
  AssertEquals('search.everywhere', R.Action);
end;

procedure TKeymapTests.TestDoubleShiftNeedsCleanTaps;
var
  D: TKeyDispatcher;
begin
  D := TKeyDispatcher.Create(Map('search.everywhere = Shift Shift'));
  { Shift+A typed in between: not a double tap. }
  D.Feed(Key('Shift', [kmShift], 0));
  D.Feed(Key('A', [kmShift], 30));
  D.Feed(Up('Shift', 60));
  AssertTrue(D.Feed(Key('Shift', [kmShift], 120)).Kind = krNone);
  { Ctrl held with the second Shift: not a double tap either. }
  D.Feed(Up('Shift', 150));
  AssertTrue(D.Feed(Key('Shift', [kmShift, kmCtrl], 200)).Kind = krNone);
end;

procedure TKeymapTests.TestDoubleShiftTimesOut;
var
  D: TKeyDispatcher;
begin
  D := TKeyDispatcher.Create(Map('search.everywhere = Shift Shift'));
  D.Feed(Key('Shift', [kmShift], 0));
  D.Feed(Up('Shift', 50));
  AssertTrue(D.Feed(Key('Shift', [kmShift], 1000)).Kind = krNone);
end;

procedure TKeymapTests.TestBundledKeymapsLoad;
var
  M: TKeymap;
begin
  M := BundledKeymap('intellij-windows');
  AssertEquals('IntelliJ IDEA (Windows/Linux)', M.Name);
  AssertEquals('Ctrl+Shift+N', M.BindingsOf('navigate.gotoFile')[0].ToText());
  AssertEquals('Shift Shift', M.BindingsOf('navigate.searchEverywhere')[0].ToText());
  M := BundledKeymap('intellij-macos');
  AssertEquals('Shift+Meta+O', M.BindingsOf('navigate.gotoFile')[0].ToText());
  AssertTrue('unknown name', BundledKeymap('nope') = nil);
end;

procedure TKeymapTests.TestHexagramKeymapOverridesIntelliJ;
var
  M: TKeymap;
begin
  M := BundledKeymap('hexagram-windows');
  AssertEquals('Hexagram (Windows/Linux)', M.Name);
  AssertEquals('pascal.declarationImplementation',
    M.ActionFor(Key('Up', [kmCtrl, kmShift]).Stroke));
  AssertEquals('pascal.classCompletion', M.ActionFor(Key('C', [kmCtrl, kmShift]).Stroke));
  AssertEquals('still IntelliJ', 'navigate.gotoFile', M.ActionFor(Key('N', [kmCtrl, kmShift]).Stroke));
  AssertEquals('hexagram-macos', BundledKeymapNameFor(True));
end;

procedure TKeymapTests.TestQuitShortcut;
begin
  AssertEquals('file.exit', BundledKeymap('hexagram-windows').ActionFor(Key('Q', [kmCtrl]).Stroke));
  AssertEquals('file.exit', BundledKeymap('hexagram-macos').ActionFor(Key('Q', [kmMeta]).Stroke));
end;

procedure TKeymapTests.TestNewShortcut;
begin
  AssertEquals('project.newFile', BundledKeymap('hexagram-windows').ActionFor(Key('Insert', [kmAlt]).Stroke));
  AssertEquals('project.newFile', BundledKeymap('hexagram-macos').ActionFor(Key('N', [kmMeta]).Stroke));
end;

initialization
  RegisterTest(TKeyTests);
  RegisterTest(TKeymapTests);

end.
