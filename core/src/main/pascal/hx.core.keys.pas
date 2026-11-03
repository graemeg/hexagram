{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Key strokes and bindings as keymaps write them (docs/plan.adoc,
  "Keymaps"): "Ctrl+Shift+N", chords "Ctrl+K Ctrl+B", and double-tapped
  modifiers "Shift Shift".  Pure data; the UI turns toolkit key events into
  TKeyInput values.

  Names are normalised: modifiers print in the order Ctrl, Alt, Shift,
  Meta (Meta is Command on macOS); keys are upper-case letters or digits,
  punctuation as itself, or a name (Enter, Escape, F1..F12, Left, ...). }

unit hx.core.keys;

interface

type
  TStringArray = array of string;

  TKeyMod = (kmCtrl, kmAlt, kmShift, kmMeta);
  TKeyMods = set of TKeyMod;

  TKeyStroke = record
    Key: string;
    Mods: TKeyMods;
    function ToText(): string;
    function Same(const AOther: TKeyStroke): Boolean;
    { Shift, Ctrl, Alt or Meta pressed on its own. }
    function IsModifierKey(): Boolean;
  end;

  TKeyBindingKind = (kbStroke, kbChord, kbDoubleModifier);

  TKeyBinding = record
    Kind: TKeyBindingKind;
    First: TKeyStroke;
    { The chord's second stroke. }
    Second: TKeyStroke;
    function ToText(): string;
  end;

  { One key event as the dispatcher sees it. }
  TKeyInput = record
    Stroke: TKeyStroke;
    Down: Boolean;
    TimeMs: Int64;
  end;

function ParseStroke(const AText: string; out AStroke: TKeyStroke): Boolean;
function ParseBinding(const AText: string; out ABinding: TKeyBinding): Boolean;
{ AKey in any accepted spelling; returns '' when it is not a key name. }
function NormaliseKeyName(const AKey: string): string;
function KeyInput(const AKey: string; AMods: TKeyMods; ADown: Boolean; ATimeMs: Int64): TKeyInput;
function Stroke(const AKey: string; AMods: TKeyMods): TKeyStroke;

implementation

uses
  SysUtils;

const
  Names: array[0..29] of string = ('Enter', 'Escape', 'Tab', 'Backspace', 'Delete', 'Insert',
    'Home', 'End', 'PageUp', 'PageDown', 'Left', 'Right', 'Up', 'Down', 'Space',
    'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10', 'F11', 'F12',
    'Shift', 'Ctrl', 'Alt');

function NormaliseKeyName(const AKey: string): string;
var
  L: string;
  I: Int;
begin
  L := LowerCase(Trim(AKey));
  if L = '' then
    Exit('');
  if Length(L) = 1 then
    Exit(UpperCase(L));
  if (L = 'esc') then Exit('Escape');
  if (L = 'return') then Exit('Enter');
  if (L = 'del') then Exit('Delete');
  if (L = 'ins') then Exit('Insert');
  if (L = 'pgup') then Exit('PageUp');
  if (L = 'pgdn') or (L = 'pgdown') then Exit('PageDown');
  if (L = 'control') then Exit('Ctrl');
  if (L = 'option') then Exit('Alt');
  if (L = 'meta') or (L = 'cmd') or (L = 'command') then Exit('Meta');
  for I := 0 to Length(Names) - 1 do
    if LowerCase(Names[I]) = L then
      Exit(Names[I]);
  Result := '';
end;

function ModOf(const AName: string; out AMod: TKeyMod): Boolean;
var
  N: string;
begin
  N := NormaliseKeyName(AName);
  Result := True;
  if N = 'Ctrl' then AMod := kmCtrl
  else if N = 'Alt' then AMod := kmAlt
  else if N = 'Shift' then AMod := kmShift
  else if N = 'Meta' then AMod := kmMeta
  else
    Result := False;
end;

function Stroke(const AKey: string; AMods: TKeyMods): TKeyStroke;
begin
  Result.Key := AKey;
  Result.Mods := AMods;
end;

function KeyInput(const AKey: string; AMods: TKeyMods; ADown: Boolean; ATimeMs: Int64): TKeyInput;
begin
  Result.Stroke := Stroke(NormaliseKeyName(AKey), AMods);
  Result.Down := ADown;
  Result.TimeMs := ATimeMs;
end;

function TKeyStroke.ToText(): string;
begin
  Result := '';
  if kmCtrl in Mods then Result := Result + 'Ctrl+';
  if kmAlt in Mods then Result := Result + 'Alt+';
  if kmShift in Mods then Result := Result + 'Shift+';
  if kmMeta in Mods then Result := Result + 'Meta+';
  Result := Result + Key;
end;

function TKeyStroke.Same(const AOther: TKeyStroke): Boolean;
begin
  Result := (Key = AOther.Key) and (Mods = AOther.Mods);
end;

function TKeyStroke.IsModifierKey(): Boolean;
begin
  Result := (Key = 'Shift') or (Key = 'Ctrl') or (Key = 'Alt') or (Key = 'Meta');
end;

function TKeyBinding.ToText(): string;
begin
  case Kind of
    kbStroke: Result := First.ToText();
    kbChord: Result := First.ToText() + ' ' + Second.ToText();
  else
    Result := First.Key + ' ' + First.Key;
  end;
end;

{ Split AText at ASep, keeping empty parts. }
function Split(const AText: string; ASep: Int): TStringArray;
var
  I, Start, N: Int;
begin
  SetLength(Result, 0);
  N := 0;
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = ASep) then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(AText, Start, I - Start);
      N := N + 1;
      Start := I + 1;
    end;
