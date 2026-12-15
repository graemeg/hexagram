{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Hexagram, the Blaise IDE: the composition root (docs/plan.adoc,
  "Hexagonal structure").  It creates the adapters, hands their ports to
  the domain and the UI, and opens the window.

    hexagram [project.xml | directory]

  With no argument it reopens the last project, or shows the start
  window's recent projects (Settings > System Settings, "When Hexagram
  starts").  BUI_BACKEND=headless renders one frame
  of the IDE to hexagram.png instead of opening a window.

  Started from the Dock or Finder (inside Hexagram.app), it first reads
  the user's login-shell environment, so that the tools it runs are found
  as from a terminal, and starts in the home folder rather than in /. }

program Hexagram;

uses
  SysUtils, Generics.Collections,
  bui.graphics.png,
  bui.platform, bui.platform.headless, bui.platform.native,
  bui.toolkit.widget, bui.toolkit.testing,
  { Screen readers (AT-SPI on Linux, NSAccessibility on macOS) and the
    Metal renderer on macOS ($BUI_RENDERER=software keeps software). }
  bui.toolkit.atspi, bui.toolkit.nsaccessibility, bui.toolkit.metal,
  hx.core.paths, hx.core.process, hx.core.files, hx.index.store, hx.project.model, hx.project.buildtool,
  hx.project.pasbuild, hx.project.checker, hx.adapters.process, hx.adapters.toolchain, hx.adapters.files,
  hx.adapters.watch, hx.adapters.environment,
  hx.core.keymap, hx.core.settings, hx.ui.mainwindow, hx.ui.startwindow, hx.ui.settingsdialog;

var
  Fs: IFileSystem;
  App: TApplication;
  { The IDE-wide settings, shared by every window. }
  Settings: TIdeSettings;

function ProjectFileOf(const AArg: string): string;
begin
  Result := AArg;
  if not IsAbsolutePath(Result) then
    Result := JoinPath(GetCurrentDir(), Result);
  Result := NormalisePath(Result);
  if DirectoryExists(Result) then
    Result := JoinPath(Result, 'project.xml');
end;

function NewBuildTool(ASettings: TIdeSettings): IBuildTool;
begin
  Result := TPasBuildTool.Create(TLocalProcessRunner.Create(), DefaultPasBuild(ASettings.PasBuild),
    DefaultBlaiseCompiler());
end;

function Resolve(const AFile: string; out AProblem: string): TProject;
begin
  Result := nil;
  AProblem := '';
  try
    Result := NewBuildTool(Settings).Resolve(AFile, Args([]));
  except
    on E: EBuildToolError do
      AProblem := E.Message;
  end;
end;

function DefaultKeymap(): string;
begin
  {$IFDEF DARWIN}
  Result := BundledKeymapNameFor(True);
  {$ELSE}
  Result := BundledKeymapNameFor(False);
  {$ENDIF}
end;

function OpenProject(const AFile: string): Boolean; forward;

{ The start window: why AFile's project could not be loaded (AProblem, ''
  for nothing), the recent projects, and the settings (the PasBuild to
  run, saved for every window). }
function NewStartWindow(const AProblem, ADirectory: string): TStartWindow;
var
  [Weak] W: TStartWindow;
begin
  Result := TStartWindow.Create(App, AProblem, ADirectory, Settings.RecentProjects,
    procedure (const AProjectFile: string)
    begin
      OpenProject(AProjectFile);
    end);
  W := Result;
  Result.OnSettings := procedure ()
    begin
      if W = nil then
        Exit;
      ShowSettingsDialog(W, Settings, DefaultKeymap(),
        procedure (ASettings: TIdeSettings; const AKeymapId: string)
        begin
          Settings.Assign(ASettings);
          try
            SaveSettings(Fs, DefaultSettingsPath(), Settings);
          except
            on E: EFileError do
              WriteLn('settings not saved: ', E.Message);
          end;
        end);
    end;
end;

