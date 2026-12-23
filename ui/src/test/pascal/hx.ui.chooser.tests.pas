{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.chooser.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  bui.core.geometry, bui.platform, bui.platform.events, bui.platform.headless,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing, bui.toolkit.layouts,
  bui.widgets.basic,
  bui.graphics.hvif, hx.ui.chooser, hx.ui.icons, hx.ui.icondata;

type
  TChooserTests = class(TTestCase)
  private
    FPlatform: THeadlessPlatform;
    FApp: TApplication;
    FWin: TWindow;
    function Driver(): TTestDriver;
    function Names(): TChooserProvider;
  published
    procedure TestFiltersAsYouType;
    procedure TestBestMatchFirst;
    procedure TestArrowsAndEnterChoose;
    procedure TestEscapeCloses;
    procedure TestIconsResolve;
    procedure TestIconsFollowTheTheme;
    procedure TestListRowsHeight;
  end;

implementation

function TChooserTests.Driver(): TTestDriver;
begin
  FPlatform := THeadlessPlatform.Create(1);
  FApp := TApplication.Create(FPlatform);
  FWin := TWindow.Create(FApp, 'Chooser', 900, 600);
  FWin.SetRoot(TLabel.Create(nil, 'behind'));
  Result := TTestDriver.Create(FWin, FPlatform);
  Result.Show();
end;

function TChooserTests.Names(): TChooserProvider;
begin
  Result := function (const APattern: string): TChooserItems
    var
      Src: array of string;
      Scores: TList<Int>;
      It: TChooserItem;
      S, I: Int;
    begin
      SetLength(Src, 4);
      Src[0] := 'main.pas';
      Src[1] := 'bui.widgets.codeedit.pas';
      Src[2] := 'readme.adoc';
      Src[3] := 'hx.core.fuzzy.pas';
      Result := TChooserItems.Create();
      Scores := TList<Int>.Create();
      for I := 0 to Length(Src) - 1 do
        if MatchItem(APattern, Src[I], 'dir', Src[I], nil, It, S) then
        begin
          Result.Add(It);
          Scores.Add(S);
        end;
      SortByScore(Result, Scores);
    end;
end;

procedure TChooserTests.TestFiltersAsYouType;
var
  D: TTestDriver;
  C: TChooserPopup;
begin
  D := Driver();
  C := TChooserPopup.Create('Files', 'Type a file name', Names(), procedure (const AItem: TChooserItem) begin end);
  C.ShowIn(FWin);
  D.RunFrames(1);
  AssertEquals('everything at first', 4, C.ItemCount());
  D.TypeText('bwc');
  AssertEquals(1, C.ItemCount());
  AssertEquals('bui.widgets.codeedit.pas', C.Item(0).Text);
  AssertTrue('a semantic list row', D.Exists(srListItem, 'bui.widgets.codeedit.pas'));
end;

procedure TChooserTests.TestBestMatchFirst;
var
  D: TTestDriver;
  C: TChooserPopup;
begin
  D := Driver();
  C := TChooserPopup.Create('Files', '', Names(), procedure (const AItem: TChooserItem) begin end);
  C.ShowIn(FWin, 'ma');
  AssertEquals('prefix match wins', 'main.pas', C.Item(0).Text);
end;

procedure TChooserTests.TestArrowsAndEnterChoose;
var
  D: TTestDriver;
  C: TChooserPopup;
  Got: string;
begin
  D := Driver();
  Got := '';
  C := TChooserPopup.Create('Files', '', Names(), procedure (const AItem: TChooserItem)
    begin
      Got := AItem.Key;
    end);
  C.ShowIn(FWin, '.pas');
  D.PressKey(kcDown, []);
  D.PressKey(kcEnter, []);
  AssertEquals('second result chosen', C.Item(1).Key, Got);
  AssertEquals('closed after choosing', 0, FWin.PopupCount());
end;

procedure TChooserTests.TestEscapeCloses;
var
  D: TTestDriver;
  C: TChooserPopup;
begin
  D := Driver();
  C := TChooserPopup.Create('Files', '', Names(), procedure (const AItem: TChooserItem) begin end);
  C.ShowIn(FWin);
  AssertEquals(1, FWin.PopupCount());
  D.PressKey(kcEscape, []);
  AssertEquals(0, FWin.PopupCount());
end;

procedure TChooserTests.TestIconsResolve;
begin
  AssertTrue('folder', Icon('folder') <> nil);
  AssertTrue('pascal file', FileIcon('/x/hx.core.paths.pas') <> nil);
  AssertEquals('pascal', FileIconName('A.PAS'));
  AssertEquals('unknown', FileIconName('Makefile'));
  AssertEquals('markdown', FileIconName('CLAUDE.md'));
  AssertEquals('asciidoc', FileIconName('README.adoc'));
  AssertEquals('asciidoc', FileIconName('x.asciidoc'));
  AssertEquals('xml', FileIconName('project.xml'));
  AssertEquals('xsd', FileIconName('s.xsd'));
  AssertEquals('html', FileIconName('index.html'));
  AssertTrue('asciidoc icon', FileIcon('README.adoc') <> nil);
  AssertTrue('xml icon', FileIcon('project.xml') <> nil);
  AssertTrue('xsd icon', FileIcon('s.xsd') <> nil);
  AssertTrue('missing icon', Icon('no-such-icon') = nil);
end;

{ Switching the theme keeps the icon objects that widgets hold and gives
  them the other variant's shapes. }
procedure TChooserTests.TestIconsFollowTheTheme;
var
  I, LightIcon, DarkIcon: THvifIcon;
begin
  LightIcon := THvifIcon.Parse(IconData('add', False));
  DarkIcon := THvifIcon.Parse(IconData('add', True));
  AssertTrue('the variants differ',
    LightIcon.Style(0).Color.ToHex() <> DarkIcon.Style(0).Color.ToHex());
  I := Icon('add');
  try
    UseDarkIcons(True);
    AssertTrue('the same object', Icon('add') = I);
    AssertEquals('drawn dark', DarkIcon.Style(0).Color.ToHex(), I.Style(0).Color.ToHex());
    UseDarkIcons(False);
    AssertEquals('and light again', LightIcon.Style(0).Color.ToHex(), I.Style(0).Color.ToHex());
  finally
    UseDarkIcons(False);
  end;
end;

procedure TChooserTests.TestListRowsHeight;
var
  L: TChooserList;
begin
  L := TChooserList.Create(nil);
  AssertTrue('a row has a height', L.RowsHeight(1) > 0);
  AssertTrue('in proportion to the rows', L.RowsHeight(3) = 3 * L.RowsHeight(1));
end;

initialization
  RegisterTest(TChooserTests);

end.
