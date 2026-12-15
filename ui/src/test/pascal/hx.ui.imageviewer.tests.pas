{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The image viewer: the zoom steps, a picture shown at its own size or
  fitted when larger than the view, the toolbar (chessboard, grid, zoom
  in and out, actual size, fit; the colour picker not yet), zooming about
  a point, panning a picture larger than the view, the information line,
  an HVIF icon, and a file that is no picture.  Golden 'image-viewer'. }
unit hx.ui.imageviewer.tests;

interface

uses
  SysUtils, blaise.testing,
  bui.core.geometry, bui.core.colour, bui.core.bytes, bui.core.pixels, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing, bui.graphics.png, bui.graphics.golden,
  hx.ui.icondata, hx.ui.imageviewer;

type
  TImageViewerTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    function Viewer(out AViewer: TImageViewer): TTestDriver;
  published
    procedure TestZoomSteps;
    procedure TestASmallPictureShowsAtItsOwnSize;
    procedure TestALargePictureIsFitted;
    procedure TestInformation;
    procedure TestToolbar;
    procedure TestZoomButtons;
    procedure TestZoomAboutAPoint;
    procedure TestPanALargePicture;
    procedure TestAnHvifIcon;
    procedure TestNotAPicture;
    procedure TestGoldenImageViewer;
  end;

implementation

{ AWidth by AHeight: a red-green gradient, the top-left quarter
  half-transparent (where the chessboard shows through). }
function Picture(AWidth, AHeight: Int32): TBytes;
var
  P: TPixelBuffer;
  X, Y: Int32;
  A: UInt8;
begin
  P := TPixelBuffer.Create(AWidth, AHeight);
  for Y := 0 to AHeight - 1 do
    for X := 0 to AWidth - 1 do
    begin
      if (X < AWidth div 2) and (Y < AHeight div 2) then
        A := 128
      else
        A := 255;
      P.SetPixel(X, Y, PremultiplyColor(TColor.Create(UInt8(X * 255 div AWidth), UInt8(Y * 255 div AHeight), 80, A)));
    end;
  Result := EncodePng(P);
end;

function TImageViewerTests.Viewer(out AViewer: TImageViewer): TTestDriver;
var
  W: TWindow;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  W := TWindow.Create(FApp, 'Image', 640, 420);
  AViewer := TImageViewer.Create(nil, '/w/app/res/terrain.png');
  W.SetRoot(AViewer);
  Result := TTestDriver.Create(W, FPlatform);
  Result.Show();
end;

procedure TImageViewerTests.TestZoomSteps;
begin
  AssertEquals(Float64(1.5), Float64(ZoomStep(1, True)), 0.0001);
  AssertEquals(Float64(0.75), Float64(ZoomStep(1, False)), 0.0001);
  AssertEquals('between steps: the next one', Float64(2), Float64(ZoomStep(1.7, True)), 0.0001);
  AssertEquals(Float64(1.5), Float64(ZoomStep(1.7, False)), 0.0001);
  AssertEquals('the largest stays', Float64(MaxZoom), Float64(ZoomStep(MaxZoom, True)), 0.0001);
  AssertEquals('the smallest stays', Float64(MinZoom), Float64(ZoomStep(MinZoom, False)), 0.0001);
end;

procedure TImageViewerTests.TestASmallPictureShowsAtItsOwnSize;
var
  D: TTestDriver;
  V: TImageViewer;
  R: TRectF;
begin
  D := Viewer(V);
  V.Load(Picture(40, 30));
  D.RunFrames(1);
  AssertEquals(Float64(1), Float64(V.Canvas.Zoom), 0.0001);
  R := V.Canvas.PictureRect();
  AssertEquals(Float64(40), Float64(R.Width), 0.01);
  AssertEquals(Float64(30), Float64(R.Height), 0.01);
  AssertEquals('centred', Float64((V.Canvas.Bounds.Width - 40) / 2), Float64(R.Left), 0.5);
  AssertEquals(Float64((V.Canvas.Bounds.Height - 30) / 2), Float64(R.Top), 0.5);
end;

procedure TImageViewerTests.TestALargePictureIsFitted;
var
  D: TTestDriver;
  V: TImageViewer;
  R: TRectF;
