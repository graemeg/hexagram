#!/bin/sh
# Hexagram — the Blaise IDE
# Copyright (c) 2026 Graeme Geldenhuys
# SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
#
# Git end to end: hexagram-cli vcs reads a scratch repository through the
# git on PATH, as the IDE does, and must report what git says: the
# branch, each file's state (a rename, a path with a space), and a
# file's changed lines against HEAD.  It checks the porcelain v2 parser
# against real git output on each CI host.  Then hexagram-cli blame and
# log read a second repository, with a branch merged back, through the
# blame --porcelain, log and name-status parsers and the log's graph.
# Last, hexagram-cli commit and rollback write to a third: a commit takes
# only the files chosen, as they are on disk, leaving what else is staged
# or changed; an amend; a rollback to HEAD; part of a file committed
# through a temporary index; and push, pull and fetch through a bare
# repository as the remote, and the branches listed.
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

# Blame and the log.  Fixed dates give git log --date-order one answer.
HIST=$(mktemp -d)
trap 'rm -rf "$REPO" "$OUT" "$HIST"' EXIT
cd "$HIST"
git init -q -b main .
git config user.name 'Hexagram CI'
git config user.email 'ci@example.invalid'
at() { GIT_AUTHOR_DATE="$1 +0100" GIT_COMMITTER_DATE="$1 +0100"; export GIT_AUTHOR_DATE GIT_COMMITTER_DATE; }
at '2026-01-01T10:00:00'
printf 'one\ntwo\nthree\n' > a.pas
git add a.pas && git commit -q -m 'First'
git checkout -q -b side
at '2026-01-02T10:00:00'
printf 'one\nTWO\nthree\n' > a.pas
git commit -q -am 'Side change'
git checkout -q main
at '2026-01-03T10:00:00'
printf 'b\n' > b.pas
git add b.pas && git commit -q -m 'Main change'
at '2026-01-04T10:00:00'
git merge -q --no-ff side -m 'Merge side'
git mv b.pas 'c d.pas'
at '2026-01-05T10:00:00'
git commit -q -m 'Rename b'
FIRST=$(git rev-parse --short=8 HEAD~1^1~1)
SIDE=$(git rev-parse --short=8 side)
MAIN=$(git rev-parse --short=8 HEAD~1^1)
MERGE=$(git rev-parse --short=8 HEAD~1)
RENAME=$(git rev-parse --short=8 HEAD)

"$CLI" blame "$HIST/a.pas" > "$OUT"
cat "$OUT"
cat > "$HIST.expected" <<X
1 $FIRST 2026-01-01 Hexagram CI | First
2 $SIDE 2026-01-02 Hexagram CI | Side change
3 $FIRST 2026-01-01 Hexagram CI | First
X
if ! diff -u "$HIST.expected" "$OUT"; then
  rm -f "$HIST.expected"
  echo 'vcs-e2e: blame FAILED'
  exit 1
fi

"$CLI" log "$HIST" --files > "$OUT"
cat "$OUT"
cat > "$HIST.expected" <<X
* $RENAME Rename b (HEAD -> main)
    R c d.pas (from b.pas)
* $MERGE Merge side
    M a.pas
*| $MAIN Main change
    A b.pas
|* $SIDE Side change (side)
    M a.pas
* $FIRST First
    A a.pas
X
if ! diff -u "$HIST.expected" "$OUT"; then
  rm -f "$HIST.expected"
  echo 'vcs-e2e: log FAILED'
  exit 1
fi
rm -f "$HIST.expected"

# Commit and rollback.
WORK=$(mktemp -d)
trap 'rm -rf "$REPO" "$OUT" "$HIST" "$WORK"' EXIT
cd "$WORK"
git init -q -b main .
git config user.name 'Hexagram CI'
git config user.email 'ci@example.invalid'
printf 'a\n' > a.pas
printf 'keep\n' > keep.pas
printf 'old\n' > old.pas
printf 'gone\n' > gone.pas
printf 'staged\n' > staged.pas
git add . && git commit -q -m 'First'
printf 'A\n' > a.pas
printf 'KEEP\n' > keep.pas
git mv old.pas 'new name.pas'
rm gone.pas
printf 'new\n' > new.pas
printf 'STAGED\n' > staged.pas
git add staged.pas

