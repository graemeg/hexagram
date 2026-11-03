{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
(* Conditional compilation as the Blaise compiler does it: $IFDEF, $IFNDEF,
   $ELSE, $ENDIF, $DEFINE and $UNDEF (uLexer.Next).  Tokens in an inactive
   branch become skDisabled trivia, so the parser sees the code the
   compiler sees and the tree still holds every byte. *)

unit hx.lang.conditionals;

interface

uses
  Generics.Collections, hx.lang.lexer;

{ The symbols the compiler defines for this host: BLAISE, the OS (DARWIN,
  LINUX or FREEBSD, with UNIX) and the CPU. }
function DefaultDefines(): TList<string>;
{ Mark the tokens of inactive branches skDisabled, given the defined
  symbols (upper case; the list is not changed). }
procedure ApplyConditionals(ATokens: TList<TLexToken>; const ASource: string; ADefines: TList<string>);

implementation

uses
  SysUtils, hx.lang.syntax;

function DefaultDefines(): TList<string>;
begin
  Result := TList<string>.Create();
  Result.Add('BLAISE');
  {$IFDEF DARWIN}
  Result.Add('DARWIN');
  {$ENDIF}
  {$IFDEF LINUX}
  Result.Add('LINUX');
  {$ENDIF}
  {$IFDEF FREEBSD}
  Result.Add('FREEBSD');
  {$ENDIF}
  {$IFDEF UNIX}
  Result.Add('UNIX');
  {$ENDIF}
  {$IFDEF CPUARM64}
  Result.Add('CPUARM64');
  Result.Add('CPUAARCH64');
  {$ENDIF}
  {$IFDEF CPUX86_64}
  Result.Add('CPUX86_64');
  Result.Add('CPUAMD64');
  {$ENDIF}
end;

function IsNameByte(B: Byte): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or ((B >= Ord('A')) and (B <= Ord('Z'))) or
    ((B >= Ord('0')) and (B <= Ord('9'))) or (B = Ord('_'));
end;

{ A directive's name and first argument, upper case. }
procedure SplitDirective(const AText: string; out AName, AArg: string);
var
  I, J: Int;
begin
  AName := '';
  AArg := '';
  { Past the opener: a brace and $, or a paren, star and $. }
  I := 0;
  while (I < Length(AText)) and (AText[I] <> Ord('$')) do
    I := I + 1;
  I := I + 1;
  J := I;
  while (J < Length(AText)) and IsNameByte(AText[J]) do
    J := J + 1;
  AName := UpperCase(Copy(AText, I, J - I));
  while (J < Length(AText)) and ((AText[J] = 32) or (AText[J] = 9)) do
    J := J + 1;
  I := J;
  while (J < Length(AText)) and IsNameByte(AText[J]) do
    J := J + 1;
  AArg := UpperCase(Copy(AText, I, J - I));
end;

type
  TBranch = record
    { The enclosing code is active, and this branch's condition held. }
    Outer, Taken: Boolean;
  end;

procedure ApplyConditionals(ATokens: TList<TLexToken>; const ASource: string; ADefines: TList<string>);
var
  Defines: TList<string>;
  Stack: TList<TBranch>;
  Active: Boolean;
  I: Int;
  T: TLexToken;
  Name, Arg: string;
  Br: TBranch;

  function Defined(const S: string): Boolean;
  begin
    Result := Defines.IndexOf(S) >= 0;
  end;

begin
  Defines := TList<string>.Create();
  Defines.AddRange(ADefines);
  Stack := TList<TBranch>.Create();
  Active := True;
  for I := 0 to ATokens.Count - 1 do
  begin
    T := ATokens[I];
    if T.Kind = skDirective then
    begin
      SplitDirective(Copy(ASource, T.Start, T.Len), Name, Arg);
      if (Name = 'IFDEF') or (Name = 'IFNDEF') then
      begin
        Br.Outer := Active;
        Br.Taken := Defined(Arg) = (Name = 'IFDEF');
        Stack.Add(Br);
        Active := Br.Outer and Br.Taken;
      end
      else if (Name = 'ELSE') and (Stack.Count > 0) then
      begin
        Br := Stack[Stack.Count - 1];
        Active := Br.Outer and not Br.Taken;
      end
      else if (Name = 'ENDIF') and (Stack.Count > 0) then
      begin
        Active := Stack[Stack.Count - 1].Outer;
        Stack.Delete(Stack.Count - 1);
      end
      else if Active and (Name = 'DEFINE') and not Defined(Arg) then
        Defines.Add(Arg)
      else if Active and (Name = 'UNDEF') and Defined(Arg) then
        Defines.Delete(Defines.IndexOf(Arg));
    end
    else if not Active and not IsTrivia(T.Kind) then
    begin
      T.Kind := skDisabled;
      ATokens[I] := T;
    end;
  end;
end;

end.
