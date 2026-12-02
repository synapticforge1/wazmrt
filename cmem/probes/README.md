# cmem/probes — measurement scripts kept WITH the memory, not on a machine

🔒 **Owner, 2026-09-21: "scratch pad items should be in the cmem by design and not stored on this
machine."** A session's scratchpad is local to one machine and one session, and it vanishes. A
probe that produced a recorded number belongs next to the number, so the next session (or the next
machine) can re-derive it. **Save probes here as you write them, not afterwards.** Build outputs and
fixture directories are regenerated and are not kept.

The scripts below are TypeScript run by **Bun** (`working-rules.md` → TOOLING), or Zig. They were
written for Deno in 2026-09 and ported 2026-10-23, each proven against its Deno original (the commit
that ported them records the comparison). Every probe that spawns a process does it through
[`run.ts`](run.ts), which returns what `Deno.Command(…).output()` returned (`code`, `success`,
byte `stdout`/`stderr`; `env` merged into the parent's), so a new probe imports it rather than
re-deriving those semantics. **Run `--dir` probes through a direct spawn (`run.ts`) or a native
shell, never Git Bash**: MSYS rewrites `./data:/m` into `.\data;M:\` before the program sees it.

| file | what it measures | how to run |
| --- | --- | --- |
| `c50-feature-verdicts.ts` | letter C50 item 1: the three `--features` verdicts wasmrt 3.0.0 changed, with controls | `bun c50-feature-verdicts.ts <out-dir>`, then each `.wasm` |
| `c50-limits.ts` | letter C50 item 2: ten modules past wasmrt's decode limits, to measure each limit's memory cost | `bun c50-limits.ts <out-dir>`, then `wazmrt <module>` and its peak memory |
| `c50-words.ts` + `c50-words-seed.wat` | C50 item 3: one-byte corruptions through wazmrt and wasm-tools | `bun c50-words.ts <wazmrt> <out-dir> <seeds…>` → `report.tsv` |
| `c62-depth-memories.ts` | letter C62: a deep subtype chain × calls, and 3,000,000 memories | `bun c62-depth-memories.ts <out-dir> [N] [M] [K]` |
| `const-expr-cost.ts` | what decoding constant expressions while parsing costs: 10,000,000 element items and 1,000,000 globals through the summary mode (2026-12-02, ReleaseSmall: items 1,051 → 1,173 ms, 215 MiB both; globals within noise) | `bun cmem/probes/const-expr-cost.ts <out-dir> <wazmrt> [N] [K]`, once per build |
| `zig-mutants.ts` | the Zig mutation runner: does each test fail for the guard a mutant removes (`zig build test`)? Lists in `../review-mutants/` | `bun cmem/probes/zig-mutants.ts . cmem/review-mutants/<list>.json` (repo root) |
| `argv-echo.ts` | prints its own argv as JSON, so you measure the SHELL, not wazmrt | `bun argv-echo.ts <args…>` from each shell |
| `bash-argv.ts` | hands a typed line to a real `bash` and reports what arrived | `bun bash-argv.ts <abs path to argv-echo.ts>` |
| `h1-measure.ts` | the workspace-letter-H1 CLI sweep: `--dir` forms, guest-position flags, unknown/abbreviated flags | `bun h1-measure.ts <wazmrt> <module.wat>` |
| `dir-forms.ts` | which HOST spellings `--dir` accepts (guest half pinned with `::`) | from a dir containing `./data`, `./q` and a sibling `../probe2/data` |
| `sep-forms.ts` | the `:` / `::` split, no shell in the path | same cwd as above |
| `posix-forms.ts` | the `--dir` grammar on a POSIX host; creates `a:b` and `back\slash` itself | `bun posix-forms.ts <wazmrt> <abs module.wat>` |
| `guest_names.zig` | a `wasm32-wasi` guest that opens names whose CONTENTS say which file they are | `zig build-exe guest_names.zig -target wasm32-wasi -O ReleaseSmall "-femit-bin=guest_names.wasm"` |
| `guest-fixtures.ts` | the fixtures for it: `x\y`, `x/y`, `a:b`, `c:`, `b`, two symlinks | `bun guest-fixtures.ts <dir>`, then `wazmrt guest_names.wasm --dir <dir>::/` |
| `body-parity.ts` | letter H13: wazmrt's module BODIES vs `wasm-tools parse`, custom sections stripped, each difference classed as local-runs or other | `bun body-parity.ts <wazmrt> <corpus dir> <out dir> [--list]` |
| `pin-parity.ts` | `.wat` PIN parity: full-file equality (= equal pins) vs wasmrt's built binary, or vs `wasm-tools` | `bun pin-parity.ts <wazmrt> <wasmrt.exe \| wasm-tools> <corpus dir> <out dir>` |
| `type-order.ts` | one file's TYPE SECTION from wazmrt and wasm-tools side by side, differing indices marked | `bun type-order.ts <wazmrt> <file.wat> <out dir>` |
| `i14-interleave.wat` | the two-function module that separates "function by function" from "all signatures first" interning | with `type-order.ts` |
| `constexpr-elemflags.ts` | two fuzz findings re-measured on wazmrt, wasmrt, wasm-tools and binaryang (the same `.wasm` each): const-expr operand-stack depth 1–128, element-segment flags 0 / 8 / 0x0d / 0x41 / 0x4b | `bun constexpr-elemflags.ts <work dir> <wazmrt> <wasmrt> <binaryang checkout>` |
| `d2-matrix.ts` | wazmrt vs binaryang's `wasm-validate`, validate-only, over `tests/behaviour` × D2's presets, `-all,<f>`, `all,-<f>` and `-all` (binaryang asked for every difference, 2026-10-24); with `--runtime <exe>`, against another runtime instead (wasmrt, for the contract's `--features` row). Recorded: 2,352 / 0 differ against binaryang 2.2.0 and against wasmrt 1.0.0 (wazmrt 4.0.0, 2026-10-24) | `bun d2-matrix.ts <wazmrt> <binaryang checkout> <tests/behaviour> <work dir> [--runtime <exe>]` |
| `h13-fixtures/` | the three minimal modules whose wasm-tools bytes the H13 unit test asserts | `body-parity.ts` on the dir: 3/3 same |
| `h13-invert.ts` | undoes each H13 fix in turn; each must fail the unit test AND bring back its own corpus files. Restores `src/wat.zig` byte-for-byte | `bun h13-invert.ts <repo root> <corpus dir> <out dir>` |
| `four-assemblers.ts` | letter H8: one or more `.wat` through wasm-tools, wazmrt, wasmrt and binaryang; exit, custom-section list, equality with wasm-tools | `bun four-assemblers.ts <wazmrt> <wasmrt.exe> <binaryang dir> <out dir> <file.wat>...` |
| `h8-fixtures/` | the two `(@custom "name" …)` inputs for I8, with and without identifiers | with `four-assemblers.ts` |
| `feature-names.ts` | letter H8 / I6: which of wasm-tools' `--features` names (read from the tool) each runtime knows | `bun feature-names.ts <module.wat> <runtime exe>...` |
| `feature-matrix.ts` | what every wasm-tools `--features` name ADMITS: presets × one-module-per-feature, then the single name (or minimal pair) that suffices for each module. Pass a runtime exe to run the same matrix on it | `bun feature-matrix.ts <out dir> [runtime exe]` |
| `features-invert.ts` | undoes each of the 11 pieces of the 2026-09-21 feature work (six gates, the SIMD float list, both holes, the typed-reference rule, the `try_table` leak); `zig build test` must fail every time. Restores every touched file | `bun features-invert.ts <repo root>` → "ALL GUARDED" |
| `legacy-eh/` | flat legacy-EH forms (`forms.ts`), fixtures that assemble byte-identically to wasm-tools and RUN (`flat/`), and their inversion (`invert.ts`) | see each file's header |
| `opcode-sweep.ts` | letter H8 / I5: 748 candidate opcodes through wasm-tools, wazmrt, wasmrt and binaryang; calibrates each tool's "unknown opcode" message, then prints only the disagreements | `bun opcode-sweep.ts <out dir> <wazmrt> <wasmrt.exe> <binaryang dir> [--calibrate]` |
| `sweep-groups.ts` | groups an `opcode-sweep.ts` result by agreement pattern (who knows what) | `bun sweep-groups.ts <result.txt> [--full]` |
| `three-proposals.ts` | stack-switching, memory-control, shared-everything-threads: does wasm-tools validate each by default, and does wasmtime RUN it, with and without its `-W` switch? | `bun three-proposals.ts <out dir>` |
| `simd-holes.ts` | the twenty unassigned `0xFD` gaps given 1/2/3 v128 operands: do they VALIDATE, do they run? | `bun simd-holes.ts <wazmrt> <out dir>` |
| `h3-sections.ts` | a Markdown file's headings with the BYTES under each — how the INDEX cut was planned | `bun h3-sections.ts <file.md>` |
| `h3-build.ts` | letter H3: rebuilt INDEX.md and created working-rules.md by MOVING line ranges verbatim from a baseline commit, each range asserted to start at its expected heading | `bun h3-build.ts <repo root> <baseline>` (done once; kept as the record of what moved) |
| `h3-check.ts` | letter H3's proof: every hash the old INDEX cited still resolves AND is still cited; every link resolves; every by-name section reference resolves. `--invert` must report the sabotage. Since the H19 purge the baseline cites pre-purge ids; each is translated through `../history-map-2026-10-23.md` (25/25, 2026-10-23) | `bun h3-check.ts <repo root> 3f1bfbc1d [--invert]` |
| `carry-forward.ts` | H6 rule 3 scoping: builds each tag in a throwaway worktree and diffs consecutive binaries' accept/refuse verdicts over a corpus under four presets; flags ACCEPTING LESS. ⚠️ A verdict RUNS a `_start` module | `bun carry-forward.ts <repo> <corpus> <out dir> v1.0.2 v1.0.3 HEAD` |
| `rename-track-h.ts` | ✅ applied one-off: `H1`–`H8` → `zH1`–`zH8` | ⚠️ **never `--apply` again**: a bare `H<n>` now means a workspace letter. Dry run = a census to READ (3 intended hits, 2026-09-21) |

## Recorded results (re-derive before quoting — a number is a claim with a date)

**2026-09-21, Windows (PowerShell 5.1, cmd, Git Bash) and WSL2 Ubuntu 26.04 / ext4 / bash 5.3.9,
Zig 0.16.0, Deno 2.9.7:**

- **Shells.** PowerShell and cmd pass `--dir` specs verbatim. Git Bash rewrites any spec it reads
  as a POSIX PATH list (`./data:/m`, `.:/`, `/etc:/m`); **`::` is never rewritten**, and neither is
  `MSYS_NO_PATHCONV=1` / `MSYS2_ARG_CONV_EXCL='*'`. Linux bash passes all 7 verbatim. PowerShell 5.1
  has two corruptions of its own: embedded double quotes are stripped, and an unquoted `-x=a.b` is
  split at the `.`.
- **`--dir` grammar** (`interop.md` v27): the 19-row POSIX matrix and the Windows matrix match the
  agreed table with 0 mismatches.
- **The guest on Linux, BEFORE the resolver fix:** `x\y` opened `x/y`, a symlink to `x\y` opened
  `x/y`, and a symlink to `a:b` opened `b` (all SUCCESS, all the wrong file). `a:b` and `c:` were
  `NOTCAPABLE`. **AFTER:** each opens itself, `../../../../etc/passwd` is `NOTCAPABLE`, and its
  backslash spelling is `NOENT`. On Windows the same guest is unchanged by the fix.

**2026-10-26, I8 re-run (`four-assemblers.ts`, wasm-tools 1.262.0, wasmrt `2ee6628`, binaryang
2.2.0):** the two `h8-fixtures/` plus five variants. Before `852ff84`, wazmrt alone wrote a
generated `name` section beside a `(@custom "name" …)` on the five that name anything (identifiers or `@name`; 60 B vs
43 B on the fixture); after, all seven equal wasm-tools on both runtimes, and the fixture's pins
are equal. (On 1.259, 2026-09-21, wasm-tools wrote both sections and wazmrt matched it.)

**2026-09-21, letter H13 (Windows, wasm-tools 1.259.0, the 532 `.wat` of `wasmtk/tests`):** bodies
equal wasm-tools' on **64/528 before, 528/528 after**; the 464 were 460 local-runs + 2 export-order
+ 2 type-order. Full files (= `.wat` pins) after the fix: **528/528 identical to `wasm-tools parse`**,
and **64/528 identical to wasmrt's 2026-09-20 build** (down from 528, until wasmrt fixes the same).
All three fixes inversion-proven by `h13-invert.ts`. ⚠️ Its first draft reported one fix as
unguarded because the sabotage did not COMPILE; it now builds first and says so.

**2026-09-21, wasm-tools 1.259.0 feature semantics (`feature-matrix.ts`), the basis for supporting
every wat/wasm feature name (owner: "broadest compatibility"):**

| preset | admits (measured, one module per feature) |
| --- | --- |
| `mvp` | the 1.0 core only. ⚠️ **NOT the same as `wasm1`**: `mvp` refuses a mutable-global EXPORT, although `--help` says the two select the same thing |
| `wasm1` | `mvp` + `mutable-global` |
| `wasm2` | `wasm1` + sign-extension, saturating-float-to-int, multi-value, reference-types, bulk-memory (+ `-opt`), simd, call-indirect-overlong |
| `wasm3` | `wasm2` + relaxed-simd, threads, tail-call, multi-memory, exceptions, memory64, extended-const, function-references, gc, gc-types. **Not** legacy-exceptions, custom-page-sizes, wide-arithmetic |
| `lime1` | mutable-global, floats, sign-extension, saturating-float-to-int, multi-value, bulk-memory-OPT (not bulk-memory), extended-const, call-indirect-overlong |

Dependencies: `bulk-memory` ⇒ `bulk-memory-opt`; `reference-types` ⇒ `call-indirect-overlong`; `gc` ⇒
`function-references`; saturating truncation needs `floats`; **`externref` needs reference-types AND
`gc-types`**; legacy `try` needs exceptions AND `legacy-exceptions`; `(type (struct))` needs gc AND
gc-types. ⚠️ The first run scored every module "refused" because `--features -all,x` as TWO arguments
makes clap read `-all` as a flag; `--features=-all,x` is one argument. *A probe that fails the control
row is measuring itself.*

**2026-09-21, after the feature work: `feature-matrix.ts` run on wazmrt produces output IDENTICAL to
wasm-tools'** — every preset, single name, minimal pair, group-name, per-instruction and reference-type
row. That is the acceptance test for `interop.md` v30; wasmrt matches when the same command on it
diffs clean.

**2026-09-21, letter H8 / I5 (`opcode-sweep.ts`, ranges widened the same day to 1,276 candidates):**
wasm-tools knows 626; **wazmrt 582 = wasmrt 582**, both short only by the 44 opcodes of three
proposals (stack-switching 7, memory-control 1, shared-everything-threads 36) — which wasm-tools
validates only with `--features=all` and **wasmtime 48.0.2 cannot run at all** (`three-proposals.ts`).
The first ranges stopped at `0xfe 4f` and reported nine; binaryang 639
(accepts 64 unassigned `0xFD`, lacks `0xfb 20`–`26`). wazmrt was 602 until its twenty `0xFD` gaps
were refused. ⚠️ Two probe artifacts, both caught before they became findings: the output was
truncated before wazmrt's verdict (scored "knows everything"), and `end` was read as a lane
immediate (scored wasmrt as missing eleven lane ops it runs). *An alarming row is re-run with a
complete module before it is reported.*

## ⬜ Open: the macOS pass

🍎 **Owner, 2026-09-21: "when I have access to that machine."** Linux is measured; macOS is not. The
four POSIX resolver defects (`known-issues.md`, fixed 2026-09-21) are fixed there **by construction
only**, since macOS runs the same `.native = .posix` code. **The check, not the conclusion** — on a Mac
with Zig 0.16.0 and Bun (Deno 2.9.7 when this was written; the probes are Bun since 2026-10-23):

1. `zig build test` — every test passing, **0 skipped**.
2. `WAZMRT_SECURITY_STRICT=1 zig build test-security` — 3/3.
3. The `--dir` grammar matrix (`posix-forms.ts`): `./a:b::/m` and `./back\slash::/m` mount; `q:/m`,
   `C:` and `data:/m` are the bare-relative error.
4. `guest_names.zig` + `guest-fixtures.ts`: a `wasm32-wasi` guest `path_open`s, with
   `SYMLINK_FOLLOW`, files whose CONTENTS name them (`x\y`, `x/y`, `a:b`, `c:`, `b`, symlinks to `x\y`
   and `a:b`, plus `../../../../etc/passwd` and its backslash spelling). Expect each to open itself,
   the `../` escape `NOTCAPABLE`, and the backslash spelling `NOENT`.

⚠️ **APFS is case-insensitive by default, unlike ext4**, so a fixture pair differing only in case would
collide; none of the above does. Everything the pass needs is in this folder. *(This checklist lived
in `INDEX.md`'s STATE block until the letter-H3 restructuring moved it here, where the pointers lead.)*
