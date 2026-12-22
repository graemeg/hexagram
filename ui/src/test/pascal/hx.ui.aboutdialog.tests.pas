{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.aboutdialog.tests;

interface

uses
  blaise.testing, bui.core.version, bui.toolkit.layouts, bui.widgets.about, bui.widgets.basic,
  hx.ui.icons, hx.ui.aboutdialog;

type
  TAboutDialogTests = class(TTestCase)
  published
    { the About box names the version it reports and, on the runtime
      line, the BlaiseUI version Hexagram was built with }
    procedure TestShowsTheVersions;
    { The credit's heart is text, in the theme's text colour (a drawn heart
      stayed black on the dark theme). }
    procedure TestCreditHeartIsText;
    { Hexagram's own icon, the one its macOS bundle has }
    procedure TestShowsTheIcon;
  end;

implementation

procedure TAboutDialogTests.TestShowsTheVersions;
var
  D: TAboutDialog;
begin
  D := NewAboutDialog('1.2.3', nil);
  AssertEquals('title', 'About Hexagram', D.Title);
  AssertEquals('version', 'Version 1.2.3', D.VersionLabel.Text);
  AssertTrue('BlaiseUI version: ' + D.ComponentsLabel.Text,
    Pos('BlaiseUI ' + BlaiseUIVersion + ' on ', D.ComponentsLabel.Text) = 0);
  AssertTrue('the issue tracker', D.Info.IssueUrl <> '');
  AssertTrue('the credit line', D.Extra().ChildCount() > 0);
end;

procedure TAboutDialogTests.TestCreditHeartIsText;
var
  D: TAboutDialog;
begin
  D := NewAboutDialog('1.2.3', nil);
  AssertEquals('one label', 1, D.Extra().ChildCount());
  AssertTrue('a label', D.Extra().Child(0) is TLabel);
  AssertEquals('Built with ♥ for the Pascal community by Graeme.', TLabel(D.Extra().Child(0)).Text);
end;

procedure TAboutDialogTests.TestShowsTheIcon;
var
  D: TAboutDialog;
begin
  D := NewAboutDialog('1.2.3', nil);
  AssertTrue('an icon', D.Info.Icon <> nil);
  AssertTrue('Hexagram''s', D.Info.Icon = Icon('hexagram'));
end;

initialization
  RegisterTest(TAboutDialogTests);
end.
