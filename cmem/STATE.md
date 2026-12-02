# STATE: wazmrt

Updated: 2026-12-01, at the end of the session

## Version
- Released: 5.0.1 on 2026-11-12 (the first release made by CI)
- Unreleased on `main` (pushed): C58, H47 1–2, C50 item 3, the `atomic.fence` refusal, the H37 review fixes
- The next release is at least MINOR (surface gate +3 −0); README has its "next (unreleased)" rows
- Working branch: `main` · `review-2026-12-01` merged `--no-ff` on 2026-12-01 (owner: "merge to main") · Zig 0.17.1

## Now
- Contract v42–v45 written by wazmrt (the pen) and pushed; ⏳ PENDING MIRROR in wasmrt's copy.
- C50 item 3 DONE: stages A–C committed (words 95% / offsets 89% vs wasm-tools; verdicts 0 apart).
- H38 migration: steps 1–3 done (this file, the router `INDEX.md`, root `CLAUDE.md`); 4–7 open.
- The project drive is on the test machines for the platform checks (`../workspace/cmem/machine-setup.md`).
- CI passed on `bf0b28e`, `c7fdd2e` and `43bf1db` (GitHub check-runs, read 2026-12-01).

## Review
- Run for: everything since 5.0.1, `v5.0.1..a0dec9b` — H37's standard (owner, 2026-12-01: "review")
- Position: first review + 4 re-review rounds DONE; round 4 EMPTY in all five classes; fixes merged to `main`
- Release tooling REHEARSED locally (2026-12-02: fresh clone, bump.ts minor, push.ts --dry-run, CI's is-release /
  tag / release commands against a stand-in API; five bad entries refused before any tag) — passed
- CI RED on `b426b9d`, `d264eb4`, `4c156ba`: only "Release-tool self-tests" (log needs sign-in; unit suite skipped
  behind it). Likely the HARD-1 timeout test's race (child file at 3 s vs a slow cold kill); test rewritten
- Open issues (`review-issues.md`, gitignored): HARD-3, HARD-4 only (held for wasmrt, letter C62)
- Platforms passed: Windows x64, full suite with every fix (2026-12-01; `size`: lib +22, the documented path gap HEAD shows too); the rest of the matrix next

## Next
1. The H37 review: the full suite on the other platforms of the tier-3 matrix (test machines); then it is complete.
2. H37 (a), (f): `review-process.md` slots and `platforms.md`; Owner commands with the seven review words.
3. Read CI's check-runs on the test-fix commit; green confirms the race, red means read the log (signed in).
4. H37 (d), (e) — the release script runs the review set; the test steps leave CI — then the release.
5. H38 steps 4–7 (before contract v46: move old change-log entries down; wasmrt mirrors it).

## Waiting on owner
- Dropping CI's test steps (H37 e); the next release's level and word.
- C55's gap: no gate runs C against the shipped `wazmrt.lib` / DLL (whether to add one).
- H47 step 3 (a GC collector) to schedule. `ZIG_LOCAL_CACHE_DIR` is user-wide (shared by every Zig build).

## Read next
- [open-work.md](open-work.md): every open item, with its record (§ 2026-12-01 for today's letters)
- [working-rules.md](working-rules.md): before the first commit or command
- [interop.md](interop.md): before a CLI or security change (v45; its parts list)
