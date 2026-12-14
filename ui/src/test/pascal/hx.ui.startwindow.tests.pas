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
  SysUtils, Generics.Collections, blaise.testing, bui.graphics.golden,
  bui.platform, bui.platform.headless, bui.toolkit.types, bui.toolkit.theme, bui.toolkit.widget,
  bui.toolkit.testing, bui.widgets.basic, hx.ui.startwindow;

type
  TStartWindowTests = class(TTestCase)
  published
    procedure TestRecentProjects;
    procedure TestProblemShown;
    procedure TestLongProblemWraps;
    procedure TestSettingsButton;
    procedure TestGoldenProblem;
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

procedure TStartWindowTests.TestLongProblemWraps;
var
  P: THeadlessPlatform;
  W: TStartWindow;
  D: TTestDriver;
  Problem: string;
begin
  P := THeadlessPlatform.Create(1);
  Problem := '/home/someone/blaise/pasbuild/pasbuild resolve failed (exit code 1):' + #10 +
    '[ERROR] Dependency "florialib:0.0.1-SNAPSHOT" not found for target "blaise-x86_64-linux-0.17.0-SNAPSHOT" ' +
    'in /home/someone/Documents/projects/kirana/florialib/floria-dom/project.xml';
  W := TStartWindow.Create(TApplication.Create(P), Problem, '/x', TList<string>.Create(), nil);
  D := TTestDriver.Create(W, P);
  D.Show();
  AssertTrue('shown', W.Problem <> nil);
  AssertTrue('in the error colour', W.Problem.ColorRole = crError);
  AssertTrue('inside the window: ' + FloatToStr(W.Problem.Bounds.Right()),
    W.Problem.Bounds.Right() <= W.Root.Bounds.Width);
  AssertTrue('wrapped: more lines than its own two',
    W.Problem.Bounds.Height > W.Problem.Measure(TSizeConstraints.Unconstrained()).Height + 1);
end;

procedure TStartWindowTests.TestSettingsButton;
var
  P: THeadlessPlatform;
  W: TStartWindow;
  D: TTestDriver;
  Asked: Boolean;
begin
  P := THeadlessPlatform.Create(1);
  W := TStartWindow.Create(TApplication.Create(P), 'cannot run pasbuild', '/x', TList<string>.Create(), nil);
  Asked := False;
  W.OnSettings := procedure ()
    begin
      Asked := True;
    end;
  D := TTestDriver.Create(W, P);
  D.Show();
  AssertTrue(D.Exists(srButton, 'Settings…'));
  D.Click(srButton, 'Settings…');
  AssertTrue('asks for the settings', Asked);
end;

procedure TStartWindowTests.TestGoldenProblem;
var
  P: THeadlessPlatform;
  W: TStartWindow;
  D: TTestDriver;
  Recent: TList<string>;
  Msg: string;
begin
  P := THeadlessPlatform.Create(1);
  Recent := TList<string>.Create();
  Recent.Add('/home/someone/projects/florialib/project.xml');
  W := TStartWindow.Create(TApplication.Create(P),
    '/home/someone/blaise/pasbuild/pasbuild resolve failed (exit code 1):' + #10 +
    '[ERROR] Dependency "florialib:0.0.1-SNAPSHOT" not found for target "blaise-x86_64-linux-0.17.0-SNAPSHOT"',
    '/x', Recent, nil);
  D := TTestDriver.Create(W, P);
  D.Show();
  D.RunFrames(2);
  AssertTrue(Msg, D.MatchesGolden(ModuleTestResource('golden'), 'start-window-problem', Msg));
end;

initialization
  RegisterTest(TStartWindowTests);
end.
