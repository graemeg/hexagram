{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.settings.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.memfs, hx.core.settings;

type
  TSettingsTests = class(TTestCase)
  published
    procedure TestDefaults;
    procedure TestSaveAndLoad;
    procedure TestRecentProjects;
    procedure TestBadFileGivesDefaults;
    procedure TestAppearance;
    procedure TestResolveAppearance;
    procedure TestStartup;
    procedure TestStartupProject;
    procedure TestAssignCopiesEverything;
    procedure TestAccentColour;
    procedure TestParameterHints;
    procedure TestPasBuild;
    procedure TestCommitMessageHistory;
  end;

implementation

procedure TSettingsTests.TestDefaults;
var
  S: TIdeSettings;
begin
  S := LoadSettings(TMemoryFileSystem.Create(), '/home/u/.config/hexagram/settings.json');
  AssertTrue('a project replaces the window by default', S.OpenProject = opSameWindow);
  AssertEquals(0, S.RecentProjects.Count);
  AssertTrue('the system''s appearance by default', S.Appearance = apSystem);
end;

procedure TSettingsTests.TestSaveAndLoad;
var
  F: TMemoryFileSystem;
  S: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  S.OpenProject := opAsk;
  S.AddRecentProject('/p/a/project.xml');
  SaveSettings(F, '/c/settings.json', S);
  S := LoadSettings(F, '/c/settings.json');
  AssertTrue(S.OpenProject = opAsk);
  AssertEquals('/p/a/project.xml', S.RecentProjects[0]);
  S.OpenProject := opNewWindow;
  SaveSettings(F, '/c/settings.json', S);
  AssertTrue(LoadSettings(F, '/c/settings.json').OpenProject = opNewWindow);
end;

procedure TSettingsTests.TestRecentProjects;
var
  S: TIdeSettings;
  I: Int;
begin
  S := LoadSettings(TMemoryFileSystem.Create(), '/c/settings.json');
  S.AddRecentProject('/p/a/project.xml');
  S.AddRecentProject('/p/b/project.xml');
  S.AddRecentProject('/p/a/project.xml');
  AssertEquals('no duplicates', 2, S.RecentProjects.Count);
  AssertEquals('most recent first', '/p/a/project.xml', S.RecentProjects[0]);
  for I := 1 to 30 do
    S.AddRecentProject('/p/' + IntToStr(I) + '/project.xml');
  AssertEquals('kept to twenty', 20, S.RecentProjects.Count);
end;

procedure TSettingsTests.TestBadFileGivesDefaults;
var
  F: TMemoryFileSystem;
begin
  F := TMemoryFileSystem.Create();
  F.AddFile('/c/settings.json', '{ not json');
  AssertTrue(LoadSettings(F, '/c/settings.json').OpenProject = opSameWindow);
end;

procedure TSettingsTests.TestAppearance;
var
  F: TMemoryFileSystem;
  S: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  S.Appearance := apDark;
  SaveSettings(F, '/c/settings.json', S);
  AssertTrue('saved as words', Pos('"dark"', F.ReadText('/c/settings.json')) >= 0);
  AssertTrue(LoadSettings(F, '/c/settings.json').Appearance = apDark);
  F.AddFile('/c/settings.json', '{ "appearance": "purple" }');
  AssertTrue('an unknown value follows the system', LoadSettings(F, '/c/settings.json').Appearance = apSystem);
  S.Appearance := apHighContrastDark;
  SaveSettings(F, '/c/settings.json', S);
  AssertTrue(Pos('"highContrastDark"', F.ReadText('/c/settings.json')) >= 0);
  AssertTrue(LoadSettings(F, '/c/settings.json').Appearance = apHighContrastDark);
end;

function Resolved(A: TAppearance; ADark, AContrast: Boolean): string;
var
  Dark, Contrast: Boolean;
begin
  ResolveAppearance(A, ADark, AContrast, Dark, Contrast);
  Result := '';
  if Contrast then
    Result := 'contrast ';
  if Dark then
    Result := Result + 'dark'
  else
    Result := Result + 'light';
end;

procedure TSettingsTests.TestResolveAppearance;
begin
  AssertEquals('the system''s', 'light', Resolved(apSystem, False, False));
  AssertEquals('contrast dark', Resolved(apSystem, True, True));
  AssertEquals('contrast light', Resolved(apSystem, False, True));
  AssertEquals('a choice ignores the system', 'light', Resolved(apLight, True, True));
  AssertEquals('dark', Resolved(apDark, False, True));
  AssertEquals('contrast light', Resolved(apHighContrastLight, True, False));
  AssertEquals('contrast dark', Resolved(apHighContrastDark, False, False));
end;

procedure TSettingsTests.TestStartup;
var
  F: TMemoryFileSystem;
  S: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  AssertTrue('the last project reopens by default', S.Startup = suReopenLast);
  S.Startup := suShowProjects;
  SaveSettings(F, '/c/settings.json', S);
  AssertTrue(LoadSettings(F, '/c/settings.json').Startup = suShowProjects);
end;

{ The project to open at start: the one asked for, else (by the setting)
  the most recent that still exists; '' for the start window. }
procedure TSettingsTests.TestStartupProject;
var
  F: TMemoryFileSystem;
  S: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  F.AddFile('/p/b/project.xml', '<project/>');
  S := TIdeSettings.Create();
  AssertEquals('nothing recent', '', StartupProject('', S, F));
  S.AddRecentProject('/p/b/project.xml');
  S.AddRecentProject('/p/gone/project.xml');
  AssertEquals('the most recent that exists', '/p/b/project.xml', StartupProject('', S, F));
  AssertEquals('asked for wins', '/p/x/project.xml', StartupProject('/p/x/project.xml', S, F));
  S.Startup := suShowProjects;
  AssertEquals('the start window', '', StartupProject('', S, F));
  AssertEquals('asked for still wins', '/p/x/project.xml', StartupProject('/p/x/project.xml', S, F));
end;

procedure TSettingsTests.TestAssignCopiesEverything;
var
  S, C: TIdeSettings;
begin
  S := TIdeSettings.Create();
  S.OpenProject := opAsk;
  S.Appearance := apDark;
  S.Startup := suShowProjects;
  S.AddRecentProject('/p/a/project.xml');
  C := TIdeSettings.Create();
  C.AddRecentProject('/p/old/project.xml');
  C.Assign(S);
  AssertTrue(C.OpenProject = opAsk);
  AssertTrue(C.Appearance = apDark);
  AssertTrue(C.Startup = suShowProjects);
  AssertEquals(1, C.RecentProjects.Count);
  AssertEquals('/p/a/project.xml', C.RecentProjects[0]);
  AssertTrue('a copy of the list', C.RecentProjects <> S.RecentProjects);
end;

{ The accent colour: '' for the theme's own, else '#rrggbb'. }
procedure TSettingsTests.TestAccentColour;
var
  F: TMemoryFileSystem;
  S, C: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  AssertEquals('the theme''s by default', '', S.AccentColour);
  S.AccentColour := '#c75450';
  SaveSettings(F, '/c/settings.json', S);
  AssertEquals('#c75450', LoadSettings(F, '/c/settings.json').AccentColour);
  C := TIdeSettings.Create();
  C.Assign(S);
  AssertEquals('copied', '#c75450', C.AccentColour);
end;

{ Parameter name hints in the editor: on by default. }
procedure TSettingsTests.TestParameterHints;
var
  F: TMemoryFileSystem;
  S, C: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  AssertTrue('on by default', S.ParameterHints);
  S.ParameterHints := False;
  SaveSettings(F, '/c/settings.json', S);
  AssertFalse('saved', LoadSettings(F, '/c/settings.json').ParameterHints);
  C := TIdeSettings.Create();
  C.Assign(S);
  AssertFalse('copied', C.ParameterHints);
end;

procedure TSettingsTests.TestPasBuild;
var
  F: TMemoryFileSystem;
  S, C: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  AssertEquals('none by default: looked for', '', S.PasBuild);
  S.PasBuild := '/opt/pasbuild/bin/pasbuild';
  SaveSettings(F, '/c/settings.json', S);
  AssertEquals('saved', '/opt/pasbuild/bin/pasbuild', LoadSettings(F, '/c/settings.json').PasBuild);
  C := TIdeSettings.Create();
  C.Assign(S);
  AssertEquals('copied', '/opt/pasbuild/bin/pasbuild', C.PasBuild);
end;

procedure TSettingsTests.TestCommitMessageHistory;
var
  F: TMemoryFileSystem;
  S, C: TIdeSettings;
begin
  F := TMemoryFileSystem.Create();
  S := LoadSettings(F, '/c/settings.json');
  AssertTrue('on by default', S.CommitMessageHistory);
  S.CommitMessageHistory := False;
  SaveSettings(F, '/c/settings.json', S);
  AssertFalse('saved', LoadSettings(F, '/c/settings.json').CommitMessageHistory);
  C := TIdeSettings.Create();
  C.Assign(S);
  AssertFalse('copied', C.CommitMessageHistory);
end;

initialization
  RegisterTest(TSettingsTests);
end.
