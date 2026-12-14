{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Parameter Info (Ctrl+P) and Quick Documentation, as IntelliJ IDEA shows
  them: popups at the caret that leave the editor the focus.

  Parameter Info lists the routine's signatures, one a line, the argument
  the caret is in marked in the one that fits.  Quick Documentation shows
  the declaration as written, where it is declared, and its comment. }

unit hx.ui.insight;

interface

uses
  Generics.Collections,
  bui.core.geometry, bui.graphics.canvas, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.codeedit, hx.lang.resolve;

type
  TParameterInfoPopup = class(TPopup)
  private
    FInfo: TParameterInfo;
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure Paint(ACanvas: ICanvas); override;
    procedure Describe(ANode: TSemanticNode); override;
  public
    constructor Create(const AInfo: TParameterInfo);
    procedure SetInfo(const AInfo: TParameterInfo);
    property Info: TParameterInfo read FInfo;
    { Signature AIndex as shown: its parameters, or <no parameters>. }
    function LineText(AIndex: Int): string;
  end;

  TQuickDocPopup = class(TPopup)
  private
    FFrame: TVBox;
    FDeclaration, FLocation, FComment: TLabel;
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
  public
    constructor Create(const ADoc: TDocumentation);
    property Declaration: TLabel read FDeclaration;
    property Location: TLabel read FLocation;
    property Comment: TLabel read FComment;
  end;

  { Quick Definition: the definition's lines, read-only and highlighted,
    numbered as in their file, under the file's name. }
  TQuickDefinitionPopup = class(TPopup)
  private
    FCaption: TLabel;
    FCode: TCodeEditor;
    FCodeSize: TSizeF;
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
  public
    constructor Create(const ADef: TDefinition);
    property Caption: TLabel read FCaption;
    property Code: TCodeEditor read FCode;
  end;

implementation

uses
  SysUtils, StrUtils, bui.core.colour, bui.graphics.paint, bui.text.layout, bui.toolkit.theme, hx.core.paths,
  hx.ui.highlighters;

const
  Pad = 8;
  DocWidth = 520;
  { Quick Definition shows at most this many lines and columns; more scroll. }
  DefinitionLines = 20;
  DefinitionColumns = 100;

function NoParameters(): string;
begin
  Result := '<no parameters>';
end;

constructor TParameterInfoPopup.Create(const AInfo: TParameterInfo);
begin
  inherited Create();
  TakesFocus := False;
  Passive := True;
  FInfo := AInfo;
end;

procedure TParameterInfoPopup.SetInfo(const AInfo: TParameterInfo);
begin
  FInfo := AInfo;
  RequestLayout();
  Invalidate();
end;

function TParameterInfoPopup.LineText(AIndex: Int): string;
var
  I: Int;
  S: TSignature;
begin
  S := FInfo.Signatures[AIndex];
  if S.Params.Count = 0 then
    Exit(NoParameters());
  Result := '';
  for I := 0 to S.Params.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + S.Params[I];
  end;
end;

function TParameterInfoPopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
var
  I: Int;
  W: Float32;
  L: TTextLine;
  F: TFont;
begin
  F := Theme().Font(tsBodyStrong);
  W := 0;
  for I := 0 to FInfo.Signatures.Count - 1 do
  begin
    L := TTextLine.Create(F, LineText(I));
    if L.Width() > W then
      W := L.Width();
  end;
  L := TTextLine.Create(F, 'Xg');
  Result := SizeF(W + 2 * Pad, FInfo.Signatures.Count * (L.Height() + 4) + 2 * Pad - 4);
end;

procedure TParameterInfoPopup.Paint(ACanvas: ICanvas);
var
  T: TTheme;
  I, K: Int;
  X, Y, H: Float32;
  S: TSignature;
  Plain, Strong: TFont;
  Ink, Dim: TColor;
  L: TTextLine;
  Text: string;
begin
  inherited Paint(ACanvas);
  T := Theme();
  Plain := T.Font(tsBody);
  Strong := T.Font(tsBodyStrong);
  Ink := T.Color(crText);
  Dim := T.Color(crTextSecondary);
  H := TTextLine.Create(Plain, 'Xg').Height() + 4;
  Y := Pad;
  for I := 0 to FInfo.Signatures.Count - 1 do
  begin
    S := FInfo.Signatures[I];
    X := Pad;
    if S.Params.Count = 0 then
    begin
      L := TTextLine.Create(Plain, NoParameters());
      L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Dim));
    end
    else
      for K := 0 to S.Params.Count - 1 do
      begin
        Text := S.Params[K];
        if K < S.Params.Count - 1 then
          Text := Text + ', ';
        { The argument the caret is in, in the overload that fits. }
        if (I = FInfo.Active) and (K = FInfo.Argument) then
          L := TTextLine.Create(Strong, Text)
        else
          L := TTextLine.Create(Plain, Text);
        if I = FInfo.Active then
          L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink))
        else
          L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Dim));
        X := X + L.Width();
      end;
    Y := Y + H;
  end;