begin
  D := Viewer(V);
  V.Load(Picture(1200, 300));
  D.RunFrames(1);
  R := V.Canvas.PictureRect();
  AssertTrue('smaller', V.Canvas.Zoom < 1);
  AssertTrue('inside the view', (R.Left >= 0) and (R.Right() <= V.Canvas.Bounds.Width));
  AssertTrue(R.Width > V.Canvas.Bounds.Width * 0.8);
end;

procedure TImageViewerTests.TestInformation;
var
  D: TTestDriver;
  V: TImageViewer;
  B: TBytes;
begin
  D := Viewer(V);
  B := Picture(40, 30);
  V.Load(B);
  AssertEquals('40x30 PNG (32-bit color) ' + IntToStr(Length(B)) + ' B', V.Info.Text);
  AssertTrue(D.Exists(srLabel, V.Info.Text));
end;

procedure TImageViewerTests.TestToolbar;
var
  D: TTestDriver;
  V: TImageViewer;
begin
  D := Viewer(V);
  V.Load(Picture(40, 30));
  AssertTrue('the chessboard by default', V.Canvas.Chessboard);
  AssertTrue('the grid by default', V.Canvas.Grid);
  AssertTrue(ssChecked in D.Find(srButton, 'Show Chessboard').States);
  AssertTrue(D.Perform(srButton, 'Show Chessboard', saPress));
  AssertFalse(V.Canvas.Chessboard);
  AssertFalse(ssChecked in D.Find(srButton, 'Show Chessboard').States);
  AssertTrue(D.Perform(srButton, 'Show Grid', saPress));
  AssertFalse(V.Canvas.Grid);
  AssertTrue(D.Exists(srButton, 'Zoom In'));
  AssertTrue(D.Exists(srButton, 'Zoom Out'));
  AssertTrue(D.Exists(srButton, 'Actual Size'));
  AssertTrue(D.Exists(srButton, 'Fit Zoom to Window'));
  AssertTrue('the colour picker is to come', ssDisabled in D.Find(srButton, 'Show Colour Picker').States);
end;

procedure TImageViewerTests.TestZoomButtons;
var
  D: TTestDriver;
  V: TImageViewer;
begin
  D := Viewer(V);
  V.Load(Picture(40, 30));
  D.RunFrames(1);
  AssertTrue(D.Perform(srButton, 'Zoom In', saPress));
  AssertEquals(Float64(1.5), Float64(V.Canvas.Zoom), 0.0001);
  AssertTrue(D.Perform(srButton, 'Zoom In', saPress));
  AssertEquals(Float64(2), Float64(V.Canvas.Zoom), 0.0001);
  AssertTrue(D.Perform(srButton, 'Zoom Out', saPress));
  AssertEquals(Float64(1.5), Float64(V.Canvas.Zoom), 0.0001);
  AssertTrue(D.Perform(srButton, 'Fit Zoom to Window', saPress));
  D.RunFrames(1);
  AssertTrue('fitted: as tall as the view, less a margin', V.Canvas.PictureRect().Height > V.Canvas.Bounds.Height * 0.8);
  AssertTrue(V.Canvas.PictureRect().Height <= V.Canvas.Bounds.Height);
  AssertTrue(D.Perform(srButton, 'Actual Size', saPress));
  AssertEquals(Float64(1), Float64(V.Canvas.Zoom), 0.0001);
end;

procedure TImageViewerTests.TestZoomAboutAPoint;
var
  D: TTestDriver;
  V: TImageViewer;
  R, After: TRectF;
  P: TPointF;
  U, W: Float32;
