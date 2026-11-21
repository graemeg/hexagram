{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ New file, directory, unit and document: what is offered where, the
  names allowed, and the text from templates. }

unit hx.project.newfile.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.memfs, hx.project.model, hx.project.newfile;

type
  TNewFileTests = class(TTestCase)
  private
    FFs: TMemoryFileSystem;
    function Project(): TProject;
    function Kinds(const ADir: string): string;
    function PathOf(AKind: TNewKind; const AName: string): string;
    function ErrorOf(AKind: TNewKind; const AName: string): string;
  protected
    procedure SetUp; override;
  published
    procedure TestKindsInSourceRoot;
    procedure TestKindsInTestRoot;
    procedure TestKindsElsewhere;
    procedure TestUnitPath;
    procedure TestUnitNamesRejected;
    procedure TestExistingRejected;
    procedure TestFileAndDirectoryPaths;
    procedure TestRelativePathsRejected;
    procedure TestAsciiDocAddsExtension;
    procedure TestUnitText;
    procedure TestTestUnitText;
    procedure TestProgramText;
    procedure TestAsciiDocTitle;
    procedure TestProjectTemplatesAndHeader;
    procedure TestCreateFileAndDirectory;
  end;

implementation

const
  Src = '/w/app/src/main/pascal';
  Tst = '/w/app/src/test/pascal';

procedure TNewFileTests.SetUp;
begin
  FFs := TMemoryFileSystem.Create();
  FFs.AddFile('/w/app/project.xml', '<project/>');
  FFs.AddFile(Src + '/app.util.pas', 'unit app.util;');
  FFs.AddFile(Src + '/notes.txt', '');
end;

function TNewFileTests.Project(): TProject;
var
  M: TModule;
begin
  Result := TProject.Create();
  Result.Name := 'app';
  Result.ProjectDir := '/w/app';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := Src;
  M.TestRoot := Tst;
  Result.Modules.Add(M);
end;

function TNewFileTests.Kinds(const ADir: string): string;
var
  K: TNewKind;
begin
  Result := '';
  for K in NewKindsIn(Project(), ADir) do
    Result := Result + NewKindTitle(K) + ';';
end;

function TNewFileTests.PathOf(AKind: TNewKind; const AName: string): string;
var
  E: string;
begin
  if not NewElementPath(FFs, AKind, Src, AName, Result, E) then
    Result := 'error: ' + E;
end;

function TNewFileTests.ErrorOf(AKind: TNewKind; const AName: string): string;
var
  P: string;
begin
  Result := '';
  if NewElementPath(FFs, AKind, Src, AName, P, Result) then
    Result := 'accepted: ' + P;
end;

procedure TNewFileTests.TestKindsInSourceRoot;
begin
  AssertEquals('Pascal Unit;Pascal Program;AsciiDoc Document;File;Directory;', Kinds(Src));
  AssertEquals('below it too', 'Pascal Unit;Pascal Program;AsciiDoc Document;File;Directory;', Kinds(Src + '/sub'));
end;

procedure TNewFileTests.TestKindsInTestRoot;
begin
  AssertEquals('Pascal Test Unit;Pascal Unit;AsciiDoc Document;File;Directory;', Kinds(Tst));
end;

procedure TNewFileTests.TestKindsElsewhere;
begin
  AssertEquals('module', 'AsciiDoc Document;File;Directory;', Kinds('/w/app'));
  AssertEquals('resources', 'AsciiDoc Document;File;Directory;', Kinds('/w/app/src/main/resources'));
  AssertEquals('a sibling named like the root', 'AsciiDoc Document;File;Directory;', Kinds(Src + 'x'));
end;

procedure TNewFileTests.TestUnitPath;
begin
  AssertEquals(Src + '/app.extra.pas', PathOf(nkPascalUnit, 'app.extra'));
  AssertEquals('extension given', Src + '/app.extra.pas', PathOf(nkPascalUnit, 'app.extra.pas'));
  AssertEquals('trimmed', Src + '/app.extra.pas', PathOf(nkPascalUnit, '  app.extra '));
  AssertEquals('program', Src + '/Tool.pas', PathOf(nkPascalProgram, 'Tool'));
end;

