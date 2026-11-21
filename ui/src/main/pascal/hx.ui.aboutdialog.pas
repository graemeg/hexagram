{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}

{ The About page, as the Hexagram's AboutPanel: Hexagram's version, where it
  comes from, its licence and what it runs on, as upstream's AboutDialog
  shows its own. }
unit hx.ui.aboutdialog;

interface

uses
  sysutils, bui.core.geometry, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.toolkit.theme,
  bui.widgets.basic, bui.widgets.imageview, bui.widgets.dialogs;

type
  TAboutDialog = class(TDialog)
  public
    VersionLabel: TLabel;
    RuntimeLabel: TLabel;
    constructor Create(const AVersion: string);
  end;

implementation

uses
  hx.ui.icons,
  platform.info;

{ What Facet runs on: BlaiseUI, the system and the processor. }
function RuntimeDescription(): string;
var
  System_, Processor: string;
begin
{$IFDEF DARWIN}
  System_ := 'macOS';
{$ELSE}
{$IFDEF LINUX}
  System_ := 'Linux';
{$ELSE}
{$IFDEF FREEBSD}
  System_ := 'FreeBSD';
{$ELSE}
  System_ := 'Windows';
{$ENDIF}
{$ENDIF}
{$ENDIF}
{$IFDEF CPUARM64}
  Processor := 'arm64';
{$ELSE}
  Processor := 'x86_64';
{$ENDIF}
  Result := 'BlaiseUI on ' + System_ + ' ' + Processor;
end;

constructor TAboutDialog.Create(const AVersion: string);
var
  Title: TLabel;
  Line: TLabel;
  Credit: THBox;
  Heart: TImageView;
begin
  inherited Create('About Hexagram');
  Content().Spacing := 4;
  Title := TLabel.Create(Content(), 'Hexagram');
  Title.TextStyle := tsHeading2;
  VersionLabel := TLabel.Create(Content(), 'Version ' + AVersion);
  VersionLabel.ColorRole := crTextSecondary;
  Line := TLabel.Create(Content(), 'An IDE in Blaise: inspired by the fpGUI IDE,');
  Line.Layout.Margin := TInsets.Create(0, 8, 0, 0);
  TLabel.Create(Content(), 'and many others.');
  Credit := THBox.Create(Content());
  Credit.Spacing := 4;
  TLabel.Create(Credit, 'Built with');
  Heart := TImageView.Create(Credit);
  Heart.Icon := Icon('heart');
  Heart.AccessibleName := 'love';
  Heart.Layout.MinSize := SizeF(16, 16);
  Heart.Layout.MaxSize := SizeF(16, 16);
  Heart.Layout.VAlign := alCentre;
  TLabel.Create(Credit, 'for the Pascal community by Graeme.');
  Line := TLabel.Create(Content(), 'Licensed under the Apache-2.0 WITH Swift-exception.');
  Line.Layout.Margin := TInsets.Create(0, 8, 0, 0);
  RuntimeLabel := TLabel.Create(Content(), 'BlaiseUI on ' + TargetOSDisplayName() + ' (' + TargetCPU + ')');
  RuntimeLabel.ColorRole := crTextSecondary;
  RuntimeLabel.Layout.Margin := TInsets.Create(0, 8, 0, 0);
  AddButton('OK', drOK, True);
end;

end.
