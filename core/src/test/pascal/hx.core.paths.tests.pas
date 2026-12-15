{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}

unit hx.core.paths.tests;

interface

uses
  blaise.testing, hx.core.paths;

type
  TPathTests = class(TTestCase)
  published
    procedure TestJoinRelative;
    procedure TestJoinAbsoluteWins;
    procedure TestJoinAvoidsDoubleSeparator;
    procedure TestJoinEmptyParts;
    procedure TestParentDir;
    procedure TestBaseName;
    procedure TestSharedDirs;
    procedure TestIsAbsolute;
    procedure TestNormaliseDotSegments;
    procedure TestNormaliseKeepsLeadingDotDot;
    procedure TestSegments;
    procedure TestImagePaths;
  end;

implementation

procedure TPathTests.TestJoinRelative;
begin
  AssertEquals('/a/b/c', JoinPath('/a/b', 'c'));
  AssertEquals('/a/b/c/d', JoinPath('/a/b', 'c/d'));
end;

procedure TPathTests.TestJoinAbsoluteWins;
begin
  AssertEquals('/x/y', JoinPath('/a/b', '/x/y'));
end;

procedure TPathTests.TestJoinAvoidsDoubleSeparator;
begin
  AssertEquals('/a/b/c', JoinPath('/a/b/', 'c'));
end;

procedure TPathTests.TestJoinEmptyParts;
begin
  AssertEquals('/a', JoinPath('/a', ''));
  AssertEquals('c', JoinPath('', 'c'));
end;

procedure TPathTests.TestParentDir;
begin
  AssertEquals('/a/b', ParentDir('/a/b/c'));
  AssertEquals('/a/b', ParentDir('/a/b/c/'));
  AssertEquals('/', ParentDir('/a'));
  AssertEquals('', ParentDir('a'));
end;

procedure TPathTests.TestBaseName;
begin
  AssertEquals('c.pas', BaseName('/a/b/c.pas'));
  AssertEquals('b', BaseName('/a/b/'));
  AssertEquals('x', BaseName('x'));
end;

procedure TPathTests.TestSharedDirs;
begin
  AssertEquals('the same directory: /, p, s2, src', 4, SharedDirs('/p/s2/src/a.pas', '/p/s2/src/b.pas'));
  AssertEquals('a sibling', 3, SharedDirs('/p/s2/src/a.pas', '/p/s2/test/b.pas'));
  AssertEquals('whole names only', 2, SharedDirs('/p/step1/a.pas', '/p/step10/a.pas'));
  AssertEquals('nothing', 0, SharedDirs('/p/a.pas', ''));
  AssertEquals('relative', 0, SharedDirs('a.pas', 'b.pas'));
end;

procedure TPathTests.TestIsAbsolute;
begin
  AssertTrue(IsAbsolutePath('/a'));
  AssertFalse(IsAbsolutePath('a/b'));
  AssertFalse(IsAbsolutePath(''));
end;

procedure TPathTests.TestNormaliseDotSegments;
begin
  AssertEquals('/a/c', NormalisePath('/a/./b/../c'));
  AssertEquals('/a/b', NormalisePath('/a//b/'));
  AssertEquals('/', NormalisePath('/a/..'));
  AssertEquals('/', NormalisePath('/..'));
end;

procedure TPathTests.TestNormaliseKeepsLeadingDotDot;
begin
  AssertEquals('../x', NormalisePath('../x'));
  AssertEquals('../../y', NormalisePath('a/../../../y'));
  AssertEquals('.', NormalisePath('a/..'));
end;

procedure TPathTests.TestSegments;
var
  S: TPathSegments;
begin
  S := PathSegments('/a/b//c/');
  AssertEquals(3, Length(S));
  AssertEquals('a', S[0]);
  AssertEquals('c', S[2]);
end;

procedure TPathTests.TestImagePaths;
begin
  AssertTrue(IsImagePath('/w/app/res/terrain.png'));
  AssertTrue('any case', IsImagePath('/w/PHOTO.JPG'));
  AssertTrue(IsImagePath('a.jpeg'));
  AssertTrue(IsImagePath('a.bmp'));
  AssertTrue(IsImagePath('a.webp'));
  AssertTrue(IsImagePath('icons/run.hvif'));
  AssertFalse('SVG opens as XML', IsImagePath('a.svg'));
  AssertFalse(IsImagePath('a.pas'));
  AssertFalse('a directory named like one', IsImagePath('/w/x.png/a'));
  AssertFalse('no extension', IsImagePath('/w/png'));
end;

initialization
  RegisterTest(TPathTests);

end.
