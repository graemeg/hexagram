{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The lossless lexer: every byte of the source belongs to exactly one
  token, trivia (white space, line breaks, comments, directives) included,
  so the tokens' texts concatenate to the source.  Malformed input never
  fails: an unterminated string ends at the line break, an unterminated
  comment or text block at the end of the source, and any other byte is a
  one-byte skUnknown token.

  Token boundaries follow Blaise's uPasTokeniser (the compiler's own
  scanner), which the corpus parity check compares against. }

unit hx.lang.lexer;

interface

uses
  Generics.Collections, hx.lang.syntax;

type
  TLexToken = record
    Kind: TSyntaxKind;
    { 0-based byte offset and length in the source. }
    Start, Len: Int;
  end;

function Lex(const ASource: string): TList<TLexToken>;

implementation

function IsAlpha(C: Int): Boolean;
begin
  Result := ((C >= 65) and (C <= 90)) or ((C >= 97) and (C <= 122)) or (C = 95);
end;

function IsDigit(C: Int): Boolean;
begin
  Result := (C >= 48) and (C <= 57);
end;

function IsHex(C: Int): Boolean;
begin
  Result := IsDigit(C) or ((C >= 65) and (C <= 70)) or ((C >= 97) and (C <= 102));
end;

type
  TScanner = class
  private
    FSrc: string;
    FLen: Int;
    FPos: Int;
    function At(I: Int): Int;
    procedure Digits(AHex: Boolean);
    function Number(): TSyntaxKind;
    function StringLit(): TSyntaxKind;
    function TextBlock(): TSyntaxKind;
    function BlockComment(AClose: Int; AParen: Boolean): TSyntaxKind;
    function Symbol(): TSyntaxKind;
  public
    constructor Create(const ASource: string);
    function Next(out AToken: TLexToken): Boolean;
  end;

constructor TScanner.Create(const ASource: string);
begin
  FSrc := ASource;
  FLen := Length(ASource);
  FPos := 0;
end;

{ The byte at I, or 0 past the end. }
function TScanner.At(I: Int): Int;
begin
  if (I >= 0) and (I < FLen) then
    Result := FSrc[I]
  else
    Result := 0;
end;

procedure TScanner.Digits(AHex: Boolean);
begin
  while (FPos < FLen) and ((AHex and IsHex(FSrc[FPos])) or (not AHex and IsDigit(FSrc[FPos])) or
    (FSrc[FPos] = 95)) do
    FPos := FPos + 1;
end;

function TScanner.Number(): TSyntaxKind;
var
  C: Int;
begin
  Result := skNumber;
  C := FSrc[FPos];
  if C = 36 then
  begin
    FPos := FPos + 1;
    Digits(True);
    Exit;
  end;
  if C = 37 then
  begin
    FPos := FPos + 1;
    while (FPos < FLen) and ((FSrc[FPos] = 48) or (FSrc[FPos] = 49) or (FSrc[FPos] = 95)) do
      FPos := FPos + 1;
    Exit;
  end;
  if C = 38 then
  begin
    FPos := FPos + 1;
    while (FPos < FLen) and (((FSrc[FPos] >= 48) and (FSrc[FPos] <= 55)) or (FSrc[FPos] = 95)) do
      FPos := FPos + 1;
    Exit;
  end;
  Digits(False);
  { A fraction, unless '..' (a range) follows. }
  if (At(FPos) = 46) and (At(FPos + 1) <> 46) then
  begin
    FPos := FPos + 1;
    Digits(False);
  end;
  if (At(FPos) = 101) or (At(FPos) = 69) then
  begin
    FPos := FPos + 1;
    if (At(FPos) = 43) or (At(FPos) = 45) then
      FPos := FPos + 1;
    Digits(False);
  end;
end;

{ 'quoted' parts (with '' inside), #nn and #$hh codes and ^X control
  characters, joined. }
function TScanner.StringLit(): TSyntaxKind;
var
  C: Int;
begin
  Result := skString;
  while True do
  begin
    C := At(FPos);
    if C = 39 then
    begin
      FPos := FPos + 1;
      while FPos < FLen do
      begin
        if FSrc[FPos] = 39 then
        begin
          FPos := FPos + 1;
          if At(FPos) = 39 then
            FPos := FPos + 1
          else
            Break;
        end
        else if (FSrc[FPos] = 10) or (FSrc[FPos] = 13) then
          Break
        else
          FPos := FPos + 1;
      end;
    end
    else if C = 35 then
    begin
      FPos := FPos + 1;
      if At(FPos) = 36 then
      begin
        FPos := FPos + 1;
        while (FPos < FLen) and IsHex(FSrc[FPos]) do
          FPos := FPos + 1;
      end
      else
        while (FPos < FLen) and IsDigit(FSrc[FPos]) do
          FPos := FPos + 1;
    end
    else if C = 94 then
    begin
      FPos := FPos + 1;
      if ((At(FPos) >= 65) and (At(FPos) <= 90)) or ((At(FPos) >= 97) and (At(FPos) <= 122)) then
        FPos := FPos + 1;
    end
    else
      Break;
  end;
end;

