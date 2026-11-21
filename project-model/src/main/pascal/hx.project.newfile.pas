{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ New: the files, directories, units and documents a project directory
  offers (as IntelliJ IDEA's New in the Project view), the names allowed,
  and the text a new file starts with.

  Each kind of file has a template, bundled with Hexagram; a project
  replaces one with a file of the same name (unit.pas, test-unit.pas,
  program.pas, asciidoc.adoc) in <project>/.ide/templates.  A template's
  variables are NAME (the unit, program or file name), CLASS (a test
  unit's TTestCase class), TITLE (a document's title), YEAR, HEADER
  (<project>/.ide/templates/file-header.pas, for the project's licence
  header, else empty) and CARET (where the caret goes), each written as a
  dollar sign and the name in braces. }

unit hx.project.newfile;

interface

uses
  Generics.Collections, hx.core.files, hx.project.model;

type
  TNewKind = (nkPascalUnit, nkPascalTestUnit, nkPascalProgram, nkAsciiDoc, nkFile, nkDirectory);

  TNewFileText = record
    Text: string;
    CaretLine: Int;
    CaretCol: Int;
  end;

function NewKindTitle(AKind: TNewKind): string;
{ What the name box asks for. }
function NewKindPrompt(AKind: TNewKind): string;
{ The kinds offered in ADir, the most specific first: Pascal units and
  programs in a module's source root, test units in its test root (and
  below them); documents, files and directories everywhere. }
function NewKindsIn(AProject: TProject; const ADir: string): TList<TNewKind>;
{ Where AName, typed for a new AKind in ADir, goes.  Files, documents and
  directories may name subdirectories (docs/guide), created with them; a
  unit name is dotted identifiers.  False with AError when the name is not
  allowed or is taken. }
function NewElementPath(AFs: IFileSystem; AKind: TNewKind; const ADir, AName: string;
  out APath, AError: string): Boolean;
{ The text a new AKind at APath starts with, and where its caret goes. }
function NewFileText(AFs: IFileSystem; const AProjectDir: string; AKind: TNewKind; const APath: string;
  AYear: Int): TNewFileText;
{ Create it: the directory, or the file with its text (also returned). }
function CreateNewElement(AFs: IFileSystem; const AProjectDir: string; AKind: TNewKind; const APath: string;
  AYear: Int): TNewFileText;
function TemplatesDir(const AProjectDir: string): string;

implementation

uses
  SysUtils, StrUtils, hx.core.paths;

const
  UnitTemplate: string = {$EMBEDSTR '../resources/templates/unit.pas.template'};
  TestUnitTemplate: string = {$EMBEDSTR '../resources/templates/test-unit.pas.template'};
  ProgramTemplate: string = {$EMBEDSTR '../resources/templates/program.pas.template'};
  AsciiDocTemplate: string = {$EMBEDSTR '../resources/templates/asciidoc.adoc.template'};
  CaretMark = '${CARET}';

function NewKindTitle(AKind: TNewKind): string;
begin
  case AKind of
    nkPascalUnit: Result := 'Pascal Unit';
    nkPascalTestUnit: Result := 'Pascal Test Unit';
    nkPascalProgram: Result := 'Pascal Program';
    nkAsciiDoc: Result := 'AsciiDoc Document';
    nkFile: Result := 'File';
  else
    Result := 'Directory';
  end;
end;

function NewKindPrompt(AKind: TNewKind): string;
begin
  case AKind of
    nkPascalUnit: Result := 'Unit name (dotted, for example app.utils)';
    nkPascalTestUnit: Result := 'Unit name (for example app.utils.tests)';
    nkPascalProgram: Result := 'Program name';
    nkAsciiDoc: Result := 'Document name (.adoc is added; may name subdirectories)';
    nkFile: Result := 'File name (may name subdirectories: docs/notes.txt)';
  else
    Result := 'Directory name (may name subdirectories: a/b)';
  end;
end;

function Under(const APath, ARoot: string): Boolean;
begin
  Result := (ARoot <> '') and ((APath = ARoot) or StartsStr(ARoot + '/', APath));
end;

function NewKindsIn(AProject: TProject; const ADir: string): TList<TNewKind>;
var
  I: Int;
  InSource, InTests: Boolean;