end;

procedure TParameterInfoPopup.Describe(ANode: TSemanticNode);
begin
  ANode.Role := srTooltip;
  if FInfo.Signatures.Count > 0 then
    ANode.Name := LineText(FInfo.Active);
end;

constructor TQuickDocPopup.Create(const ADoc: TDocumentation);
begin
  inherited Create();
  TakesFocus := False;
  DismissOnOutsideClick := True;
  FFrame := TVBox.Create(Self);
  FFrame.Padding := TInsets.Uniform(Pad);
  FFrame.Spacing := 6;
  FDeclaration := TLabel.Create(FFrame, ADoc.Declaration);
  FDeclaration.TextStyle := tsMonospace;
  FDeclaration.WrapWidth := DocWidth;
  FDeclaration.Layout.HAlign := alStart;
  FLocation := TLabel.Create(FFrame, ADoc.Location);
  FLocation.TextStyle := tsCaption;
  FLocation.Layout.HAlign := alStart;
  FComment := TLabel.Create(FFrame, ADoc.Comment);
  FComment.WrapWidth := DocWidth;
  FComment.Layout.HAlign := alStart;
  FComment.Visible := ADoc.Comment <> '';
end;

function TQuickDocPopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
begin
  Result := FFrame.Measure(TSizeConstraints.Loose(SizeF(DocWidth + 2 * Pad, 600)));
end;

procedure TQuickDocPopup.ArrangeContent(const ABounds: TRectF);
begin
  FFrame.Arrange(ABounds);
end;

constructor TQuickDefinitionPopup.Create(const ADef: TDefinition);
var
  Lines, Longest, Start, I: Int;
  Mono: TFont;
begin
  inherited Create();
  TakesFocus := False;
  DismissOnOutsideClick := True;
  FCaption := TLabel.Create(Self, BaseName(ADef.Path));
  FCaption.TextStyle := tsCaption;
  FCode := TCodeEditor.Create(Self);
  FCode.Highlighter := HighlighterFor(ADef.Path);
  FCode.Text := ADef.Text;
  FCode.FirstLineNumber := ADef.FirstLine + 1;
  FCode.ReadOnly := True;
  { As large as its lines, up to a screenful. }
  Lines := 1;
  Longest := 0;
  Start := 0;
  for I := 0 to Length(ADef.Text) do
    if (I = Length(ADef.Text)) or (ADef.Text[I] = 10) then
    begin
      if I - Start > Longest then
        Longest := I - Start;
      if I < Length(ADef.Text) then
        Lines := Lines + 1;
      Start := I + 1;
    end;
  { The editor keeps a spare line below the last: all of a short
    definition shows without a scroll bar. }
  if Lines >= DefinitionLines then
    Lines := DefinitionLines
  else
    Lines := Lines + 1;
  if Longest > DefinitionColumns then
    Longest := DefinitionColumns;
  Mono := Theme().Font(tsMonospace);
  FCodeSize := SizeF(TTextLine.Create(Mono, DupeString(' ', Longest + 2)).Width() + 80,
    Lines * FCode.LineHeight() + 2);
end;

function TQuickDefinitionPopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
var
  C: TSizeF;
begin
  C := FCaption.Measure(TSizeConstraints.Loose(SizeF(FCodeSize.Width, 100)));
  Result := SizeF(FCodeSize.Width + 2 * Pad, C.Height + 6 + FCodeSize.Height + 2 * Pad);
end;

procedure TQuickDefinitionPopup.ArrangeContent(const ABounds: TRectF);
var
  C: TSizeF;
begin
  C := FCaption.Measure(TSizeConstraints.Loose(SizeF(FCodeSize.Width, 100)));
  FCaption.Arrange(RectF(ABounds.Left + Pad, ABounds.Top + Pad, ABounds.Width - 2 * Pad, C.Height));
  FCode.Arrange(RectF(ABounds.Left + Pad, ABounds.Top + Pad + C.Height + 6, ABounds.Width - 2 * Pad,
    ABounds.Height - 2 * Pad - C.Height - 6));
end;

end.
