{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The action registry (docs/plan.adoc, "Actions and Search Everywhere"):
  every command has an id (the keymap's: 'navigate.gotoFile'), a text and
  a handler.  Menus, toolbars, Find Action and the keymap all run actions
  through it; a key bound to an action that is not registered passes on
  to the focused widget. }

unit hx.ui.actions;

interface

uses
  Generics.Collections;

type
  TActionProc = reference to procedure();
  TAppliesFunc = reference to function(): Boolean;

  TUiAction = class
  public
    Id: string;
    Text: string;
    Run: TActionProc;
    { Whether the action applies where the focus is (nil: everywhere): a
      key bound to several actions runs the first that applies. }
    Applies: TAppliesFunc;
    constructor Create(const AId, AText: string; ARun: TActionProc);
  end;

  TActionRegistry = class
  private
    FList: TList<TUiAction>;
    FById: TDictionary<string, TUiAction>;
  public
    constructor Create();
    function Add(const AId, AText: string; ARun: TActionProc): TUiAction;
    function Find(const AId: string): TUiAction;
    { False when no such action is registered. }
    function Execute(const AId: string): Boolean;
    function Count(): Int;
    function Item(AIndex: Int): TUiAction;
    { Of AIds, the first registered action that applies; nil for none. }
    function FirstApplying(AIds: TList<string>): TUiAction;
  end;

implementation

constructor TUiAction.Create(const AId, AText: string; ARun: TActionProc);
begin
  Id := AId;
  Text := AText;
  Run := ARun;
end;

constructor TActionRegistry.Create();
begin
  FList := TList<TUiAction>.Create();
  FById := TDictionary<string, TUiAction>.Create();
end;

function TActionRegistry.Add(const AId, AText: string; ARun: TActionProc): TUiAction;
begin
  Result := TUiAction.Create(AId, AText, ARun);
  if not FById.ContainsKey(AId) then
    FList.Add(Result)
  else
    FList[FList.IndexOf(FById[AId])] := Result;
  FById[AId] := Result;
end;

function TActionRegistry.Find(const AId: string): TUiAction;
begin
  if not FById.TryGetValue(AId, Result) then
    Result := nil;
end;

function TActionRegistry.Execute(const AId: string): Boolean;
var
  A: TUiAction;
begin
  A := Find(AId);
  Result := (A <> nil) and (A.Run <> nil);
  if Result then
    A.Run();
end;

function TActionRegistry.FirstApplying(AIds: TList<string>): TUiAction;
var
  Id: string;
  A: TUiAction;
begin
  for Id in AIds do
  begin
    A := Find(Id);
    if (A <> nil) and ((A.Applies = nil) or A.Applies()) then
      Exit(A);
  end;
  Result := nil;
end;

function TActionRegistry.Count(): Int;
begin
  Result := FList.Count;
end;

function TActionRegistry.Item(AIndex: Int): TUiAction;
begin
  Result := FList[AIndex];
end;

end.
