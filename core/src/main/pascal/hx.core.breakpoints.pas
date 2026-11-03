{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Line breakpoints by file: 0-based lines, as the editor counts them,
  each with an optional condition (an expression the debugger tests). }

unit hx.core.breakpoints;

interface

uses
  Generics.Collections;

type
  TBreakpoints = class
  private
    FByPath: TDictionary<string, TList<Int>>;
    { Path + #0 + line to condition, for breakpoints that have one. }
    FConditions: TDictionary<string, string>;
    function Key(const APath: string; ALine: Int): string;
  public
    constructor Create();
    { Set or clear a breakpoint; True when it is now set. }
    function Toggle(const APath: string; ALine: Int): Boolean;
    function Has(const APath: string; ALine: Int): Boolean;
    { The lines with breakpoints in APath, in order. }
    function Lines(const APath: string): TList<Int>;
    { Files with breakpoints, in order. }
    function Paths(): TList<string>;
    function Count(): Int;
    { The breakpoint's condition; '' when it has none. }
    function Condition(const APath: string; ALine: Int): string;
    { Set the condition of the breakpoint at ALine, setting the breakpoint
      when there is none; '' makes it unconditional. }
    procedure SetCondition(const APath: string; ALine: Int; const ACondition: string);
    { Keep breakpoints on their code when ADelta lines are inserted
      (positive) or deleted (negative) at AFrom: those at or after AFrom
      move, and those on deleted lines go. }
    procedure ShiftLines(const APath: string; AFrom, ADelta: Int);
  end;

implementation

uses
  SysUtils;

constructor TBreakpoints.Create();
begin
  FByPath := TDictionary<string, TList<Int>>.Create();
  FConditions := TDictionary<string, string>.Create();
end;

function TBreakpoints.Key(const APath: string; ALine: Int): string;
begin
  Result := APath + #0 + IntToStr(ALine);
end;

function TBreakpoints.Condition(const APath: string; ALine: Int): string;
begin
  if not FConditions.TryGetValue(Key(APath, ALine), Result) then
    Result := '';
end;

procedure TBreakpoints.SetCondition(const APath: string; ALine: Int; const ACondition: string);
begin
  if not Has(APath, ALine) then
    Toggle(APath, ALine);
  if ACondition = '' then
    FConditions.Remove(Key(APath, ALine))
  else
    FConditions[Key(APath, ALine)] := ACondition;
end;

function TBreakpoints.Toggle(const APath: string; ALine: Int): Boolean;
var
  L: TList<Int>;
  I: Int;
begin
  if not FByPath.TryGetValue(APath, L) then
  begin
    L := TList<Int>.Create();
    FByPath[APath] := L;
  end;
  I := L.IndexOf(ALine);
  if I >= 0 then
  begin
    L.Delete(I);
    FConditions.Remove(Key(APath, ALine));
    if L.Count = 0 then
      FByPath.Remove(APath);
    Exit(False);
  end;
  I := 0;
  while (I < L.Count) and (L[I] < ALine) do
    I := I + 1;
  L.Insert(I, ALine);
  Result := True;
end;

function TBreakpoints.Has(const APath: string; ALine: Int): Boolean;
var
  L: TList<Int>;
begin
  Result := FByPath.TryGetValue(APath, L) and (L.IndexOf(ALine) >= 0);
end;

function TBreakpoints.Lines(const APath: string): TList<Int>;
var
  L: TList<Int>;
begin
  Result := TList<Int>.Create();
  if FByPath.TryGetValue(APath, L) then
    Result.AddRange(L);
end;

function TBreakpoints.Paths(): TList<string>;
var
  K: TList<string>;
  I, J: Int;
  S: string;
begin
  K := FByPath.Keys();
  Result := TList<string>.Create();
  for I := 0 to K.Count - 1 do
  begin
    S := K[I];
    J := 0;
    while (J < Result.Count) and (Result[J] < S) do
      J := J + 1;
    Result.Insert(J, S);
  end;
end;

function TBreakpoints.Count(): Int;
var
  K: TList<string>;
  I: Int;
begin
  Result := 0;
  K := FByPath.Keys();
  for I := 0 to K.Count - 1 do
    Result := Result + FByPath[K[I]].Count;
end;

procedure TBreakpoints.ShiftLines(const APath: string; AFrom, ADelta: Int);
var
  L, Moved: TList<Int>;
  Conds: TDictionary<Int, string>;
  I, N: Int;
  C: string;
begin
  if (ADelta = 0) or not FByPath.TryGetValue(APath, L) then
    Exit;
  Moved := TList<Int>.Create();
  Conds := TDictionary<Int, string>.Create();
  for I := 0 to L.Count - 1 do
  begin
    N := L[I];
    C := Condition(APath, N);
    FConditions.Remove(Key(APath, N));
    if N >= AFrom then
    begin
      if (ADelta < 0) and (N < AFrom - ADelta) then
        Continue;
      N := N + ADelta;
    end;
    Moved.Add(N);
    if C <> '' then
      Conds[N] := C;
  end;
  for I := 0 to Moved.Count - 1 do
    if Conds.TryGetValue(Moved[I], C) then
      FConditions[Key(APath, Moved[I])] := C;
  if Moved.Count = 0 then
    FByPath.Remove(APath)
  else
    FByPath[APath] := Moved;
end;

end.
