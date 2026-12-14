#!/bin/sh
# Hexagram — the Blaise IDE
# Copyright (c) 2026 Graeme Geldenhuys
# SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
#
# The debugger end to end: hexagram-cli debug builds each example with
# the debug profile, runs it under the debug adapter (pdr-dap, found as
# the IDE finds it: $HEXAGRAM_DEBUG_ADAPTER, else on PATH) and prints
# every stop.  Each scenario checks the lines it must print.
#
# Usage: scripts/ci/debug-e2e.sh   (from the repository root, after a build)

set -u

CLI=cli/target/hexagram-cli
FAILED=0
OUT=$(mktemp)

# expect DESCRIPTION LINE...: every LINE occurs in the last run's output.
expect() {
  what=$1
  shift
  for line in "$@"; do
    if ! grep -F -q -- "$line" "$OUT"; then
      echo "FAIL: $what: missing '$line'"
      FAILED=1
    fi
  done
}

# A scenario that has not finished in LIMIT seconds fails (a debugger
# that cannot trace the program waits for ever; it does so under an
# emulator such as Rosetta).
LIMIT=${DEBUG_E2E_LIMIT:-180}

run() {
  echo "== hexagram-cli debug $*"
  "$CLI" debug "$@" > "$OUT" 2>&1 &
  pid=$!
  ( sleep "$LIMIT"; kill -9 $pid 2>/dev/null ) &
  watchdog=$!
  if ! wait $pid; then
    echo "FAIL: hexagram-cli debug $* did not finish (in $LIMIT s) or failed"
    FAILED=1
  fi
  kill $watchdog 2>/dev/null
  grep -v '^\[INFO\]' "$OUT"
}

# A conditional breakpoint, the stop's variables and a watch.
run examples/debug-demo --break DebugDemo.pas:19 --condition 'I = 3' --watch Total
expect "conditional breakpoint" \
  'stopped (breakpoint)' \
  '> #0 Sum at DebugDemo.pas:19' \
  '#1 main at DebugDemo.pas:27' \
  'Arguments ACount = 4' \
  'Locals I = 3' \
  'watch Total = 3' \
  'exited with code 0'

# Run to Cursor from a stop in the main block.
run examples/debug-demo --break DebugDemo.pas:27 --run-to DebugDemo.pas:20
expect "run to cursor" \
  '> #0 main at DebugDemo.pas:27' \
  'run to DebugDemo.pas:20' \
  '> #0 Sum at DebugDemo.pas:20' \
  'Locals Total = 10' \
  'exited with code 0'

# Stop on Raised Exceptions (on by default): the stop is at the raise,
# in the routine that raised, although the program catches it.
run examples/exception-demo
expect "stop on raised exceptions" \
  'stopped (exception) Exception: too big: 3' \
  '> #1 Check at ExceptionDemo.pas:20' \
  '#2 main at ExceptionDemo.pas:29' \
  'Arguments AValue = 3' \
  'caught too big: 3' \
  'exited with code 0'

rm -f "$OUT"
if [ $FAILED -ne 0 ]; then
  echo "debug-e2e: FAILED"
  exit 1
fi
echo "debug-e2e: all scenarios passed"
