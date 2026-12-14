{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Live templates: abbreviations that expand to code (Ctrl+J, or the
  abbreviation then Tab) and the code Surround With (Ctrl+Alt+T) wraps a
  selection in.  Templates are data (resources/templates/pascal.templates,
  whose header gives the format); an expansion is its text and the stops
  Tab moves through. }
unit hx.core.templates;

interface

uses
  Generics.Collections;

type
  TLiveTemplate = record
    Abbreviation: string;
    Description: string;
    { Its lines, $NAME=default$, $END$ and $SELECTION$ in them. }
    Body: string;
    { Holds $SELECTION$: offered by Surround With. }
    Surrounds: Boolean;
  end;

  { A place in an expansion's text the caret moves to: a variable's text
    (selected), then the end. }
  TTemplateStop = record
    Offset, Length: Int;
  end;

  TExpansion = record
    Text: string;
    { The variables in order, then $END$ (length 0). }
    Stops: TList<TTemplateStop>;
  end;

function ParseTemplates(const AText: string): TList<TLiveTemplate>;
{ The templates Hexagram has for Pascal. }
function PascalTemplates(): TList<TLiveTemplate>;
function FindTemplate(ATemplates: TList<TLiveTemplate>; const AAbbreviation: string; out ATemplate: TLiveTemplate): Boolean;
{ ATemplate inserted on a line indented by AIndent (its first line at the
  caret, the rest indented by AIndent), around ASelection ('' for none:
  lines, their shared indentation removed). }
function ExpandTemplate(const ATemplate: TLiveTemplate; const AIndent, ASelection: string): TExpansion;
{ ATemplate around whole lines (ALines): indented as the first of them. }
function SurroundLines(const ATemplate: TLiveTemplate; const ALines: string): TExpansion;

implementation

uses
  SysUtils;

const
  BundledPascal: string = {$EMBEDSTR '../resources/templates/pascal.templates'};

var
  GPascal: TList<TLiveTemplate>;

function SplitLines(const AText: string): TList<string>;
var
  I, Start: Int;
  L: string;
begin
  Result := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 10) then
    begin
      L := Copy(AText, Start, I - Start);
      if (Length(L) > 0) and (L[Length(L) - 1] = 13) then
        L := Copy(L, 0, Length(L) - 1);
      Result.Add(L);
      Start := I + 1;
    end;
end;

function LeadingSpaces(const S: string): Int;
begin
  Result := 0;
  while (Result < Length(S)) and ((S[Result] = 32) or (S[Result] = 9)) do
    Result := Result + 1;
end;

procedure AddTemplate(AList: TList<TLiveTemplate>; const AHeader: string; ABody: TList<string>);
var
  T: TLiveTemplate;
  Rest: string;
  Sp, I: Int;
begin
  while (ABody.Count > 0) and (Trim(ABody[ABody.Count - 1]) = '') do
    ABody.Delete(ABody.Count - 1);
  Rest := Trim(Copy(AHeader, 9, Length(AHeader) - 9));
  Sp := Pos(' ', Rest);
  if Sp < 0 then
  begin
    T.Abbreviation := Rest;
    T.Description := '';
  end
  else
  begin
    T.Abbreviation := Copy(Rest, 0, Sp);
    T.Description := Trim(Copy(Rest, Sp + 1, Length(Rest) - Sp - 1));
  end;
  T.Body := '';
  for I := 0 to ABody.Count - 1 do
  begin
    if I > 0 then
      T.Body := T.Body + #10;
    T.Body := T.Body + ABody[I];
  end;
  T.Surrounds := Pos('$SELECTION$', T.Body) >= 0;
  if T.Abbreviation <> '' then
    AList.Add(T);
end;

function ParseTemplates(const AText: string): TList<TLiveTemplate>;
var
  L: string;
  Header: string;
  Body: TList<string>;
  InTemplate: Boolean;
begin
  Result := TList<TLiveTemplate>.Create();
  Body := TList<string>.Create();
  Header := '';
  InTemplate := False;
  for L in SplitLines(AText) do
    if Pos('template ', L) = 0 then
    begin
      if InTemplate then
        AddTemplate(Result, Header, Body);
      Header := L;
      Body := TList<string>.Create();
      InTemplate := True;
    end
    else if InTemplate then
      Body.Add(L);
  if InTemplate then
    AddTemplate(Result, Header, Body);
end;

