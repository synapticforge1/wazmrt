# STATE: wazmrt

Updated: 2026-12-02, at the owner's "commit and push"

## Version
- Released: 5.0.1 on 2026-11-12 (the first release made by CI)
- Unreleased on `main` (pushed): C58, H47 1–2, C50 item 3, the `atomic.fence` refusal, the H37 review fixes,
  contract v46 (100 memories, subtype depth 63), the v46 re-review's below-floor and round-6 items
- The next release is at least MINOR (surface gate +3 −0); README has its "next (unreleased)" rows
- Working branch: `main` · Zig 0.17.1

## Now
- Contract v42–v46 written by wazmrt (the pen) and pushed; ⏳ PENDING MIRROR in wasmrt's copy (v46: §3.7b,
  agreed by wasmrt in letter C62 — the owner directs wasmrt's edit).
- C50 item 3 DONE: stages A–C committed (words 95% / offsets 89% vs wasm-tools; verdicts 0 apart).
- H38 migration: steps 1–3 done (this file, the router `INDEX.md`, root `CLAUDE.md`); 4–7 open.
- The project drive is on the test machines for the platform checks (`../workspace/cmem/machine-setup.md`).
- CI GREEN on `935f03b` (the HARD-1 test-race fix); not yet read on the 2026-12-02 commit.

## Review
- Run for: everything since 5.0.1, `v5.0.1..a0dec9b` — H37's standard (owner, 2026-12-01: "review")
- Position: v46 + the below-floor + round-6 items committed and pushed 2026-12-02 (owner: "commit and push")
  WITHOUT their re-review round — tests for every rule, 22/22 mutants (`review-mutants/mutants-r15-round6-items.json`)
- Release tooling REHEARSED locally (2026-12-02: fresh clone, bump.ts minor, push.ts --dry-run, CI's is-release /
  tag / release commands against a stand-in API; five bad entries refused before any tag) — passed
- Open issues (`review-issues.md`, gitignored): none held; known difference left: body-validation words
  (`UndefinedFunc` etc.)
- Platforms passed: Windows x64, full suite 2026-12-02 (`test` 905/905, conformance 0 regressed; `size`: lib +22,
  the documented path gap); the rest of the matrix next

## Next
1. The re-review round of the v46 / below-floor / round-6 changes, a new agent per class (`review-issues.md`).
2. Read CI's check-runs on the 2026-12-02 commit.
3. The H37 review: the full suite on the other platforms of the tier-3 matrix (test machines); then it is complete.
4. H37 (a), (f): `review-process.md` slots and `platforms.md`; Owner commands with the seven review words.
5. H37 (d), (e) — the release script runs the review set; the test steps leave CI — then the release.
6. H38 steps 4–7 (move old change-log entries down; wasmrt mirrors it).
7. The workspace's C62 letter and its index line need a workspace commit (the workspace's own word).

## Waiting on owner
- Dropping CI's test steps (H37 e); the next release's level and word.
- C55's gap: no gate runs C against the shipped `wazmrt.lib` / DLL (whether to add one).
- H47 step 3 (a GC collector) to schedule. `ZIG_LOCAL_CACHE_DIR` is user-wide (shared by every Zig build).

## Read next
- [open-work.md](open-work.md): every open item, with its record (§ 2026-12-01 for today's letters)
- [working-rules.md](working-rules.md): before the first commit or command
- [interop.md](interop.md): before a CLI or security change (v46; its parts list)
