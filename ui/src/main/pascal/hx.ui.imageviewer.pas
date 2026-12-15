{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The image viewer, an editor tab for a picture (PNG, JPEG, BMP, WebP or
  an HVIF icon), as IntelliJ IDEA's image editor: a toolbar at the top
  left (Show Chessboard, Show Grid; Zoom In, Zoom Out, Actual Size, Fit
  Zoom to Window; Show Colour Picker, not yet) and the picture's size,
  format, depth and file size at the top right.

  A picture opens at its own size (one logical unit a pixel), or fitted
  when it is larger than the view, centred.  The chessboard shows behind
  it where it is transparent; the grid draws a line between pixels once
  each is ZoomGridFrom units or more.  Ctrl (Cmd) and the wheel zoom about
  the pointer; the wheel and a drag move a picture larger than the view,
  never past its edges.  Enlarged, pixels stay sharp; shrunk, they are
  filtered. }

unit hx.ui.imageviewer;

interface

uses
  SysUtils, bui.core.geometry, bui.core.signals, bui.core.bytes, bui.core.colour,
  bui.graphics.image, bui.graphics.hvif, bui.graphics.canvas, bui.platform.events,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.widgets.basic, bui.widgets.controls, bui.widgets.containers;

const
  MinZoom = 0.0625;
  MaxZoom = 64;
  { The grid shows from this zoom (pixels this many units across). }
  ZoomGridFrom = 4;

type
  TImageCanvas = class(TWidget)
  private
    FImage: TImage;
    FIcon: THvifIcon;
    FZoom: Float32;
    { The picture's centre, from the view's centre. }
    FPan: TPointF;
    FChessboard: Boolean;
    FGrid: Boolean;
    FFitPending: Boolean;
    FDragging: Boolean;
    FDragFrom: TPointF;
    FDragPan: TPointF;
    FAccessibleName: string;
    procedure SetZoom(AValue: Float32);
    procedure SetChessboard(AValue: Boolean);
    procedure SetGrid(AValue: Boolean);
    procedure ClampPan();
    procedure PaintChessboard(ACanvas: ICanvas; const R: TRectF);
    procedure PaintGrid(ACanvas: ICanvas; const R: TRectF);
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
    procedure Paint(ACanvas: ICanvas); override;
    function Wheel(const E: TWheelEvent): Boolean; override;
    function PointerDown(const E: TPointerEvent): Boolean; override;
    function PointerMove(const E: TPointerEvent): Boolean; override;
    function PointerUp(const E: TPointerEvent): Boolean; override;
    procedure Describe(ANode: TSemanticNode); override;
  public
    { The zoom changed (a button, the wheel, fitting). }
    ZoomChanged: TNotifySignal;
    constructor Create(AParent: TWidget);
    procedure ReleaseHandlers(); override;
    { Show AImage, or AIcon, or (both nil) nothing; at its own size, or
      fitted when larger than the view. }
    procedure SetPicture(AImage: TImage; AIcon: THvifIcon);
    { Its size at zoom 1, in logical units (an icon: 64 by 64). }
    function PictureSize(): TSizeF;
    { Where the picture is drawn, in local coordinates. }
    function PictureRect(): TRectF;
    procedure ZoomIn();
    procedure ZoomOut();
    procedure ActualSize();
    procedure FitToWindow();
    { One zoom step in or out keeping the pixel under APoint (local) there. }
    procedure ZoomAt(const APoint: TPointF; AIn: Boolean);
    property Zoom: Float32 read FZoom write SetZoom;
    property Chessboard: Boolean read FChessboard write SetChessboard;
    property Grid: Boolean read FGrid write SetGrid;
    property Image: TImage read FImage;
    property Icon: THvifIcon read FIcon;
    property AccessibleName: string read FAccessibleName write FAccessibleName;
  end;

  TImageViewer = class(TVBox)
  private
    FPath: string;
    FCanvas: TImageCanvas;
    FInfo: TLabel;
    FProblem: TLabel;
    FChessButton, FGridButton: TToolButton;
    procedure UpdateButtons();
  public
    constructor Create(AParent: TWidget; const APath: string);
    { Show the file's bytes: the picture and its description, or why it
      cannot be shown. }
    procedure Load(const AData: TBytes);
    { Why the file cannot be shown; '' when it is. }
    function Problem(): string;
    property Path: string read FPath;
    property Canvas: TImageCanvas read FCanvas;
    { Its size, format, depth and file size. }
    property Info: TLabel read FInfo;
  end;

