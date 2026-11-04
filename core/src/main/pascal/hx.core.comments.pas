{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Code > Comment with Line Comment and with Block Comment, as IntelliJ
  IDEA does them, for Pascal: two slashes at the first column of each
  line, and braces around a selection (or parenthesis-star pairs when the
  selection holds a closing brace, which would end a brace comment). }

unit hx.core.comments;

interface

uses
  Generics.Collections;

{ ALines uncommented when every non-blank one is commented ('//' after
  its indentation), else each non-blank one commented at the first
  column.  A single blank line is commented too. }
function ToggleLineComments(ALines: TList<string>): TList<string>;
{ AText without the block comment around it, or wrapped in one. }
function ToggleBlockComment(const AText: string): string;

implementation

uses
  SysUtils, hx.core.text;

function IsBlank(const S: string): Boolean;
begin
  Result := Trim(S) = '';
end;

function Indent(const S: string): Int;
begin
  Result := 0;
  while (Result < Length(S)) and ((S[Result] = 32) or (S[Result] = 9)) do
    Result := Result + 1;
end;

function IsCommented(const S: string): Boolean;
begin
  Result := StartsWith(Copy(S, Indent(S), Length(S)), '//');
end;

function ToggleLineComments(ALines: TList<string>): TList<string>;
var
  I, At: Int;
  All, Any: Boolean;
begin
  Result := TList<string>.Create();
  All := True;
  Any := False;
  for I := 0 to ALines.Count - 1 do
    if not IsBlank(ALines[I]) then
    begin
      Any := True;
      if not IsCommented(ALines[I]) then
        All := False;
    end;
  for I := 0 to ALines.Count - 1 do
    if not Any then
      Result.Add('//' + ALines[I])
    else if IsBlank(ALines[I]) then
      Result.Add(ALines[I])
    else if All then
    begin
      At := Indent(ALines[I]);
      Result.Add(Copy(ALines[I], 0, At) + Copy(ALines[I], At + 2, Length(ALines[I])));
    end
    else
      Result.Add('//' + ALines[I]);
end;

function ToggleBlockComment(const AText: string): string;
begin
  if StartsWith(AText, '{') and not StartsWith(AText, '{$') and EndsWith(AText, '}') and
    (Length(AText) >= 2) then
    Exit(Copy(AText, 1, Length(AText) - 2));
  if StartsWith(AText, '(*') and not StartsWith(AText, '(*$') and EndsWith(AText, '*)') and
    (Length(AText) >= 4) then
    Exit(Copy(AText, 2, Length(AText) - 4));
  if Pos('}', AText) >= 0 then
    Result := '(*' + AText + '*)'
  else
    Result := '{' + AText + '}';
end;

end.
