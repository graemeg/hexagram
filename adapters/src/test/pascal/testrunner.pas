{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-adapters: `pasbuild test -m hexagram-adapters`. }

program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.adapters.process.tests,
  hx.adapters.environment.tests,
  hx.adapters.watch.tests,
  hx.adapters.toolchain.tests,
  hx.adapters.files.tests;

begin
  Halt(RunAll());
end.
