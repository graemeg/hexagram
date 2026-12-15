{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-vcs: `pasbuild test -m hexagram-vcs`. }
program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.vcs.status.tests,
  hx.vcs.changes.tests,
  hx.vcs.git.tests,
  hx.vcs.log.tests,
  hx.vcs.blame.tests,
  hx.vcs.graph.tests;

begin
  Halt(RunAll());
end.
