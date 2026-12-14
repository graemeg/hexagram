{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-index: `pasbuild test -m hexagram-index`. }
program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.index.code.tests,
  hx.index.usages.tests,
  hx.index.store.tests,
  hx.index.refresh.tests,
  hx.index.rename.tests;

begin
  Halt(RunAll());
end.
