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
    procedure TestPasBuildFrom;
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

procedure TToolchainTests.TestPasBuildFrom;
begin
  AssertEquals('the setting first', '/s/pasbuild', PasBuildFrom('/s/pasbuild', '/e/pasbuild', '/bin', '/opt'));
  AssertEquals('a setting naming a tool is looked for', '/bin/sh', PasBuildFrom('sh', '/e/pasbuild', '/bin', '/opt'));
  AssertEquals('then $HEXAGRAM_PASBUILD', '/e/pasbuild', PasBuildFrom('', '/e/pasbuild', '/bin', '/opt'));
  AssertEquals('then the PATH', '/bin/sh', PasBuildFrom('', '', '/bin', '/opt', 'sh'));
  AssertEquals('then beside Hexagram', '/bin/sh', PasBuildFrom('', '', '/no/such', '/bin', 'sh'));
  AssertEquals('else the bare name', 'pasbuild', PasBuildFrom('', '', '/no/such', '/no/such'));
end;

initialization
  RegisterTest(TToolchainTests);
end.
