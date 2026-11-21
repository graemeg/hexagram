{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-project: `pasbuild test -m hexagram-project`. }

program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.project.resolve.tests,
  hx.project.pasbuild.tests,
  hx.project.json.tests,
  hx.project.files.tests,
  hx.project.diagnostics.tests,
  hx.project.runconfig.tests,
  hx.project.checker.tests,
  hx.project.testrun.tests,
  hx.project.newfile.tests;

begin
  Halt(RunAll());
end.
