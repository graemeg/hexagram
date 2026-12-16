{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.files.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.memfs, hx.project.model,
  hx.project.files, hx.project.session;

type
  TProjectFilesTests = class(TTestCase)
  private
    function Fs(): TMemoryFileSystem;
    function Project(): TProject;
  published
    procedure TestModuleFilesAndLibraries;
    procedure TestBuildOutputAndHiddenDirectoriesAreSkipped;
    procedure TestLibraryFilesAreReadOnly;
    procedure TestOwnerOfAPath;
    procedure TestSessionRoundTrip;
    procedure TestMissingSessionIsEmpty;
    procedure TestSessionDebuggerAndLayout;
    procedure TestSessionPathsAreRelative;
    procedure TestSessionWindowFrame;
  end;

implementation

function TProjectFilesTests.Fs(): TMemoryFileSystem;
begin
  Result := TMemoryFileSystem.Create();
  Result.AddFile('/w/app/project.xml', '<project/>');
  Result.AddFile('/w/app/src/main/pascal/App.pas', 'program App;');
  Result.AddFile('/w/app/src/main/pascal/app.util.pas', 'unit app.util;');
  Result.AddFile('/w/app/src/test/pascal/testrunner.pas', 'program T;');
  Result.AddFile('/w/app/target/units/App.o', 'binary');
  Result.AddFile('/w/app/.ide/session.json', '{}');
  Result.AddFile('/w/app/.git/HEAD', 'ref');
  Result.AddFile('/repo/bui-core/0.1/blaise/src/bui.core.geometry.pas', 'unit x;');
end;

function TProjectFilesTests.Project(): TProject;
var
  M: TModule;
  L: TLibrary;
begin
  Result := TProject.Create();
  Result.Name := 'app';
  Result.ProjectDir := '/w/app';
  M := TModule.Create();
  M.Name := 'app';
  M.ProjectDir := '/w/app';
  M.SourceRoot := '/w/app/src/main/pascal';
  M.TestRoot := '/w/app/src/test/pascal';
  Result.Modules.Add(M);
  L := TLibrary.Create();
  L.Name := 'bui-core';
  L.Version := '0.1';
  L.SourceDir := '/repo/bui-core/0.1/blaise/src';
  Result.Libraries.Add(L);
end;

procedure TProjectFilesTests.TestModuleFilesAndLibraries;
var
  F: TList<TProjectFile>;
begin
  F := CollectProjectFiles(Project(), Fs());
  AssertEquals(5, F.Count);
  AssertEquals('/w/app/project.xml', F[0].Path);
  AssertEquals('project.xml', F[0].RelativePath);
  AssertEquals('app', F[0].Owner);
  AssertEquals('/repo/bui-core/0.1/blaise/src/bui.core.geometry.pas', F[4].Path);
  AssertEquals('bui-core', F[4].Owner);
  AssertEquals('bui.core.geometry.pas', F[4].RelativePath);
end;

procedure TProjectFilesTests.TestBuildOutputAndHiddenDirectoriesAreSkipped;
var
  F: TList<TProjectFile>;
  I: Int;
begin
  F := CollectProjectFiles(Project(), Fs());
  for I := 0 to F.Count - 1 do
  begin
    AssertTrue(F[I].Path, Pos('/target/', F[I].Path) < 0);
    AssertTrue(F[I].Path, Pos('/.ide/', F[I].Path) < 0);
    AssertTrue(F[I].Path, Pos('/.git/', F[I].Path) < 0);
  end;
end;

procedure TProjectFilesTests.TestLibraryFilesAreReadOnly;
var
  F: TList<TProjectFile>;
begin
  F := CollectProjectFiles(Project(), Fs());
  AssertFalse(F[1].ReadOnly);
  AssertTrue(F[4].ReadOnly);
end;

procedure TProjectFilesTests.TestOwnerOfAPath;
var
  P: TProject;
begin
  P := Project();
  AssertEquals('app', OwnerOf(P, '/w/app/src/main/pascal/App.pas'));
  AssertEquals('bui-core', OwnerOf(P, '/repo/bui-core/0.1/blaise/src/bui.core.geometry.pas'));
  AssertEquals('', OwnerOf(P, '/elsewhere/x.pas'));
  AssertTrue(IsLibraryPath(P, '/repo/bui-core/0.1/blaise/src/bui.core.geometry.pas'));
  AssertFalse(IsLibraryPath(P, '/w/app/src/main/pascal/App.pas'));
end;

procedure TProjectFilesTests.TestSessionRoundTrip;
var
  F: TMemoryFileSystem;
  S, R: TSession;
begin
  F := Fs();
  S := TSession.Create();
  S.Keymap := 'hexagram-macos';
  S.RunConfig := 'app (release)';
  S.Active := 1;
  S.AddFile('/w/app/src/main/pascal/App.pas', 3, 4);
  S.AddFile('/w/app/src/main/pascal/app.util.pas', 10, 0);
  SaveSession(F, '/w/app', S);
  AssertTrue(F.Exists('/w/app/.ide/session.json'));
  R := LoadSession(F, '/w/app');
  AssertEquals('hexagram-macos', R.Keymap);
  AssertEquals('the selected run configuration', 'app (release)', R.RunConfig);
  AssertEquals(1, R.Active);
  AssertEquals(2, R.Files.Count);
  AssertEquals('/w/app/src/main/pascal/app.util.pas', R.Files[1].Path);
  AssertEquals(10, R.Files[1].Line);
  AssertEquals(4, R.Files[0].Col);
end;

procedure TProjectFilesTests.TestMissingSessionIsEmpty;
var
  R: TSession;
begin
  R := LoadSession(TMemoryFileSystem.Create(), '/nowhere');
  AssertEquals(0, R.Files.Count);
  AssertEquals(-1, R.Active);
  AssertEquals(0, R.Breakpoints.Count);
  AssertEquals(0, R.Watches.Count);
  AssertTrue('stop on exceptions by default', R.CatchExceptions);
  AssertEquals('the default side width', 0, Round(R.SideWidth));
  AssertEquals('no bottom tool window', -1, R.BottomPage);
  AssertEquals('the default bottom height', 0, Round(R.BottomHeight));
  AssertEquals('the default commit message height', 0, Round(R.CommitMessageHeight));
  AssertEquals('no commit messages', 0, R.CommitMessages.Count);
end;

{ The debugger's state (breakpoints with their conditions, watches, stop
  on exceptions) and the layout (the side pane's width, the bottom tool
  window shown) are kept too. }
