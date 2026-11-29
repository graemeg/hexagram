{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.ui.startwindow.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing,
  bui.platform, bui.platform.headless, bui.toolkit.types, bui.toolkit.widget, bui.toolkit.testing,
  hx.ui.startwindow;

type
  TStartWindowTests = class(TTestCase)
  published
    procedure TestRecentProjects;
    procedure TestProblemShown;
  end;

implementation

procedure TStartWindowTests.TestRecentProjects;
var
  P: THeadlessPlatform;
  App: TApplication;
  W: TStartWindow;
  D: TTestDriver;
  Recent: TList<string>;
  Opened: string;
begin
  P := THeadlessPlatform.Create(1);
  App := TApplication.Create(P);
  Recent := TList<string>.Create();
  Recent.Add('/p/test-project3/project.xml');
  Recent.Add('/w/hexagram/project.xml');
  Opened := '';
  W := TStartWindow.Create(App, '', '/p', Recent,
    procedure (const AProjectFile: string)
    begin
      Opened := AProjectFile;
    end);
  D := TTestDriver.Create(W, P);
  D.Show();
  AssertEquals('each by its directory''s name and path',
    'test-project3 — /p/test-project3' + #10 + 'hexagram — /w/hexagram' + #10, W.RecentText());
  W.Recent.Activated.Emit(1);
  AssertEquals('/w/hexagram/project.xml', Opened);
end;

procedure TStartWindowTests.TestProblemShown;
var
  P: THeadlessPlatform;
  W: TStartWindow;
  D: TTestDriver;
begin
  P := THeadlessPlatform.Create(1);
  W := TStartWindow.Create(TApplication.Create(P), 'cannot load /x/project.xml', '/x',
    TList<string>.Create(), nil);
  D := TTestDriver.Create(W, P);
  D.Show();
  AssertTrue(D.Exists(srLabel, 'cannot load /x/project.xml'));
  AssertEquals('no recent projects', '', W.RecentText());
end;

initialization
  RegisterTest(TStartWindowTests);
end.