begin
  InSource := False;
  InTests := False;
  for I := 0 to AProject.Modules.Count - 1 do
  begin
    if Under(ADir, AProject.Modules[I].SourceRoot) then
      InSource := True;
    if Under(ADir, AProject.Modules[I].TestRoot) then
      InTests := True;
  end;
  Result := TList<TNewKind>.Create();
  if InTests then
    Result.Add(nkPascalTestUnit);
  if InSource or InTests then
    Result.Add(nkPascalUnit);
  if InSource then
    Result.Add(nkPascalProgram);
  Result.Add(nkAsciiDoc);
  Result.Add(nkFile);
  Result.Add(nkDirectory);
end;

function IsIdent(const S: string): Boolean;
var
  I: Int;
  C: Byte;
begin
  if S = '' then
    Exit(False);
  for I := 0 to Length(S) - 1 do
  begin
    C := S[I];
    if not (((C >= Ord('a')) and (C <= Ord('z'))) or ((C >= Ord('A')) and (C <= Ord('Z'))) or (C = Ord('_'))
      or ((I > 0) and (C >= Ord('0')) and (C <= Ord('9')))) then
      Exit(False);
  end;
  Result := True;
end;

function Split(const S: string; ASep: Byte): TList<string>;
var
  I, Start: Int;
begin
  Result := TList<string>.Create();
  Start := 0;
  for I := 0 to Length(S) do
    if (I = Length(S)) or (S[I] = ASep) then
    begin
      Result.Add(Copy(S, Start, I - Start));
      Start := I + 1;
    end;
end;

function IsDottedName(const S: string): Boolean;
var
  Part: string;
begin
  for Part in Split(S, Ord('.')) do
    if not IsIdent(Part) then
      Exit(False);
  Result := True;
end;

{ A path below the directory: no empty, . or .. part, not absolute. }
function IsRelativeBelow(const S: string): Boolean;
var
  Part: string;
