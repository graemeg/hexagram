# CLAUDE.md

Guidance for Claude sessions working in this repository.

## What this project is

**Hexagram, the Blaise IDE**: an IntelliJ-style IDE for Blaise and PasBuild
projects, written in **Blaise** on **BlaiseUI**. It understands
Blaise only (not FPC or Delphi).

**Read first:** `docs/plan.adoc` (architecture, decisions, roadmap), then
`docs/progress.adoc`, `docs/spikes.adoc` and `docs/upstream-gaps.adoc`.

## Related repositories

| Repository | Local path | Use |
|---|---|---|
| Blaise | `~/devel/blaise` | Compiler, RTL, stdlib. Compiler binary: `~/devel/blaise/compiler/target/blaise`. |
| BlaiseUI | `~/devel/blaiseui` | The toolkit. Hexagram depends on the released 0.1.0 from the PasBuild registry; for unreleased changes, `pasbuild install` there and point the `bui-*` dependencies at its `-SNAPSHOT` version. |
| PasBuild | `/nas/data/devel/pasbuild` | Build tool; Hexagram calls its CLI (`resolve`, `compile`, `test`). |
| opdebugger (OPDF, PDR) | `/nas/data/devel/opdebugger` | Debugger engine; `pdr-dap` goes here. FPC, BSD-3-Clause. |
| Maximus (fpGUI IDE) | `/nas/data/devel/fpgui/ide` | Source of ported pure-logic units and their tests. |
| fpGUI | `/nas/data/devel/fpgui` | HVIF code to port; `tools/svg2hvif`. |
| OpenIDEA | `~/devel/openidea` | Apache-2.0 reference: keymaps as data, expui icons, VCS and agent behaviour. |

## Building and testing

```sh
export PASBUILD_COMPILER=~/devel/blaise/compiler/target/blaise
pasbuild test                        # all modules
pasbuild test -m hexagram-project    # one module
BUI_BACKEND=headless app/target/hexagram .   # renders hexagram.png
cli/target/hexagram-cli project ~/devel/blaiseui
```

The `bui-*` dependencies (`app`, `ui`, `spikes`) name BlaiseUI 0.1.0,
which PasBuild fetches from the registry.  To use a BlaiseUI change before
it is released, run `pasbuild install` in BlaiseUI and switch those
versions to its `-SNAPSHOT` (do not commit that switch with a release).

## Architecture rules

- Hexagonal: domain modules (`core`, `project-model`, later `index`,
  `debug`, …) never touch the UI, file system, processes or network
  directly; they declare ports (`IProcessRunner`, `IBuildTool`, …) that
  `adapters` implements. Tests use fakes (`hx.project.fakes`).
- `cli` and `app` are composition roots; keep logic out of them.
- Module names `hexagram-*`; unit prefix `hx.` (lower-case dotted).
- TDD: a failing test first for every feature and defect.
- Upstream defects in Blaise, PasBuild, BlaiseUI or PDR are fixed in those
  repositories (with a test there), not worked around here. Record them in
  `docs/upstream-gaps.adoc` (library gaps) or `docs/blaise-patches/`
  (compiler defects).

## Blaise reminders

See BlaiseUI's CLAUDE.md for the full list. Most often hit:
0-based UTF-8 strings, `S[N]` is a `Byte`, no `Char`; `Pos` returns -1;
every zero-argument call needs `()` (including `inherited Destroy()`);
`{ ... }` comments end at the first `}` (even inside quotes);
`TDictionary` uses the indexer (no `AddOrSetValue`); tests register with
`RegisterTest(TMyTests)` in `initialization`.

## Conventions

- Documentation is AsciiDoc in `docs/`, `:toc: left`, `:sectnums:`,
  decisions as *Decision / Alternatives rejected / Rationale*, British
  spelling.
- Licence header (Apache-2.0 WITH Swift-exception) on every source file;
  copy it from an existing unit.
- Do not commit or push unless asked; ask before committing new `.adoc`
  files.
