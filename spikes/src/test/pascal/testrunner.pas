{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-spikes: `pasbuild test -m hexagram-spikes`. }

program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.spikes.threads.tests;

begin
  Halt(RunAll());
end.
