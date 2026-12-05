# STATE: wazmrt

Updated: 2026-12-04, round 15 run, fixed and pushed — it found a round-14 regression, so no release yet; round 16 next

## Version
- Released: 5.0.1 on 2026-11-12 (the first release made by CI)
- Unreleased on `main`: C58, H47 1–2, C50 item 3, the `atomic.fence` refusal, the H37 review fixes, contract v46
  (pushed, `786ff17`); review rounds 7–8, constant expressions decoded while parsing, the CLI output rules, contract
  v47 (pushed, `1b3436a`; CI GREEN on it: `checks` success, the lib's size graded there for the first time); the
  assembler's round-trip check (roadmap B-a, owner 2026-12-04: "yes") — pushed (`d9b2c7e`, `1578e01`); the
  definitions copy regenerated from binaryang 4.2.0, label only (letter H10; `35c5a56`) — pushed (`1328930`);
  review rounds 9–15 — pushed (round 15 in this commit; CI not read: only the exe's ceiling changed, in round 12, and it is
  graded locally)
- 🔒 RELEASE: owner 2026-12-04 "release" → level **MINOR (5.1.0)**, and **round 15 FIRST** ("Round 15 first"):
  release only after a re-review round with no findings. Then the checklist (`releasing.md`), notes before the bump.
- The next release is at least MINOR (surface gate: `stdio` added); README has its "next (unreleased)" rows
- Working branch: `main` · Zig 0.17.1

## Now
- 🔒 THE PEN PASSES TO wasmrt (owner, 2026-12-04, letter C64: wasmrt is ahead and drives the contract). v47 is
  wazmrt's LAST version; wasmrt mirrors it, then writes v48 (header "wasmrt LEADS", the cadence table swapped).
  wazmrt mirrors v48 and every later version; it never originates one. Findings go to wasmrt as letters. wazmrt
  answered C64 (agreed; v47 final; no edit in progress; four round-9/10 findings for wasmrt to measure) and C63 (a
  descriptor slot is charged nothing, as wasmrt does). Both answers are in the workspace, uncommitted.
  Until v48: wasmrt mirrors v46 byte-identical (C64); v47 (§2.3) is ⏳ PENDING MIRROR there.
- C50 item 3 DONE: stages A–C committed (words 95% / offsets 89% vs wasm-tools; verdicts 0 apart).
- H38 migration: steps 1–3 done (this file, the router `INDEX.md`, root `CLAUDE.md`); 4–7 open.
- The project drive is on the test machines for the platform checks (`../workspace/cmem/machine-setup.md`).
- CI GREEN on `b445202` (run `47413767629`, 2026-12-04: `checks` success, so the lib's LOWERED ceiling passed).
  ⚠️ CI FAILED on `5f00ed7` (run `47371087043`): `tools/release/spawn.test.ts:366` — a time-limited child's
  program could not be confirmed ended ("cmd.exe was ended, but the program it started may still be running").
  Intermittent: green before and after, 5/5 locally. Open: judge the kill by re-querying, not by taskkill's status.
- Before: CI GREEN on `1328930` (run `47368366128`, 2026-12-04, every `checks` step success) and before it on `1578e01`
  (run `47362045146`, every `checks` step success):
  its conformance step ran the round-trip sweep for the first time, and the size gate passed the lib's +6 ceiling.
  The job log needs a sign-in, so the sweep's line and the lib's measured size were not read, only the verdicts.
- The assembler's ROUND-TRIP check is built (roadmap B-a; it was wrongly recorded "blocked: no disassembler"):
  `wat.roundTrip`, `zig build roundtrip -Dtestsuite=<dir>`, run by `conformance` (so by CI) — 2,686 text modules
  of the spec corpus, 0 mismatched; mutants r20 9/9.

## Review
- Run for: everything since 5.0.1, `v5.0.1..a0dec9b` — H37's standard (owner, 2026-12-01: "review")
- Position: re-review rounds 7–15 RUN, their findings fixed (rounds 7–8 `71dda5e`; round 9 `2b4658a`; round 10
  `b445202`; round 11 `da3992e`; round 12 `44d2a19` — one REAL finding (R12-1), older than the review; round 13 `4f6142c` — a second `--db`
  dropped the first, `pin ''` pinned the cwd, both now refused as wasmtime does; round 14 `41f9eca` —
  `--db -x` refused (measured against wasmtime), a Windows device name as an output path (`NUL` discards, `CON`…
  refused; each made an undeletable file); round 15 (this commit) — round 14's device rule
  took ANY extension as the device and silently lost `nul.db` / `keygen --out nul`'s key; now as measured
  against wasmtime (only a bare name is a device); `known-issues.md` § FIXED 2026-12-02 and 2026-12-04; the full record in the gitignored
  `review-issues.md` § rounds 7–15). Round 12: `pin` dropped an unknown flag, `--db=x` and a second path
  with exit 0 — now refused (aligned with wasmtime), `--db=<path>`, `--` and `--help` accepted, an empty `--db` path
  refused; `--db -` left (a file named `-`). Round 11: the `(exit N)` note names the masked status, `pin --db` refuses a
  flag as its path (aligned with wasmtime). Round 10's main finding: the CLI's WASI path never ran a module's START
  function (older than the review). Round 10's owner decision (basic F6): `pin <dir>` exits 1 when it skipped a
  file, aligned with `wasmtime compile` (🔒 2026-12-04: "stay as it is if that is what wasmtime does, if not align
  with wasmtime"). Round 9's main finding: every stdio writer was POSITIONAL — now streaming. Round 8's owner
  decisions: the lib's size graded in CI only; unwritable output fails the run; diagnostics on stderr.
  ⚠️ Round 15's fixes have had NO re-review round of their own (the rule: a review stops when a round finds nothing).
- Release tooling REHEARSED locally (2026-12-02: fresh clone, bump.ts minor, push.ts --dry-run, CI's is-release /
  tag / release commands against a stand-in API; five bad entries refused before any tag) — passed
- Open issues: none held. Known differences left: body-validation words (`UndefinedFunc` etc.); 19
  validation-class constant-expression shapes worded at validation, with no offset (verdicts agree)
- Platforms passed: Windows x64, full suite 2026-12-04 on round 15's tree (`test` 941/941, conformance 64,092 /
  0 regressed, round trip 2,686 / 0 mismatched, release tools 238/0, `size` green locally; the exe's ceiling RAISED +3,072 in round 12 and +512 in round 14) and
  CI on `1328930`;
  the rest of the matrix next

## Next
1. Re-review round 16 of its fixes (the device rule as measured; `pin --db
   NUL` silent), a new agent per class (`review-issues.md` § round 15). Tell each reviewer to confirm its folder
   before cloning, to build in the SHARED cache (`C:\zig-cache\wazmrt`), and to MEASURE wasmtime. LESSON (rounds
   12–15): measure wasmtime before writing a CLI rule; two rounds were spent on guesses.
2. On a clean round: the release (5.1.0, owner's word given) — `releasing.md` checklist, notes, `bump.ts minor`,
   `push.ts`; a round with findings: fix, commit, push, and another round (CI is read only when a push changes something only CI checks — owner
   2026-12-04).
3. The H37 review: the full suite on the other platforms of the tier-3 matrix (test machines); then it is complete.
4. H37 (a), (f): `review-process.md` slots and `platforms.md`; Owner commands with the seven review words.
5. H37 (d), (e) — the release script runs the review set; THEN the test steps leave CI (🔒 owner 2026-12-04:
   "sounds good" — `checks` runs on every push until (d) is done, then for releases only; CI is read between
   releases only when a push changes something only CI checks) — then the release.
6. H38 steps 4–7 (move old change-log entries down; wasmrt mirrors it).
7. The workspace's C62 letter and its index line need a workspace commit (the workspace's own word).

## Waiting on owner
- The next release's level and word.
- C55's gap: no gate runs C against the shipped `wazmrt.lib` / DLL (whether to add one).
- H47 step 3 (a GC collector) to schedule. `ZIG_LOCAL_CACHE_DIR` is user-wide (shared by every Zig build).

## Read next
- [open-work.md](open-work.md): every open item, with its record (§ 2026-12-01 for today's letters)
- [working-rules.md](working-rules.md): before the first commit or command
- [interop.md](interop.md): before a CLI or security change (v47; its parts list)
