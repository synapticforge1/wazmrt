# STATE: wazmrt

Updated: 2026-12-01, at the end of the session

## Version
- Released: 5.0.1 on 2026-11-12 (the first release made by CI); nothing unreleased on `main` but memory
- Working branch: main
- Zig 0.17.1 is the minimum

## Now
- Taking up the workspace standards of 2026-11-17 / 11-19: letters H37, H38, H41, H42, H43.
- H38 migration: steps 1–3 done (this file, the router `INDEX.md`, root `CLAUDE.md`); 4–7 open.
- The project drive moves to the test machines for the platform checks (`../workspace/cmem/machine-setup.md`).
- H43: done; before the drive moved (2026-11-27) everything machine-only was pulled into the project.
- C58 done on `main` (growth summed per defining instance; contract v42), uncommitted, unreleased until H47 step 1.

## Review
- Run for: the release tooling, v5.0.0..v5.0.1 (round 12, class by class, the 2026-11-13 method)
- Position: class C, re-check 3 next; then class B, then class A
- Open issues: C 0 (re-check pending), B 8, A 1
- Platforms passed: none recorded under H37 yet

## Next
1. Decide with the owner: finish round 12, or carry its open issues into H37's review.
2. H37 (a)–(c), (f): `review-process.md` slots, `platforms.md`, gitignored `review-issues.md`, Owner commands.
3. H37 (d), (e): the release script runs the review set; the test steps leave CI (rehearsed first).
4. H38 steps 4–7: archive closed items, split files over 25 KB, wrap long lines, `scripts/check-cmem.ts`.
5. Answer C58 and H47 (positions in `open-work.md`); H47 steps 1–2 once wasmrt agrees; C50 item 1 (owner: yes).

## Waiting on owner
- Round 12 vs H37's review (above); dropping CI's test steps (H37 e).
- C50 items 2 and 3 (decode limits; wasmtime's wording); whether a gate runs C against the shipped libraries (C55).
- `ZIG_LOCAL_CACHE_DIR` is user-wide, so every Zig build on the machine shares wazmrt's cache.

## Read next
- [open-work.md](open-work.md): every open item, with its record
- [working-rules.md](working-rules.md): before the first commit or command
- [known-issues.md](known-issues.md): § REVIEW 2026-11-13, round 12, when the review resumes