{ ''' then a line break, up to the next ''' not followed by another '. }
function TScanner.TextBlock(): TSyntaxKind;
begin
  Result := skTextBlock;
  FPos := FPos + 3;
  while FPos < FLen do
  begin
    if (FSrc[FPos] = 39) and (At(FPos + 1) = 39) and (At(FPos + 2) = 39) and (At(FPos + 3) <> 39) then
    begin
      FPos := FPos + 3;
      Exit;
    end;
    FPos := FPos + 1;
  end;
end;

// A brace comment, or a paren-star one; a directive when $ follows the opener.
function TScanner.BlockComment(AClose: Int; AParen: Boolean): TSyntaxKind;
begin
  if AParen then
  begin
    if At(FPos + 2) = 36 then Result := skDirective else Result := skComment;
    FPos := FPos + 2;
    while FPos < FLen do
    begin
      if (FSrc[FPos] = 42) and (At(FPos + 1) = 41) then
      begin
        FPos := FPos + 2;
        Exit;
      end;
      FPos := FPos + 1;
    end;
  end
  else
  begin
    if At(FPos + 1) = 36 then Result := skDirective else Result := skComment;
    FPos := FPos + 1;
    while FPos < FLen do
    begin
      if FSrc[FPos] = AClose then
      begin
        FPos := FPos + 1;
        Exit;
      end;
      FPos := FPos + 1;
    end;
  end;
end;

function TScanner.Symbol(): TSyntaxKind;
var
  C, C2: Int;
begin
  C := FSrc[FPos];
  C2 := At(FPos + 1);
  FPos := FPos + 1;
  case C of
    43: Result := skPlus;
    45:
      if C2 = 62 then begin FPos := FPos + 1; Result := skArrow; end
      else Result := skMinus;
    42:
      if C2 = 42 then begin FPos := FPos + 1; Result := skStarStar; end
      else Result := skStar;
    47: Result := skSlash;
    58:
      if C2 = 61 then begin FPos := FPos + 1; Result := skAssign; end
      else Result := skColon;
    61: Result := skEq;
    60:
      if C2 = 62 then begin FPos := FPos + 1; Result := skNotEq; end
      else if C2 = 61 then begin FPos := FPos + 1; Result := skLe; end
      else Result := skLt;
    62:
      if C2 = 61 then begin FPos := FPos + 1; Result := skGe; end
      else Result := skGt;
    40: Result := skLParen;
    41: Result := skRParen;
    91: Result := skLBracket;
    93: Result := skRBracket;
    44: Result := skComma;
    59: Result := skSemi;
    46:
      if C2 = 46 then begin FPos := FPos + 1; Result := skDotDot; end
      else Result := skDot;
    94: Result := skCaret;
    64:
      if C2 = 64 then begin FPos := FPos + 1; Result := skAtAt; end
      else Result := skAt;
    38: Result := skAmp;
  else
    Result := skUnknown;
  end;
end;

function TScanner.Next(out AToken: TLexToken): Boolean;
var
  C, C2: Int;
  K: TSyntaxKind;
begin
  if FPos >= FLen then
    Exit(False);
  AToken.Start := FPos;
  C := FSrc[FPos];
  C2 := At(FPos + 1);
  if (C = 32) or (C = 9) then
  begin
    while (FPos < FLen) and ((FSrc[FPos] = 32) or (FSrc[FPos] = 9)) do
      FPos := FPos + 1;
    K := skWhitespace;
  end
  else if (C = 13) or (C = 10) then
  begin
    if (C = 13) and (C2 = 10) then
      FPos := FPos + 2
    else
      FPos := FPos + 1;
    K := skNewline;
  end
  else if IsAlpha(C) then
  begin
    while (FPos < FLen) and (IsAlpha(FSrc[FPos]) or IsDigit(FSrc[FPos])) do
      FPos := FPos + 1;
    K := KeywordKind(Copy(FSrc, AToken.Start, FPos - AToken.Start));
  end
  else if IsDigit(C) or ((C = 36) and IsHex(C2)) or ((C = 37) and ((C2 = 48) or (C2 = 49))) or
    ((C = 38) and (C2 >= 48) and (C2 <= 55)) then
    K := Number()
  else if (C = 39) and (C2 = 39) and (At(FPos + 2) = 39) and
    ((At(FPos + 3) = 10) or (At(FPos + 3) = 13) or (At(FPos + 3) = 0)) then
    K := TextBlock()
  else if (C = 39) or (C = 35) then
    K := StringLit()
  else if C = 123 then
    K := BlockComment(125, False)
  else if (C = 40) and (C2 = 42) then
    K := BlockComment(0, True)
  else if (C = 47) and (C2 = 47) then
  begin
    while (FPos < FLen) and (FSrc[FPos] <> 10) and (FSrc[FPos] <> 13) do
      FPos := FPos + 1;
    K := skComment;
  end
  else
    K := Symbol();
  AToken.Kind := K;
  AToken.Len := FPos - AToken.Start;
  Result := True;
end;

function Lex(const ASource: string): TList<TLexToken>;
var
  S: TScanner;
  T: TLexToken;
begin
  Result := TList<TLexToken>.Create();
  S := TScanner.Create(ASource);
  while S.Next(T) do
    Result.Add(T);
end;

end.
