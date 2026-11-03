{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Back and forward navigation (Alt+Left/Right in Maximus, Ctrl+Alt+Left/
  Right in IntelliJ), after Maximus's cursor history (same author).  The
  caller records the location it leaves before every jump; going back
  stores the current location for going forward again. }

unit hx.core.history;

interface

uses
  Generics.Collections;

type
  TLocation = record
    Path: string;
    Line, Col: Int;
  end;

  TNavigationHistory = class
  private
    FBack, FForward: TList<TLocation>;
    FCapacity: Int;
  public
    constructor Create(ACapacity: Int = 200);
    { The location being left by a jump.  Clears the forward list; a
      location on the line already on top is not added again. }
    procedure Remember(const ALocation: TLocation);
    function Back(const ACurrent: TLocation; out ATarget: TLocation): Boolean;
    function Forward(const ACurrent: TLocation; out ATarget: TLocation): Boolean;
    function CanGoBack(): Boolean;
    function CanGoForward(): Boolean;
    function BackCount(): Int;
  end;

function Location(const APath: string; ALine, ACol: Int): TLocation;

implementation

function Location(const APath: string; ALine, ACol: Int): TLocation;
begin
  Result.Path := APath;
  Result.Line := ALine;
  Result.Col := ACol;
end;

function SameLine(const A, B: TLocation): Boolean;
begin
  Result := (A.Path = B.Path) and (A.Line = B.Line);
end;

constructor TNavigationHistory.Create(ACapacity: Int = 200);
begin
  FBack := TList<TLocation>.Create();
  FForward := TList<TLocation>.Create();
  FCapacity := ACapacity;
end;

procedure Push(AList: TList<TLocation>; const L: TLocation; ACapacity: Int);
begin
  if (AList.Count > 0) and SameLine(AList[AList.Count - 1], L) then
    Exit;
  AList.Add(L);
  while AList.Count > ACapacity do
    AList.Delete(0);
end;

procedure TNavigationHistory.Remember(const ALocation: TLocation);
begin
  Push(FBack, ALocation, FCapacity);
  FForward.Clear();
end;

function TNavigationHistory.Back(const ACurrent: TLocation; out ATarget: TLocation): Boolean;
begin
  Result := FBack.Count > 0;
  if not Result then
    Exit;
  ATarget := FBack[FBack.Count - 1];
  FBack.Delete(FBack.Count - 1);
  Push(FForward, ACurrent, FCapacity);
end;

function TNavigationHistory.Forward(const ACurrent: TLocation; out ATarget: TLocation): Boolean;
begin
  Result := FForward.Count > 0;
  if not Result then
    Exit;
  ATarget := FForward[FForward.Count - 1];
  FForward.Delete(FForward.Count - 1);
  Push(FBack, ACurrent, FCapacity);
end;

function TNavigationHistory.CanGoBack(): Boolean;
begin
  Result := FBack.Count > 0;
end;

function TNavigationHistory.CanGoForward(): Boolean;
begin
  Result := FForward.Count > 0;
end;

function TNavigationHistory.BackCount(): Int;
begin
  Result := FBack.Count;
end;

end.
