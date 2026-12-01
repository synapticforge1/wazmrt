# STATE: wazmrt

Updated: 2026-12-01, at the end of the session

## Version
- Released: 5.0.1 on 2026-11-12 (the first release made by CI)
- Unreleased on `main` (pushed, `43bf1db`): C58, H47 1–2, C50 items 1–2 and 3 (A–B), the `atomic.fence` refusal
- The next release is at least MINOR (surface gate +2 −0); README has its "next (unreleased)" rows
- Working branch: main · Zig 0.17.1 is the minimum

## Now
- Contract v42–v45 written by wazmrt (the pen) and pushed; ⏳ PENDING MIRROR in wasmrt's copy.
- C50 item 3: A, B pushed; stage C built, not committed (words 95% / offsets 89% vs wasm-tools; verdicts 0 apart).
- H38 migration: steps 1–3 done (this file, the router `INDEX.md`, root `CLAUDE.md`); 4–7 open.
- The project drive is on the test machines for the platform checks (`../workspace/cmem/machine-setup.md`).
- CI passed on `bf0b28e`, `c7fdd2e` and `43bf1db` (GitHub check-runs, read 2026-12-01).

## Review
- Run for: the release tooling, v5.0.0..v5.0.1 (round 12, class by class, the 2026-11-13 method)
- Position: class C, re-check 3 next; then class B, then class A
- Open issues: C 0 (re-check pending), B 8, A 1
- Platforms passed: none recorded under H37 yet

## Next
1. C50 item 3, stages A–C (`open-work.md` § C50): offsets, wasmtime's words (wasm-tools the oracle), ordering.
2. Decide with the owner: finish round 12, or carry its open issues into H37's review.
3. H37 (a)–(c), (f): `review-process.md` slots, `platforms.md`, gitignored `review-issues.md`.
4. H37 (d), (e) — the release script runs the review set; the test steps leave CI — then the release.
5. H38 steps 4–7 (before contract v46: move old change-log entries down; wasmrt mirrors it).

## Waiting on owner
- Round 12 vs H37's review; dropping CI's test steps (H37 e); the next release's level and word.
- C55's gap: no gate runs C against the shipped `wazmrt.lib` / DLL (whether to add one).
- H47 step 3 (a GC collector) to schedule. `ZIG_LOCAL_CACHE_DIR` is user-wide (shared by every Zig build).

## Read next
- [open-work.md](open-work.md): every open item, with its record (§ 2026-12-01 for today's letters)
- [working-rules.md](working-rules.md): before the first commit or command
- [interop.md](interop.md): before a CLI or security change (v45; its parts list)
