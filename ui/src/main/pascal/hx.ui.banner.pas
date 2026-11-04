{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The strip above a read-only editor: a lock, what the file is, and
  where it comes from, on a background tinted towards the theme's
  warning colour (with a stronger line under it), so a library source
  does not pass for a project file. }

unit hx.ui.banner;

interface

uses
  cui.core.geometry, cui.graphics.canvas, cui.text.layout,
  cui.toolkit.types, cui.toolkit.theme, cui.toolkit.theme.highcontrast, cui.toolkit.widget;

type
  TReadOnlyBanner = class(TWidget)
  private
    FTitle, FDetail: string;
    FTitleLine, FDetailLine: TTextLine;
    procedure Shape();
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure Paint(ACanvas: ICanvas); override;
    procedure Describe(ANode: TSemanticNode); override;
  public
    { ATitle reads first ("Library source (read-only)."), ADetail after
      it in the secondary colour (the artefact and the path). }
    constructor Create(AParent: TWidget; const ATitle, ADetail: string);
    property Title: string read FTitle;
    property Detail: string read FDetail;
  end;

implementation

uses
  cui.core.colour, cui.graphics.paint, cui.graphics.hvif, hx.ui.icons;

const
  PadX = 10;
  IconSize = 16;
  Gap = 8;
  Height_ = 30;

constructor TReadOnlyBanner.Create(AParent: TWidget; const ATitle, ADetail: string);
begin
  inherited Create(AParent);
  FTitle := ATitle;
  FDetail := ADetail;
end;

procedure TReadOnlyBanner.Shape();
begin
  if FTitleLine = nil then
  begin
    FTitleLine := TTextLine.Create(Theme().Font(tsBody), FTitle);
    FDetailLine := TTextLine.Create(Theme().Font(tsBody), FDetail);
  end;
end;

function TReadOnlyBanner.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
begin
  Shape();
  Result := SizeF(PadX * 2 + IconSize + Gap + FTitleLine.Width() + Gap + FDetailLine.Width(), Height_);
end;

procedure TReadOnlyBanner.Paint(ACanvas: ICanvas);
var
  T: TTheme;
  Back, Line, Ink: TColor;
  Lock: THvifIcon;
  X, Y, LineWidth: Float32;
begin
  Shape();
  T := Theme();
  LineWidth := 1;
  Ink := T.Color(crTextSecondary);
  if T is THighContrastTheme then
  begin
    { A solid line in the warning colour and full-strength text. }
    Back := T.Color(crSurface).Mix(T.Color(crWarning), 0.15);
    Line := T.Color(crWarning);
    LineWidth := 2;
    Ink := T.Color(crText);
  end
  else if T.Dark then
  begin
    Back := T.Color(crSurface).Mix(T.Color(crWarning), 0.2);
    Line := T.Color(crSurface).Mix(T.Color(crWarning), 0.55);
  end
  else
  begin
    Back := T.Color(crSurface).Mix(T.Color(crWarning), 0.1);
    Line := T.Color(crSurface).Mix(T.Color(crWarning), 0.35);
  end;
  ACanvas.FillRect(RectF(0, 0, Bounds.Width, Bounds.Height), PaintSolid(Back));
  ACanvas.FillRect(RectF(0, Bounds.Height - LineWidth, Bounds.Width, LineWidth), PaintSolid(Line));
  X := PadX;
  Lock := Icon('locked');
  if Lock <> nil then
    Lock.Draw(ACanvas, RectF(X, (Bounds.Height - IconSize) / 2, IconSize, IconSize));
  X := X + IconSize + Gap;
  Y := (Bounds.Height - FTitleLine.Height()) / 2;
  FTitleLine.DrawAt(ACanvas, PointF(X, Y), PaintSolid(T.Color(crText)));
  X := X + FTitleLine.Width() + Gap;
  FDetailLine.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink));
end;

procedure TReadOnlyBanner.Describe(ANode: TSemanticNode);
begin
  ANode.Role := srLabel;
  ANode.Name := FTitle + ' ' + FDetail;
end;

end.
