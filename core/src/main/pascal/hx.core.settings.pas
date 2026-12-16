{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The IDE's own settings, the same for every project (docs/plan.adoc:
  ~/.config/<ide>/): the appearance and accent colour, how another
  project is opened, what opens at start, whether commit messages are
  remembered, and the projects opened recently.  A file that is missing or unreadable gives the
  defaults. }

unit hx.core.settings;

interface

uses
  Generics.Collections, hx.core.files;

type
  { Opening a project: in place of this one, in a window of its own, or
    asking which each time. }
  TOpenProjectMode = (opSameWindow, opNewWindow, opAsk);
  { The IDE's colours: the system's (dark mode and increased contrast,
    followed as they change), or a theme chosen here. }
  TAppearance = (apSystem, apLight, apDark, apHighContrastLight, apHighContrastDark);
  { At start without a project named: the last project, or the start
    window's list of recent ones. }
  TStartupMode = (suReopenLast, suShowProjects);

  TIdeSettings = class
  public
    OpenProject: TOpenProjectMode;
    Appearance: TAppearance;
    Startup: TStartupMode;
    { The accent colour, '#rrggbb'; '' for the theme's own. }
    AccentColour: string;
    { The editor shows a parameter's name before a literal argument. }
    ParameterHints: Boolean;
    { The PasBuild to run, a path or a name looked for on the PATH; '' to
      look for one (hx.adapters.toolchain, PasBuildFrom). }
    PasBuild: string;
    { The Commit tool window remembers the messages committed (each
      project's in its session) for Commit Message History. }
    CommitMessageHistory: Boolean;
    { Project files, most recent first. }
    RecentProjects: TList<string>;
    constructor Create();
    { Every setting of ASource (the recent projects as a copy of its
      list); one place, so a new setting cannot be left out. }
    procedure Assign(ASource: TIdeSettings);
    procedure AddRecentProject(const AProjectFile: string);
  end;

{ ~/.config/hexagram/settings.json ($XDG_CONFIG_HOME when set). }
function DefaultSettingsPath(): string;
function LoadSettings(AFs: IFileSystem; const APath: string): TIdeSettings;
procedure SaveSettings(AFs: IFileSystem; const APath: string; ASettings: TIdeSettings);
{ The project file to open at start: AAsked (named on the command line)
  when given; else, reopening the last, the most recent that still
  exists; '' for the start window. }
function StartupProject(const AAsked: string; ASettings: TIdeSettings; AFs: IFileSystem): string;
{ The theme an appearance means, given the system's dark mode and
  increased contrast. }
procedure ResolveAppearance(AAppearance: TAppearance; ASystemDark, ASystemContrast: Boolean;
  out ADark, AHighContrast: Boolean);

implementation

uses
  SysUtils, json.types, json.parser;

const
  MaxRecent = 20;
  ModeNames: array[opSameWindow..opAsk] of string = ('sameWindow', 'newWindow', 'ask');
  AppearanceNames: array[apSystem..apHighContrastDark] of string = ('system', 'light', 'dark',
    'highContrastLight', 'highContrastDark');
  StartupNames: array[suReopenLast..suShowProjects] of string = ('reopenLast', 'showProjects');

constructor TIdeSettings.Create();
begin
  OpenProject := opSameWindow;
  Appearance := apSystem;
  ParameterHints := True;
  CommitMessageHistory := True;
  RecentProjects := TList<string>.Create();
end;

procedure TIdeSettings.Assign(ASource: TIdeSettings);
begin
  OpenProject := ASource.OpenProject;
  Appearance := ASource.Appearance;
  Startup := ASource.Startup;
  AccentColour := ASource.AccentColour;
  ParameterHints := ASource.ParameterHints;
  PasBuild := ASource.PasBuild;
  CommitMessageHistory := ASource.CommitMessageHistory;
  RecentProjects.Clear();
  RecentProjects.AddRange(ASource.RecentProjects);
end;

procedure TIdeSettings.AddRecentProject(const AProjectFile: string);
var
  I: Int;
begin
  I := RecentProjects.IndexOf(AProjectFile);
  if I >= 0 then
    RecentProjects.Delete(I);
  RecentProjects.Insert(0, AProjectFile);
  while RecentProjects.Count > MaxRecent do
    RecentProjects.Delete(RecentProjects.Count - 1);
end;

function DefaultSettingsPath(): string;
var
  Base: string;
begin
  Base := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Base = '' then
    Base := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + '.config';
  Result := IncludeTrailingPathDelimiter(Base) + 'hexagram/settings.json';
end;

function LoadSettings(AFs: IFileSystem; const APath: string): TIdeSettings;
var
  D, V: TJSONData;
  Root: TJSONObject;
  M: TOpenProjectMode;
  A: TAppearance;
  St: TStartupMode;
  L: TJSONArray;
  I: Int;
begin
  Result := TIdeSettings.Create();
  if not AFs.Exists(APath) then
    Exit;
  try
    D := TJSONParser.Create(AFs.ReadText(APath)).Parse();
  except
    on E: Exception do
      Exit;
  end;
  if D.JSONType <> jtObject then
    Exit;
  Root := TJSONObject(D);
  V := Root.Find('openProject');
  if (V <> nil) and (V.JSONType = jtString) then
    for M := opSameWindow to opAsk do
      if V.AsString = ModeNames[M] then
        Result.OpenProject := M;
  V := Root.Find('appearance');
  if (V <> nil) and (V.JSONType = jtString) then
    for A := apSystem to apHighContrastDark do
      if V.AsString = AppearanceNames[A] then
        Result.Appearance := A;
  V := Root.Find('startup');
  if (V <> nil) and (V.JSONType = jtString) then
    for St := suReopenLast to suShowProjects do
      if V.AsString = StartupNames[St] then
        Result.Startup := St;
  V := Root.Find('accentColour');
  if (V <> nil) and (V.JSONType = jtString) then
    Result.AccentColour := V.AsString;
  V := Root.Find('parameterHints');
  if (V <> nil) and (V.JSONType = jtBoolean) then
    Result.ParameterHints := V.AsBoolean;
  V := Root.Find('pasbuild');
  if (V <> nil) and (V.JSONType = jtString) then
    Result.PasBuild := V.AsString;
  V := Root.Find('commitMessageHistory');
  if (V <> nil) and (V.JSONType = jtBoolean) then
    Result.CommitMessageHistory := V.AsBoolean;
  V := Root.Find('recentProjects');
  if (V <> nil) and (V.JSONType = jtArray) then
  begin
    L := TJSONArray(V);
    for I := 0 to L.Count - 1 do
      if (L[I].JSONType = jtString) and (Result.RecentProjects.Count < MaxRecent) then
        Result.RecentProjects.Add(L[I].AsString);
  end;
end;

procedure SaveSettings(AFs: IFileSystem; const APath: string; ASettings: TIdeSettings);
var
  Root: TJSONObject;
  L: TJSONArray;
  I: Int;
begin
  Root := TJSONObject.Create();
  Root.Add('openProject', ModeNames[ASettings.OpenProject]);
  Root.Add('appearance', AppearanceNames[ASettings.Appearance]);
  Root.Add('startup', StartupNames[ASettings.Startup]);
  if ASettings.AccentColour <> '' then
    Root.Add('accentColour', ASettings.AccentColour);
  Root.Add('parameterHints', ASettings.ParameterHints);
  if ASettings.PasBuild <> '' then
    Root.Add('pasbuild', ASettings.PasBuild);
  Root.Add('commitMessageHistory', ASettings.CommitMessageHistory);
  L := TJSONArray.Create();
  for I := 0 to ASettings.RecentProjects.Count - 1 do
    L.Add(ASettings.RecentProjects[I]);
  Root.Add('recentProjects', L);
  AFs.WriteText(APath, Root.FormatJSON() + #10);
end;

function StartupProject(const AAsked: string; ASettings: TIdeSettings; AFs: IFileSystem): string;
var
  I: Int;
begin
  if AAsked <> '' then
    Exit(AAsked);
  Result := '';
  if ASettings.Startup <> suReopenLast then
    Exit;
  for I := 0 to ASettings.RecentProjects.Count - 1 do
    if AFs.Exists(ASettings.RecentProjects[I]) then
      Exit(ASettings.RecentProjects[I]);
end;

procedure ResolveAppearance(AAppearance: TAppearance; ASystemDark, ASystemContrast: Boolean;
  out ADark, AHighContrast: Boolean);
begin
  case AAppearance of
    apLight:
      begin
        ADark := False;
        AHighContrast := False;
      end;
    apDark:
      begin
        ADark := True;
        AHighContrast := False;
      end;
    apHighContrastLight:
      begin
        ADark := False;
        AHighContrast := True;
      end;
    apHighContrastDark:
      begin
        ADark := True;
        AHighContrast := True;
      end;
  else
    ADark := ASystemDark;
    AHighContrast := ASystemContrast;
  end;
end;

end.
