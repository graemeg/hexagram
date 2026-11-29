{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.consolefilter.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.consolefilter;

type
  TConsoleFilterTests = class(TTestCase)
  published
    procedure TestProgramOutputPasses;
    procedure TestAdapterLinesAreDropped;
    procedure TestErrorsPass;
    procedure TestLinesSplitAcrossChunks;
    procedure TestPromptShowsAtOnce;
    procedure TestFlush;
  end;

implementation

procedure TConsoleFilterTests.TestProgramOutputPasses;
var
  F: TConsoleFilter;
begin
  F := TConsoleFilter.Create();
  AssertEquals('Hello from myide! Graeme' + #10, F.Feed('Hello from myide! Graeme' + #10));
  AssertEquals('looks like a tag but is not' + #10 + '[log] Graeme' + #10,
    F.Feed('looks like a tag but is not' + #10 + '[log] Graeme' + #10));
  AssertEquals('#1 in the queue' + #10, F.Feed('#1 in the queue' + #10));
end;

procedure TConsoleFilterTests.TestAdapterLinesAreDropped;
var
  F: TConsoleFilter;
begin
  F := TConsoleFilter.Create();
  AssertEquals('Hello' + #10 + 'Build tool: PasBuild' + #10, F.Feed(
    '[INFO] Running program: /tmp/test-project3/target/myide' + #10 +
    '[INFO] Program started and paused at entry point' + #10 +
    '#0  main at Main.pas:19' + #10 +
    'Hello' + #10 +
    '[INFO] Stepped to line: src/main/pascal/Main.pas:20' + #10 +
    '#1  <unknown>' + #10 +
    '[DEBUG] Current address: 0x1' + #10 +
    'Build tool: PasBuild' + #10 +
    '[INFO] Process exited with code 0' + #10 +
    '[WARN] Not attached to any process' + #10));
end;

procedure TConsoleFilterTests.TestErrorsPass;
var
  F: TConsoleFilter;
begin
  F := TConsoleFilter.Create();
  AssertEquals('[ERROR] Failed to read memory' + #10, F.Feed('[ERROR] Failed to read memory' + #10));
end;

procedure TConsoleFilterTests.TestLinesSplitAcrossChunks;
var
  F: TConsoleFilter;
begin
  F := TConsoleFilter.Create();
  AssertEquals('held: it may be an adapter line', '', F.Feed('[IN'));
  AssertEquals('[lo', F.Feed('FO] Stepped to line: A.pas:3' + #10 + '[lo'));
  AssertEquals('g] Graeme' + #10, F.Feed('g] Graeme' + #10));
  AssertEquals('', F.Feed('#0 '));
  AssertEquals('', F.Feed(' Log at A.pas:12' + #10));
end;

procedure TConsoleFilterTests.TestPromptShowsAtOnce;
var
  F: TConsoleFilter;
begin
  F := TConsoleFilter.Create();
  AssertEquals('Name: ', F.Feed('Name: '));
  AssertEquals('the rest of the line follows', 'Graeme' + #10, F.Feed('Graeme' + #10));
end;

procedure TConsoleFilterTests.TestFlush;
var
  F: TConsoleFilter;
begin
  F := TConsoleFilter.Create();
  AssertEquals('', F.Feed('[WA'));
  AssertEquals('what is held shows at the end', '[WA', F.Flush());
  AssertEquals('', F.Flush());
end;

initialization
  RegisterTest(TConsoleFilterTests);
end.
