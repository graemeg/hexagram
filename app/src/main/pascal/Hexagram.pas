{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Hexagram, the Blaise IDE: the composition root (docs/plan.adoc,
  "Hexagonal structure").  It wires the adapters into the domain's ports and
  opens the main window.

    hexagram [project.xml | directory]

  With no display (or CUI_BACKEND=headless) it renders one frame headless,
  writes hexagram.png and exits: the Phase 0 check that the application
  builds and draws from installed canvas-ui artefacts. }

program Hexagram;

uses
  SysUtils,
  cui.graphics.png,
  cui.platform, cui.platform.headless, cui.platform.native,
  cui.toolkit.widget, cui.toolkit.testing,
  hx.core.paths, hx.core.process, hx.project.model, hx.project.buildtool,
  hx.project.pasbuild, hx.adapters.process, hx.adapters.toolchain,
  hx.app.mainwindow;

var
  Project: TProject;
  Problem: string;

procedure LoadProject();
var
  F: string;
  Tool: IBuildTool;
begin
  Project := nil;
  Problem := '';
  if ParamCount() < 1 then
    Exit;
  F := ParamStr(1);
  if not IsAbsolutePath(F) then
    F := JoinPath(GetCurrentDir(), F);
  F := NormalisePath(F);
  if DirectoryExists(F) then
    F := JoinPath(F, 'project.xml');
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), DefaultPasBuild(),
    DefaultBlaiseCompiler());
  try
    Project := Tool.Resolve(F, Args([]));
  except
    on E: EBuildToolError do
      Problem := E.Message;
  end;
end;

procedure RunHeadless();
var
  P: THeadlessPlatform;
  App: TApplication;
  W: THexagramWindow;
  D: TTestDriver;
begin
  P := THeadlessPlatform.Create(1);
  App := TApplication.Create(P);
  W := THexagramWindow.Create(App, Project, Problem);
  D := TTestDriver.Create(W, P);
  D.Show();
  D.RunFrames(2);
  SavePng(D.Screenshot(), 'hexagram.png');
  WriteLn('headless: wrote hexagram.png');
end;

var
  Native: IPlatform;
  Reason: string;
  App: TApplication;
  Window: THexagramWindow;
begin
  LoadProject();
  { cui.platform.native honours CUI_BACKEND=headless on Linux and FreeBSD;
    honour it on macOS too, for CI and scripted checks. }
  if LowerCase(GetEnvironmentVariable('CUI_BACKEND')) = 'headless' then
  begin
    RunHeadless();
    Exit;
  end;
  Native := TryCreateNativePlatform(Reason);
  if (Native = nil) or (Native.Name() = 'headless') then
  begin
    if Reason <> '' then
      WriteLn('no native display (', Reason, '); running headless');
    RunHeadless();
    Exit;
  end;
  App := TApplication.Create(Native);
  Window := THexagramWindow.Create(App, Project, Problem);
  Window.Show();
  App.Run();
end.
