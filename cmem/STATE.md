# STATE: wazmrt

Updated: 2026-12-04, at the owner's "commit" (re-review round 10 and its fixes)

## Version
- Released: 5.0.1 on 2026-11-12 (the first release made by CI)
- Unreleased on `main`: C58, H47 1–2, C50 item 3, the `atomic.fence` refusal, the H37 review fixes, contract v46
  (pushed, `786ff17`); review rounds 7–8, constant expressions decoded while parsing, the CLI output rules, contract
  v47 (pushed, `1b3436a`; CI GREEN on it: `checks` success, the lib's size graded there for the first time); the
  assembler's round-trip check (roadmap B-a, owner 2026-12-04: "yes") — pushed (`d9b2c7e`, `1578e01`); the
  definitions copy regenerated from binaryang 4.2.0, label only (letter H10; `35c5a56`) — pushed (`1328930`)
- The next release is at least MINOR (surface gate: `stdio` added); README has its "next (unreleased)" rows
- Working branch: `main` · Zig 0.17.1

## Now
- Contract v42–v47 written by wazmrt (the pen); ⏳ PENDING MIRROR in wasmrt's copy. v46: §3.7b, agreed by wasmrt
  (letter C62). v47 (§2.3): output that cannot be written fails the run (exit 1), and stdout carries results while
  stderr carries diagnostics; wasmrt complies with the stderr half by its source, and likely breaks the other
  (not measured: no wasmrt build here). The owner directs wasmrt's edit.
- C50 item 3 DONE: stages A–C committed (words 95% / offsets 89% vs wasm-tools; verdicts 0 apart).
- H38 migration: steps 1–3 done (this file, the router `INDEX.md`, root `CLAUDE.md`); 4–7 open.
- The project drive is on the test machines for the platform checks (`../workspace/cmem/machine-setup.md`).
- CI GREEN on `1328930` (run `47368366128`, 2026-12-04, every `checks` step success) and before it on `1578e01`
  (run `47362045146`, every `checks` step success):
  its conformance step ran the round-trip sweep for the first time, and the size gate passed the lib's +6 ceiling.
  The job log needs a sign-in, so the sweep's line and the lib's measured size were not read, only the verdicts.
- The assembler's ROUND-TRIP check is built (roadmap B-a; it was wrongly recorded "blocked: no disassembler"):
  `wat.roundTrip`, `zig build roundtrip -Dtestsuite=<dir>`, run by `conformance` (so by CI) — 2,686 text modules
  of the spec corpus, 0 mismatched; mutants r20 9/9.

## Review
- Run for: everything since 5.0.1, `v5.0.1..a0dec9b` — H37's standard (owner, 2026-12-01: "review")
- Position: re-review rounds 7–10 RUN, their findings fixed (rounds 7–8 `71dda5e`; round 9 `2b4658a`; round 10
  in this commit; `known-issues.md` § FIXED 2026-12-02 and 2026-12-04; the full record in the gitignored
  `review-issues.md` § rounds 7–10). Round 10's main finding: the CLI's WASI path never ran a module's START
  function (older than the review). Round 10's owner decision (basic F6): `pin <dir>` exits 1 when it skipped a
  file, aligned with `wasmtime compile` (🔒 2026-12-04: "stay as it is if that is what wasmtime does, if not align
  with wasmtime"). Round 9's main finding: every stdio writer was POSITIONAL — now streaming. Round 8's owner
  decisions: the lib's size graded in CI only; unwritable output fails the run; diagnostics on stderr.
  ⚠️ Round 10's fixes have had NO re-review round of their own (the rule: a review stops when a round finds nothing).
- Release tooling REHEARSED locally (2026-12-02: fresh clone, bump.ts minor, push.ts --dry-run, CI's is-release /
  tag / release commands against a stand-in API; five bad entries refused before any tag) — passed
- Open issues: none held. Known differences left: body-validation words (`UndefinedFunc` etc.); 19
  validation-class constant-expression shapes worded at validation, with no offset (verdicts agree)
- Platforms passed: Windows x64, full suite 2026-12-04 on round 10's tree (`test` 939/939, conformance 64,092 /
  0 regressed, round trip 2,686 / 0 mismatched, release tools 238/0, `size` green locally, ceilings lowered) and
  CI on `1328930`;
  the rest of the matrix next

## Next
1. Re-review round 11 of round 10's fixes (the CLI running the start function, `proc_exit`'s `n & 0xff`, the
   guest's buffered stderr, `fd_write` past a dead stdout, `pin`'s exit statuses, the round-trip check's
   supertype / import / tag / `ref.func` comparisons), a new agent per class (`review-issues.md` § round 10).
   Brief the reviewers to build in the SHARED cache (`C:\zig-cache\wazmrt`).
2. "push" (CI is read only when a push changes something only CI checks — owner 2026-12-04).
3. The H37 review: the full suite on the other platforms of the tier-3 matrix (test machines); then it is complete.
4. H37 (a), (f): `review-process.md` slots and `platforms.md`; Owner commands with the seven review words.
5. H37 (d), (e) — the release script runs the review set; THEN the test steps leave CI (🔒 owner 2026-12-04:
   "sounds good" — `checks` runs on every push until (d) is done, then for releases only; CI is read between
   releases only when a push changes something only CI checks) — then the release.
6. H38 steps 4–7 (move old change-log entries down; wasmrt mirrors it).
7. The workspace's C62 letter and its index line need a workspace commit (the workspace's own word).

## Waiting on owner
- wasmrt's mirror of contract v46–v47 (the owner directs it).
- The next release's level and word.
- C55's gap: no gate runs C against the shipped `wazmrt.lib` / DLL (whether to add one).
- H47 step 3 (a GC collector) to schedule. `ZIG_LOCAL_CACHE_DIR` is user-wide (shared by every Zig build).

## Read next
- [open-work.md](open-work.md): every open item, with its record (§ 2026-12-01 for today's letters)
- [working-rules.md](working-rules.md): before the first commit or command
- [interop.md](interop.md): before a CLI or security change (v47; its parts list)
