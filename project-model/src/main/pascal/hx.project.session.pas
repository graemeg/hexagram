{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Per-project session state in <project>/.ide/session.json (as in
  Maximus): the open editors with their caret positions, the active one,
  and the keymap. }

unit hx.project.session;

interface

uses
  Generics.Collections, hx.core.files;

type
  TSessionFile = record
    Path: string;
    Line, Col: Int;
  end;

  TSession = class
  public
    Files: TList<TSessionFile>;
    { Index into Files, or -1. }
    Active: Int;
    Keymap: string;
    { The run configuration selected on the toolbar. }
    RunConfig: string;
    constructor Create();
    procedure AddFile(const APath: string; ALine, ACol: Int);
  end;

function SessionPath(const AProjectDir: string): string;
{ An empty session when the file is missing or unreadable. }
function LoadSession(AFs: IFileSystem; const AProjectDir: string): TSession;
procedure SaveSession(AFs: IFileSystem; const AProjectDir: string; ASession: TSession);

implementation

uses
  SysUtils, json.types, json.parser;

constructor TSession.Create();
begin
  Files := TList<TSessionFile>.Create();
  Active := -1;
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
          Result.AddFile(F.Find('path').AsString, F.Find('line').AsInt64, F.Find('col').AsInt64);
      end;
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
    F.Add('path', ASession.Files[I].Path);
    F.Add('line', Int64(ASession.Files[I].Line));
    F.Add('col', Int64(ASession.Files[I].Col));
    Arr.Add(F);
  end;
  Root.Add('files', Arr);
  AFs.WriteText(SessionPath(AProjectDir), Root.FormatJSON());
end;

end.
