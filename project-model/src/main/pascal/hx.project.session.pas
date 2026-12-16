{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Per-project session state in <project>/.ide/session.json (as in
  Maximus): the open editors with their caret positions, the active one,
  the keymap, the run configuration selected, the debugger's breakpoints
  (with their conditions), watches and Stop on Exceptions, the commit
  messages remembered, and the layout
  (the side pane's width, the bottom tool window shown, the window's
  frame).  Paths inside the
  project are stored relative to it, so the session follows a moved
  project. }

unit hx.project.session;

interface

uses
  Generics.Collections, hx.core.files;

type
  TSessionFile = record
    Path: string;
    Line, Col: Int;
  end;

  TSessionBreakpoint = record
    Path: string;
    { 0-based, as the editor counts. }
    Line: Int;
    Condition: string;
  end;

  TSession = class
  public
    Files: TList<TSessionFile>;
    Breakpoints: TList<TSessionBreakpoint>;
    Watches: TList<string>;
    CatchExceptions: Boolean;
    { The side pane's width; 0 for the default. }
    SideWidth: Float32;
    { The bottom tool window shown, or -1 for none. }
    BottomPage: Int;
    { The bottom tool windows' height; 0 for the default. }
    BottomHeight: Float32;
    { The Commit tool window's message height; 0 for the default. }
    CommitMessageHeight: Float32;
    { Commit Message History: the messages committed, the latest first
      (none when the setting is off). }
    CommitMessages: TList<string>;
    { The window's frame when last normal (not maximised): its top-left
      from the primary screen's, and its size; WindowWidth 0 for none. }
    WindowX, WindowY, WindowWidth, WindowHeight: Float32;
    WindowMaximised: Boolean;
    function HasWindowFrame(): Boolean;
    { Index into Files, or -1. }
    Active: Int;
    Keymap: string;
    { The run configuration selected on the toolbar. }
    RunConfig: string;
    constructor Create();
    procedure AddFile(const APath: string; ALine, ACol: Int);
    procedure AddBreakpoint(const APath: string; ALine: Int; const ACondition: string);
  end;

function SessionPath(const AProjectDir: string): string;
{ An empty session when the file is missing or unreadable. }
function LoadSession(AFs: IFileSystem; const AProjectDir: string): TSession;
procedure SaveSession(AFs: IFileSystem; const AProjectDir: string; ASession: TSession);

implementation

uses
  StrUtils, SysUtils, json.types, json.parser, hx.core.paths;

constructor TSession.Create();
begin
  Files := TList<TSessionFile>.Create();
  Breakpoints := TList<TSessionBreakpoint>.Create();
  Watches := TList<string>.Create();
  CommitMessages := TList<string>.Create();
  CatchExceptions := True;
  Active := -1;
  BottomPage := -1;
end;

function TSession.HasWindowFrame(): Boolean;
begin
  Result := (WindowWidth > 0) and (WindowHeight > 0);
end;

procedure TSession.AddBreakpoint(const APath: string; ALine: Int; const ACondition: string);
var
  B: TSessionBreakpoint;
begin
  B.Path := APath;
  B.Line := ALine;
  B.Condition := ACondition;
  Breakpoints.Add(B);
end;

{ APath as stored: relative to AProjectDir when inside it. }
function Stored(const AProjectDir, APath: string): string;
begin
  if StartsStr(AProjectDir + '/', APath) then
    Result := Copy(APath, Length(AProjectDir) + 1, Length(APath) - Length(AProjectDir) - 1)
  else
    Result := APath;
end;

{ A stored path, absolute again. }
function Restored(const AProjectDir, APath: string): string;
begin
  if IsAbsolutePath(APath) then
    Result := APath
  else
    Result := JoinPath(AProjectDir, APath);
end;

function Str(AObj: TJSONObject; const AName: string): string;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtString) then
    Result := D.AsString
  else
    Result := '';
end;

function Num(AObj: TJSONObject; const AName: string; ADefault: Int): Int;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtNumber) then
    Result := Int(D.AsInt64)
  else
    Result := ADefault;
end;

procedure TSession.AddFile(const APath: string; ALine, ACol: Int);
var
  F: TSessionFile;
begin
  F.Path := APath;
  F.Line := ALine;
  F.Col := ACol;
  Files.Add(F);
end;

function SessionPath(const AProjectDir: string): string;
begin
  Result := AProjectDir + '/.ide/session.json';
end;

function LoadSession(AFs: IFileSystem; const AProjectDir: string): TSession;
var
  Root, F: TJSONObject;
  D: TJSONData;
  Arr: TJSONArray;
  I: Int;
begin
  Result := TSession.Create();
  if not AFs.Exists(SessionPath(AProjectDir)) then
    Exit;
  try
    D := TJSONParser.Create(AFs.ReadText(SessionPath(AProjectDir))).Parse();
  except
    on E: Exception do
      Exit;
  end;
  if D.JSONType <> jtObject then
    Exit;
  Root := TJSONObject(D);
  if Root.Find('keymap') <> nil then
    Result.Keymap := Root.Find('keymap').AsString;
  if (Root.Find('runConfig') <> nil) and (Root.Find('runConfig').JSONType = jtString) then
    Result.RunConfig := Root.Find('runConfig').AsString;
  if Root.Find('active') <> nil then
    Result.Active := Root.Find('active').AsInt64;
  D := Root.Find('files');
  if (D <> nil) and (D.JSONType = jtArray) then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr[I].JSONType = jtObject then
      begin
        F := TJSONObject(Arr[I]);
        if F.Find('path') <> nil then
          Result.AddFile(Restored(AProjectDir, F.Find('path').AsString),
            F.Find('line').AsInt64, F.Find('col').AsInt64);
      end;
  end;
  D := Root.Find('breakpoints');
  if (D <> nil) and (D.JSONType = jtArray) then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr[I].JSONType = jtObject then
      begin
        F := TJSONObject(Arr[I]);
        if (Str(F, 'path') <> '') and (Num(F, 'line', -1) >= 0) then
          Result.AddBreakpoint(Restored(AProjectDir, Str(F, 'path')), Num(F, 'line', 0), Str(F, 'condition'));
      end;
  end;
  D := Root.Find('watches');
  if (D <> nil) and (D.JSONType = jtArray) then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr[I].JSONType = jtString then
        Result.Watches.Add(Arr[I].AsString);
  end;
  D := Root.Find('catchExceptions');
  if (D <> nil) and (D.JSONType = jtBoolean) then
    Result.CatchExceptions := D.AsBoolean;
  Result.SideWidth := Num(Root, 'sideWidth', 0);
  Result.BottomPage := Num(Root, 'bottomPage', -1);
  Result.BottomHeight := Num(Root, 'bottomHeight', 0);
  Result.CommitMessageHeight := Num(Root, 'commitMessageHeight', 0);
  D := Root.Find('commitMessages');
  if (D <> nil) and (D.JSONType = jtArray) then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr[I].JSONType = jtString then
        Result.CommitMessages.Add(Arr[I].AsString);
  end;
  D := Root.Find('window');
  if (D <> nil) and (D.JSONType = jtObject) then
  begin
    F := TJSONObject(D);
    Result.WindowX := Num(F, 'x', 0);
    Result.WindowY := Num(F, 'y', 0);
    Result.WindowWidth := Num(F, 'width', 0);
    Result.WindowHeight := Num(F, 'height', 0);
    if (F.Find('maximised') <> nil) and (F.Find('maximised').JSONType = jtBoolean) then
      Result.WindowMaximised := F.Find('maximised').AsBoolean;
  end;
  if Result.Active >= Result.Files.Count then
    Result.Active := Result.Files.Count - 1;
end;

procedure SaveSession(AFs: IFileSystem; const AProjectDir: string; ASession: TSession);
var
  Root, F: TJSONObject;
  Arr: TJSONArray;
  I: Int;
begin
  Root := TJSONObject.Create();
  Root.Add('keymap', ASession.Keymap);
  if ASession.RunConfig <> '' then
    Root.Add('runConfig', ASession.RunConfig);
  Root.Add('active', Int64(ASession.Active));
  Arr := TJSONArray.Create();
  for I := 0 to ASession.Files.Count - 1 do
  begin
    F := TJSONObject.Create();
    F.Add('path', Stored(AProjectDir, ASession.Files[I].Path));
    F.Add('line', Int64(ASession.Files[I].Line));
    F.Add('col', Int64(ASession.Files[I].Col));
    Arr.Add(F);
  end;
  Root.Add('files', Arr);
  Arr := TJSONArray.Create();
  for I := 0 to ASession.Breakpoints.Count - 1 do
  begin
    F := TJSONObject.Create();
    F.Add('path', Stored(AProjectDir, ASession.Breakpoints[I].Path));
    F.Add('line', Int64(ASession.Breakpoints[I].Line));
    if ASession.Breakpoints[I].Condition <> '' then
      F.Add('condition', ASession.Breakpoints[I].Condition);
    Arr.Add(F);
  end;
  Root.Add('breakpoints', Arr);
  Arr := TJSONArray.Create();
  for I := 0 to ASession.Watches.Count - 1 do
    Arr.Add(ASession.Watches[I]);
  Root.Add('watches', Arr);
  Root.Add('catchExceptions', ASession.CatchExceptions);
  if ASession.SideWidth > 0 then
    Root.Add('sideWidth', Int64(Round(ASession.SideWidth)));
  Root.Add('bottomPage', Int64(ASession.BottomPage));
  if ASession.BottomHeight > 0 then
    Root.Add('bottomHeight', Int64(Round(ASession.BottomHeight)));
  if ASession.CommitMessageHeight > 0 then
    Root.Add('commitMessageHeight', Int64(Round(ASession.CommitMessageHeight)));
  if ASession.CommitMessages.Count > 0 then
  begin
    Arr := TJSONArray.Create();
    for I := 0 to ASession.CommitMessages.Count - 1 do
      Arr.Add(ASession.CommitMessages[I]);
    Root.Add('commitMessages', Arr);
  end;
  if ASession.HasWindowFrame() then
  begin
    F := TJSONObject.Create();
    F.Add('x', Int64(Round(ASession.WindowX)));
    F.Add('y', Int64(Round(ASession.WindowY)));
    F.Add('width', Int64(Round(ASession.WindowWidth)));
    F.Add('height', Int64(Round(ASession.WindowHeight)));
    F.Add('maximised', ASession.WindowMaximised);
    Root.Add('window', F);
  end;
  AFs.WriteText(SessionPath(AProjectDir), Root.FormatJSON());
end;

end.
