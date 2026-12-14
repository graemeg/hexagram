{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The bridge from BlaiseUI key events to Hexagram's keymap: a window's
  KeyPreview feeds every key event to a TKeyDispatcher and runs the action
  it names when one is registered.  While a popup is open (a dialog, a
  menu, Search Everywhere) keys go to it instead, so Escape still closes
  it. }

unit hx.ui.keyboard;

interface

uses
  bui.platform.events, bui.toolkit.widget,
  hx.core.keys, hx.core.keymap, hx.ui.actions;

function KeyInputOf(const E: TKeyEvent; ATimeMs: Int64): TKeyInput;
procedure InstallKeymap(AWindow: TWindow; ADispatcher: TKeyDispatcher; AActions: TActionRegistry);
{ An action's first binding for a menu ('' when unbound); Meta reads Cmd
  on macOS. }
function BindingText(AKeymap: TKeymap; const AAction: string; AMac: Boolean): string;

implementation

uses
  StrUtils, SysUtils, Generics.Collections;

function KeyNameOf(const E: TKeyEvent): string;
begin
  case E.Key of
    kcCharacter: Result := UpperCase(E.KeyText);
    kcEscape: Result := 'Escape';
    kcTab: Result := 'Tab';
    kcBackspace: Result := 'Backspace';
    kcEnter: Result := 'Enter';
    kcSpace: Result := 'Space';
    kcInsert: Result := 'Insert';
    kcDelete: Result := 'Delete';
    kcHome: Result := 'Home';
    kcEnd: Result := 'End';
    kcPageUp: Result := 'PageUp';
    kcPageDown: Result := 'PageDown';
    kcLeft: Result := 'Left';
    kcRight: Result := 'Right';
    kcUp: Result := 'Up';
    kcDown: Result := 'Down';
    kcShift: Result := 'Shift';
    kcControl: Result := 'Ctrl';
    kcAlt: Result := 'Alt';
    kcSuper: Result := 'Meta';
  else
    Result := KeyCodeName(E.Key);
  end;
end;

function KeyInputOf(const E: TKeyEvent; ATimeMs: Int64): TKeyInput;
var
  M: TKeyMods;
begin
  M := [];
  if mdControl in E.Modifiers then M := M + [kmCtrl];
  if mdAlt in E.Modifiers then M := M + [kmAlt];
  if mdShift in E.Modifiers then M := M + [kmShift];
  if mdSuper in E.Modifiers then M := M + [kmMeta];
  Result := KeyInput(KeyNameOf(E), M, E.Phase = kpDown, ATimeMs);
end;

procedure InstallKeymap(AWindow: TWindow; ADispatcher: TKeyDispatcher; AActions: TActionRegistry);
var
  [Weak] W: TWindow;
begin
  W := AWindow;
  AWindow.KeyPreview := function (const E: TKeyEvent): Boolean
    var
      R: TKeyResult;
      A: TUiAction;
    begin
      Result := False;
      { A popup with the focus (a chooser, a dialog) takes the keys; one
        that leaves it in the editor (completion, Parameter Info) does not. }
      if (W = nil) or ((W.TopPopup() <> nil) and W.TopPopup().TakesFocus) then
        Exit;
      R := ADispatcher.Feed(KeyInputOf(E, W.Backend().NowNs() div 1000000));
      case R.Kind of
        krAction:
          begin
            { Alt+Insert: Generate in the editor, New elsewhere. }
            A := AActions.FirstApplying(R.Actions);
            if A <> nil then
            begin
              AActions.Execute(A.Id);
              Result := True;
            end;
          end;
        krPending, krConsumed:
          Result := True;
      end;
    end;
end;

function BindingText(AKeymap: TKeymap; const AAction: string; AMac: Boolean): string;
var
  B: TList<TKeyBinding>;
begin
  B := AKeymap.ActiveBindingsOf(AAction);
  if B.Count = 0 then
    Exit('');
  Result := B[0].ToText();
  if AMac then
    Result := ReplaceAll(Result, 'Meta', 'Cmd');
end;

end.
