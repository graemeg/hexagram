{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
(* Running a module's tests for the Test Runner (docs/plan.adoc, Phase 2):
   `pasbuild test-compile -m <module>` builds target/TestRunner, which runs
   in target/ (as `pasbuild test` runs it) with --format=json and prints
   one line per test,
     {"suite":"S","test":"T","outcome":"ok|fail|error|ignored","message":"..."}
   then {"summary":{"tests":N,"failures":F,"errors":E,"ignored":I}}. *)

unit hx.project.testrun;

interface

uses
  Generics.Collections, hx.core.process, hx.core.files, hx.project.model;

type
  TTestState = (tsPassed, tsFailed, tsError, tsIgnored);

  TRunnerOutcome = record
    Module: string;
    Suite: string;
    Test: string;
    State: TTestState;
    Message: string;
  end;

  TTestSummary = record
    Tests, Failures, Errors, Ignored: Int;
  end;

function ParseTestOutcome(const ALine: string; out AOutcome: TRunnerOutcome): Boolean;
function ParseTestSummary(const ALine: string; out ASummary: TTestSummary): Boolean;
{ AModule's test runner; AFilters ('Suite' or 'Suite.Test') limits the run. }
function TestRunnerSpec(AModule: TModule; AFilters: TList<string>): TProcessSpec;
{ The modules that have test sources. }
function ModulesWithTests(AProject: TProject; AFs: IFileSystem): TList<TModule>;

implementation

uses
  SysUtils, json.types, json.parser, hx.core.paths, hx.core.text;

function ParseObject(const ALine: string): TJSONObject;
var
  D: TJSONData;
begin
  Result := nil;
  if not StartsWith(Trim(ALine), '{') then
    Exit;
  try
    D := TJSONParser.Create(ALine).Parse();
  except
    on E: Exception do
      Exit;
  end;
  if D.JSONType = jtObject then
    Result := TJSONObject(D);
end;

function Str(O: TJSONObject; const AName: string): string;
var
  D: TJSONData;
begin
  D := O.Find(AName);
  if (D = nil) or D.IsNull() then
    Result := ''
  else
    Result := D.AsString;
end;

function Num(O: TJSONObject; const AName: string): Int;
var
  D: TJSONData;
begin
  D := O.Find(AName);
  if (D <> nil) and (D.JSONType = jtNumber) then
    Result := Int(D.AsInt64)
  else
    Result := 0;
end;

function ParseTestOutcome(const ALine: string; out AOutcome: TRunnerOutcome): Boolean;
var
  O: TJSONObject;
  S: string;
begin
  AOutcome.Module := '';
  AOutcome.Suite := '';
  AOutcome.Test := '';
  AOutcome.State := tsPassed;
  AOutcome.Message := '';
  O := ParseObject(ALine);
  Result := (O <> nil) and (O.Find('suite') <> nil) and (O.Find('outcome') <> nil);
  if not Result then
    Exit;
  AOutcome.Suite := Str(O, 'suite');
  AOutcome.Test := Str(O, 'test');
  AOutcome.Message := Str(O, 'message');
  S := Str(O, 'outcome');
  if S = 'fail' then
    AOutcome.State := tsFailed
  else if S = 'error' then
    AOutcome.State := tsError
  else if S = 'ignored' then
    AOutcome.State := tsIgnored;
end;

function ParseTestSummary(const ALine: string; out ASummary: TTestSummary): Boolean;
var
  O, S: TJSONObject;
  D: TJSONData;
begin
  ASummary.Tests := 0;
  ASummary.Failures := 0;
  ASummary.Errors := 0;
  ASummary.Ignored := 0;
  O := ParseObject(ALine);
  Result := False;
  if O = nil then
    Exit;
  D := O.Find('summary');
  if (D = nil) or (D.JSONType <> jtObject) then
    Exit;
  S := TJSONObject(D);
  ASummary.Tests := Num(S, 'tests');
  ASummary.Failures := Num(S, 'failures');
  ASummary.Errors := Num(S, 'errors');
  ASummary.Ignored := Num(S, 'ignored');
  Result := True;
end;

function TestRunnerSpec(AModule: TModule; AFilters: TList<string>): TProcessSpec;
var
  I: Int;
  F: string;
begin
  Result.Executable := JoinPath(AModule.ProjectDir, 'target/TestRunner');
  Result.WorkingDirectory := JoinPath(AModule.ProjectDir, 'target');
  if (AFilters = nil) or (AFilters.Count = 0) then
    Result.Args := Args(['--format=json'])
  else
  begin
    F := '';
    for I := 0 to AFilters.Count - 1 do
    begin
      if I > 0 then
        F := F + ',';
      F := F + AFilters[I];
    end;
    Result.Args := Args(['--format=json', '--suite', F]);
  end;
end;

function ModulesWithTests(AProject: TProject; AFs: IFileSystem): TList<TModule>;
var
  I: Int;
  M: TModule;
begin
  Result := TList<TModule>.Create();
  for I := 0 to AProject.Modules.Count - 1 do
  begin
    M := AProject.Modules[I];
    if (M.TestRoot <> '') and AFs.IsDirectory(M.TestRoot) then
      Result.Add(M);
  end;
end;

end.
