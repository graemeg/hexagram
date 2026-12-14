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
    procedure TestDispatchSharedStroke;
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
    { A key bound in a keymap hides its parent's bindings of that key. }
    procedure TestChildHidesParentsStroke;
    procedure TestChildChordHidesParentsStroke;
    procedure TestChildStrokeHidesParentsChord;
    { The user's changes to a keymap: a keymap derived from it, by its id,
      written as text and read back. }
    procedure TestUserKeymap;
    procedure TestOverridesText;
    procedure TestConflicts;
    procedure TestLazarusKeymaps;
    procedure TestDelphiKeymap;
    procedure TestVSCodeKeymaps;
    procedure TestEveryBundledKeymapLoads;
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

{ Alt+Insert is Generate in the editor and New elsewhere: a stroke bound
  to several actions gives them all, in keymap order, for the window to
  run the first that applies. }
procedure TKeymapTests.TestDispatchSharedStroke;
var
  D: TKeyDispatcher;
  R: TKeyResult;
begin
  D := TKeyDispatcher.Create(Map('a.one = Alt+Insert' + #10 + 'a.two = Ctrl+N' + #10 + 'a.three = Alt+Insert'));
  R := D.Feed(Key('Insert', [kmAlt]));
  AssertTrue(R.Kind = krAction);
  AssertEquals('the first', 'a.one', R.Action);
  AssertEquals(2, R.Actions.Count);
  AssertEquals('a.one', R.Actions[0]);
  AssertEquals('a.three', R.Actions[1]);
  R := D.Feed(Key('N', [kmCtrl]));
  AssertEquals(1, R.Actions.Count);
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

procedure TKeymapTests.TestChildHidesParentsStroke;
var
  Parent, Child: TKeymap;
  D: TKeyDispatcher;
  R: TKeyResult;
begin
  Parent := LoadKeymap('p', 'a.one = Ctrl+K' + #10 + 'a.two = F2' + #10 + 'a.copy = Ctrl+Shift+C', nil);
  Child := LoadKeymap('c', 'b.one = Ctrl+K' + #10 + 'a.copy = Ctrl+Alt+C' + #10 + 'b.cls = Ctrl+Shift+C', Parent);
  D := TKeyDispatcher.Create(Child);
  R := D.Feed(Key('K', [kmCtrl]));
  AssertEquals('b.one', R.Action);
  AssertEquals('the parent''s is hidden', 1, R.Actions.Count);
  AssertEquals('a.two', D.Feed(Key('F2', [])).Action);
  AssertEquals('b.cls', Child.ActionFor(Key('C', [kmCtrl, kmShift]).Stroke));
  AssertEquals('a.copy', Child.ActionFor(Key('C', [kmCtrl, kmAlt]).Stroke));
  AssertEquals('a hidden binding is not shown', 0, Child.ActiveBindingsOf('a.one').Count);
  AssertEquals(1, Child.ActiveBindingsOf('a.two').Count);
  AssertEquals('still defined', 1, Child.BindingsOf('a.one').Count);
end;

procedure TKeymapTests.TestChildChordHidesParentsStroke;
var
  Child: TKeymap;
  D: TKeyDispatcher;
begin
  Child := LoadKeymap('c', 'b.settings = Ctrl+K Ctrl+S', LoadKeymap('p', 'a.commit = Ctrl+K', nil));
  D := TKeyDispatcher.Create(Child);
  AssertTrue('the chord waits', D.Feed(Key('K', [kmCtrl])).Kind = krPending);
  AssertEquals('b.settings', D.Feed(Key('S', [kmCtrl])).Action);
  AssertEquals(0, Child.ActiveBindingsOf('a.commit').Count);
end;

procedure TKeymapTests.TestChildStrokeHidesParentsChord;
var
  Child: TKeymap;
  D: TKeyDispatcher;
begin
  Child := LoadKeymap('c', 'b.cut = Ctrl+K', LoadKeymap('p', 'a.chord = Ctrl+K Ctrl+B', nil));
  D := TKeyDispatcher.Create(Child);
  AssertEquals('b.cut', D.Feed(Key('K', [kmCtrl])).Action);
  AssertFalse(D.Pending());
end;

procedure TKeymapTests.TestUserKeymap;
var
  M: TKeymap;
begin
  M := UserKeymap('hexagram-windows', 'code.completion = Ctrl+Alt+Space' + #10 + 'file.save =');
  AssertEquals('hexagram-windows', M.Id);
  AssertEquals('Hexagram (Windows/Linux)', M.Name);
  AssertEquals('Ctrl+Alt+Space', M.BindingsOf('code.completion')[0].ToText());
  AssertEquals('unbound', 0, M.BindingsOf('file.save').Count);
  AssertEquals('the rest as it was', 'Ctrl+Shift+N', M.BindingsOf('navigate.gotoFile')[0].ToText());
  AssertTrue(UserKeymap('nope', '') = nil);
  AssertEquals('no changes: the bundled one', 'hexagram-windows', UserKeymap('hexagram-windows', '').Id);
end;

procedure TKeymapTests.TestOverridesText;
var
  M, Again: TKeymap;
  B: TList<TKeyBinding>;
  One: TKeyBinding;
begin
  M := UserKeymap('hexagram-windows', '');
  M := DeriveKeymap(M);
  B := TList<TKeyBinding>.Create();
  ParseBinding('Ctrl+Alt+Space', One);
  B.Add(One);
  ParseBinding('Ctrl+K Ctrl+Space', One);
  B.Add(One);
  M.Bind('code.completion', B);
  M.Bind('file.save', TList<TKeyBinding>.Create());
  AssertTrue(M.Defines('code.completion'));
  AssertEquals('code.completion = Ctrl+Alt+Space | Ctrl+K Ctrl+Space' + #10 + 'file.save =' + #10,
    OverridesText(M));
  Again := UserKeymap('hexagram-windows', OverridesText(M));
  AssertEquals('Ctrl+K Ctrl+Space', Again.BindingsOf('code.completion')[1].ToText());
  M.Unbind('file.save');
  AssertFalse(M.Defines('file.save'));
  AssertEquals('Ctrl+S', M.BindingsOf('file.save')[0].ToText());
end;

procedure TKeymapTests.TestConflicts;
var
  M: TKeymap;
  B: TKeyBinding;
  C: TList<string>;
begin
  M := BundledKeymap('hexagram-windows');
  ParseBinding('Ctrl+Shift+N', B);
  C := M.Conflicts(B, '');
  AssertEquals(1, C.Count);
  AssertEquals('navigate.gotoFile', C[0]);
  AssertEquals('not itself', 0, M.Conflicts(B, 'navigate.gotoFile').Count);
  ParseBinding('Ctrl+K', B);
  AssertEquals('a chord''s first stroke', 'vcs.commit', M.Conflicts(B, '')[0]);
end;

procedure TKeymapTests.TestLazarusKeymaps;
var
  M: TKeymap;
begin
  M := BundledKeymap('lazarus-windows');
  AssertEquals('Lazarus (Windows/Linux)', M.Name);
  AssertEquals('pascal.classCompletion', M.ActionFor(Key('C', [kmCtrl, kmShift]).Stroke));
  AssertEquals('pascal.declarationImplementation', M.ActionFor(Key('Down', [kmCtrl, kmShift]).Stroke));
  AssertEquals('navigate.declaration', M.ActionFor(Key('Up', [kmAlt]).Stroke));
  AssertEquals('code.insertLiveTemplate', M.ActionFor(Key('J', [kmCtrl]).Stroke));
  AssertEquals('code.parameterInfo', M.ActionFor(Key('Space', [kmCtrl, kmShift]).Stroke));
  AssertEquals('F9 continues a paused program, else debugs', 'debug.resume,run.debug',
    M.ActionsFor(Key('F9', []).Stroke)[0] + ',' + M.ActionsFor(Key('F9', []).Stroke)[1]);
  AssertEquals('run.run', M.ActionFor(Key('F9', [kmCtrl, kmShift]).Stroke));
  AssertEquals('build.buildProject', M.ActionFor(Key('F9', [kmCtrl]).Stroke));
  AssertEquals('debug.stepInto', M.ActionFor(Key('F7', []).Stroke));
  AssertEquals('debug.stepOver', M.ActionFor(Key('F8', []).Stroke));
  AssertEquals('debug.stepOut', M.ActionFor(Key('F8', [kmShift]).Stroke));
  AssertEquals('debug.runToCursor', M.ActionFor(Key('F4', []).Stroke));
  AssertEquals('run.stop', M.ActionFor(Key('F2', [kmCtrl]).Stroke));
  AssertEquals('debug.toggleBreakpoint', M.ActionFor(Key('F5', []).Stroke));
  AssertEquals('refactor.rename', M.ActionFor(Key('F2', []).Stroke));
  AssertEquals('find.inFile', M.ActionFor(Key('F', [kmCtrl]).Stroke));
  AssertEquals('find.replaceInFile', M.ActionFor(Key('R', [kmCtrl]).Stroke));
  AssertEquals('find.next', M.ActionFor(Key('F3', []).Stroke));
  AssertEquals('code.commentLine', M.ActionFor(Key('/', [kmCtrl]).Stroke));
  AssertEquals('kept from Hexagram', 'navigate.gotoFile', M.ActionFor(Key('N', [kmCtrl, kmShift]).Stroke));
  M := BundledKeymap('lazarus-macos');
  AssertEquals('Lazarus (macOS)', M.Name);
  AssertEquals('pascal.classCompletion', M.ActionFor(Key('C', [kmMeta, kmShift]).Stroke));
  AssertEquals('run.debug', M.ActionsFor(Key('R', [kmMeta]).Stroke)[1]);
  AssertEquals('debug.stepOver', M.ActionFor(Key('F8', []).Stroke));
end;

procedure TKeymapTests.TestDelphiKeymap;
var
  M: TKeymap;
begin
  M := BundledKeymap('delphi');
  AssertEquals('Delphi', M.Name);
  AssertEquals('pascal.classCompletion', M.ActionFor(Key('C', [kmCtrl, kmShift]).Stroke));
  AssertEquals('pascal.declarationImplementation', M.ActionFor(Key('Up', [kmCtrl, kmShift]).Stroke));
  AssertEquals('navigate.declaration', M.ActionFor(Key('Up', [kmAlt]).Stroke));
  AssertEquals('refactor.rename', M.ActionFor(Key('E', [kmCtrl, kmShift]).Stroke));
  AssertEquals('find.usages', M.ActionFor(Key('Enter', [kmCtrl, kmShift]).Stroke));
  AssertEquals('navigate.gotoLine', M.ActionFor(Key('G', [kmAlt]).Stroke));
  AssertEquals('run.debug', M.ActionsFor(Key('F9', []).Stroke)[1]);
  AssertEquals('build.buildProject', M.ActionFor(Key('F9', [kmShift]).Stroke));
  AssertEquals('debug.stepOut', M.ActionFor(Key('F8', [kmShift]).Stroke));
  AssertEquals('debug.evaluate', M.ActionFor(Key('F7', [kmCtrl]).Stroke));
end;

procedure TKeymapTests.TestVSCodeKeymaps;
var
  M: TKeymap;
  D: TKeyDispatcher;
begin
  M := BundledKeymap('vscode-windows');
  AssertEquals('VS Code (Windows/Linux)', M.Name);
  AssertEquals('navigate.declaration', M.ActionFor(Key('F12', []).Stroke));
  AssertEquals('code.quickDefinition', M.ActionFor(Key('F12', [kmAlt]).Stroke));
  AssertEquals('find.showUsages', M.ActionFor(Key('F12', [kmShift]).Stroke));
  AssertEquals('navigate.gotoFile', M.ActionFor(Key('P', [kmCtrl]).Stroke));
  AssertEquals('navigate.findAction', M.ActionFor(Key('P', [kmCtrl, kmShift]).Stroke));
  AssertEquals('navigate.fileStructure', M.ActionFor(Key('O', [kmCtrl, kmShift]).Stroke));
  AssertEquals('navigate.gotoSymbol', M.ActionFor(Key('T', [kmCtrl]).Stroke));
  AssertEquals('refactor.rename', M.ActionFor(Key('F2', []).Stroke));
  AssertEquals('code.showIntentions', M.ActionFor(Key('.', [kmCtrl]).Stroke));
  AssertEquals('code.moveLineUp', M.ActionFor(Key('Up', [kmAlt]).Stroke));
  AssertEquals('build.buildProject', M.ActionFor(Key('B', [kmCtrl, kmShift]).Stroke));
  AssertEquals('run.debug', M.ActionsFor(Key('F5', []).Stroke)[1]);
  AssertEquals('debug.stepOver', M.ActionFor(Key('F10', []).Stroke));
  AssertEquals('debug.toggleBreakpoint', M.ActionFor(Key('F9', []).Stroke));
  D := TKeyDispatcher.Create(M);
  AssertTrue(D.Feed(Key('K', [kmCtrl])).Kind = krPending);
  AssertEquals('code.quickDocumentation', D.Feed(Key('I', [kmCtrl])).Action);
  M := BundledKeymap('vscode-macos');
  AssertEquals('VS Code (macOS)', M.Name);
  AssertEquals('navigate.gotoFile', M.ActionFor(Key('P', [kmMeta]).Stroke));
  AssertEquals('navigate.findAction', M.ActionFor(Key('P', [kmMeta, kmShift]).Stroke));
  AssertEquals('navigate.declaration', M.ActionFor(Key('F12', []).Stroke));
end;

procedure TKeymapTests.TestEveryBundledKeymapLoads;
var
  Id: string;
begin
  AssertEquals(9, BundledKeymapIds().Count);
  for Id in BundledKeymapIds() do
  begin
    AssertTrue(Id, BundledKeymap(Id) <> nil);
    AssertTrue(Id + ' has bindings', BundledKeymap(Id).Actions().Count > 50);
  end;
end;

initialization
  RegisterTest(TKeyTests);
  RegisterTest(TKeymapTests);

end.
