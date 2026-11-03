{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.diagnostics.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.project.model, hx.project.files,
  hx.project.diagnostics;

type
  TDiagnosticsTests = class(TTestCase)
  private
    function Files(): TList<TProjectFile>;
    function Project(): TProject;
  published
    procedure TestSemanticErrorByUnitName;
    procedure TestParseErrorByPath;
    procedure TestWarning;
    procedure TestDuplicatesAndNoise;
    procedure TestUnknownFileKeepsMessage;
    procedure TestJsonDiagnostics;
    procedure TestJsonIgnoresOtherLines;
  end;

implementation

function TDiagnosticsTests.Project(): TProject;
var
  M: TModule;
begin
  Result := TProject.Create();
  Result.ProjectDir := '/w';
  M := TModule.Create();
  M.Name := 'hexagram-ui';
  M.ProjectDir := '/w/ui';
  Result.Modules.Add(M);
end;

function TDiagnosticsTests.Files(): TList<TProjectFile>;
var
  F: TProjectFile;
begin
  Result := TList<TProjectFile>.Create();
  F.Path := '/w/ui/src/main/pascal/hx.ui.mainwindow.pas';
  F.RelativePath := 'src/main/pascal/hx.ui.mainwindow.pas';
  F.Owner := 'hexagram-ui';
  F.ReadOnly := False;
  Result.Add(F);
end;

procedure TDiagnosticsTests.TestSemanticErrorByUnitName;
var
  D: TList<TDiagnostic>;
begin
  D := ParseDiagnostics('[ERROR]   Semantic error: Bare reference to ''Count'' requires () for a call ' +
    'at line 311 col 17 in hx.ui.mainwindow', Project(), Files());
  AssertEquals(1, D.Count);
  AssertTrue(D[0].Severity = dsError);
  AssertEquals('/w/ui/src/main/pascal/hx.ui.mainwindow.pas', D[0].Path);
  AssertEquals('0-based line', 310, D[0].Line);
  AssertEquals(16, D[0].Col);
  AssertEquals('Bare reference to ''Count'' requires () for a call', D[0].Message);
end;

procedure TDiagnosticsTests.TestParseErrorByPath;
var
  D: TList<TDiagnostic>;
begin
  D := ParseDiagnostics('[ERROR]   Compiler error [EParseError]: Expected ''end'' but got ''.'' at line 185 col 31 ' +
    'in src/main/pascal/hx.ui.mainwindow.pas', Project(), Files());
  AssertEquals(1, D.Count);
  AssertEquals('/w/ui/src/main/pascal/hx.ui.mainwindow.pas', D[0].Path);
  AssertEquals(184, D[0].Line);
  AssertEquals('Expected ''end'' but got ''.''', D[0].Message);
end;

procedure TDiagnosticsTests.TestWarning;
var
  D: TList<TDiagnostic>;
begin
  D := ParseDiagnostics('Warning: implicit narrowing from Int64 to Int32 keeps the low 32 bits at line 4 col 7 ' +
    'in hx.ui.mainwindow', Project(), Files());
  AssertEquals(1, D.Count);
  AssertTrue(D[0].Severity = dsWarning);
end;

procedure TDiagnosticsTests.TestDuplicatesAndNoise;
var
  D: TList<TDiagnostic>;
  S: string;
begin
  { PasBuild repeats the compiler's last lines; notes are not problems. }
  S := '[INFO] Compiling project...' + #10 +
    '  note: SysUtils.o iface compiled by a different blaise binary; recompiling from source' + #10 +
    'Semantic error: X at line 2 col 3 in hx.ui.mainwindow' + #10 +
    '[ERROR]   Semantic error: X at line 2 col 3 in hx.ui.mainwindow' + #10 +
    '[ERROR] Goal failed: compile';
  D := ParseDiagnostics(S, Project(), Files());
  AssertEquals(1, D.Count);
end;

procedure TDiagnosticsTests.TestUnknownFileKeepsMessage;
var
  D: TList<TDiagnostic>;
begin
  D := ParseDiagnostics('Semantic error: Y at line 9 col 1 in some.other.unit', Project(), Files());
  AssertEquals(1, D.Count);
  AssertEquals('', D[0].Path);
  AssertEquals('some.other.unit', D[0].Unit_);
end;

procedure TDiagnosticsTests.TestJsonDiagnostics;
var
  D: TList<TDiagnostic>;
begin
  D := ParseJsonDiagnostics(
    '{"severity":"warning","kind":"semantic","message":"loop variable ''I'' is unsigned","line":4,"col":3,"unit":"hx.ui.mainwindow"}' + #10 +
    '{"severity":"error","kind":"parse","message":"Expected ''end'' but got ''.''","line":9,"col":24,"file":"/w/ui/src/main/pascal/hx.ui.mainwindow.pas"}' + #10,
    Project(), Files());
  AssertEquals(2, D.Count);
  AssertTrue(D[0].Severity = dsWarning);
  AssertEquals('/w/ui/src/main/pascal/hx.ui.mainwindow.pas', D[0].Path);
  AssertEquals(3, D[0].Line);
  AssertEquals(2, D[0].Col);
  AssertTrue(D[1].Severity = dsError);
  AssertEquals('/w/ui/src/main/pascal/hx.ui.mainwindow.pas', D[1].Path);
  AssertEquals('Expected ''end'' but got ''.''', D[1].Message);
end;

procedure TDiagnosticsTests.TestJsonIgnoresOtherLines;
var
  D: TList<TDiagnostic>;
begin
  D := ParseJsonDiagnostics('note: something' + #10 + 'not json {' + #10 +
    '{"severity":"error","kind":"unit","message":"Unit not found: foo"}', Project(), Files());
  AssertEquals(1, D.Count);
  AssertEquals('no position', '', D[0].Path);
  AssertEquals('Unit not found: foo', D[0].Message);
end;

initialization
  RegisterTest(TDiagnosticsTests);

end.
