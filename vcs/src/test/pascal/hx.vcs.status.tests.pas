{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.status.tests;

interface

uses
  SysUtils, blaise.testing, hx.vcs.status;

type
  TVcsStatusTests = class(TTestCase)
  published
    procedure TestBranchHeaders;
    procedure TestDetachedHeadBeforeTheFirstCommit;
    procedure TestOrdinaryEntries;
    procedure TestPathWithSpaces;
    procedure TestRenameKeepsTheOriginalPath;
    procedure TestUntrackedIgnoredAndConflicted;
    procedure TestUnlistedPathIsUnmodified;
    procedure TestEmptyOutput;
  end;

implementation

const
  Nul = #0;

procedure TVcsStatusTests.TestBranchHeaders;
var
  S: TVcsStatus;
begin
  S := ParseStatus(
    '# branch.oid 5d23372aa' + Nul +
    '# branch.head master' + Nul +
    '# branch.upstream github/master' + Nul +
    '# branch.ab +2 -1' + Nul);
  AssertEquals('5d23372aa', S.Branch.Oid);
  AssertEquals('master', S.Branch.Head);
  AssertFalse(S.Branch.Detached);
  AssertEquals('github/master', S.Branch.Upstream);
  AssertEquals(2, S.Branch.Ahead);
  AssertEquals(1, S.Branch.Behind);
  AssertEquals(0, S.Files.Count);
end;

procedure TVcsStatusTests.TestDetachedHeadBeforeTheFirstCommit;
var
  S: TVcsStatus;
begin
  S := ParseStatus('# branch.oid (initial)' + Nul + '# branch.head (detached)' + Nul);
  AssertEquals('', S.Branch.Oid);
  AssertEquals('', S.Branch.Head);
  AssertTrue(S.Branch.Detached);
  AssertEquals('', S.Branch.Upstream);
end;

procedure TVcsStatusTests.TestOrdinaryEntries;
var
  S: TVcsStatus;
begin
  S := ParseStatus(
    '1 .M N... 100644 100644 100644 aaa aaa src/a.pas' + Nul +
    '1 M. N... 100644 100644 100644 aaa bbb src/b.pas' + Nul +
    '1 A. N... 000000 100644 100644 000 bbb src/c.pas' + Nul +
    '1 AM N... 000000 100644 100644 000 bbb src/d.pas' + Nul +
    '1 .D N... 100644 100644 000000 aaa aaa src/e.pas' + Nul +
    '1 D. N... 100644 000000 000000 aaa 000 src/f.pas' + Nul);
  AssertEquals(6, S.Files.Count);
  AssertTrue(vfsModified = S.StateOf('src/a.pas'));
  AssertTrue(vfsModified = S.StateOf('src/b.pas'));
  AssertTrue(vfsAdded = S.StateOf('src/c.pas'));
  { Added to the index and changed since: still a new file. }
  AssertTrue(vfsAdded = S.StateOf('src/d.pas'));
  AssertTrue(vfsDeleted = S.StateOf('src/e.pas'));
  AssertTrue(vfsDeleted = S.StateOf('src/f.pas'));
end;

procedure TVcsStatusTests.TestPathWithSpaces;
var
  S: TVcsStatus;
begin
  S := ParseStatus(
    '1 .M N... 100644 100644 100644 aaa aaa docs/my notes.adoc' + Nul +
    '? new dir/a b.pas' + Nul);
  AssertTrue(vfsModified = S.StateOf('docs/my notes.adoc'));
  AssertTrue(vfsUntracked = S.StateOf('new dir/a b.pas'));
end;

procedure TVcsStatusTests.TestRenameKeepsTheOriginalPath;
var
  S: TVcsStatus;
begin
  S := ParseStatus(
    '2 R. N... 100644 100644 100644 aaa aaa R100 src/new name.pas' + Nul +
    'src/old.pas' + Nul +
    '1 .M N... 100644 100644 100644 aaa aaa src/after.pas' + Nul);
  AssertTrue(vfsRenamed = S.StateOf('src/new name.pas'));
  AssertEquals('src/old.pas', S.OriginalPath('src/new name.pas'));
  { The original path is not an entry of its own. }
  AssertTrue(vfsUnmodified = S.StateOf('src/old.pas'));
  AssertTrue(vfsModified = S.StateOf('src/after.pas'));
  AssertEquals('', S.OriginalPath('src/after.pas'));
end;

procedure TVcsStatusTests.TestUntrackedIgnoredAndConflicted;
var
  S: TVcsStatus;
begin
  S := ParseStatus(
    '? scratch.pas' + Nul +
    '! target/a.o' + Nul +
    'u UU N... 100644 100644 100644 100644 aaa bbb ccc src/clash.pas' + Nul);
  AssertTrue(vfsUntracked = S.StateOf('scratch.pas'));
  AssertTrue(vfsIgnored = S.StateOf('target/a.o'));
  AssertTrue(vfsConflicted = S.StateOf('src/clash.pas'));
end;

procedure TVcsStatusTests.TestUnlistedPathIsUnmodified;
var
  S: TVcsStatus;
begin
  S := ParseStatus('1 .M N... 100644 100644 100644 aaa aaa a.pas' + Nul);
  AssertTrue(vfsUnmodified = S.StateOf('b.pas'));
end;

procedure TVcsStatusTests.TestEmptyOutput;
var
  S: TVcsStatus;
begin
  S := ParseStatus('');
  AssertEquals(0, S.Files.Count);
  AssertEquals('', S.Branch.Head);
  AssertFalse(S.Branch.Detached);
end;

initialization
  RegisterTest(TVcsStatusTests);
end.