end;

function ParseStroke(const AText: string; out AStroke: TKeyStroke): Boolean;
var
  Parts: TStringArray;
  I: Int;
  M: TKeyMod;
  Key: string;
begin
  AStroke.Key := '';
  AStroke.Mods := [];
  if Trim(AText) = '' then
    Exit(False);
  { '+' is a key too: "Ctrl++" ends with an empty part. }
  Parts := Split(AText, 43);
  if (Length(Parts) >= 2) and (Parts[Length(Parts) - 1] = '') and (Parts[Length(Parts) - 2] = '') then
  begin
    SetLength(Parts, Length(Parts) - 1);
    Parts[Length(Parts) - 1] := '+';
  end;
  for I := 0 to Length(Parts) - 2 do
  begin
    if not ModOf(Parts[I], M) then
      Exit(False);
    AStroke.Mods := AStroke.Mods + [M];
  end;
  Key := NormaliseKeyName(Parts[Length(Parts) - 1]);
  if Key = '' then
    Exit(False);
  AStroke.Key := Key;
  Result := True;
end;

function ParseBinding(const AText: string; out ABinding: TKeyBinding): Boolean;
var
  Parts: TStringArray;
  Words: array of string;
  I, N: Int;
begin
  ABinding.Kind := kbStroke;
  Parts := Split(Trim(AText), 32);
  SetLength(Words, 0);
  N := 0;
  for I := 0 to Length(Parts) - 1 do
    if Parts[I] <> '' then
    begin
      SetLength(Words, N + 1);
      Words[N] := Parts[I];
      N := N + 1;
    end;
  if N = 1 then
    Exit(ParseStroke(Words[0], ABinding.First));
  if N <> 2 then
    Exit(False);
  if not ParseStroke(Words[0], ABinding.First) or not ParseStroke(Words[1], ABinding.Second) then
    Exit(False);
  if ABinding.First.IsModifierKey() or ABinding.Second.IsModifierKey() then
  begin
    { Only a bare modifier tapped twice: "Shift Shift". }
    if (ABinding.First.Key <> ABinding.Second.Key) or (ABinding.First.Mods <> []) or
      (ABinding.Second.Mods <> []) or not ABinding.Second.IsModifierKey() then
      Exit(False);
    ABinding.Kind := kbDoubleModifier;
    Exit(True);
  end;
  ABinding.Kind := kbChord;
  Result := True;
end;

end.