procedure TNewFileTests.TestUnitNamesRejected;
begin
  AssertEquals('Enter a name', ErrorOf(nkPascalUnit, '  '));
  AssertEquals('''app..x'' is not a unit name: each part is an identifier', ErrorOf(nkPascalUnit, 'app..x'));
  AssertEquals('''1app'' is not a unit name: each part is an identifier', ErrorOf(nkPascalUnit, '1app'));
  AssertEquals('''app-x'' is not a unit name: each part is an identifier', ErrorOf(nkPascalUnit, 'app-x'));
  AssertEquals('''a/b'' is not a unit name: each part is an identifier', ErrorOf(nkPascalUnit, 'a/b'));
end;

procedure TNewFileTests.TestExistingRejected;
begin
  AssertEquals('''app.util.pas'' already exists', ErrorOf(nkPascalUnit, 'app.util'));
  AssertEquals('''notes.txt'' already exists', ErrorOf(nkFile, 'notes.txt'));
  AssertEquals('''notes.txt'' is a file', ErrorOf(nkFile, 'notes.txt/x'));
end;

procedure TNewFileTests.TestFileAndDirectoryPaths;
begin
  AssertEquals(Src + '/readme.txt', PathOf(nkFile, 'readme.txt'));
  AssertEquals('nested', Src + '/sub/deeper/readme.txt', PathOf(nkFile, 'sub/deeper/readme.txt'));
  AssertEquals(Src + '/a/b', PathOf(nkDirectory, 'a/b'));
end;

procedure TNewFileTests.TestRelativePathsRejected;
begin
  AssertEquals('''../x'' must stay in this directory', ErrorOf(nkFile, '../x'));
  AssertEquals('''/x'' must stay in this directory', ErrorOf(nkFile, '/x'));
  AssertEquals('''a//b'' must stay in this directory', ErrorOf(nkDirectory, 'a//b'));
  AssertEquals('''a/'' must stay in this directory', ErrorOf(nkFile, 'a/'));
  AssertEquals('''a/./b'' must stay in this directory', ErrorOf(nkFile, 'a/./b'));
end;

procedure TNewFileTests.TestAsciiDocAddsExtension;
begin
  AssertEquals(Src + '/guide.adoc', PathOf(nkAsciiDoc, 'guide'));
  AssertEquals(Src + '/guide.adoc', PathOf(nkAsciiDoc, 'guide.adoc'));
  AssertEquals(Src + '/docs/guide.adoc', PathOf(nkAsciiDoc, 'docs/guide'));
end;

procedure TNewFileTests.TestUnitText;
var
  T: TNewFileText;
begin
  T := NewFileText(FFs, '/w/app', nkPascalUnit, Src + '/app.extra.pas', 2026);
  AssertEquals('unit app.extra;' + #10 + #10 + 'interface' + #10 + #10 + #10 + #10 +
    'implementation' + #10 + #10 + 'end.' + #10, T.Text);
  AssertEquals('caret in the interface', 4, T.CaretLine);
  AssertEquals(0, T.CaretCol);
end;

procedure TNewFileTests.TestTestUnitText;
var
  T: TNewFileText;
begin
  T := NewFileText(FFs, '/w/app', nkPascalTestUnit, Tst + '/app.extra.tests.pas', 2026);
  AssertTrue('unit', Pos('unit app.extra.tests;', T.Text) = 0);
  AssertTrue('class', Pos('  TExtraTests = class(TTestCase)', T.Text) > 0);
  AssertTrue('registered', Pos('  RegisterTest(TExtraTests);', T.Text) > 0);
  AssertTrue('a first test', Pos('procedure TExtraTests.TestFirst;', T.Text) > 0);
  AssertEquals('caret in the first test', 2, T.CaretCol);
end;

procedure TNewFileTests.TestProgramText;
var
  T: TNewFileText;
begin
  T := NewFileText(FFs, '/w/app', nkPascalProgram, Src + '/Tool.pas', 2026);
  AssertEquals('program Tool;' + #10 + #10 + 'begin' + #10 + '  ' + #10 + 'end.' + #10, T.Text);
  AssertEquals(3, T.CaretLine);
  AssertEquals(2, T.CaretCol);
end;

procedure TNewFileTests.TestAsciiDocTitle;
var
  T: TNewFileText;
begin
  T := NewFileText(FFs, '/w/app', nkAsciiDoc, '/w/app/docs/getting-started.adoc', 2026);
  AssertEquals('= Getting started' + #10 + ':toc: left' + #10 + ':sectnums:' + #10 + #10 + #10, T.Text);
  AssertEquals(4, T.CaretLine);
  T := NewFileText(FFs, '/w/app', nkFile, '/w/app/notes.txt', 2026);
  AssertEquals('a plain file is empty', '', T.Text);
end;

procedure TNewFileTests.TestProjectTemplatesAndHeader;
var
  T: TNewFileText;
begin
  FFs.AddFile('/w/app/.ide/templates/file-header.pas', '{ (c) ${YEAR} me }');
  T := NewFileText(FFs, '/w/app', nkPascalProgram, Src + '/Tool.pas', 2031);
  AssertEquals('header before the bundled template', '{ (c) 2031 me }' + #10 + 'program Tool;', Copy(T.Text, 0, 29));
  AssertEquals('caret moved down by the header', 4, T.CaretLine);
  FFs.AddFile('/w/app/.ide/templates/unit.pas', 'unit ${NAME}; // ${YEAR}' + #10 + '${CARET}end.' + #10);
  T := NewFileText(FFs, '/w/app', nkPascalUnit, Src + '/app.extra.pas', 2031);
  AssertEquals('the project''s own template', 'unit app.extra; // 2031' + #10 + 'end.' + #10, T.Text);
  AssertEquals(1, T.CaretLine);
end;

procedure TNewFileTests.TestCreateFileAndDirectory;
var
  T: TNewFileText;
begin
  T := CreateNewElement(FFs, '/w/app', nkPascalUnit, Src + '/sub/app.extra.pas', 2026);
  AssertEquals(T.Text, FFs.ReadText(Src + '/sub/app.extra.pas'));
  CreateNewElement(FFs, '/w/app', nkDirectory, '/w/app/docs/guide', 2026);
  AssertTrue('directory', FFs.IsDirectory('/w/app/docs/guide'));
  AssertEquals('listed, empty', 0, FFs.List('/w/app/docs/guide').Count);
  AssertEquals('and listed in its parent', 'guide', FFs.List('/w/app/docs')[0].Name);
end;

initialization
  RegisterTest(TNewFileTests);
end.
