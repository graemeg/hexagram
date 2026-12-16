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

  TRecentLocation = record
    Path: string;
    Line, Col: Int;
    { Edited there, not only visited. }
    Changed: Boolean;
    { When it was last edited (a count, larger later); 0 when never. }
    EditStamp: Int;
  end;

  { Recent Locations (Ctrl+Shift+E): the places visited and edited, the
    latest first.  A place within a few lines of one already listed in
    the same file is that place (moved to the front, changed if either
    was); places follow the lines inserted and deleted above them. }
  TRecentLocations = class
  private
    FItems: TList<TRecentLocation>;
    FCapacity: Int;
    FStamp: Int;
    procedure Add(const ALocation: TLocation; AChanged: Boolean);
  public
    constructor Create(ACapacity: Int = 50);
    procedure Visit(const ALocation: TLocation);
    procedure Change(const ALocation: TLocation);
    { APath's lines AStartLine to AOldEndLine were replaced by text now
      ending at ANewEndLine. }
    procedure Edited(const APath: string; AStartLine, AOldEndLine, ANewEndLine: Int);
    function Count(): Int;
    function Item(AIndex: Int): TRecentLocation;
    { Last Edit Location: the place edited before the one at ACurrent (the
      latest when ACurrent is not an edited place); False when none. }
    function EditBefore(const ACurrent: TLocation; out ATarget: TRecentLocation): Boolean;
  end;

function Location(const APath: string; ALine, ACol: Int): TLocation;
{ Commit Message History: AMessage (less trailing white space) to the front
  of AMessages, the latest first, once each; a blank one is not kept;
  at most ACapacity. }
procedure RememberMessage(AMessages: TList<string>; const AMessage: string; ACapacity: Int);

implementation

uses
  SysUtils, StrUtils;

procedure RememberMessage(AMessages: TList<string>; const AMessage: string; ACapacity: Int);
var
  M: string;
  I: Int;
begin
  M := TrimRight(AMessage);
  if Trim(M) = '' then
    Exit;
  I := AMessages.IndexOf(M);
  if I >= 0 then
    AMessages.Delete(I);
  AMessages.Insert(0, M);
  while AMessages.Count > ACapacity do
    AMessages.Delete(AMessages.Count - 1);
end;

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

const
  { Places closer than this many lines are one. }
  NearLines = 3;

constructor TRecentLocations.Create(ACapacity: Int);
begin
  FItems := TList<TRecentLocation>.Create();
  FCapacity := ACapacity;
end;

procedure TRecentLocations.Add(const ALocation: TLocation; AChanged: Boolean);
var
  I: Int;
  R: TRecentLocation;
begin
  R.Path := ALocation.Path;
  R.Line := ALocation.Line;
  R.Col := ALocation.Col;
  R.Changed := AChanged;
  R.EditStamp := 0;
  if AChanged then
  begin
    FStamp := FStamp + 1;
    R.EditStamp := FStamp;
  end;
  for I := FItems.Count - 1 downto 0 do
    if (FItems[I].Path = ALocation.Path) and (Abs(FItems[I].Line - ALocation.Line) < NearLines) then
    begin
      R.Changed := R.Changed or FItems[I].Changed;
      if FItems[I].EditStamp > R.EditStamp then
        R.EditStamp := FItems[I].EditStamp;
      FItems.Delete(I);
    end;
  FItems.Insert(0, R);
  while FItems.Count > FCapacity do
    FItems.Delete(FItems.Count - 1);
end;

procedure TRecentLocations.Visit(const ALocation: TLocation);
begin
  Add(ALocation, False);
end;

procedure TRecentLocations.Change(const ALocation: TLocation);
begin
  Add(ALocation, True);
end;

procedure TRecentLocations.Edited(const APath: string; AStartLine, AOldEndLine, ANewEndLine: Int);
var
  I: Int;
  R: TRecentLocation;
begin
  for I := 0 to FItems.Count - 1 do
  begin
    R := FItems[I];
    if R.Path <> APath then
      Continue;
    if R.Line > AOldEndLine then
      R.Line := R.Line + ANewEndLine - AOldEndLine
    else if (R.Line > AStartLine) and (R.Line > ANewEndLine) then
      R.Line := ANewEndLine;
    FItems[I] := R;
  end;
end;

function TRecentLocations.Count(): Int;
begin
  Result := FItems.Count;
end;

function TRecentLocations.EditBefore(const ACurrent: TLocation; out ATarget: TRecentLocation): Boolean;
var
  I, Limit, Best: Int;
begin
  Limit := High(Int);
  for I := 0 to FItems.Count - 1 do
    if (FItems[I].EditStamp > 0) and (FItems[I].Path = ACurrent.Path) and
      (Abs(FItems[I].Line - ACurrent.Line) < NearLines) then
      Limit := FItems[I].EditStamp;
  Best := -1;
  for I := 0 to FItems.Count - 1 do
    if (FItems[I].EditStamp > 0) and (FItems[I].EditStamp < Limit) and
      ((Best < 0) or (FItems[I].EditStamp > FItems[Best].EditStamp)) then
      Best := I;
  Result := Best >= 0;
  if Result then
    ATarget := FItems[Best];
end;

function TRecentLocations.Item(AIndex: Int): TRecentLocation;
begin
  Result := FItems[AIndex];
end;

end.
