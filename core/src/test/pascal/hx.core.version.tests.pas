{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.version.tests;

interface

uses
  blaise.testing, hx.core.version;

type
  TVersionTests = class(TTestCase)
  published
    { HexagramVersion is the version the root project.xml declares: a
      release that bumps one and not the other fails here }
    procedure TestVersionMatchesTheProject;
  end;

implementation

const
  ProjectXml: string = {$EMBEDSTR '../../../../project.xml'};

procedure TVersionTests.TestVersionMatchesTheProject;
var
  Start, Stop: Int;
begin
  Start := Pos('<version>', ProjectXml);
  AssertTrue('project.xml declares a version', Start >= 0);
  Start := Start + Length('<version>');
  Stop := PosEx('</version>', ProjectXml, Start);
  AssertEquals('HexagramVersion', Copy(ProjectXml, Start, Stop - Start), HexagramVersion);
end;

initialization
  RegisterTest(TVersionTests);
end.