function PascalTemplates(): TList<TLiveTemplate>;
begin
  if GPascal = nil then
    GPascal := ParseTemplates(BundledPascal);
  Result := GPascal;
end;

function FindTemplate(ATemplates: TList<TLiveTemplate>; const AAbbreviation: string; out ATemplate: TLiveTemplate): Boolean;
var
  T: TLiveTemplate;
begin
  for T in ATemplates do
    if T.Abbreviation = AAbbreviation then
    begin
      ATemplate := T;
      Exit(True);
    end;
  Result := False;
end;

function Stop(AOffset, ALength: Int): TTemplateStop;
begin
  Result.Offset := AOffset;
  Result.Length := ALength;
end;

{ ASelection's lines without the indentation they share. }
function Dedented(const ASelection: string): TList<string>;
var
  Lines: TList<string>;
  L: string;
  Least, I: Int;
begin
  Lines := SplitLines(ASelection);
  Least := -1;
  for L in Lines do
    if (Trim(L) <> '') and ((Least < 0) or (LeadingSpaces(L) < Least)) then
      Least := LeadingSpaces(L);
  if Least < 0 then
    Least := 0;
  Result := TList<string>.Create();
  for I := 0 to Lines.Count - 1 do
    if Length(Lines[I]) >= Least then
      Result.Add(Copy(Lines[I], Least, Length(Lines[I]) - Least))
    else
      Result.Add('');
end;

function ExpandTemplate(const ATemplate: TLiveTemplate; const AIndent, ASelection: string): TExpansion;
var
  Body, Out_, Name, Default, LinePad: string;
  I, E, Eq, EndAt, K: Int;
  Sel: TList<string>;
begin
  Result.Stops := TList<TTemplateStop>.Create();
  Body := ATemplate.Body;
  Out_ := '';
  EndAt := -1;
  LinePad := '';
  I := 0;
  while I < Length(Body) do
  begin
    if Body[I] = 10 then
    begin
      Out_ := Out_ + #10 + AIndent;
      I := I + 1;
      LinePad := '';
      while (I < Length(Body)) and (Body[I] = 32) do
      begin
        Out_ := Out_ + ' ';
        LinePad := LinePad + ' ';
        I := I + 1;
      end;
      Continue;
    end;
    if Body[I] = Ord('$') then
    begin
      E := I + 1;
      while (E < Length(Body)) and (Body[E] <> Ord('$')) and (Body[E] <> 10) do
        E := E + 1;
      if (E < Length(Body)) and (Body[E] = Ord('$')) and (E > I + 1) then
      begin
        Name := Copy(Body, I + 1, E - I - 1);
        if Name = 'END' then
          EndAt := Length(Out_)
        else if Name = 'SELECTION' then
        begin
          Sel := Dedented(ASelection);
          if ASelection = '' then
            Sel.Clear();
          for K := 0 to Sel.Count - 1 do
          begin
            if K > 0 then
              Out_ := Out_ + #10 + AIndent + LinePad;
            Out_ := Out_ + Sel[K];
          end;
        end
        else
        begin
          Eq := Pos('=', Name);
          if Eq >= 0 then
            Default := Copy(Name, Eq + 1, Length(Name) - Eq - 1)
          else
            Default := Name;
          Result.Stops.Add(Stop(Length(Out_), Length(Default)));
          Out_ := Out_ + Default;
        end;
        I := E + 1;
        Continue;
      end;
    end;
    Out_ := Out_ + Copy(Body, I, 1);
    I := I + 1;
  end;
  if EndAt < 0 then
    EndAt := Length(Out_);
  Result.Stops.Add(Stop(EndAt, 0));
  Result.Text := Out_;
end;

function SurroundLines(const ATemplate: TLiveTemplate; const ALines: string): TExpansion;
var
  Lines: TList<string>;
  Indent: string;
  L: string;
  S: TTemplateStop;
  I: Int;
begin
  Lines := SplitLines(ALines);
  Indent := '';
  for L in Lines do
    if Trim(L) <> '' then
    begin
      Indent := Copy(L, 0, LeadingSpaces(L));
      Break;
    end;
  Result := ExpandTemplate(ATemplate, Indent, ALines);
  Result.Text := Indent + Result.Text;
  for I := 0 to Result.Stops.Count - 1 do
  begin
    S := Result.Stops[I];
    S.Offset := S.Offset + Length(Indent);
    Result.Stops[I] := S;
  end;
end;

end.
