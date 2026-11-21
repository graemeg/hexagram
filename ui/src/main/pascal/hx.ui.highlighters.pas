{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Syntax highlighters for the files beside the Pascal sources: XML
  (project.xml), Markdown and AsciiDoc, and the choice of highlighter for a
  path.  Each is a line-at-a-time IHighlighter (bui.widgets.codeedit): the
  state carried from one line to the next is a comment, CDATA section,
  open tag or delimited block still open.  They use the editor's token
  kinds:

  * XML: tag names keyword, attribute values string, comments comment,
    declarations, processing instructions and DOCTYPE directive, entities
    number, markup punctuation symbol.
  * Markdown: headings keyword, code spans and fenced code string, fences
    and link targets directive, list, quote, table and emphasis markers
    symbol, HTML comments comment.
  * AsciiDoc: section and block titles and admonition labels keyword,
    comments comment, listing, literal and passthrough blocks and
    monospace string, attribute entries and references, block attributes,
    macros, URLs and cross references directive, delimiters and list and
    table markers symbol. }

unit hx.ui.highlighters;

interface

uses
  bui.widgets.codeedit;

type
  TXmlHighlighter = class(IHighlighter)
  public
    function Highlight(const ALine: string; AState: Int32; out AEndState: Int32): TTokenSpans;
  end;

  TMarkdownHighlighter = class(IHighlighter)
  public
    function Highlight(const ALine: string; AState: Int32; out AEndState: Int32): TTokenSpans;
  end;

  TAsciiDocHighlighter = class(IHighlighter)
  public
    function Highlight(const ALine: string; AState: Int32; out AEndState: Int32): TTokenSpans;
  end;

{ The highlighter for APath by its extension, or nil for plain text. }
function HighlighterFor(const APath: string): IHighlighter;

implementation

uses
  SysUtils;

type
  TSpanList = record
    Spans: TTokenSpans;
    Count: Int;
  end;

procedure Add(var L: TSpanList; AStart, ALen: Int; AKind: TTokenKind);
begin
  if ALen <= 0 then
    Exit;
  if L.Count >= Length(L.Spans) then
    SetLength(L.Spans, L.Count * 2 + 8);
  L.Spans[L.Count].Start := AStart;
  L.Spans[L.Count].Length := ALen;
  L.Spans[L.Count].Kind := AKind;
  L.Count := L.Count + 1;
end;

{ The spans, in order, with the text between them as tkText spans: the
  editor draws only the text inside a span. }
function Finish(var L: TSpanList; const ALine: string): TTokenSpans;
var
  K, Pos, Count: Int;
  Spans: TTokenSpans;

  procedure Put(AStart, ALen: Int; AKind: TTokenKind);
  begin
    if ALen <= 0 then
      Exit;
    Spans[Count].Start := AStart;
    Spans[Count].Length := ALen;
    Spans[Count].Kind := AKind;
    Count := Count + 1;
  end;

begin
  SetLength(Spans, L.Count * 2 + 1);
  Count := 0;
  Pos := 0;
  for K := 0 to L.Count - 1 do
  begin
    Put(Pos, L.Spans[K].Start - Pos, tkText);
    Put(L.Spans[K].Start, L.Spans[K].Length, L.Spans[K].Kind);
    Pos := L.Spans[K].Start + L.Spans[K].Length;
  end;
  Put(Pos, Length(ALine) - Pos, tkText);
  SetLength(Spans, Count);
  Result := Spans;
end;

{ The byte at AIndex, or -1 outside the string. }
function At(const S: string; AIndex: Int): Int;
begin
  if (AIndex < 0) or (AIndex >= Length(S)) then
    Result := -1
  else
    Result := S[AIndex];
end;

function Has(const S: string; AIndex: Int; const P: string): Boolean;
var
  I: Int;
begin
  if (AIndex < 0) or (AIndex + Length(P) > Length(S)) then
    Exit(False);
  for I := 0 to Length(P) - 1 do
    if S[AIndex + I] <> P[I] then
      Exit(False);
  Result := True;
end;

{ The index of P in S at or after AFrom and ending by ALimit, or -1. }
function FindFrom(const S: string; AFrom: Int; const P: string; ALimit: Int): Int;
var
  I: Int;
begin
  for I := AFrom to ALimit - Length(P) do
    if Has(S, I, P) then
      Exit(I);
  Result := -1;
