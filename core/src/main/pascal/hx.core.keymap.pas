{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Keymaps and key dispatch (docs/plan.adoc, "Keymaps").

  A keymap maps action ids to bindings and may inherit from a parent,
  overriding only what differs; an action written with no bindings is
  unbound.  The bundled keymaps are text files in src/main/resources/
  keymaps (IntelliJ's come from OpenIDEA, Apache-2.0).

  TKeyDispatcher turns a stream of key inputs into actions: single
  strokes, two-stroke chords (a wrong second stroke is swallowed, as in
  IntelliJ) and double-tapped modifiers (two clean taps of the same bare
  modifier within DoubleTapMs). }

unit hx.core.keymap;

interface

uses
  Generics.Collections, hx.core.keys;

type
  TKeymap = class
  private
    FName: string;
    FId: string;
    FParent: TKeymap;
    FActions: TDictionary<string, TList<TKeyBinding>>;
    FOrder: TList<string>;
  public
    constructor Create(const AId, AName: string; AParent: TKeymap);
    { Replace AAction's bindings in this keymap (none unbinds it). }
    procedure Bind(const AAction: string; ABindings: TList<TKeyBinding>);
    { This keymap's bindings for AAction, else its parent's. }
    function BindingsOf(const AAction: string): TList<TKeyBinding>;
    { Every action with bindings here or in a parent. }
    function Actions(): TList<string>;
    { The action bound to AStroke as a single stroke, or ''. }
    function ActionFor(const AStroke: TKeyStroke): string;
    { The action bound to the chord, or ''. }
    function ActionForChord(const AFirst, ASecond: TKeyStroke): string;
    function StartsChord(const AStroke: TKeyStroke): Boolean;
    { The action bound to double-tapping AModifier ('Shift'), or ''. }
    function ActionForDoubleTap(const AModifier: string): string;
    property Name: string read FName;
    property Id: string read FId;
    property Parent: TKeymap read FParent;
  end;

  TKeyResultKind = (krNone, krAction, krPending, krConsumed);

  TKeyResult = record
    Kind: TKeyResultKind;
    Action: string;
  end;

  TKeyDispatcher = class
  private
    FKeymap: TKeymap;
    FPending: Boolean;
    FChordStart: TKeyStroke;
    FTapKey: string;
    FTapClean: Boolean;
    FLastTapKey: string;
    FLastTapUpMs: Int64;
  public
    const DoubleTapMs = 400;
    constructor Create(AKeymap: TKeymap);
    function Feed(const AInput: TKeyInput): TKeyResult;
    function Pending(): Boolean;
    procedure Reset();
    property Keymap: TKeymap read FKeymap write FKeymap;
  end;

{ Parse a keymap file; unparsable bindings are skipped. }
function LoadKeymap(const AId, AText: string; AParent: TKeymap): TKeymap;
{ A keymap bundled with Hexagram, with its parents, or nil:
  'intellij-windows', 'intellij-macos', 'hexagram-windows',
  'hexagram-macos'. }
function BundledKeymap(const AId: string): TKeymap;
{ The default keymap's id for the host. }
function BundledKeymapNameFor(AMacOS: Boolean): string;
function BundledKeymapIds(): TList<string>;

implementation

uses
  SysUtils;

const
  IntelliJWindows: string = {$EMBEDSTR '../resources/keymaps/intellij-windows.keymap'};
  IntelliJMacOS: string = {$EMBEDSTR '../resources/keymaps/intellij-macos.keymap'};
  HexagramWindows: string = {$EMBEDSTR '../resources/keymaps/hexagram-windows.keymap'};
  HexagramMacOS: string = {$EMBEDSTR '../resources/keymaps/hexagram-macos.keymap'};

constructor TKeymap.Create(const AId, AName: string; AParent: TKeymap);
begin
  FId := AId;
  FName := AName;
  FParent := AParent;
  FActions := TDictionary<string, TList<TKeyBinding>>.Create();
  FOrder := TList<string>.Create();
end;

procedure TKeymap.Bind(const AAction: string; ABindings: TList<TKeyBinding>);
begin
  if not FActions.ContainsKey(AAction) then
    FOrder.Add(AAction);
  FActions[AAction] := ABindings;
end;

function TKeymap.BindingsOf(const AAction: string): TList<TKeyBinding>;
begin
  if FActions.TryGetValue(AAction, Result) then
    Exit;
  if FParent <> nil then
    Exit(FParent.BindingsOf(AAction));
  Result := TList<TKeyBinding>.Create();
end;

function TKeymap.Actions(): TList<string>;
var
  Seen: TDictionary<string, Boolean>;
  K: TKeymap;
  I: Int;
begin
  Result := TList<string>.Create();
  Seen := TDictionary<string, Boolean>.Create();
  K := Self;
  while K <> nil do
  begin
    for I := 0 to K.FOrder.Count - 1 do
      if not Seen.ContainsKey(K.FOrder[I]) then
      begin
        Seen[K.FOrder[I]] := True;
        if BindingsOf(K.FOrder[I]).Count > 0 then
          Result.Add(K.FOrder[I]);
      end;
    K := K.FParent;
  end;
end;

function TKeymap.ActionFor(const AStroke: TKeyStroke): string;
var
  A: TList<string>;
  B: TList<TKeyBinding>;
  I, J: Int;
begin
  A := Actions();
  for I := 0 to A.Count - 1 do
  begin
    B := BindingsOf(A[I]);
    for J := 0 to B.Count - 1 do
      if (B[J].Kind = kbStroke) and B[J].First.Same(AStroke) then
        Exit(A[I]);
  end;
  Result := '';
end;

function TKeymap.ActionForChord(const AFirst, ASecond: TKeyStroke): string;
var
  A: TList<string>;
  B: TList<TKeyBinding>;
  I, J: Int;
begin
  A := Actions();
  for I := 0 to A.Count - 1 do
  begin
    B := BindingsOf(A[I]);
    for J := 0 to B.Count - 1 do
      if (B[J].Kind = kbChord) and B[J].First.Same(AFirst) and B[J].Second.Same(ASecond) then
        Exit(A[I]);
  end;
  Result := '';
end;

function TKeymap.StartsChord(const AStroke: TKeyStroke): Boolean;
var
  A: TList<string>;
  B: TList<TKeyBinding>;
  I, J: Int;
begin
  A := Actions();
  for I := 0 to A.Count - 1 do
  begin
    B := BindingsOf(A[I]);
    for J := 0 to B.Count - 1 do
      if (B[J].Kind = kbChord) and B[J].First.Same(AStroke) then
        Exit(True);
  end;
  Result := False;
end;

function TKeymap.ActionForDoubleTap(const AModifier: string): string;
var
  A: TList<string>;
  B: TList<TKeyBinding>;
  I, J: Int;
begin
  A := Actions();
  for I := 0 to A.Count - 1 do
  begin
    B := BindingsOf(A[I]);
    for J := 0 to B.Count - 1 do
      if (B[J].Kind = kbDoubleModifier) and (B[J].First.Key = AModifier) then
        Exit(A[I]);
  end;
  Result := '';
end;

{ TKeyDispatcher }

constructor TKeyDispatcher.Create(AKeymap: TKeymap);
begin
  FKeymap := AKeymap;
  Reset();
end;

procedure TKeyDispatcher.Reset();
begin
  FPending := False;
  FTapKey := '';
  FTapClean := False;
  FLastTapKey := '';
  FLastTapUpMs := -1000000;
end;

function TKeyDispatcher.Pending(): Boolean;
begin
  Result := FPending;
end;

function ModCount(const S: TKeyStroke): Int;
begin
  Result := Ord(kmCtrl in S.Mods) + Ord(kmAlt in S.Mods) + Ord(kmShift in S.Mods) + Ord(kmMeta in S.Mods);
end;

function Res(AKind: TKeyResultKind; const AAction: string): TKeyResult;
begin
  Result.Kind := AKind;
  Result.Action := AAction;
end;

function TKeyDispatcher.Feed(const AInput: TKeyInput): TKeyResult;
var
  S: TKeyStroke;
  A: string;
begin
  S := AInput.Stroke;
  if S.IsModifierKey() then
  begin
    if AInput.Down then
    begin
      { A modifier alone: the start of a tap, or the second tap. }
      if (S.Mods - [kmShift, kmCtrl, kmAlt, kmMeta] = []) and (ModCount(S) <= 1) then
      begin
        if (FLastTapKey = S.Key) and (AInput.TimeMs - FLastTapUpMs <= DoubleTapMs) then
        begin
          FLastTapKey := '';
          FTapKey := '';
          A := FKeymap.ActionForDoubleTap(S.Key);
          if A <> '' then
            Exit(Res(krAction, A));
        end;
        FTapKey := S.Key;
        FTapClean := True;
      end
      else
        FTapClean := False;
    end
    else
    begin
      if (FTapKey = S.Key) and FTapClean then
      begin
        FLastTapKey := S.Key;
        FLastTapUpMs := AInput.TimeMs;
      end
      else
        FLastTapKey := '';
      FTapKey := '';
    end;
    Exit(Res(krNone, ''));
  end;
  if not AInput.Down then
    Exit(Res(krNone, ''));
  { Any other key breaks a tap sequence. }
  FTapClean := False;
  FLastTapKey := '';
  if FPending then
  begin
    FPending := False;
    A := FKeymap.ActionForChord(FChordStart, S);
    if A <> '' then
      Exit(Res(krAction, A));
    Exit(Res(krConsumed, ''));
  end;
  A := FKeymap.ActionFor(S);
  if A <> '' then
    Exit(Res(krAction, A));
  if FKeymap.StartsChord(S) then
  begin
    FPending := True;
    FChordStart := S;
    Exit(Res(krPending, ''));
  end;
  Result := Res(krNone, '');
end;

function LoadKeymap(const AId, AText: string; AParent: TKeymap): TKeymap;
var
  Lines: TStringArray;
  Line, Key, Value, Name, ParentId: string;
  I, P, Q, Start: Int;
  List: TList<TKeyBinding>;
  B: TKeyBinding;
begin
  Name := AId;
  Result := TKeymap.Create(AId, Name, AParent);
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 10) then
    begin
      Line := Trim(Copy(AText, Start, I - Start));
      Start := I + 1;
      if (Line = '') or (Line[0] = 35) then
        Continue;
      if Pos('name:', Line) = 0 then
      begin
        Result.FName := Trim(Copy(Line, 5, Length(Line) - 5));
        Continue;
      end;
      if Pos('parent:', Line) = 0 then
        Continue;
      P := Pos('=', Line);
      if P < 0 then
        Continue;
      Key := Trim(Copy(Line, 0, P));
      Value := Copy(Line, P + 1, Length(Line) - P - 1);
      List := TList<TKeyBinding>.Create();
      Q := 0;
      while Q <= Length(Value) do
      begin
        P := Q;
        while (P < Length(Value)) and (Value[P] <> 124) do  // |
          P := P + 1;
        if (Trim(Copy(Value, Q, P - Q)) <> '') and ParseBinding(Copy(Value, Q, P - Q), B) then
          List.Add(B);
        Q := P + 1;
      end;
      Result.Bind(Key, List);
    end;
end;

function ParentOf(const AText: string): string;
var
  P, E: Int;
begin
  Result := '';
  P := Pos('parent:', AText);
  if P < 0 then
    Exit;
  E := P;
  while (E < Length(AText)) and (AText[E] <> 10) do
    E := E + 1;
  Result := Trim(Copy(AText, P + 7, E - P - 7));
end;

function BundledText(const AId: string): string;
begin
  if AId = 'intellij-windows' then Result := IntelliJWindows
  else if AId = 'intellij-macos' then Result := IntelliJMacOS
  else if AId = 'hexagram-windows' then Result := HexagramWindows
  else if AId = 'hexagram-macos' then Result := HexagramMacOS
  else
    Result := '';
end;

function BundledKeymap(const AId: string): TKeymap;
var
  Text, P: string;
  Parent: TKeymap;
begin
  Text := BundledText(AId);
  if Text = '' then
    Exit(nil);
  Parent := nil;
  P := ParentOf(Text);
  if P <> '' then
    Parent := BundledKeymap(P);
  Result := LoadKeymap(AId, Text, Parent);
end;

function BundledKeymapNameFor(AMacOS: Boolean): string;
begin
  if AMacOS then
    Result := 'hexagram-macos'
  else
    Result := 'hexagram-windows';
end;

function BundledKeymapIds(): TList<string>;
begin
  Result := TList<string>.Create();
  Result.Add('hexagram-windows');
  Result.Add('hexagram-macos');
  Result.Add('intellij-windows');
  Result.Add('intellij-macos');
end;

end.
