{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Compiler diagnostics from build output, until Blaise writes them as JSON
  (docs/upstream-gaps.adoc, B3).  Blaise reports
    Semantic error: <message> at line <n> col <m> in <unit>
    Compiler error [EParseError]: <message> at line <n> col <m> in <path>
    Warning: <message> at line <n> col <m> in <unit>
  and PasBuild prefixes and repeats them.  The unit or path is mapped to a
  project file.  Lines and columns become 0-based. }

unit hx.project.diagnostics;

interface

uses
  Generics.Collections, hx.project.model, hx.project.files;

type
  TDiagnosticSeverity = (dsError, dsWarning);

  TDiagnostic = record
    Severity: TDiagnosticSeverity;
    Message: string;
    { Empty when the file is not in the project. }
    Path: string;
    { The unit or path as the compiler wrote it. }
    Unit_: string;
    Line, Col: Int;
  end;

function ParseDiagnostics(const AOutput: string; AProject: TProject;
  AFiles: TList<TProjectFile>): TList<TDiagnostic>;
{ From `blaise --check --diagnostics=json`: one JSON object per line
  (severity, kind, message, line, col, and unit or file); other lines are
  ignored. }
function ParseJsonDiagnostics(const AOutput: string; AProject: TProject;
  AFiles: TList<TProjectFile>): TList<TDiagnostic>;

implementation

uses
  StrUtils, SysUtils, json.types, json.parser, hx.core.text, hx.core.paths;

function AfterPrefix(const ALine, APrefix: string; out ARest: string): Boolean;
var
  P: Int;
begin
  P := Pos(APrefix, ALine);
  Result := P >= 0;
  if Result then
    ARest := Copy(ALine, P + Length(APrefix), Length(ALine) - P - Length(APrefix));
end;

function FindFile(const AWhere: string; AProject: TProject; AFiles: TList<TProjectFile>): string;
var
  I: Int;
  Name: string;
begin
  Result := '';
  if EndsStr('.pas', AWhere) or EndsStr('.inc', AWhere) or EndsStr('.pp', AWhere) then
  begin
    for I := 0 to AFiles.Count - 1 do
      if EndsStr('/' + AWhere, AFiles[I].Path) or (AFiles[I].Path = AWhere) then
        Exit(AFiles[I].Path);
    Exit;
  end;
  Name := LowerCase(AWhere) + '.pas';
  for I := 0 to AFiles.Count - 1 do
    if LowerCase(BaseName(AFiles[I].Path)) = Name then
      Exit(AFiles[I].Path);
end;

function ParseDiagnostics(const AOutput: string; AProject: TProject;
  AFiles: TList<TProjectFile>): TList<TDiagnostic>;
var
  Lines: TList<string>;
  I, J, K, LineNo, ColNo: Int;
  L, Rest, Tail, Key: string;
  D: TDiagnostic;
  Seen: TDictionary<string, Boolean>;
  Found: Boolean;
begin
  Result := TList<TDiagnostic>.Create();
  Seen := TDictionary<string, Boolean>.Create();
  Lines := SplitLines(AOutput);
  for I := 0 to Lines.Count - 1 do
  begin
    L := Lines[I];
    Found := False;
    if AfterPrefix(L, 'Semantic error: ', Rest) then
    begin
      D.Severity := dsError;
      Found := True;
    end
    else if AfterPrefix(L, 'Compiler error [', Rest) then
    begin
      J := Pos(']: ', Rest);
      if J >= 0 then
      begin
        Rest := Copy(Rest, J + 3, Length(Rest) - J - 3);
        D.Severity := dsError;
        Found := True;
      end;
    end
    else if AfterPrefix(L, 'Warning: ', Rest) then
    begin
      D.Severity := dsWarning;
      Found := True;
    end;
    if not Found then
      Continue;
    { "<message> at line <n> col <m> in <where>" — the last " at line ". }
    J := -1;
    K := Pos(' at line ', Rest);
    while K >= 0 do
    begin
      J := K;
      Tail := Copy(Rest, J + 1, Length(Rest) - J - 1);
      K := Pos(' at line ', Tail);
      if K >= 0 then
        K := K + J + 1;
    end;
    if J < 0 then
      Continue;
    D.Message := Copy(Rest, 0, J);
    Tail := Copy(Rest, J + 9, Length(Rest) - J - 9);
    K := Pos(' col ', Tail);
    if K < 0 then
      Continue;
    LineNo := StrToIntDef(Trim(Copy(Tail, 0, K)), 0);
    Tail := Copy(Tail, K + 5, Length(Tail) - K - 5);
    K := Pos(' in ', Tail);
    if K < 0 then
      Continue;
    ColNo := StrToIntDef(Trim(Copy(Tail, 0, K)), 0);
    D.Unit_ := Trim(Copy(Tail, K + 4, Length(Tail) - K - 4));
    D.Line := LineNo - 1;
    D.Col := ColNo - 1;
    D.Path := FindFile(D.Unit_, AProject, AFiles);
    Key := D.Message + '|' + D.Unit_ + '|' + IntToStr(D.Line) + '|' + IntToStr(D.Col);
    if Seen.ContainsKey(Key) then
      Continue;
    Seen[Key] := True;
    Result.Add(D);
  end;
end;

function JStr(AObj: TJSONObject; const AName: string): string;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D = nil) or D.IsNull() then
    Result := ''
  else
    Result := D.AsString;
end;

function JInt(AObj: TJSONObject; const AName: string): Int;
var
  D: TJSONData;
begin
  D := AObj.Find(AName);
  if (D <> nil) and (D.JSONType = jtNumber) then
    Result := Int(D.AsInt64)
  else
    Result := 0;
end;

function ParseJsonDiagnostics(const AOutput: string; AProject: TProject;
  AFiles: TList<TProjectFile>): TList<TDiagnostic>;
var
  Lines: TList<string>;
  I: Int;
  L, Where: string;
  Data: TJSONData;
  O: TJSONObject;
  Diag: TDiagnostic;
begin
  Result := TList<TDiagnostic>.Create();
  Lines := SplitLines(AOutput);
  for I := 0 to Lines.Count - 1 do
  begin
    L := Trim(Lines[I]);
    if not StartsStr('{', L) then
      Continue;
    try
      Data := TJSONParser.Create(L).Parse();
    except
      on E: Exception do
        Continue;
    end;
    if Data.JSONType <> jtObject then
      Continue;
    O := TJSONObject(Data);
    if JStr(O, 'severity') = 'warning' then
      Diag.Severity := dsWarning
    else
      Diag.Severity := dsError;
    Diag.Message := JStr(O, 'message');
    Where := JStr(O, 'file');
    if Where = '' then
      Where := JStr(O, 'unit');
    Diag.Unit_ := Where;
    Diag.Path := '';
    if Where <> '' then
      Diag.Path := FindFile(Where, AProject, AFiles);
    Diag.Line := JInt(O, 'line') - 1;
    if Diag.Line < 0 then
      Diag.Line := 0;
    Diag.Col := JInt(O, 'col') - 1;
    if Diag.Col < 0 then
      Diag.Col := 0;
    Result.Add(Diag);
  end;
end;

end.
