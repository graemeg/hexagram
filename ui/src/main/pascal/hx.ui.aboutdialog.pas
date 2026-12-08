{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}

{ Hexagram's About box: BlaiseUI's standard About dialog with Hexagram's
  description, and its own "Built with love" line. }
unit hx.ui.aboutdialog;

interface

uses
  bui.toolkit.widget, bui.widgets.about;

{ What Hexagram's About box says about it. }
function HexagramAboutInfo(const AVersion: string): TAboutInfo;
{ The About box for Hexagram at AVersion, to show in AHost (nil until it
  shows). }
function NewAboutDialog(const AVersion: string; AHost: TWindow): TAboutDialog;

implementation

uses
  bui.core.geometry, bui.toolkit.types, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.imageview,
  hx.ui.icons;

function HexagramAboutInfo(const AVersion: string): TAboutInfo;
begin
  Result := AboutInfo('Hexagram', AVersion);
  Result.Description := 'An IDE in Blaise: inspired by the fpGUI IDE, and many others.';
  Result.Copyright := 'Copyright (c) 2026 Graeme Geldenhuys';
  Result.Licence := 'Licensed under the Apache-2.0 WITH Swift-exception.';
  Result.Website := 'https://github.com/graemeg/hexagram';
  Result.IssueUrl := 'https://github.com/graemeg/hexagram/issues';
end;

function NewAboutDialog(const AVersion: string; AHost: TWindow): TAboutDialog;
var
  Credit: THBox;
  Heart: TImageView;
begin
  Result := TAboutDialog.Create(HexagramAboutInfo(AVersion), AHost);
  Credit := THBox.Create(Result.Extra());
  Credit.Spacing := 4;
  TLabel.Create(Credit, 'Built with');
  Heart := TImageView.Create(Credit);
  Heart.Icon := Icon('heart');
  Heart.AccessibleName := 'love';
  Heart.Layout.MinSize := SizeF(16, 16);
  Heart.Layout.MaxSize := SizeF(16, 16);
  Heart.Layout.VAlign := alCentre;
  TLabel.Create(Credit, 'for the Pascal community by Graeme.');
end;

end.
