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

initialization
  RegisterTest(TSettingsTests);
end.
