{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}

{ Test runner for hexagram-core: `pasbuild test -m hexagram-core`. }

program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.core.paths.tests,
  hx.core.keymap.tests,
  hx.core.fuzzy.tests,
  hx.core.history.tests,
  hx.core.search.tests,
  hx.core.text.tests,
  hx.core.version.tests,
  hx.core.findinfile.tests,
  hx.core.dap.tests,
  hx.core.breakpoints.tests,
  hx.core.debugsession.tests,
  hx.core.diff.tests,
  hx.core.diskchange.tests,
  hx.core.settings.tests,
  hx.core.comments.tests,
  hx.core.templates.tests,
  hx.core.localhistory.tests,
  hx.core.consolefilter.tests,
  hx.core.lineops.tests;

begin
  Halt(RunAll());
end.