{ The next zoom step above (AUp) or below AZoom, within MinZoom..MaxZoom. }
function ZoomStep(AZoom: Float32; AUp: Boolean): Float32;

implementation

uses
  bui.graphics.paint, bui.graphics.stroke, bui.graphics.compose, bui.graphics.imagefile,
  bui.toolkit.theme, hx.core.paths, hx.ui.icons;

const
  Steps: array[0..21] of Float32 = (0.0625, 0.125, 0.25, 0.33333334, 0.5, 0.6666667, 0.75, 1, 1.5, 2, 3, 4, 6, 8,
    12, 16, 24, 32, 40, 48, 56, 64);
  { The space left around a fitted picture. }
  FitMargin = 16;
  ChessCell = 8;

function ZoomStep(AZoom: Float32; AUp: Boolean): Float32;
var
  I: Int;
begin
  if AUp then
  begin
    for I := 0 to Length(Steps) - 1 do
      if Steps[I] > AZoom + 0.0001 then
        Exit(Steps[I]);
    Result := MaxZoom;
  end
  else
  begin
    for I := Length(Steps) - 1 downto 0 do
      if Steps[I] < AZoom - 0.0001 then
        Exit(Steps[I]);
    Result := MinZoom;
  end;
end;

{ TImageCanvas }

constructor TImageCanvas.Create(AParent: TWidget);
begin
  inherited Create(AParent);
  ZoomChanged := TNotifySignal.Create();
  FZoom := 1;
  FChessboard := True;
  FGrid := True;
  SetClipChildren(True);
end;

procedure TImageCanvas.ReleaseHandlers();
begin
  inherited ReleaseHandlers();
  if ZoomChanged <> nil then
    ZoomChanged.DisconnectAll();
end;

procedure TImageCanvas.SetPicture(AImage: TImage; AIcon: THvifIcon);
begin
  FImage := AImage;
  FIcon := AIcon;
  FZoom := 1;
  FPan := PointF(0, 0);
  FFitPending := True;
  RequestLayout();
  Invalidate();
end;

function TImageCanvas.PictureSize(): TSizeF;
begin
  if FIcon <> nil then
    Result := SizeF(64, 64)
  else if FImage <> nil then
    Result := FImage.LogicalSize()
  else
    Result := SizeF(0, 0);
end;

function TImageCanvas.PictureRect(): TRectF;
var
  S: TSizeF;
  W, H: Float32;
begin
  S := PictureSize();
  W := S.Width * FZoom;
  H := S.Height * FZoom;
  Result := RectF(Bounds.Width / 2 + FPan.X - W / 2, Bounds.Height / 2 + FPan.Y - H / 2, W, H);
end;

{ A picture larger than the view along an axis moves no further than its
  edges; one smaller stays centred. }
procedure TImageCanvas.ClampPan();
var
  S: TSizeF;
  Spare: Float32;
begin
  S := PictureSize();
  Spare := (S.Width * FZoom - Bounds.Width) / 2;
  if Spare <= 0 then
    FPan.X := 0
  else
    FPan.X := ClampF(FPan.X, -Spare, Spare);
  Spare := (S.Height * FZoom - Bounds.Height) / 2;
  if Spare <= 0 then
    FPan.Y := 0
  else
    FPan.Y := ClampF(FPan.Y, -Spare, Spare);
end;

