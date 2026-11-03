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
  cui.core.geometry, cui.platform, cui.platform.events, cui.platform.headless,
  cui.toolkit.types, cui.toolkit.widget, cui.toolkit.testing, cui.toolkit.layouts,
  cui.widgets.basic,
  hx.ui.chooser, hx.ui.icons;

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
      Src[1] := 'cui.widgets.codeedit.pas';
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
  D.TypeText('cwc');
  AssertEquals(1, C.ItemCount());
  AssertEquals('cui.widgets.codeedit.pas', C.Item(0).Text);
  AssertTrue('a semantic list row', D.Exists(srListItem, 'cui.widgets.codeedit.pas'));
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
  AssertTrue('missing icon', Icon('no-such-icon') = nil);
end;

initialization
  RegisterTest(TChooserTests);

end.