{ The IDE window on AProject, with the real adapters. }
function NewMainWindow(AProject: TProject): THexagramWindow;
begin
  Result := THexagramWindow.Create(App, AProject, Fs, NewBuildTool(Settings), TLocalProcessLauncher.Create(),
    DefaultDebugAdapter(), DefaultKeymap());
  Result.NewBuildTool := function (ASettings: TIdeSettings): IBuildTool
    begin
      Result := NewBuildTool(ASettings);
    end;
  Result.Checker := TBlaiseChecker.Create(TLocalProcessRunner.Create(), DefaultBlaiseCompiler(), Fs);
  Result.ToolchainDirs := CompilerUnitPaths(TLocalProcessRunner.Create(), DefaultBlaiseCompiler());
  Result.IndexCacheDir := DefaultIndexCacheDir();
  Result.StartIndexing();
  Result.Watcher := TNativeFileWatcher.Create();
  { git from PATH; a project outside a working tree shows no Git state. }
  Result.StartVcs(TLocalProcessRunner.Create(), 'git');
  Result.UseSettings(Settings, DefaultSettingsPath());
  Result.OnOpenProject := function (const AProjectFile: string): Boolean
    begin
      Result := OpenProject(AProjectFile);
    end;
end;

{ A window on AFile's project; a start window saying why when it cannot
  be loaded (and False). }
function OpenProject(const AFile: string): Boolean;
var
  P: TProject;
  Problem: string;
  W: TWindow;
begin
  P := Resolve(AFile, Problem);
  Result := P <> nil;
  if P = nil then
    W := NewStartWindow(Problem, ParentDir(AFile))
  else
    W := NewMainWindow(P);
  W.Show();
end;

function StartingWindow(): TWindow;
var
  F, Problem: string;
  P: TProject;
begin
  { The project named on the command line; else, by the startup setting,
    the last one opened or the start window's list. }
  F := '';
  if ParamCount() >= 1 then
    F := ProjectFileOf(ParamStr(1));
  F := StartupProject(F, Settings, Fs);
  Problem := '';
  if F <> '' then
  begin
    P := Resolve(F, Problem);
    if P <> nil then
      Exit(NewMainWindow(P));
  end;
  Result := NewStartWindow(Problem, GetCurrentDir());
end;

{ Before the program ends: its units are finalised (the lexer's keyword
  table among them) while a background thread still running would use
  them, so each window's indexing and file watching is stopped first. }
procedure StopBackgroundWork();
var
  I: Int;
begin
  for I := 0 to App.WindowCount() - 1 do
    if App.Window(I) is THexagramWindow then
      THexagramWindow(App.Window(I)).StopBackgroundWork();
end;

{ The environment and folder a terminal would give the IDE, for one started
  from an application bundle (see hx.adapters.environment). }
procedure StartAsFromATerminal();
const
  ShellTimeoutMs = 10000;
var
  Shell, Problem, Home: string;
  Vars: TDictionary<string, string>;
begin
  Shell := GetEnvironmentVariable('SHELL');
  if Shell = '' then
    Shell := '/bin/sh';
  Vars := LoadShellEnvironment(Shell, ShellTimeoutMs, Problem);
  if Problem <> '' then
    WriteLn('the login shell''s environment is not used: ', Problem)
  else
    UseEnvironment(Vars);
  Home := GetEnvironmentVariable('HOME');
  if (Home <> '') and DirectoryExists(Home) then
    SetCurrentDir(Home);
end;

procedure RunHeadless();
var
  P: THeadlessPlatform;
  D: TTestDriver;
begin
  P := THeadlessPlatform.Create(1);
  App := TApplication.Create(P);
  D := TTestDriver.Create(StartingWindow(), P);
  D.Show();
  D.RunFrames(2);
  SavePng(D.Screenshot(), 'hexagram.png');
  WriteLn('headless: wrote hexagram.png');
  StopBackgroundWork();
end;

var
  Native: IPlatform;
  Reason: string;
begin
  if StartedFromAppBundle(ParamStr(0)) then
    StartAsFromATerminal();
  Fs := TLocalFileSystem.Create();
  Settings := LoadSettings(Fs, DefaultSettingsPath());
  Native := TryCreateNativePlatform(Reason);
  if (Native = nil) or (Native.Name() = 'headless') then
  begin
    if Reason <> '' then
      WriteLn('no native display (', Reason, '); running headless');
    RunHeadless();
    Exit;
  end;
  App := TApplication.Create(Native);
  StartingWindow().Show();
  App.Run();
  StopBackgroundWork();
end.