begin
  D := Viewer(V);
  V.Load(Picture(200, 150));
  V.Canvas.Zoom := 4;
  D.RunFrames(1);
  R := V.Canvas.PictureRect();
  { Larger than the view: the pixel under a point near the middle stays
    under it.  (A picture smaller than the view stays centred.) }
  P := PointF(V.Canvas.Bounds.Width / 2 + 30, V.Canvas.Bounds.Height / 2 + 20);
  U := (P.X - R.Left) / V.Canvas.Zoom;
  W := (P.Y - R.Top) / V.Canvas.Zoom;
  V.Canvas.ZoomAt(P, True);
  D.RunFrames(1);
  After := V.Canvas.PictureRect();
  AssertEquals(Float64(6), Float64(V.Canvas.Zoom), 0.0001);
  AssertTrue('larger than the view', After.Width > V.Canvas.Bounds.Width);
  AssertEquals('the same pixel under the point', Float64(U), Float64((P.X - After.Left) / V.Canvas.Zoom), 0.01);
  AssertEquals(Float64(W), Float64((P.Y - After.Top) / V.Canvas.Zoom), 0.01);
end;

procedure TImageViewerTests.TestPanALargePicture;
var
  D: TTestDriver;
  V: TImageViewer;
  R, After: TRectF;
  C: TRectF;
begin
  D := Viewer(V);
  V.Load(Picture(40, 30));
  D.RunFrames(1);
  V.Canvas.Zoom := 32;
  D.RunFrames(1);
  R := V.Canvas.PictureRect();
  AssertTrue('larger than the view', R.Width > V.Canvas.Bounds.Width);
  C := V.Canvas.WindowBounds();
  D.Drag(PointF(C.Left + 200, C.Top + 150), PointF(C.Left + 260, C.Top + 120));
  D.RunFrames(1);
  After := V.Canvas.PictureRect();
  AssertEquals('dragged right', Float64(R.Left + 60), Float64(After.Left), 0.5);
  AssertEquals('and up', Float64(R.Top - 30), Float64(After.Top), 0.5);
  D.Scroll(PointF(C.Left + 200, C.Top + 150), 40);
  D.RunFrames(1);
  AssertEquals('the wheel scrolls', Float64(After.Top - 40), Float64(V.Canvas.PictureRect().Top), 0.5);
  { Never past an edge. }
  D.Drag(PointF(C.Left + 100, C.Top + 100), PointF(C.Left + 600, C.Top + 400));
  D.Drag(PointF(C.Left + 100, C.Top + 100), PointF(C.Left + 600, C.Top + 400));
  D.Drag(PointF(C.Left + 100, C.Top + 100), PointF(C.Left + 600, C.Top + 400));
  D.RunFrames(1);
  AssertEquals('the left edge at the view''s', Float64(0), Float64(V.Canvas.PictureRect().Left), 0.5);
  AssertEquals(Float64(0), Float64(V.Canvas.PictureRect().Top), 0.5);
end;

procedure TImageViewerTests.TestAnHvifIcon;
var
  D: TTestDriver;
  V: TImageViewer;
begin
  D := Viewer(V);
  V.Load(IconData('grid', False));
  D.RunFrames(1);
  AssertEquals('HVIF (vector) ' + IntToStr(Length(IconData('grid', False))) + ' B', V.Info.Text);
  AssertTrue(V.Canvas.Icon <> nil);
  AssertEquals('its 64-unit canvas', Float64(64), Float64(V.Canvas.PictureRect().Width), 0.01);
end;

procedure TImageViewerTests.TestNotAPicture;
var
  D: TTestDriver;
  V: TImageViewer;
  B: TBytes;
begin
  D := Viewer(V);
  B := Picture(40, 30);
  SetLength(B, 60);
  V.Load(B);
  AssertTrue(V.Canvas.Image = nil);
  AssertTrue(V.Problem() <> '');
  AssertTrue(D.Exists(srLabel, V.Problem()));
  V.Load(BytesOfString('program App;'));
  AssertEquals('terrain.png is not a picture Hexagram can show (PNG, JPEG, BMP, WebP, HVIF).', V.Problem());
end;

procedure TImageViewerTests.TestGoldenImageViewer;
var
  D: TTestDriver;
  V: TImageViewer;
  Msg: string;
  Ok: Boolean;
begin
  D := Viewer(V);
  V.Load(Picture(24, 16));
  V.Canvas.Zoom := 12;
  D.RunFrames(2);
  Ok := D.MatchesGolden(ModuleTestResource('golden'), 'image-viewer', Msg);
  AssertTrue(Msg, Ok);
end;

initialization
  RegisterTest(TImageViewerTests);

end.
