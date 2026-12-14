#!/bin/bash
# Hexagram — the Blaise IDE
# Copyright (c) 2026 Graeme Geldenhuys
# SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
#
# Builds and checks Hexagram on the machine it runs on, with the toolchain
# fetch-toolchain.sh downloaded:
#
#   1. installs BlaiseUI (the SNAPSHOT Hexagram depends on);
#   2. builds pdr-dap from opdebugger;
#   3. pasbuild test: every module's tests, the spikes (threads and
#      reference counting) and the golden images among them;
#   4. the IDE starts headless on an example project and renders a frame;
#   5. hexagram-cli: the project model, and the parser's and lexer's parity
#      checks over Hexagram's own sources;
#   6. the debugger end to end (debug-e2e.sh);
#   7. Git end to end (vcs-e2e.sh): hexagram-cli vcs over a scratch
#      repository, against the git on the host.
#
# Usage: scripts/ci/build-and-test.sh <toolchain dir>   (from the repository root)

set -euo pipefail

# shellcheck disable=SC1091
. "${1:?toolchain directory}/env.sh"
ROOT=$(pwd)
PB=$HEXAGRAM_PASBUILD

step() {
  echo
  echo "=== $*"
}

step "BlaiseUI: install"
(cd "$BLAISEUI_DIR" && "$PB" install)

step "pdr-dap: build"
(cd "$OPDEBUGGER_DIR" && "$PB" compile -m pdr-dap)
test -x "$HEXAGRAM_DEBUG_ADAPTER"

step "Hexagram: test"
"$PB" test

step "Hexagram: headless start"
SMOKE=$(mktemp -d)
(cd "$SMOKE" && BUI_BACKEND=headless "$ROOT/app/target/hexagram" "$ROOT/examples/debug-demo")
test -s "$SMOKE/hexagram.png"
rm -rf "$SMOKE"

step "hexagram-cli: project, parse-check, token-check"
CLI=$ROOT/cli/target/hexagram-cli
"$CLI" project examples/debug-demo
SOURCES=$(ls -d ./*/src)
# shellcheck disable=SC2086
"$CLI" parse-check $SOURCES
# shellcheck disable=SC2086
"$CLI" token-check --compiler "$PASBUILD_COMPILER" $SOURCES

step "Debugger end to end"
scripts/ci/debug-e2e.sh

step "Git end to end"
scripts/ci/vcs-e2e.sh