procedure TImageCanvas.SetZoom(AValue: Float32);
begin
  AValue := ClampF(AValue, MinZoom, MaxZoom);
  FFitPending := False;
  if AValue = FZoom then
    Exit;
  { About the view's centre. }
  FPan := PointF(FPan.X * AValue / FZoom, FPan.Y * AValue / FZoom);
  FZoom := AValue;
  ClampPan();
  Invalidate();
  ZoomChanged.Emit();
end;

procedure TImageCanvas.ZoomAt(const APoint: TPointF; AIn: Boolean);
var
  R: TRectF;
  U, V, Z: Float32;
  S: TSizeF;
begin
  R := PictureRect();
  if FZoom <= 0 then
    Exit;
  { The picture's point under APoint, in its own units. }
  U := (APoint.X - R.Left) / FZoom;
  V := (APoint.Y - R.Top) / FZoom;
  Z := ZoomStep(FZoom, AIn);
  FFitPending := False;
  if Z = FZoom then
    Exit;
  S := PictureSize();
  FZoom := Z;
  FPan := PointF(APoint.X - U * Z - Bounds.Width / 2 + S.Width * Z / 2,
    APoint.Y - V * Z - Bounds.Height / 2 + S.Height * Z / 2);
  ClampPan();
  Invalidate();
  ZoomChanged.Emit();
end;

procedure TImageCanvas.ZoomIn();
begin
  SetZoom(ZoomStep(FZoom, True));
end;

procedure TImageCanvas.ZoomOut();
begin
  SetZoom(ZoomStep(FZoom, False));
end;

procedure TImageCanvas.ActualSize();
begin
  SetZoom(1);
end;

procedure TImageCanvas.FitToWindow();
var
  S: TSizeF;
  Z: Float32;
begin
  S := PictureSize();
  if (S.Width <= 0) or (S.Height <= 0) or (Bounds.Width <= 0) or (Bounds.Height <= 0) then
  begin
    { Not laid out yet: at the first arrange. }
    FFitPending := True;
    Exit;
  end;
  Z := MinF((Bounds.Width - 2 * FitMargin) / S.Width, (Bounds.Height - 2 * FitMargin) / S.Height);
  FPan := PointF(0, 0);
  SetZoom(MaxF(Z, MinZoom));
end;

procedure TImageCanvas.SetChessboard(AValue: Boolean);
begin
  if AValue = FChessboard then
    Exit;
  FChessboard := AValue;
  Invalidate();
end;

procedure TImageCanvas.SetGrid(AValue: Boolean);
begin
  if AValue = FGrid then
    Exit;
  FGrid := AValue;
  Invalidate();
end;

function TImageCanvas.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
begin
  Result := SizeF(MinF(AConstraints.MaxWidth, 200), MinF(AConstraints.MaxHeight, 150));
end;

procedure TImageCanvas.ArrangeContent(const ABounds: TRectF);
var
  S: TSizeF;
begin
  inherited ArrangeContent(ABounds);
  if FFitPending and (ABounds.Width > 0) and (ABounds.Height > 0) then
  begin
    FFitPending := False;
    S := PictureSize();
    if (S.Width > ABounds.Width) or (S.Height > ABounds.Height) then
      FitToWindow();
  end;
  ClampPan();
end;

procedure TImageCanvas.PaintChessboard(ACanvas: ICanvas; const R: TRectF);
var
  Light, Dark: TPaint;
  X, Y, Col, Row: Int;
  Cell: TRectF;
begin
  if Theme().Dark then
  begin
    Light := TPaint.Solid(TColor.Create(78, 80, 84));
    Dark := TPaint.Solid(TColor.Create(60, 62, 66));
  end
  else
  begin
    Light := TPaint.Solid(TColor.Create(255, 255, 255));
    Dark := TPaint.Solid(TColor.Create(226, 228, 232));
  end;
  ACanvas.Save();
  ACanvas.ClipRect(R);
  ACanvas.FillRect(R, Light);
  Row := 0;
  Y := Trunc(R.Top);
  while Y < R.Bottom() do
  begin
    Col := Row mod 2;
    X := Trunc(R.Left) + Col * ChessCell;
    while X < R.Right() do
    begin
      Cell := RectF(X, Y, ChessCell, ChessCell);
      ACanvas.FillRect(Cell, Dark);
      X := X + 2 * ChessCell;
    end;
    Y := Y + ChessCell;
    Row := Row + 1;
  end;
  ACanvas.Restore();
end;

{ A line between pixels, only across the part in view. }
procedure TImageCanvas.PaintGrid(ACanvas: ICanvas; const R: TRectF);
var
  Ink: TPaint;
  Style: TStrokeStyle;
  V: TRectF;
  I, First, Last: Int;
  P: Float32;
begin
  if Theme().Dark then
    Ink := TPaint.Solid(TColor.Create(0, 0, 0, 110))
  else
    Ink := TPaint.Solid(TColor.Create(0, 0, 0, 70));
  Style := StrokeStyle(1);
  V := RectF(MaxF(R.Left, 0), MaxF(R.Top, 0), 0, 0);
  V.Width := MinF(R.Right(), Bounds.Width) - V.Left;
  V.Height := MinF(R.Bottom(), Bounds.Height) - V.Top;
  if (V.Width <= 0) or (V.Height <= 0) then
    Exit;
  First := Trunc((V.Left - R.Left) / FZoom) + 1;
  Last := Trunc((V.Right() - R.Left) / FZoom);
  for I := First to Last do
  begin
    P := Round(R.Left + I * FZoom) - 0.5;
    if P < R.Right() - 1 then
      ACanvas.DrawLine(PointF(P, V.Top), PointF(P, V.Bottom()), Ink, Style);
  end;
  First := Trunc((V.Top - R.Top) / FZoom) + 1;
  Last := Trunc((V.Bottom() - R.Top) / FZoom);
  for I := First to Last do
  begin
    P := Round(R.Top + I * FZoom) - 0.5;
    if P < R.Bottom() - 1 then
      ACanvas.DrawLine(PointF(V.Left, P), PointF(V.Right(), P), Ink, Style);
  end;
end;

procedure TImageCanvas.Paint(ACanvas: ICanvas);
var
  R: TRectF;
  Sampling: TSampling;
begin
  if (FImage = nil) and (FIcon = nil) then
    Exit;
  R := PictureRect();
  if FChessboard then
    PaintChessboard(ACanvas, R);
  if FIcon <> nil then
    FIcon.Draw(ACanvas, R)
  else
  begin
    if FZoom >= 1 then
      Sampling := smNearest
    else
      Sampling := smBilinear;
    ACanvas.DrawImage(FImage, RectF(0, 0, FImage.Width(), FImage.Height()), R, Sampling);
    if FGrid and (FZoom >= ZoomGridFrom) then
      PaintGrid(ACanvas, R);
  end;
end;

function TImageCanvas.Wheel(const E: TWheelEvent): Boolean;
begin
  Result := (FImage <> nil) or (FIcon <> nil);
  if not Result then
    Exit;
  if (mdControl in E.Modifiers) or (mdSuper in E.Modifiers) then
  begin
    if E.Delta.Y <> 0 then
      ZoomAt(E.Position, E.Delta.Y < 0);
    Exit;
  end;
  FPan := PointF(FPan.X - E.Delta.X, FPan.Y - E.Delta.Y);
  ClampPan();
  Invalidate();
end;

function TImageCanvas.PointerDown(const E: TPointerEvent): Boolean;
begin
  Result := (E.Button = mbLeft) and ((FImage <> nil) or (FIcon <> nil));
  if not Result then
    Exit;
  FDragging := True;
  FDragFrom := E.Position;
  FDragPan := FPan;
  if Window() <> nil then
    Window().SetCursorShape(csGrabbing);
end;

function TImageCanvas.PointerMove(const E: TPointerEvent): Boolean;
begin
  Result := FDragging;
  if not FDragging then
    Exit;
  FPan := PointF(FDragPan.X + E.Position.X - FDragFrom.X, FDragPan.Y + E.Position.Y - FDragFrom.Y);
  ClampPan();
  Invalidate();
end;

function TImageCanvas.PointerUp(const E: TPointerEvent): Boolean;
begin
  Result := FDragging;
  FDragging := False;
  if Result and (Window() <> nil) then
    Window().SetCursorShape(csDefault);
end;

procedure TImageCanvas.Describe(ANode: TSemanticNode);
begin
  ANode.Role := srImage;
  ANode.Name := FAccessibleName;
end;

{ TImageViewer }

function ToolButton(ABar: TWidget; const AName, AIcon: string): TToolButton;
begin
  Result := TToolButton.Create(ABar, AName);
  Result.Icon := Icon(AIcon);
  Result.IconOnly := True;
  Result.Tooltip := AName;
end;

constructor TImageViewer.Create(AParent: TWidget; const APath: string);
var
  Bar: THBox;
  B: TToolButton;
  Sep: TSeparator;
  Gap: TWidget;
begin
  inherited Create(AParent);
  FPath := APath;
  Layout.Stretch := 1;
  Bar := THBox.Create(Self);
  Bar.Padding := TInsets.Create(6, 4, 8, 4);
  Bar.Spacing := 2;
  FChessButton := ToolButton(Bar, 'Show Chessboard', 'chessboard');
  FChessButton.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.FCanvas.Chessboard := not Self.FCanvas.Chessboard;
        Self.UpdateButtons();
      end;
    end);
  FGridButton := ToolButton(Bar, 'Show Grid', 'grid');
  FGridButton.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.FCanvas.Grid := not Self.FCanvas.Grid;
        Self.UpdateButtons();
      end;
    end);
  Sep := TSeparator.Create(Bar, orVertical);
  B := ToolButton(Bar, 'Zoom In', 'zoomIn');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.FCanvas.ZoomIn(); end);
  B := ToolButton(Bar, 'Zoom Out', 'zoomOut');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.FCanvas.ZoomOut(); end);
  B := ToolButton(Bar, 'Actual Size', 'actualZoom');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.FCanvas.ActualSize(); end);
  B := ToolButton(Bar, 'Fit Zoom to Window', 'fitContent');
  B.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.FCanvas.FitToWindow(); end);
  { To come: pick a colour from the picture. }
  B := ToolButton(Bar, 'Show Colour Picker', 'colorPicker');
  B.Enabled := False;
  Gap := TWidget.Create(Bar);
  Gap.Layout.Stretch := 1;
  FInfo := TLabel.Create(Bar, '');
  FInfo.Layout.VAlign := alCentre;
  FProblem := TLabel.Create(Self, '');
  FProblem.ColorRole := crTextSecondary;
  FProblem.Visible := False;
  FProblem.Layout.HAlign := alCentre;
  FProblem.Layout.VAlign := alCentre;
  FCanvas := TImageCanvas.Create(Self);
  FCanvas.Layout.Stretch := 1;
  FCanvas.AccessibleName := BaseName(APath);
  UpdateButtons();
end;

procedure TImageViewer.UpdateButtons();
begin
  FChessButton.Checked := FCanvas.Chessboard;
  FGridButton.Checked := FCanvas.Grid;
end;

procedure TImageViewer.Load(const AData: TBytes);
var
  Info: TImageFileInfo;
  Img: TImage;
  Ico: THvifIcon;
  Why: string;
begin
  Img := nil;
  Ico := nil;
  Why := '';
  if not ReadImageInfo(AData, Info) then
    Why := BaseName(FPath) + ' is not a picture Hexagram can show (PNG, JPEG, BMP, WebP, HVIF).'
  else
    try
      if Info.Format = ifHvif then
        Ico := THvifIcon.Parse(AData)
      else
        Img := DecodeImageFile(AData);
    except
      on E: Exception do
        Why := BaseName(FPath) + ' cannot be shown: ' + E.Message;
    end;
  FCanvas.SetPicture(Img, Ico);
  if Why = '' then
    FInfo.Text := ImageDescription(Info, Length(AData))
  else
    FInfo.Text := '';
  FProblem.Text := Why;
  FProblem.Visible := Why <> '';
  FCanvas.Visible := Why = '';
end;

function TImageViewer.Problem(): string;
begin
  Result := FProblem.Text;
end;

end.
