#!/bin/bash
# Hexagram — the Blaise IDE
# Copyright (c) 2026 Graeme Geldenhuys
# SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
#
# Downloads what a CI build of Hexagram needs for one target, into a
# directory, without building anything (so a Linux host can fetch for a
# FreeBSD guest):
#
#   blaise/      the Blaise compiler from the newest successful master run
#                of Blaise's CI (its -pre artefact), in the dev layout its
#                blaise.cfg expects, with the RTL and stdlib sources of the
#                same commit.  BlaiseUI's and Hexagram's master follow
#                Blaise master, so a released compiler is not enough.
#   pasbuild     the PasBuild release binary.
#   blaiseui/    BlaiseUI at BLAISEUI_REF (Hexagram depends on its SNAPSHOT).
#   opdebugger/  opdebugger at OPDEBUGGER_REF, for pdr-dap (built on the
#                target by build-and-test.sh).
#   env.sh       the variables build-and-test.sh reads, for sourcing.
#
# Usage: scripts/ci/fetch-toolchain.sh <linux-x86_64|macos-arm64|freebsd-x86_64> <dir>
# Needs gh, authenticated (GH_TOKEN), for the Blaise artefact.
# Optional: BLAISE_RUN (a Blaise CI run id), PASBUILD_VERSION, BLAISEUI_REF,
# OPDEBUGGER_REF, and BLAISEUI_URL and OPDEBUGGER_URL (another clone, such
# as a local one, for a trial run).

set -euo pipefail

TARGET=${1:?target}
DEST=${2:?directory}
PASBUILD_VERSION=${PASBUILD_VERSION:-1.11.1}
BLAISEUI_REF=${BLAISEUI_REF:-master}
OPDEBUGGER_REF=${OPDEBUGGER_REF:-blaise-port}
BLAISEUI_URL=${BLAISEUI_URL:-https://github.com/graemeg/BlaiseUI}
OPDEBUGGER_URL=${OPDEBUGGER_URL:-https://github.com/graemeg/opdebugger}

case "$TARGET" in
  linux-x86_64)   ART=blaise-pre;              PB=x86_64-linux ;;
  macos-arm64)    ART=blaise-macos-arm64;      PB=aarch64-darwin ;;
  freebsd-x86_64) ART=blaise-pre-freebsd;      PB=x86_64-freebsd ;;
  *) echo "unknown target: $TARGET" >&2; exit 2 ;;
esac

mkdir -p "$DEST"
DEST=$(cd "$DEST" && pwd)

# The newest successful master run of Blaise's CI, and its commit.
RUN=${BLAISE_RUN:-$(gh api "repos/graemeg/blaise/actions/workflows/bootstrap.yml/runs?branch=master&status=success&per_page=1" \
  --jq '.workflow_runs[0].id')}
SHA=$(gh api "repos/graemeg/blaise/actions/runs/$RUN" --jq .head_sha)
echo "Blaise: run $RUN, commit $SHA"

# The RTL, stdlib and blaise.cfg of that commit, and the compiler beside
# the cfg (compiler/target/), where its relative unit paths resolve.
rm -rf "$DEST/blaise"
git clone -q --filter=blob:none --no-checkout https://github.com/graemeg/blaise "$DEST/blaise"
git -C "$DEST/blaise" sparse-checkout set runtime stdlib compiler/src/main/pascal compiler/src/main/resources
git -C "$DEST/blaise" checkout -q "$SHA"
mkdir -p "$DEST/blaise/compiler/target"
gh run download "$RUN" -R graemeg/blaise -n "$ART-$SHA" -D "$DEST/blaise/compiler/target"
cp "$DEST/blaise/compiler/src/main/resources/blaise.cfg" "$DEST/blaise/compiler/target/"
chmod +x "$DEST/blaise/compiler/target/blaise"

curl -fsSL -o "$DEST/pasbuild.zip" \
  "https://github.com/graemeg/PasBuild/releases/download/v$PASBUILD_VERSION/pasbuild-$PASBUILD_VERSION-$PB.zip"
rm -rf "$DEST/pasbuild.d"
unzip -q -o "$DEST/pasbuild.zip" -d "$DEST/pasbuild.d"
cp "$(find "$DEST/pasbuild.d" -type f -name pasbuild | head -1)" "$DEST/pasbuild"
chmod +x "$DEST/pasbuild"
rm -rf "$DEST/pasbuild.zip" "$DEST/pasbuild.d"

rm -rf "$DEST/blaiseui" "$DEST/opdebugger"
git clone -q --depth 1 -b "$BLAISEUI_REF" "$BLAISEUI_URL" "$DEST/blaiseui"
git clone -q --depth 1 -b "$OPDEBUGGER_REF" "$OPDEBUGGER_URL" "$DEST/opdebugger"

# Paths relative to the directory, so a guest that mounts it elsewhere
# can source it.
cat > "$DEST/env.sh" <<'EOF'
TOOLS=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
export PASBUILD_COMPILER=$TOOLS/blaise/compiler/target/blaise
export HEXAGRAM_PASBUILD=$TOOLS/pasbuild
export BLAISEUI_DIR=$TOOLS/blaiseui
export OPDEBUGGER_DIR=$TOOLS/opdebugger
export HEXAGRAM_DEBUG_ADAPTER=$TOOLS/opdebugger/pdr-dap/target/pdr-dap
EOF
echo "Toolchain in $DEST:"
"$DEST/blaise/compiler/target/blaise" --version | head -1 || true
echo "BlaiseUI $(git -C "$DEST/blaiseui" rev-parse --short HEAD), opdebugger $(git -C "$DEST/opdebugger" rev-parse --short HEAD)"