expect() {
  if ! diff -u "$WORK.expected" "$OUT"; then
    rm -f "$WORK.expected"
    echo "vcs-e2e: $1 FAILED"
    exit 1
  fi
}

"$CLI" commit . -m "$(printf 'Second\n\nWith a body.')" a.pas 'new name.pas' gone.pas new.pas
{ git log -1 --format=%B; git diff-tree --no-commit-id --name-status -r -M HEAD; "$CLI" vcs "$WORK"; } > "$OUT"
cat "$OUT"
cat > "$WORK.expected" <<'X'
Second

With a body.

M	a.pas
D	gone.pas
R100	old.pas	new name.pas
A	new.pas
branch main
modified keep.pas
modified staged.pas
X
expect commit

"$CLI" commit . --amend -m 'Second, amended'
{ git log -1 --format=%s; git rev-list --count HEAD; } > "$OUT"
printf 'Second, amended\n2\n' > "$WORK.expected"
expect amend

printf 'added\n' > added.pas
git add added.pas
"$CLI" rollback . keep.pas staged.pas added.pas
{ cat keep.pas staged.pas; "$CLI" vcs "$WORK"; } > "$OUT"
cat > "$WORK.expected" <<'X'
keep
staged
branch main
untracked added.pas
X
expect rollback

# Part of a file: its first change committed, its second left on disk;
# the file staged alone stays staged, and the temporary index is gone.
printf 'one\ntwo\nthree\nfour\nfive\n' > part.pas
git add part.pas && git commit -q -m 'Part base' part.pas
printf 'ONE\ntwo\nthree\nfour\nFIVE\n' > part.pas
printf 'ONE\ntwo\nthree\nfour\nfive\n' > "$WORK.part"
printf 'S2\n' > staged.pas
git add staged.pas
"$CLI" commit . -m 'Part' --part part.pas "$WORK.part"
rm -f "$WORK.part"
{ git show HEAD:part.pas; git diff --name-only; echo '--'; git diff --cached --name-only;
  if [ -e .git/hexagram-commit-index ]; then echo left; else echo removed; fi; } > "$OUT"
cat > "$WORK.expected" <<'X'
ONE
two
three
four
five
part.pas
--
staged.pas
removed
X
expect part

# The remotes: push a new branch to a bare repository (it becomes the
# upstream), a second clone pulls it, and fetch sees a later push.
BARE=$(mktemp -d)
CLONE=$(mktemp -d)
trap 'rm -rf "$REPO" "$OUT" "$HIST" "$WORK" "$BARE" "$CLONE"' EXIT
git init -q --bare -b main "$BARE"
git remote add origin "$BARE"
"$CLI" push . > "$OUT"
git rev-parse --abbrev-ref '@{upstream}' >> "$OUT"
git clone -q "$BARE" "$CLONE/b"
printf 'remote\n' > remote.pas
git add remote.pas && git commit -q -m 'Remote change' remote.pas
"$CLI" push . >> "$OUT"
(cd "$CLONE/b" && git config user.name 'Hexagram CI' && git config user.email 'ci@example.invalid' &&
  "$CLI" pull . && cat remote.pas) >> "$OUT"
cat > "$WORK.expected" <<'X'
push Part
push Part base
push Second, amended
push First
origin/main
push Remote change
remote
X
# Every commit of the branch goes the first time; only the new one next.
expect remotes
printf 'more\n' > remote.pas
git commit -q -am 'More'
git push -q origin HEAD:main
(cd "$CLONE/b" && "$CLI" fetch . && git rev-list --count HEAD..origin/main) > "$OUT"
printf '1\n' > "$WORK.expected"
expect fetch

# The branches popup's list: local ones (the current marked, with its
# upstream), then remote ones without origin/HEAD.
(cd "$CLONE/b" && git branch -q topic/x && "$CLI" branches .) > "$OUT"
cat > "$WORK.expected" <<'X'
* local main -> origin/main
  local topic/x
  remote origin/main
X
expect branches
rm -f "$WORK.expected"
echo 'vcs-e2e: OK'