begin
  for Part in Split(S, Ord('/')) do
    if (Part = '') or (Part = '.') or (Part = '..') then
      Exit(False);
  Result := Pos('\', S) < 0;
end;

function NewElementPath(AFs: IFileSystem; AKind: TNewKind; const ADir, AName: string;
  out APath, AError: string): Boolean;
var
  Name, D: string;
begin
  Result := False;
  APath := '';
  AError := '';
  Name := Trim(AName);
  if Name = '' then
  begin
    AError := 'Enter a name';
    Exit;
  end;
  if AKind in [nkPascalUnit, nkPascalTestUnit, nkPascalProgram] then
  begin
    if EndsText('.pas', Name) then
      Name := Copy(Name, 0, Length(Name) - 4);
    if (AKind = nkPascalProgram) and not IsIdent(Name) then
    begin
      AError := '''' + Name + ''' is not a program name: it is an identifier';
      Exit;
    end;
    if not IsDottedName(Name) then
    begin
      AError := '''' + Name + ''' is not a unit name: each part is an identifier';
      Exit;
    end;
    Name := Name + '.pas';
  end
  else
  begin
    if not IsRelativeBelow(Name) then
    begin
      AError := '''' + Name + ''' must stay in this directory';
      Exit;
    end;
    if (AKind = nkAsciiDoc) and not EndsText('.adoc', Name) and not EndsText('.asciidoc', Name) then
      Name := Name + '.adoc';
  end;
  APath := JoinPath(ADir, Name);
  if AFs.Exists(APath) then
  begin
    AError := '''' + Name + ''' already exists';
    Exit;
  end;
  { A file where a directory would be created. }
  D := ParentDir(APath);
  while (D <> ADir) and (Length(D) > Length(ADir)) do
  begin
    if AFs.Exists(D) and not AFs.IsDirectory(D) then
    begin
      AError := '''' + Copy(D, Length(ADir) + 1, Length(D)) + ''' is a file';
      Exit;
    end;
    D := ParentDir(D);
  end;
  Result := True;
end;

function TemplatesDir(const AProjectDir: string): string;
begin
  Result := JoinPath(AProjectDir, '.ide/templates');
end;

function ReplaceAll(const S, AOld, ANew: string): string;
var
  P: Int;
  Rest: string;
begin
  Result := '';
  Rest := S;
  P := Pos(AOld, Rest);
  while P >= 0 do
  begin
    Result := Result + Copy(Rest, 0, P) + ANew;
    Rest := Copy(Rest, P + Length(AOld), Length(Rest) - P - Length(AOld));
    P := Pos(AOld, Rest);
  end;
  Result := Result + Rest;
end;

function Capitalised(const S: string): string;
begin
  Result := UpperCase(Copy(S, 0, 1)) + Copy(S, 1, Length(S) - 1);
end;

{ app.utils.tests: TUtilsTests. }
function TestClassName(const AUnit: string): string;
var
  Parts: TList<string>;
begin
  Parts := Split(AUnit, Ord('.'));
  if (Parts.Count > 1) and ((LowerCase(Parts[Parts.Count - 1]) = 'tests')
    or (LowerCase(Parts[Parts.Count - 1]) = 'test')) then
    Parts.Delete(Parts.Count - 1);
  Result := 'T' + Capitalised(Parts[Parts.Count - 1]) + 'Tests';
end;

{ getting-started: Getting started. }
function TitleOf(const AName: string): string;
begin
  Result := Capitalised(ReplaceAll(ReplaceAll(AName, '-', ' '), '_', ' '));
end;

function WithoutExtension(const AName: string): string;
var
  I: Int;
begin
  for I := Length(AName) - 1 downto 1 do
    if AName[I] = Ord('.') then
      Exit(Copy(AName, 0, I));
  Result := AName;
end;

function TemplateOf(AFs: IFileSystem; const AProjectDir: string; AKind: TNewKind): string;
var
  Own: string;
begin
  case AKind of
    nkPascalUnit:
      begin
        Own := 'unit.pas';
        Result := UnitTemplate;
      end;
    nkPascalTestUnit:
      begin
        Own := 'test-unit.pas';
        Result := TestUnitTemplate;
      end;
    nkPascalProgram:
      begin
        Own := 'program.pas';
        Result := ProgramTemplate;
      end;
    nkAsciiDoc:
      begin
        Own := 'asciidoc.adoc';
        Result := AsciiDocTemplate;
      end;
  else
    Exit('');
  end;
  Own := JoinPath(TemplatesDir(AProjectDir), Own);
  if AFs.Exists(Own) and not AFs.IsDirectory(Own) then
    Result := AFs.ReadText(Own);
end;

function NewFileText(AFs: IFileSystem; const AProjectDir: string; AKind: TNewKind; const APath: string;
  AYear: Int): TNewFileText;
var
  T, Header, HeaderPath, Name: string;
  I, P: Int;
begin
  Result.Text := '';
  Result.CaretLine := 0;
  Result.CaretCol := 0;
  if AKind = nkDirectory then
    Exit;
  T := TemplateOf(AFs, AProjectDir, AKind);
  Header := '';
  HeaderPath := JoinPath(TemplatesDir(AProjectDir), 'file-header.pas');
  if AFs.Exists(HeaderPath) and not AFs.IsDirectory(HeaderPath) then
  begin
    Header := AFs.ReadText(HeaderPath);
    if (Header <> '') and (Header[Length(Header) - 1] <> 10) then
      Header := Header + #10;
  end;
  Name := WithoutExtension(BaseName(APath));
  T := ReplaceAll(T, '${HEADER}', Header);
  T := ReplaceAll(T, '${NAME}', Name);
  T := ReplaceAll(T, '${CLASS}', TestClassName(Name));
  T := ReplaceAll(T, '${TITLE}', TitleOf(Name));
  T := ReplaceAll(T, '${YEAR}', IntToStr(AYear));
  P := Pos(CaretMark, T);
  if P >= 0 then
  begin
    T := Copy(T, 0, P) + Copy(T, P + Length(CaretMark), Length(T) - P - Length(CaretMark));
    for I := 0 to P - 1 do
      if T[I] = 10 then
      begin
        Result.CaretLine := Result.CaretLine + 1;
        Result.CaretCol := 0;
      end
      else
        Result.CaretCol := Result.CaretCol + 1;
  end;
  Result.Text := T;
end;

function CreateNewElement(AFs: IFileSystem; const AProjectDir: string; AKind: TNewKind; const APath: string;
  AYear: Int): TNewFileText;
begin
  Result := NewFileText(AFs, AProjectDir, AKind, APath, AYear);
  if AKind = nkDirectory then
    AFs.CreateDirectory(APath)
  else
    AFs.WriteText(APath, Result.Text);
end;

end.
