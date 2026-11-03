{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.dap.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.dap;

type
  TDapTests = class(TTestCase)
  published
    procedure TestEncode;
    procedure TestDecodeWhole;
    procedure TestDecodeInPieces;
    procedure TestDecodeSeveral;
    procedure TestOtherHeadersIgnored;
    procedure TestBodyLengthIsInBytes;
  end;

implementation

procedure TDapTests.TestEncode;
begin
  AssertEquals('Content-Length: 2' + #13#10#13#10 + '{}', DapEncode('{}'));
end;

procedure TDapTests.TestDecodeWhole;
var
  D: TDapDecoder;
  B: string;
begin
  D := TDapDecoder.Create();
  D.Feed(DapEncode('{"a":1}'));
  AssertTrue(D.Next(B));
  AssertEquals('{"a":1}', B);
  AssertFalse(D.Next(B));
end;

procedure TDapTests.TestDecodeInPieces;
var
  D: TDapDecoder;
  B, S: string;
  I: Int;
begin
  D := TDapDecoder.Create();
  S := DapEncode('{"event":"stopped"}');
  for I := 0 to Length(S) - 2 do
  begin
    D.Feed(Copy(S, I, 1));
    AssertFalse('incomplete at ' + IntToStr(I), D.Next(B));
  end;
  D.Feed(Copy(S, Length(S) - 1, 1));
  AssertTrue(D.Next(B));
  AssertEquals('{"event":"stopped"}', B);
end;

procedure TDapTests.TestDecodeSeveral;
var
  D: TDapDecoder;
  B: string;
begin
  D := TDapDecoder.Create();
  D.Feed(DapEncode('[1]') + DapEncode('[2]') + Copy(DapEncode('[3]'), 0, 5));
  AssertTrue(D.Next(B));
  AssertEquals('[1]', B);
  AssertTrue(D.Next(B));
  AssertEquals('[2]', B);
  AssertFalse('the third is incomplete', D.Next(B));
end;

procedure TDapTests.TestOtherHeadersIgnored;
var
  D: TDapDecoder;
  B: string;
begin
  D := TDapDecoder.Create();
  D.Feed('Content-Type: application/json' + #13#10 + 'Content-Length: 2' + #13#10#13#10 + '{}');
  AssertTrue(D.Next(B));
  AssertEquals('{}', B);
end;

procedure TDapTests.TestBodyLengthIsInBytes;
var
  D: TDapDecoder;
  B: string;
begin
  D := TDapDecoder.Create();
  D.Feed(DapEncode('"é"'));
  AssertTrue(D.Next(B));
  AssertEquals('"é"', B);
end;

initialization
  RegisterTest(TDapTests);
end.
