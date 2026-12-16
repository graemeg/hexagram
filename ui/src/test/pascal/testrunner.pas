{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Test runner for hexagram-ui: `pasbuild test -m hexagram-ui`. }

program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  hx.ui.chooser.tests,
  hx.ui.projecttree.tests,
  hx.ui.vcs.tests,
  hx.ui.git.tests,
  hx.ui.commit.tests,
  hx.ui.imageviewer.tests,
  hx.ui.diffviewer.tests,
  hx.ui.editors.tests,
  hx.ui.mainwindow.tests,
  hx.ui.findbar.tests,
  hx.ui.runpanel.tests,
  hx.ui.debugpanel.tests,
  hx.ui.runconfigdialog.tests,
  hx.ui.settingsdialog.tests,
  hx.ui.startwindow.tests,
  hx.ui.testpanel.tests,
  hx.ui.aboutdialog.tests,
  hx.ui.highlighters.tests;

begin
  Halt(RunAll());
end.