procedure TProjectFilesTests.TestSessionDebuggerAndLayout;
var
  F: TMemoryFileSystem;
  S, R: TSession;
begin
  F := Fs();
  S := TSession.Create();
  S.AddBreakpoint('/w/app/src/main/pascal/App.pas', 18, '');
  S.AddBreakpoint('/w/app/src/main/pascal/App.pas', 10, 'I > 2');
  S.Watches.Add('N + 1');
  S.CatchExceptions := False;
  S.SideWidth := 312;
  S.BottomPage := 3;
  S.BottomHeight := 244;
  S.CommitMessageHeight := 180;
  S.CommitMessages.Add('Second'#10#10'With a body');
  S.CommitMessages.Add('First');
  SaveSession(F, '/w/app', S);
  R := LoadSession(F, '/w/app');
  AssertEquals(2, R.Breakpoints.Count);
  AssertEquals('/w/app/src/main/pascal/App.pas', R.Breakpoints[0].Path);
  AssertEquals('0-based, as kept', 18, R.Breakpoints[0].Line);
  AssertEquals('', R.Breakpoints[0].Condition);
  AssertEquals('I > 2', R.Breakpoints[1].Condition);
  AssertEquals('N + 1', R.Watches[0]);
  AssertFalse(R.CatchExceptions);
  AssertEquals(312, Round(R.SideWidth));
  AssertEquals(3, R.BottomPage);
  AssertEquals(244, Round(R.BottomHeight));
  AssertEquals(180, Round(R.CommitMessageHeight));
  AssertEquals('the commit messages, in order', 2, R.CommitMessages.Count);
  AssertEquals('Second'#10#10'With a body', R.CommitMessages[0]);
  AssertEquals('First', R.CommitMessages[1]);
end;

{ Paths inside the project are stored relative to it, so the session
  follows the project when it moves; others stay absolute. }
procedure TProjectFilesTests.TestSessionPathsAreRelative;
var
  F: TMemoryFileSystem;
  S, R: TSession;
  Text: string;
begin
  F := Fs();
  S := TSession.Create();
  S.AddFile('/w/app/src/main/pascal/App.pas', 0, 0);
  S.AddFile('/repo/lib/lib.pas', 0, 0);
  S.AddBreakpoint('/w/app/src/main/pascal/App.pas', 4, '');
  SaveSession(F, '/w/app', S);
  Text := F.ReadText('/w/app/.ide/session.json');
  AssertTrue(Text, Pos('"src/main/pascal/App.pas"', Text) >= 0);
  AssertTrue(Text, Pos('"/repo/lib/lib.pas"', Text) >= 0);
  F.AddFile('/moved/app/.ide/session.json', Text);
  R := LoadSession(F, '/moved/app');
  AssertEquals('/moved/app/src/main/pascal/App.pas', R.Files[0].Path);
  AssertEquals('/repo/lib/lib.pas', R.Files[1].Path);
  AssertEquals('/moved/app/src/main/pascal/App.pas', R.Breakpoints[0].Path);
end;

{ The window's frame: where it was and its size when last normal, and
  whether it was maximised. }
procedure TProjectFilesTests.TestSessionWindowFrame;
var
  F: TMemoryFileSystem;
  S, R: TSession;
begin
  F := Fs();
  R := LoadSession(F, '/w/app');
  AssertFalse('none saved yet', R.HasWindowFrame());
  S := TSession.Create();
  S.WindowX := 40;
  S.WindowY := 30;
  S.WindowWidth := 1200;
  S.WindowHeight := 800;
  S.WindowMaximised := True;
  SaveSession(F, '/w/app', S);
  R := LoadSession(F, '/w/app');
  AssertTrue(R.HasWindowFrame());
  AssertEquals(40, Round(R.WindowX));
  AssertEquals(30, Round(R.WindowY));
  AssertEquals(1200, Round(R.WindowWidth));
  AssertEquals(800, Round(R.WindowHeight));
  AssertTrue(R.WindowMaximised);
end;

initialization
  RegisterTest(TProjectFilesTests);

end.