end;

function IsSpace(B: Int): Boolean;
begin
  Result := (B = 32) or (B = 9);
end;

function IsDigit(B: Int): Boolean;
begin
  Result := (B >= Ord('0')) and (B <= Ord('9'));
end;

function IsAlpha(B: Int): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or ((B >= Ord('A')) and (B <= Ord('Z'))) or (B >= $80);
end;

function IsAlnum(B: Int): Boolean;
begin
  Result := IsAlpha(B) or IsDigit(B);
end;

function FirstNonSpace(const S: string): Int;
begin
  Result := 0;
  while (Result < Length(S)) and IsSpace(S[Result]) do
    Result := Result + 1;
end;

{ The length of S without trailing blanks. }
function TrimmedEnd(const S: string): Int;
begin
  Result := Length(S);
  while (Result > 0) and IsSpace(S[Result - 1]) do
    Result := Result - 1;
end;

{ The length of the run of byte B starting at AIndex. }
function RunOf(const S: string; AIndex, B: Int): Int;
begin
  Result := 0;
  while At(S, AIndex + Result) = B do
    Result := Result + 1;
end;

{ ------------------------------------------------------------------------
  XML
  ------------------------------------------------------------------------ }

const
  XmlComment = 1;
  XmlCData = 2;
  XmlPI = 3;
  XmlDecl = 4;
  XmlTag = 5;
  XmlDouble = 6;
  XmlSingle = 7;

function IsXmlNameStart(B: Int): Boolean;
begin
  Result := IsAlpha(B) or (B = Ord('_')) or (B = Ord(':'));
end;

function IsXmlNameChar(B: Int): Boolean;
begin
  Result := IsXmlNameStart(B) or IsDigit(B) or (B = Ord('-')) or (B = Ord('.'));
end;

function TXmlHighlighter.Highlight(const ALine: string; AState: Int32; out AEndState: Int32): TTokenSpans;
var
  L: TSpanList;
  I, N, J, Start: Int;
  State: Int32;
  B: Int;

  { A span from AStart to the end of AClose (searched from AFrom), or to the
    end of the line in state AOpen; AAfter is the state once it closes. }
  procedure RunTo(AStart, AFrom: Int; const AClose: string; AKind: TTokenKind; AOpen, AAfter: Int32);
  var
    K: Int;
  begin
    K := FindFrom(ALine, AFrom, AClose, N);
    if K < 0 then
    begin
      Add(L, AStart, N - AStart, AKind);
      I := N;
      State := AOpen;
    end
    else
    begin
      I := K + Length(AClose);
      Add(L, AStart, I - AStart, AKind);
      State := AAfter;
    end;
  end;

