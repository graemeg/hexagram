{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.adapters.toolchain.tests;

interface

uses
  SysUtils, blaise.testing, hx.adapters.toolchain;

type
  TToolchainTests = class(TTestCase)
  published
    procedure TestFindOnPath;
    procedure TestFindTool;
  end;

implementation

procedure TToolchainTests.TestFindOnPath;
begin
  AssertEquals('/bin/sh', FindOnPath('sh', '/no/such/dir:/bin:/usr/bin'));
  AssertEquals('', FindOnPath('no-such-tool-xyz', '/bin:/usr/bin'));
  AssertEquals('a path is not searched for', '', FindOnPath('bin/sh', '/'));
end;

procedure TToolchainTests.TestFindTool;
begin
  AssertEquals('a full path is kept', '/x/pdr-dap', FindTool('/x/pdr-dap', '/bin', '/opt'));
  AssertEquals('found on the PATH', '/bin/sh', FindTool('sh', '/bin', '/opt'));
  AssertEquals('beside Hexagram', '/bin/sh', FindTool('sh', '/no/such', '/bin'));
  AssertEquals('else the bare name', 'no-such-tool-xyz', FindTool('no-such-tool-xyz', '/bin', '/usr/bin'));
end;

initialization
  RegisterTest(TToolchainTests);
end.
