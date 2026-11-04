{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Token mutations for the parser's fuzz check (docs/plan.adoc, "Language
  engine", parity test 4): delete a random token, or insert a copy of a
  random token before another.  Trivia is never chosen, so a mutant is
  one token away from the source, as a half-typed edit is.  The sequence
  is deterministic for a seed, so a failure can be replayed. }

unit hx.lang.fuzz;

interface

uses
  hx.lang.syntax, hx.lang.lexer;

type
  TMutationKind = (mkNone, mkDelete, mkInsert);

  TMutation = record
    Kind: TMutationKind;
    Text: string;
    { The edit: Removed bytes at Start became Inserted bytes. }
    Start, Removed, Inserted: Int;
    { Where and what, for a report: "delete 'begin' at 12". }
    Description: string;
  end;

{ One mutation of ASource; ASeed advances.  mkNone when ASource has no
  token but trivia. }
function Mutate(const ASource: string; var ASeed: UInt32): TMutation;

implementation

uses
  SysUtils, Generics.Collections;

{ xorshift32: small, fast and the same on every platform. }
function NextRandom(var ASeed: UInt32): UInt32;
var
  X: UInt32;
begin
  X := ASeed;
  if X = 0 then
    X := $9E3779B9;
  X := X xor (X shl 13);
  X := X xor (X shr 17);
  X := X xor (X shl 5);
  ASeed := X;
  Result := X;
end;

function Mutate(const ASource: string; var ASeed: UInt32): TMutation;
var
  All: TList<TLexToken>;
  Words: TList<TLexToken>;
  I: Int;
  T, Before: TLexToken;
  Piece: string;
begin
  Result.Kind := mkNone;
  Result.Text := ASource;
  Result.Description := 'nothing to mutate';
  Result.Start := 0;
  Result.Removed := 0;
  Result.Inserted := 0;
  All := Lex(ASource);
  Words := TList<TLexToken>.Create();
  for I := 0 to All.Count - 1 do
    if not IsTrivia(All[I].Kind) then
      Words.Add(All[I]);
  if Words.Count = 0 then
    Exit;
  T := Words[Int(NextRandom(ASeed) mod UInt32(Words.Count))];
  Piece := Copy(ASource, T.Start, T.Len);
  if NextRandom(ASeed) mod 2 = 0 then
  begin
    Result.Kind := mkDelete;
    Result.Start := T.Start;
    Result.Removed := T.Len;
    Result.Text := Copy(ASource, 0, T.Start) + Copy(ASource, T.Start + T.Len, Length(ASource));
    Result.Description := 'delete ''' + Piece + ''' at ' + IntToStr(T.Start);
  end
  else
  begin
    Before := Words[Int(NextRandom(ASeed) mod UInt32(Words.Count))];
    Result.Kind := mkInsert;
    Result.Start := Before.Start;
    Result.Inserted := T.Len;
    Result.Text := Copy(ASource, 0, Before.Start) + Piece + Copy(ASource, Before.Start, Length(ASource));
    Result.Description := 'insert ''' + Piece + ''' at ' + IntToStr(Before.Start);
  end;
end;

end.
