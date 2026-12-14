{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-lang: `pasbuild test -m hexagram-lang`. }
program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.lang.lexer.tests,
  hx.lang.parser.tests,
  hx.lang.outline.tests,
  hx.lang.statements.tests,
  hx.lang.queries.tests,
  hx.lang.resolve.tests,
  hx.lang.fuzz.tests,
  hx.lang.incremental.tests,
  hx.lang.runmarkers.tests,
  hx.lang.edits.tests,
  hx.lang.completion.tests,
  hx.lang.insight.tests,
  hx.lang.generate.tests;

begin
  Halt(RunAll());
end.
