#!/bin/sh
# Hexagram — the Blaise IDE
# Copyright (c) 2026 Graeme Geldenhuys
# SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
#
# Git end to end: hexagram-cli vcs reads a scratch repository through the
# git on PATH, as the IDE does, and must report what git says: the
# branch, each file's state (a rename, a path with a space), and a
# file's changed lines against HEAD.  It checks the porcelain v2 parser
# against real git output on each CI host.
#
# Usage: scripts/ci/vcs-e2e.sh   (from the repository root, after a build)

set -eu

CLI=$(pwd)/cli/target/hexagram-cli
REPO=$(mktemp -d)
OUT=$(mktemp)
trap 'rm -rf "$REPO" "$OUT"' EXIT

cd "$REPO"
git init -q -b main .
git config user.name 'Hexagram CI'
git config user.email 'ci@example.invalid'
printf 'one\ntwo\nthree\nfour\n' > a.pas
printf 'old\n' > old.pas
printf 'gone\n' > gone.pas
git add . && git commit -q -m 'first'
printf 'ONE\ntwo\nthree\nfour\nfive\n' > a.pas
git mv old.pas 'new name.pas'
rm gone.pas
printf 'x\n' > untracked.pas
printf 'y\n' > added.pas
git add added.pas

"$CLI" vcs "$REPO" "$REPO/a.pas" > "$OUT"
cat "$OUT"
cat > "$REPO.expected" <<'X'
branch main
modified a.pas
added added.pas
deleted gone.pas
renamed new name.pas (from old.pas)
untracked untracked.pas
lines a.pas: M0+1 A4+1
X
if ! diff -u "$REPO.expected" "$OUT"; then
  rm -f "$REPO.expected"
  echo 'vcs-e2e: FAILED'
  exit 1
fi
rm -f "$REPO.expected"
echo 'vcs-e2e: OK'
