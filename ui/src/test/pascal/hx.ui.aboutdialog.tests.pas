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
  blaise.testing, bui.core.version, bui.toolkit.layouts, bui.widgets.about, hx.ui.aboutdialog;

type
  TAboutDialogTests = class(TTestCase)
  published
    { the About box names the version it reports and, on the runtime
      line, the BlaiseUI version Hexagram was built with }
    procedure TestShowsTheVersions;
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

initialization
  RegisterTest(TAboutDialogTests);
end.