begin
  L.Count := 0;
  SetLength(L.Spans, 0);
  N := Length(ALine);
  I := 0;
  State := AState;
  while I < N do
  begin
    if State = XmlComment then
      RunTo(I, I, '-->', tkComment, XmlComment, 0)
    else if State = XmlCData then
      RunTo(I, I, ']]>', tkString, XmlCData, 0)
    else if State = XmlPI then
      RunTo(I, I, '?>', tkDirective, XmlPI, 0)
    else if State = XmlDecl then
      RunTo(I, I, '>', tkDirective, XmlDecl, 0)
    else if State = XmlDouble then
      RunTo(I, I, '"', tkString, XmlDouble, XmlTag)
    else if State = XmlSingle then
      RunTo(I, I, '''', tkString, XmlSingle, XmlTag)
    else if State = XmlTag then
    begin
      B := ALine[I];
      if IsSpace(B) then
        I := I + 1
      else if B = Ord('>') then
      begin
        Add(L, I, 1, tkSymbol);
        I := I + 1;
        State := 0;
      end
      else if Has(ALine, I, '/>') or Has(ALine, I, '?>') then
      begin
        Add(L, I, 2, tkSymbol);
        I := I + 2;
        State := 0;
      end
      else if B = Ord('=') then
      begin
        Add(L, I, 1, tkSymbol);
        I := I + 1;
      end
      else if B = Ord('"') then
        RunTo(I, I + 1, '"', tkString, XmlDouble, XmlTag)
      else if B = Ord('''') then
        RunTo(I, I + 1, '''', tkString, XmlSingle, XmlTag)
      else if IsXmlNameChar(B) then
      begin
        Start := I;
        while (I < N) and IsXmlNameChar(ALine[I]) do
          I := I + 1;
        Add(L, Start, I - Start, tkText);
      end
      else
        I := I + 1;
    end
    else
    begin
      B := ALine[I];
      if Has(ALine, I, '<!--') then
        RunTo(I, I + 4, '-->', tkComment, XmlComment, 0)
      else if Has(ALine, I, '<![CDATA[') then
        RunTo(I, I + 9, ']]>', tkString, XmlCData, 0)
      else if Has(ALine, I, '<?') then
        RunTo(I, I + 2, '?>', tkDirective, XmlPI, 0)
      else if Has(ALine, I, '<!') then
        RunTo(I, I + 2, '>', tkDirective, XmlDecl, 0)
      else if (B = Ord('<')) and (IsXmlNameStart(At(ALine, I + 1)) or
        ((At(ALine, I + 1) = Ord('/')) and IsXmlNameStart(At(ALine, I + 2)))) then
      begin
        if At(ALine, I + 1) = Ord('/') then
        begin
          Add(L, I, 2, tkSymbol);
          I := I + 2;
        end
        else
        begin
          Add(L, I, 1, tkSymbol);
          I := I + 1;
        end;
        Start := I;
        while (I < N) and IsXmlNameChar(ALine[I]) do
          I := I + 1;
        Add(L, Start, I - Start, tkKeyword);
        State := XmlTag;
      end
      else if B = Ord('&') then
      begin
        J := I + 1;
        while (J < N) and (J - I <= 12) and (IsXmlNameChar(ALine[J]) or (ALine[J] = Ord('#'))) do
          J := J + 1;
        if (J > I + 1) and (At(ALine, J) = Ord(';')) then
        begin
          Add(L, I, J + 1 - I, tkNumber);
          I := J + 1;
        end
        else
          I := I + 1;
      end
      else
        I := I + 1;
    end;
  end;
  AEndState := State;
  Result := Finish(L, ALine);
end;

{ ------------------------------------------------------------------------
  Markdown
  ------------------------------------------------------------------------ }

const
  { A fence's state is its kind plus 16 times its length. }
  MdBacktickFence = 1;
  MdTildeFence = 2;
  MdComment = 3;

function TMarkdownHighlighter.Highlight(const ALine: string; AState: Int32; out AEndState: Int32): TTokenSpans;
var
  L: TSpanList;
  I, N, P, E, R, K, FenceChar: Int;
  State: Int32;
  Table: Boolean;

  procedure Inline(AFrom, ATo: Int);
  var
    J, K, Run, Close, B: Int;
  begin
    J := AFrom;
    while J < ATo do
    begin
      B := ALine[J];
      if B = Ord('`') then
      begin
        Run := RunOf(ALine, J, B);
        Close := J + Run;
        K := -1;
        while Close < ATo do
        begin
          if ALine[Close] = Ord('`') then
          begin
            if RunOf(ALine, Close, Ord('`')) = Run then
            begin
              K := Close;
              Break;
            end;
            Close := Close + RunOf(ALine, Close, Ord('`'));
          end
          else
            Close := Close + 1;
        end;
        if K >= 0 then
        begin
          Add(L, J, K + Run - J, tkString);
          J := K + Run;
        end
        else
          J := J + Run;
      end
      else if (ATo = N) and Has(ALine, J, '<!--') then
      begin
        K := FindFrom(ALine, J + 4, '-->', N);
        if K < 0 then
        begin
          Add(L, J, N - J, tkComment);
          J := N;
          State := MdComment;
        end
        else
        begin
          Add(L, J, K + 3 - J, tkComment);
          J := K + 3;
        end;
      end
      else if (B = Ord('<')) and (Has(ALine, J + 1, 'http://') or Has(ALine, J + 1, 'https://') or
        Has(ALine, J + 1, 'mailto:')) and (FindFrom(ALine, J, '>', ATo) > 0) then
      begin
        K := FindFrom(ALine, J, '>', ATo);
        Add(L, J, K + 1 - J, tkDirective);
        J := K + 1;
      end
      else if (B = Ord('[')) or ((B = Ord('!')) and (At(ALine, J + 1) = Ord('['))) then
      begin
        Run := 1;
        if B = Ord('!') then
          Run := 2;
        K := FindFrom(ALine, J + Run, '](', ATo);
        Close := -1;
        if K >= 0 then
          Close := FindFrom(ALine, K + 2, ')', ATo);
        if Close >= 0 then
        begin
          Add(L, J, Run, tkSymbol);
          Inline(J + Run, K);
          Add(L, K, 1, tkSymbol);
          Add(L, K + 1, Close - K, tkDirective);
          J := Close + 1;
        end
        else
          J := J + Run;
      end
      else if (B = Ord('*')) or (B = Ord('_')) then
      begin
        Run := RunOf(ALine, J, B);
        K := -1;
        { Opens when followed by text (and, for _, not inside a word). }
        if (Run <= 3) and (J + Run < ATo) and not IsSpace(ALine[J + Run]) and
          ((B = Ord('*')) or not IsAlnum(At(ALine, J - 1))) then
        begin
          Close := J + Run + 1;
          while Close < ATo do
          begin
            if (ALine[Close] = B) and (RunOf(ALine, Close, B) = Run) and not IsSpace(ALine[Close - 1]) and
              ((B = Ord('*')) or not IsAlnum(At(ALine, Close + Run))) then
            begin
              K := Close;
              Break;
            end;
            Close := Close + 1;
          end;
        end;
        if K >= 0 then
        begin
          Add(L, J, Run, tkSymbol);
          Inline(J + Run, K);
          Add(L, K, Run, tkSymbol);
          J := K + Run;
        end
        else
          J := J + Run;
      end
      else if Table and (B = Ord('|')) then
      begin
        Add(L, J, 1, tkSymbol);
        J := J + 1;
      end
      else if (B = Ord('\')) and (J + 1 < ATo) then
        J := J + 2
      else
        J := J + 1;
    end;
    I := J;
  end;

begin
  L.Count := 0;
  SetLength(L.Spans, 0);
  N := Length(ALine);
  State := AState;
  Table := False;
  P := FirstNonSpace(ALine);
  E := TrimmedEnd(ALine);
  I := 0;
  if (State and 15) = MdBacktickFence then
  begin
    FenceChar := Ord('`');
    R := RunOf(ALine, P, FenceChar);
    if (P <= 3) and (R >= State shr 4) and (P + R = E) then
    begin
      Add(L, P, R, tkDirective);
      State := 0;
    end
    else
      Add(L, P, E - P, tkString);
    AEndState := State;
    Exit(Finish(L, ALine));
  end
  else if (State and 15) = MdTildeFence then
  begin
    FenceChar := Ord('~');
    R := RunOf(ALine, P, FenceChar);
    if (P <= 3) and (R >= State shr 4) and (P + R = E) then
    begin
      Add(L, P, R, tkDirective);
      State := 0;
    end
    else
      Add(L, P, E - P, tkString);
    AEndState := State;
    Exit(Finish(L, ALine));
  end
  else if State = MdComment then
  begin
    K := FindFrom(ALine, 0, '-->', N);
    if K < 0 then
    begin
      Add(L, 0, N, tkComment);
      AEndState := State;
      Exit(Finish(L, ALine));
    end;
    Add(L, 0, K + 3, tkComment);
    State := 0;
    Inline(K + 3, N);
    AEndState := State;
    Exit(Finish(L, ALine));
  end;
  if P >= N then
  begin
    AEndState := 0;
    Exit(Finish(L, ALine));
  end;
  { Fenced code. }
  if P <= 3 then
  begin
    R := RunOf(ALine, P, Ord('`'));
    if (R >= 3) and (FindFrom(ALine, P + R, '`', N) < 0) then
    begin
      Add(L, P, E - P, tkDirective);
      AEndState := MdBacktickFence + 16 * R;
      Exit(Finish(L, ALine));
    end;
    R := RunOf(ALine, P, Ord('~'));
    if R >= 3 then
    begin
      Add(L, P, E - P, tkDirective);
      AEndState := MdTildeFence + 16 * R;
      Exit(Finish(L, ALine));
    end;
    { ATX heading. }
    R := RunOf(ALine, P, Ord('#'));
    if (R >= 1) and (R <= 6) and ((P + R >= N) or IsSpace(ALine[P + R])) then
    begin
      Add(L, P, E - P, tkKeyword);
      AEndState := 0;
      Exit(Finish(L, ALine));
    end;
    { Thematic break or setext underline: one of - * _ = repeated. }
    FenceChar := ALine[P];
    if (FenceChar = Ord('-')) or (FenceChar = Ord('*')) or (FenceChar = Ord('_')) or (FenceChar = Ord('=')) then
    begin
      R := 0;
      K := P;
      while (K < E) and ((ALine[K] = FenceChar) or IsSpace(ALine[K])) do
      begin
        if ALine[K] = FenceChar then
          R := R + 1;
        K := K + 1;
      end;
      if (K = E) and (R >= 3) then
      begin
        Add(L, P, E - P, tkSymbol);
        AEndState := 0;
        Exit(Finish(L, ALine));
      end;
    end;
  end;
  I := P;
  { Block quote markers. }
  while At(ALine, I) = Ord('>') do
  begin
    Add(L, I, 1, tkSymbol);
    I := I + 1;
    while IsSpace(At(ALine, I)) do
      I := I + 1;
  end;
  { A list item marker. }
  K := At(ALine, I);
  if ((K = Ord('-')) or (K = Ord('*')) or (K = Ord('+'))) and IsSpace(At(ALine, I + 1)) then
  begin
    Add(L, I, 1, tkSymbol);
    I := I + 2;
  end
  else if IsDigit(K) then
  begin
    R := I;
    while IsDigit(At(ALine, R)) and (R - I < 9) do
      R := R + 1;
    if ((At(ALine, R) = Ord('.')) or (At(ALine, R) = Ord(')'))) and ((R + 1 >= N) or IsSpace(ALine[R + 1])) then
    begin
      Add(L, I, R + 1 - I, tkSymbol);
      I := R + 1;
    end;
  end;
  Table := At(ALine, I) = Ord('|');
  Inline(I, N);
  AEndState := State;
  Result := Finish(L, ALine);
end;

{ ------------------------------------------------------------------------
  AsciiDoc
  ------------------------------------------------------------------------ }

const
  { A delimited block's state is its kind plus 8 times its length. }
  AdComment = 1;
  AdListing = 2;
  AdLiteral = 3;
  AdPass = 4;
  AdFence = 5;

{ The length of S when it is all byte B (trailing blanks aside), else 0. }
function AllOf(const S: string; B, AEnd: Int): Int;
begin
  if (AEnd = 0) or (RunOf(S, 0, B) < AEnd) then
    Result := 0
  else
    Result := AEnd;
end;

function IsAttrNameChar(B: Int): Boolean;
begin
  Result := IsAlnum(B) or (B = Ord('-')) or (B = Ord('_'));
end;

function TAsciiDocHighlighter.Highlight(const ALine: string; AState: Int32; out AEndState: Int32): TTokenSpans;
var
  L: TSpanList;
  I, N, E, P, R, K, B, Kind, Len: Int;
  Table: Boolean;

  function Delimiter(out AKind: Int): Int;
  begin
    AKind := 0;
    Result := AllOf(ALine, Ord('/'), E);
    if Result >= 4 then
    begin
      AKind := AdComment;
      Exit;
    end;
    Result := AllOf(ALine, Ord('-'), E);
    if Result >= 4 then
    begin
      AKind := AdListing;
      Exit;
    end;
    Result := AllOf(ALine, Ord('.'), E);
    if Result >= 4 then
    begin
      AKind := AdLiteral;
      Exit;
    end;
    Result := AllOf(ALine, Ord('+'), E);
    if Result >= 4 then
    begin
      AKind := AdPass;
      Exit;
    end;
    Result := 0;
  end;

  procedure Inline(AFrom: Int);
  var
    J, K, Run, Start: Int;
    C: Int;
  begin
    J := AFrom;
    while J < N do
    begin
      C := ALine[J];
      if C = Ord('`') then
      begin
        Run := RunOf(ALine, J, C);
        K := FindFrom(ALine, J + Run, Copy(ALine, J, Run), N);
        if K >= 0 then
        begin
          Add(L, J, K + Run - J, tkString);
          J := K + Run;
        end
        else
          J := J + Run;
      end
      else if Has(ALine, J, '<<') and (FindFrom(ALine, J + 2, '>>', N) > 0) then
      begin
        K := FindFrom(ALine, J + 2, '>>', N);
        Add(L, J, K + 2 - J, tkDirective);
        J := K + 2;
      end
      else if (C = Ord('{')) and IsAttrNameChar(At(ALine, J + 1)) then
      begin
        K := J + 1;
        while IsAttrNameChar(At(ALine, K)) do
          K := K + 1;
        if At(ALine, K) = Ord('}') then
        begin
          Add(L, J, K + 1 - J, tkDirective);
          J := K + 1;
        end
        else
          J := J + 1;
      end
      else if IsAlpha(C) and not IsAlnum(At(ALine, J - 1)) then
      begin
        { An inline macro (name:target[text]) or a bare URL. }
        Start := J;
        K := J;
        while IsAlnum(At(ALine, K)) do
          K := K + 1;
        if (At(ALine, K) = Ord(':')) and (At(ALine, K + 1) > 32) then
        begin
          Run := K + 1;
          while (Run < N) and (ALine[Run] > 32) and (ALine[Run] <> Ord('[')) do
            Run := Run + 1;
          if (At(ALine, Run) = Ord('[')) and (FindFrom(ALine, Run, ']', N) > 0) then
          begin
            Run := FindFrom(ALine, Run, ']', N);
            Add(L, Start, Run + 1 - Start, tkDirective);
            J := Run + 1;
          end
          else if Has(ALine, K, '://') then
          begin
            while (Run > K) and ((ALine[Run - 1] = Ord('.')) or (ALine[Run - 1] = Ord(',')) or
              (ALine[Run - 1] = Ord(')'))) do
              Run := Run - 1;
            Add(L, Start, Run - Start, tkDirective);
            J := Run;
          end
          else
            J := K;
        end
        else
          J := K;
      end
      else if Table and (C = Ord('|')) then
      begin
        Add(L, J, 1, tkSymbol);
        J := J + 1;
      end
      else if (C = Ord('\')) and (J + 1 < N) then
        J := J + 2
      else
        J := J + 1;
    end;
  end;

begin
  L.Count := 0;
  SetLength(L.Spans, 0);
  N := Length(ALine);
  E := TrimmedEnd(ALine);
  Table := False;
  AEndState := 0;
  { Inside a delimited block: only its closing delimiter counts. }
  if AState <> 0 then
  begin
    Kind := AState and 7;
    Len := AState shr 3;
    AEndState := AState;
    if Kind = AdFence then
    begin
      if (E = 3) and Has(ALine, 0, '```') then
      begin
        Add(L, 0, 3, tkSymbol);
        AEndState := 0;
      end
      else
        Add(L, 0, E, tkString);
    end
    else if (Delimiter(K) = Len) and (K = Kind) then
    begin
      if Kind = AdComment then
        Add(L, 0, E, tkComment)
      else
        Add(L, 0, E, tkSymbol);
      AEndState := 0;
    end
    else if Kind = AdComment then
      Add(L, 0, E, tkComment)
    else
      Add(L, 0, E, tkString);
    Exit(Finish(L, ALine));
  end;
  if E = 0 then
    Exit(Finish(L, ALine));
  { Delimiters. }
  Len := Delimiter(Kind);
  if Kind <> 0 then
  begin
    if Kind = AdComment then
      Add(L, 0, E, tkComment)
    else
      Add(L, 0, E, tkSymbol);
    AEndState := Kind + 8 * Len;
    Exit(Finish(L, ALine));
  end;
  if Has(ALine, 0, '```') then
  begin
    Add(L, 0, E, tkSymbol);
    AEndState := AdFence;
    Exit(Finish(L, ALine));
  end;
  if (AllOf(ALine, Ord('='), E) >= 4) or (AllOf(ALine, Ord('*'), E) >= 4) or
    (AllOf(ALine, Ord('_'), E) >= 4) or ((E = 2) and Has(ALine, 0, '--')) or
    ((E >= 4) and (Has(ALine, 0, '|===') or Has(ALine, 0, ',===') or Has(ALine, 0, ':==='))) or
    ((E = 1) and (ALine[0] = Ord('+'))) then
  begin
    Add(L, 0, E, tkSymbol);
    Exit(Finish(L, ALine));
  end;
  { Line comment. }
  if Has(ALine, 0, '//') then
  begin
    Add(L, 0, E, tkComment);
    Exit(Finish(L, ALine));
  end;
  { Section title (= or Markdown-style #). }
  B := ALine[0];
  if (B = Ord('=')) or (B = Ord('#')) then
  begin
    R := RunOf(ALine, 0, B);
    if (R <= 6) and IsSpace(At(ALine, R)) then
    begin
      Add(L, 0, E, tkKeyword);
      Exit(Finish(L, ALine));
    end;
  end;
  { Block attributes and anchors. }
  if (B = Ord('[')) and (ALine[E - 1] = Ord(']')) then
  begin
    Add(L, 0, E, tkDirective);
    Exit(Finish(L, ALine));
  end;
  { Block title. }
  if (B = Ord('.')) and (At(ALine, 1) > 32) and (At(ALine, 1) <> Ord('.')) then
  begin
    Add(L, 0, E, tkKeyword);
    Exit(Finish(L, ALine));
  end;
  { Block macro (include::, image::, toc::). }
  K := 0;
  while IsAlnum(At(ALine, K)) do
    K := K + 1;
  if (K > 0) and Has(ALine, K, '::') and (ALine[E - 1] = Ord(']')) then
  begin
    Add(L, 0, E, tkDirective);
    Exit(Finish(L, ALine));
  end;
  I := 0;
  { Attribute entry. }
  if B = Ord(':') then
  begin
    K := 1;
    if At(ALine, K) = Ord('!') then
      K := K + 1;
    while IsAttrNameChar(At(ALine, K)) do
      K := K + 1;
    if At(ALine, K) = Ord('!') then
      K := K + 1;
    if (K > 1) and (At(ALine, K) = Ord(':')) and ((K + 1 >= N) or IsSpace(ALine[K + 1])) then
    begin
      Add(L, 0, K + 1, tkDirective);
      I := K + 1;
    end;
  end;
  { Admonition label. }
  if I = 0 then
  begin
    if Has(ALine, 0, 'NOTE: ') then K := 5
    else if Has(ALine, 0, 'TIP: ') then K := 4
    else if Has(ALine, 0, 'IMPORTANT: ') then K := 10
    else if Has(ALine, 0, 'WARNING: ') then K := 8
    else if Has(ALine, 0, 'CAUTION: ') then K := 8
    else K := 0;
    if K > 0 then
    begin
      Add(L, 0, K, tkKeyword);
      I := K;
    end;
  end;
  { List markers. }
  if I = 0 then
  begin
    P := FirstNonSpace(ALine);
    B := At(ALine, P);
    if (B = Ord('*')) or (B = Ord('.')) then
      R := RunOf(ALine, P, B)
    else if B = Ord('-') then
      R := 1
    else if IsDigit(B) then
    begin
      R := 0;
      while IsDigit(At(ALine, P + R)) do
        R := R + 1;
      if At(ALine, P + R) = Ord('.') then
        R := R + 1
      else
        R := 0;
    end
    else
      R := 0;
    if (R > 0) and IsSpace(At(ALine, P + R)) then
    begin
      Add(L, P, R, tkSymbol);
      I := P + R;
    end;
  end;
  Table := (I = 0) and (B = Ord('|'));
  Inline(I);
  Result := Finish(L, ALine);
end;

{ ------------------------------------------------------------------------
  Choice by path
  ------------------------------------------------------------------------ }

function Extension(const APath: string): string;
var
  I: Int;
begin
  Result := '';
  for I := Length(APath) - 1 downto 0 do
  begin
    if APath[I] = Ord('/') then
      Exit;
    if APath[I] = Ord('.') then
      Exit(LowerCase(Copy(APath, I + 1, Length(APath) - I - 1)));
  end;
end;

function HighlighterFor(const APath: string): IHighlighter;
var
  E: string;
begin
  E := Extension(APath);
  if (E = 'pas') or (E = 'pp') or (E = 'inc') or (E = 'lpr') or (E = 'dpr') then
    Result := TPascalHighlighter.Create()
  else if (E = 'xml') or (E = 'xsd') or (E = 'xsl') or (E = 'xslt') or (E = 'svg') or (E = 'plist') then
    Result := TXmlHighlighter.Create()
  else if (E = 'md') or (E = 'markdown') then
    Result := TMarkdownHighlighter.Create()
  else if (E = 'adoc') or (E = 'asciidoc') then
    Result := TAsciiDocHighlighter.Create()
  else
    Result := nil;
end;

end.
