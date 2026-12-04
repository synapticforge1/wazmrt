# open-work.md — what is outstanding in wazmrt

**The ONE list of open work.** Where the project stands now is [`STATE.md`](STATE.md) (letter H38);
the dated status below is history, to move to `archive/` in H38 step 4. Only open items; each points
at its record. Done work leaves this file and is summarized in [`roadmap.md`](roadmap.md) with its commits.

## 🏁 Status — 2026-11-13

**`5.0.1` is released** (2026-11-12, owner: "release" → "Migrate, build CI, then release", patch),
**the first wazmrt release made by CI**: run `43296106417` checked `e801dc2`, tagged `v5.0.1`, made
the Release page and built the tag as a user; read back on GitHub and as a user 2026-11-13; step 9a
`8cdafc6` ([`release.md`](release.md) has the record). It carries Zig 0.17.1 (the new minimum), the
I8 name-section fix, `zig build test` working in a fresh clone, and the sandbox tests on any drive.
⚠️ It shipped without the security / hardening reviews that letter H35 made required the same day
(§ Workspace letters). Nothing is unreleased on `main` but memory.

**`5.0.0`** (2026-10-24, owner: "bump to 5.0.0 and push"): a table INITIALIZER needs
function-references (found by wasmrt while mirroring v39; contract v40, `known-issues.md`). It was
accepted under every config. S1 −30, so the gate's floor is MAJOR. README has the row.

**`4.0.1` is released** (2026-10-24, owner: "fix the issues", then "yes"): two validator defects
from wasmrt's fuzz fixed. Deep constant expressions are no longer refused, and element flags > 7
are refused. A patch by the gate (+0 −0; `known-issues.md`).

**`4.0.0`** (2026-10-24, owner: "update the project memory files, bump then push"):
value types follow binaryang D2 2.2.0's `typeRules`, read from the definitions copy (`interop.md`
v39). A MAJOR by the gate: S1 −20 since `3.0.0`. wazmrt and binaryang 2.2.0 agree on all 2,352
judgements of the D2 matrix. wasmrt made the same change (`cee7bd1`) and released its own `1.0.0`
(`9871fd4`); the two agree on every D2-matrix judgement and every CLI case. ✅ **wasmrt
mirrored v39** (`e843c7e`), byte-identical to wazmrt's v39 (`4aa4e15`, checked with `cmp`).
✅ **wasmrt mirrored v40**: the two `interop.md` copies have the same SHA-256 (checked 2026-10-26,
wasmrt `2ee6628`; wasmrt records it byte-identical to wazmrt `bd97ae2`).

**`3.0.0`** (2026-10-24, owner: "cut the 3.0.0 after the H23 id clash is fixed"):
`--features` takes binaryang D2's names AND meanings (`interop.md` v37). A MAJOR by the gate: S1
−2 since `2.0.1` (`wasm3` without threads, kept by the owner; `lime1` without the overlong
`call_indirect`). README Breaking Changes has the four rows (`releasing.md`).

**`2.0.1`** (2026-10-24, owner: "ship 2.0.1"): a `--pins` DB that cannot be read
REFUSES (contract v35, §5 #14), and `--env` takes only well-formed `KEY=VALUE`, a repeated KEY
replacing (§5 #13). Both refuse what `2.0.0` accepted; 🔒 the owner ships them as a **PATCH**, as
security fixes, with README Breaking Changes rows (`releasing.md`).

**`2.0.0`** (2026-10-23, owner: "2.0.0 is fine", then "yes"): a 64-bit table needs
`memory64`. That is accepting less, so it took the gate's MAJOR floor, the first major the gate set
(`releasing.md`). `1.0.4` shipped earlier the same day. Its number is the gate's patch floor, and it carries the two wrong-trap
fixes ([`releasing.md`](releasing.md)). Every release from `v1.0.1` to `v5.0.0` is tagged on
`synapticforge1/wazmrt`. Contract: `interop.md` **v41** (v33 ended lockstep; v35 refreshed the stale wasmrt cells and decided §5 #13/#14; v36 records #13 met on both; v37 is D2's `--features`; v38 records it AGREED on both; v39 is D2 2.2.0's type rule; v40 corrects v39 for the table initializer; v41 records I8 and that every version through v40 is mirrored); wasmrt's copy was identical at v40 (SHA-256, 2026-10-26), and ✅ **at v41**: wasmrt `36091ab` (on its `origin/main`) has the same SHA-256 as wazmrt `0edbc5c` (checked 2026-10-27; ledger C7 closed). The counts are in
[`testing.md`](testing.md) and the sizes in `tools/size-ceilings.txt`, one place each; what landed
is in [`roadmap.md`](roadmap.md)'s milestone table.

## 🗓️ Owner calls

- **Tracks O and S: REVISE them when we get there** (owner, 2026-10-23: "revise Track O and S when
  we get there"). Their scope and order are reviewed at the start of each, not now. Their numbers
  come from the gate.
- ✅ **Tagged 2026-10-23** (owner: "yes lets tag those commits properly"): annotated `v1.0.2` →
  `c7a7588` and `v1.0.3` → `67d82e7`, each verified to carry its version in `root.zig`,
  `build.zig.zon` and the header, with the noreply tagger. ✅ `v1.0.1` → `9acdcb4` (Track H, the
  commit that first set it) was tagged the same day at the owner's word. **There is no
  `v1.0.0`: no commit ever carried it** (`0.1.0` went straight to `1.0.1` in `9acdcb4`), so a tag
  would claim a version the tree does not state.
- 🔒 **H6's rule 3 as behaviour carried forward from a tag: DECIDED 2026-10-23** (`releasing.md`
  → "Rule 3 as behaviour carried forward"):
  - S1 and S2 agreed, as complementary layers; S3 agreed for local testing;
  - the stages run in order and stop at the first issue until it is resolved (intended counts as
    resolved, by a deliberate re-baseline);
  - ✅ **S1 built 2026-10-23**, on `zig build test`: 198 accepted pairs (47 modules × 32 configs),
    equal to `v1.0.3`'s CLI, inverted both ways.
  - ✅ **S2 built 2026-10-23**, inside the conformance step: `v1.0.3`'s per-file results, pinned by
    content (288/288 equal to the `v1.0.3` binary's own runner), inverted six ways.
  - ✅ **S3** is `probes/carry-forward.ts`, local testing (owner).

    **H6's rule 3 is MET** by these three, in the owner's order.
  - 📬 Owner-directed: written up as workspace letter **H23** to wasmrt ("lets also make this a
    letter for wasmrt team on testing", 2026-10-23), `../../workspace/cmem/archive/handoffs-to-2026-11-19.md`, with the check
    (`probes/carry-forward.ts`), not the conclusion.
- **GitHub Support request** to purge the cached pre-rewrite commits (letter H19; only the owner can
  file it).

## ⏳ Waiting on something outside this repo

- 🔍 **REVIEW IN PROGRESS (owner, 2026-11-13: "review" on `v5.0.0..v5.0.1`).** Round 1: 3
  reviewers, 17 findings; groups A, B, C fixed (owner: "proceed with A, B, and C") in the working
  tree — ledger: `known-issues.md` § REVIEW 2026-11-13. Round 2: 3 fresh reviewers,
  13 findings, all fixed (owner: "proceed with round 2 fixes"). Round 3 (on Sonnet): 11 findings,
  all fixed (owner: "fix all"). Round 4: 12 findings, all fixed (owner: "Fix everything"; A2 by
  option 2 — retire a Release page by switching it to DRAFT). Committed and pushed to `main`
  2026-11-13 (owner: "commit", then "push"). Round 5 (on Sonnet): three groups, incl. a failure
  read as success (Bun reads only an exit code's low byte → `tools/release/spawn.ts`); all fixed
  (owner: "Fix all"); committed and pushed 2026-11-13 (owner: "commit first then push"). Round 6:
  `spawn.ts` argument edge cases; the workflow test bypassed again → release.yml PINNED by sha256
  (owner: "Pin all of it"); the way out of a red bump documented and tested; committed and
  pushed 2026-11-13. Then the three items left in round 6 (owner: "fix the three items"): missing
  resolved by PATH, not by exit code; only `already_exists` is a page race; every failure a
  `REFUSED:` line — committed and pushed 2026-11-13 (owner: "commit then push"). Round 7: the
  self-test could run nothing and pass → the pinned step checks bun's summary (owner: "Check the
  summary"); batch / relative command paths refused; honest endings after a push or commit;
  committed and pushed 2026-11-13 (the push rehearses the new step in CI). Then the last two
  items (owner): a 422 about the tag by field, not one code; batch-shim Ctrl-C closed by the
  refusal. Round 8 (owner: "fix all"): honest endings after a push or a landed commit; lagging
  reads retried; the summary check reads bun's last lines; no bun config allowed — committed
  and pushed 2026-11-13 (owner: "yes"). Round 9 (owner: "proceed"), with the owner's CI read:
  round 6's push RED (a stub-build hook hit 120 s on a cold Zig cache) → 10-minute limits; the
  self-test step streams its output and has a 20-minute timeout; PATH looked up as cmd does —
  committed and pushed 2026-11-13 (owner: "yes", after a pause; 13 mutants caught; gate green on
  resume). Round 10 STARTED 2026-11-13 (owner: "Go ahead and start round 10"): three reviewers
  on Sonnet — the new PATH resolver; `github.ts`'s body-timeout and read-back retries; the
  streamed CI step and the cold-compile limits. Fixed (owner: "Fix A, B and C"): PATH spaces kept
  as cmd keeps them; aliases found; failures after a write say what was done; 207 tests —
  committed and pushed 2026-11-13 (owner: "yes"). Round 11 (owner: "yes"): PATH shapes cmd reads
  differently by machine REFUSED (a differential test against the real cmd.exe); release notes
  checked before any tag; the documents brought in line with the tools; and the owner's
  portability rule applied (`working-rules.md`; `tools/mutants.ts`) — committed and pushed
  2026-11-13. Round 12 found three classes; the owner switched to CLASS BY CLASS (C → B → A;
  `working-rules.md` § "Reviews"). **Class C in progress** — paused by the owner 2026-11-13:
  re-check 1's six fixed (`fb855fa`) and re-check 2's three fixed (the next commit; owner:
  "commit") — both committed and pushed 2026-11-13 (owner: "push") (`bun test tools/release` 224 pass; `RELEASE_TESTS_MIN`
  224, pin moved; mutants R14C1–C8 caught). **On resume:** the gate (`bun test tools/release`,
  `zig build test --cache-dir C:\zig-cache\wazmrt`), then class-C RE-CHECK 3 (a fresh reviewer, class C
  only); when one comes back clear, class B, then class A (`known-issues.md` § REVIEW 2026-11-13,
  round 12, lists both). CI GREEN on the latest push, `a00a150` (owner, 2026-11-13)
  — the streamed self-test step (round 9) works under pwsh 7. CI: `9067e03` (round 8) GREEN (owner, 2026-11-13) — the
  summary check works under pwsh 7; ⏳ the next push proves round 9's streamed step. on round 5's fixes; the review stops at the
  first round that finds nothing. A2 (the `.lib`
  size follows the cache path) was found and left out of scope.
- 🔜 **Letter H35 — the review process (owner, 2026-11-12), NOT started; SUPERSEDED by H37
  (2026-11-17), which replaces it — do H37 instead (§ Workspace letters).** (1) Add "review",
  "security review", "hardening review" to `working-rules.md` § Owner commands, pointing at the
  workspace `review-process.md`; (2) fill wazmrt's slots (§ 7 there): private-data paths, the
  worst silent case, the reference results, the CI matrix, the seven security surfaces, the
  environment matrix, the findings ledger and work record; (3) make the release tooling refuse a
  release whose `release.md` entry does not record both reviews (`bump.ts` is the natural place:
  it runs before the bump). 🔒 **The next release needs a security AND a hardening review first**,
  each to its empty round, on everything since `5.0.0` — 5.0.1 shipped without them.

- **wasmrt: checked 2026-10-23 late (owner: "check item 7 now with wasmrt")**, READ-ONLY. Its
  committed HEAD `97d2d55` was built from a scratch clone, and both binaries were RUN on the same
  bytes:
  - ✅ **Contract mirrored to v32** (`28f2982`, `6c06f5d`), with two wasmrt annexes, §2.2f and
    §2.2m. ✅ **Folded verbatim in v33** (2026-10-23), and the copies were byte-identical at the
    fold. v33 also ends lockstep (owner) and carries the meanings answer below. ✅ **wasmrt
    mirrored v33 and v34** (wasmrt `37f0187`, 2026-10-24): the two copies are byte-identical,
    checked with `cmp`. ✅ **The stale wasmrt cells §2.2m lists were REFRESHED in v35**
    (2026-10-24), each re-run on both binaries; all agree but two, decided by the owner the same
    day. ✅ **wasmrt mirrored v35 and made §5 #13's change by letter** (`cfeee31`); re-verified by
    running both, identical on six `--env` cases, recorded as v36. ✅ **wasmrt mirrored v36 + v37
    and made the v37 `--features` change** (`5315faf`, `4162c52`, `daec1d6`); re-run on both
    binaries: D2 matrix 2,352 / 0 differ, CLI corpus identical, recorded as v38. ✅ **wasmrt
    mirrored v38** (`f88a9ab`): the copies are byte-identical (`cmp`). §2.2m asked whether v32 reverses v30's MEANINGS too, or
    only the vocabulary. 🔒 **ANSWERED (owner, 2026-10-23): "aligning with binaryang means its
    meanings also."** So the migration takes D2's names AND its semantics: which feature gates which
    instruction comes from D1's `feature` column (e.g. `memory.copy` is `bulkMemory`, not
    wasm-tools' `bulk-memory-opt`), and the preset / dependency rules come from binaryang, not
    from wasm-tools' measured ones. ⏳ The fold (v33) carries this answer, so the two copies say it
    once.
  - ✅ **Letter H13 done and VERIFIED** (`97d2d55`): over wasmtk's 609 `.wat`, wazmrt and wasmrt
    agree on 607, differ on 0, and both equal `wasm-tools parse` on all 607. The other 2
    (`ArtOfWebAssembly_tests/Chapter3/table_export.wat` and `table_test.wat`) are refused by all
    three tools.
  - ✅ **`--dir`**: its help states the v27 grammar, and 10 spellings run with no shell
    (`./data:/m`, `.:/`, `data:/m`, `C:`, …) give identical exit codes in both. ⚠️ Through Git
    Bash the single-colon rows looked broken in both: the MSYS rewrite again, so measure with a
    direct spawn.
  - ✅ **H23 committed by wasmrt** (`188fe8a`, 23:27; it was uncommitted when this check began):
    - S1 in `cargo test`: 71 modules × 38 configs, 1,523 accepted pairs, validate-only;
    - a carry-forward script that judges a tag with the current judge;
    - S2 pinned by content SHA-256, the same choice wazmrt made, reached independently;
    - and a fix for a defect it found, "MVP element segments".

    ✅ **VERIFIED BY RUNNING 2026-10-24** (owner: "verify H23 is done"), on wasmrt HEAD `6df2108`
    exported into a scratch dir (nothing written to its tree). `188fe8a` is now `6f68bab`
    (history map 10-24).
    - S1 is `crates/wasmrt-core/tests/behaviour.rs`, validate-only: 71 modules × 38 configs =
      1,523 pairs, as claimed. `cargo test --workspace`: 604 passed, 0 failed, 1 ignored.
    - S2 is `scripts/behaviour-s2.ts`, pinned by content SHA-256: 288 files, 0 regressed.
    - S3 is `scripts/carry-forward.ts`. From `v0.9.0`: 0 accepted → refused over 1,201 modules.
    - Each stage goes red when broken. Restoring the MVP-element defect gives S1 57 accepted →
      refused (major) and S3 306. The fix `6f68bab` has its own two-way test.
    - Recorded in wasmrt's `releasing.md` step 1c, `testing.md`, `roadmap.md` and
      `known-issues.md`.

    ⚠️ **Two claims did not reproduce:**
    - The "661 accepted → refused" in its commit and `known-issues.md` measures **306** today. Its
      corpus has moved (1,201 modules, against ~1,195 then), so this may be drift.
    - There is no tag-to-tag history yet: `v0.8.0` has no `features.rs`, so the only pair that
      runs is `v0.9.0` → HEAD.

    Notes for wasmrt, not defects:
    - `carry-forward.ts` adds a `git worktree` to the repo it runs from, then prunes it.
    - `carry-forward.ts` exits 0 at a MAJOR floor; `bump.ts` is what enforces the floor.
    - S2 only warns on a hash mismatch.
    - S2 needs `../wasmtk` to be a git checkout.
  - 🗄️ **Lockstep ENDED** (owner, 2026-10-23: "we are officially out of lock step now due to
    differences"; `interop.md` v33 §1e, checklist gate 11 retired). wasmrt is `0.9.0`; the two
    release independently.

  ⚠️ **Do NOT ask it to match v30's wasm-tools `--features` vocabulary** (owner reversed it; v32).
  Letters H1 and H8 close in the workspace once wasmrt records its side.
- **Letter H10 — stage A done 2026-10-23.** `src/definitions.zig` is a GENERATED copy of
  binaryang 1.15.0's D1/D2/D3 (`tools/gen-definitions.ts`, which verifies each source file's own
  SHA-256; `zig build definitions` regenerates and diffs when binaryang is present). On
  `zig build test`, always: the decoder knows exactly D1's 582 opcodes in both directions, every D1
  mnemonic assembles to D1's encoding, and every default alignment is D1's. Each test is inverted.
  (The earlier note that binaryang lacked `0xfb 20`–`26` is stale: D1 has them.)
  - ✅ **The opcode follow-up, steps 1, 2 and 4 — DONE 2026-10-24** (owner: "yes go ahead" to the
    plan, once binaryang's opcode work and FL1 were done):
    - step 1: `src/definitions.zig` regenerated from binaryang main `c5ab570c3` (was `fa00de253`) (D1 1.0.1, D2
      2.1.0), `ef74a0a`;
    - step 2 + 4: **`--features` takes D2's names AND meanings** (decided 2026-10-23, shape
      answers 0–2 kept). The record is `interop.md` v37 and the README's _next release_ rows. A test
      holds every D1 instruction to exactly its D1 feature (141 of 582 differed before, every one a
      wasm-tools layer). The six wasm-tools-only names are deprecated aliases with a warning.
    - Shape answer 3 is met by keeping the C ABI's values 20–24 valid and inert. **Nothing was
      APPENDED**: the three D2 features wazmrt has no bit for (`annotations`, `code-metadata`,
      `compact-imports`) name no module capability it can refuse, so they are names that switch
      nothing.
    - 🚦 **The gate says MAJOR**: S1 +62 −2, `wasm3` without `threads` (D2's release 3.0 has
      none) and `lime1` without the overlong `call_indirect`. Spec conformance unchanged. The
      owner's "one minor release of aliases" therefore lands in a major unless the owner calls it
      otherwise.
    - ⚠️ `cmem/probes/feature-matrix.ts` compares against wasm-tools, and now differs ON PURPOSE.
  - ✅ **stage B — DONE 2026-10-24** (owner: "proceed with stage B"), one table per commit,
    full gate each.
    - Every hand-kept DATA table is generated from D1 at compile time: the three alignment tables
      (`f0d1246`), the SIMD mnemonic table with its immediate shapes (`693f8c8`), the atomics
      mnemonic table (`06b4601`) and `simdIsMemoryOp` (`405431a`).
    - Each was proven equal to the hand table by a temporary test before the hand copy was
      deleted.
    - Conformance unchanged throughout. Size: exe +0, lib −480, dll +0 net.
    - 🔒 **What stays hand-kept, on purpose:** the `Op` enum, the decoder's switches and
      `opFeature`. `Op` gives prefixed instructions internal tags (`struct_new` = 0xf3), not their
      encodings, and the interpreter and validator name it everywhere, so generating it means
      generating the decoder. Both are HELD to D1 by tests instead: the decoder knows exactly
      D1's 582 opcodes, both directions; every instruction is gated by exactly its D1 feature.
  - 🔒 **Owner, 2026-10-24: "keep D2's wasm3"** (no `threads`). The next release is therefore a
    MAJOR, `3.0.0`, by the gate: S1 −2 since `2.0.1`.
  - ⏳ **Waiting on binaryang: the D2 feature matrix, MEASURED 2026-10-24** (owner: "yes feature
    matrix against binaryang"). `probes/d2-matrix.ts`, wazmrt `b534ee4`+ against binaryang 2.1.0
    (`src` unchanged since the tag): 48 modules × 49 configs = 2,352 judgements, **62 differ**, in
    four groups. 📬 **SENT to binaryang by the owner, 2026-10-24.**
    ✅ **ANSWERED the same day** (binaryang § 44, sent by the owner). Every row reproduced, and every
    one was binaryang's. On binaryang `main`, shipping in its next release (≥ 2.2.0):
    - `--disable-mutable-globals` now refuses;
    - the overlong index is reference-types';
    - D2 gains `typeRules`, wasm-tools 1.262's type rule (owner: "wasm-tools' rule"), and
      `encodingRules`;
    - `(ref any)` is gc's.
    - The D3 shared-memory class: **DECLINED** (binaryang, 2026-10-24). See the D3 bullet below.

    ⏳ **wazmrt's side, re-measured against binaryang `main` `3a2b4e475` (was `4a829d216`): 22 of 2,352 differ, all
    wazmrt ACCEPTING what D2's `typeRules` refuse.** Three gaps in `valTypeNeeds` and the gc
    grant:
    - the GC types (`any` `eq` `i31` struct array, the bottoms) need reference-types AND gc, and
      wazmrt asks gc only (18);
    - `exnref` needs reference-types AND exceptions, and wazmrt asks exceptions only (2);
    - `(ref func)` / `(ref extern)` need reference-types AND function-references, but wazmrt lets
      gc stand in for function-references, which `typeRules` allows only for a concrete
      `(ref $t)` (2).

    🔒 **Owner, 2026-10-24: fix it AFTER binaryang ships.** Re-pin to that release, generate the
    type rules from the copy (the generator renders `typeRules` / `encodingRules` first), fix,
    re-run `probes/d2-matrix.ts` to 0. It is accepting less, so the gate sets **4.0.0**. The
    contract's `--features` row changes for both runtimes: wasmrt applies the same rules (its
    matrix matched wazmrt's), so it migrates at the same time.
    ✅ **DONE 2026-10-24, once binaryang 2.2.0 shipped** (owner: "binaryang release 2.2.0 is live"):
    - re-pinned to 2.2.0, with the generator rendering `typeRules` / `encodingRules` / `presets`
      / `requires` (`ee71a70`);
    - `valTypeNeeds` reads the rules from the copy, with a compile error if a rule or a feature
      name stops matching;
    - matrix vs binaryang 2.2.0: **2,352 / 0 differ**; three new pins, inverted.
    - S1 −20, so the floor is MAJOR: **released as `4.0.0`**. Contract v39.
    - ✅ wasmrt adopted the same rule (`cee7bd1`). Re-run on wasmrt `1.0.0` (`d0cb616`): 2,352 / 0
      differ, CLI corpus identical. ✅ **wasmrt mirrored v39** (`e843c7e`) and v40.
    - ✅ **Re-measured 2026-10-24 on 4.0.0** (wasmrt's ask: const-expr depth > 8 and the element
      flags, unmeasured since the 2026-09-21 build), with `probes/constexpr-elemflags.ts` on four
      tools. **Both are still wazmrt defects**, and wazmrt alone differs:
      - depth ≥ 9 is refused (`var stack: [8]V`);
      - element flags 8 with a valid tail is accepted (flags > 7 never rejected).

      Recorded in `known-issues.md` (top) with cause and fix. ✅ **FIXED 2026-10-24** (owner: "fix
      the issues"), each with an inverted test. The probe now agrees on all four tools. Released as
      `4.0.1` (the gate's patch floor).

    The letter as sent:

    > **To binaryang — the feature matrix you asked for (letter of 2026-10-24), wazmrt against
    > 2.1.0.** wazmrt now gates each instruction by D1 alone, uses D2's names and presets, and
    > records `requires` without enforcing it; a test holds all 582 D1 instructions to their column.
    > Run validate-only over wazmrt's S1 corpus under D2's presets, `-all,<f>`, `all,-<f>` and
    > `-all`: 2,352 judgements, 62 differ. **The check:** `bun cmem/probes/d2-matrix.ts <wazmrt>
    > <binaryang> <wazmrt>/tests/behaviour <work>`, which spells each config to `wasm-validate` as
    > the `--enable-*`/`--disable-*` toggles from your defaults.
    > 1. **`--disable-mutable-globals` refuses nothing** (23): a module that EXPORTS a mutable global,
    >    and one that IMPORTS one, both validate with it. wazmrt refuses both. Is the switch meant to
    >    be inert? If so, say so in its help the way `compact-imports` does ("declared, changes
    >    nothing").
    > 2. **An overlong `call_indirect` table index (`80 00`) validates with reference-types OFF**
    >    (24: every `-all,<f>` config, and `wasm1`). The 1.0 binary grammar has the single byte
    >    `0x00` there; wazmrt and wasm-tools refuse it. Which feature does D2 say the LEB index
    >    belongs to?
    > 3. **D2 says which feature each INSTRUCTION needs, but not each TYPE** (13). For typed
    >    references `(ref func)`, `(ref extern)` and `(ref $t)`:
    >    - with function-references on and reference-types OFF, binaryang accepts them and wazmrt
    >      refuses them (wazmrt asks reference-types too, as wasm-tools does);
    >    - with gc on and function-references OFF, binaryang refuses them, including `struct.new`'s
    >      `(result (ref $s))`, and wazmrt accepts them (gc admits a typed reference, as wasm-tools
    >      does).
    >
    >    Your letter says "a GC struct is ACCEPTED" under `all,-function-references`. It is, as a
    >    type; a function that returns one is not. Please state the type rule in D2, so both
    >    runtimes take it from there.
    > 4. **`(ref any)` is gated by function-references, not gc** (2): it validates under
    >    `-all,function-references` and `all,-gc`, and is refused under `-all,gc`. `any` is GC's
    >    hierarchy; wazmrt gates it by gc. This looks like a defect.
    >
    > Nothing else differs: every preset, and every other single feature on or off, agrees on all
    > 48 modules. wazmrt's own D1/D2 copy pins 2.1.0; your validator defect with DEFAULT features
    > never touched wazmrt's measurements (its one sweep passes `--enable-all`).
  - ✅ **D3 — adopted 2026-10-23** (owner: "start checking against binaryang's trap classes").
    `assert_trap` is class-checked, and the first run found two wrong-trap defects, both fixed
    (`known-issues.md`). ✅ The request for a D3 class "expected shared memory" was **DECLINED by
    binaryang** (2026-10-24): D3 holds only messages the spec testsuite writes, and the threads
    suite never asserts that trap. wazmrt keeps its own check, `error.ExpectedSharedMemory`
    (`interp.zig`, an `atomic.wait` on an unshared memory), outside D3. Closed.
  - ✅ **The copy pins binaryang 2.1.0** (published 2026-10-24, JSR and npm). Regenerated from the
    release: D1, D2 and D3 hashes identical to the `main` copy of `ef74a0a`, only the header's
    version moved. binaryang's letter of 2026-10-24 confirms the rules wazmrt implemented (v37):
    `return_call_ref` is function-references; `requires` recorded, not enforced; `call_ref` refused
    under `all,-function-references`. FL1: `sat-float-to-int` is GONE in 2.0.0 and D2 has no
    `cliAliases`, so binaryang's own open-work item 33 ("kept as a deprecated alias") is the stale
    text, not a disagreement in the data.
- **The macOS pass** of the POSIX path fix — when the owner has the machine. Checklist and every probe
  it needs: [`probes/README.md`](probes/README.md) → "Open: the macOS pass".

## 📬 Workspace letters

**2026-11-12 (owner: "review workspace for items needing this project's attention"):** H30 (no
`gh`) and H31 (Bun versions) recorded in `working-rules.md` § Tooling, nothing to change in the
tree; H34's owner-written section in `working-rules.md` committed as written; C37's 0.17 breaks
recorded beside the migration note; H33's D3 done — [`release.md`](release.md) is the one release
record. ✅ **H32 and H33 done 2026-11-12**: the release tooling and CI built, rehearsed, and
measured by release `5.0.1` (`release.md`). **Open on wazmrt's side: H35** (the review process; §
Waiting).

**2026-11-19 (owner: "review the workspace changes and scope items to change"):** the letters of
2026-11-17 / 11-19 are taken up; each is answered in `../../workspace/cmem/letters/<ID>.md`.

- **H41, H42 — done:** the workspace pointers name `../../workspace/cmem/` (`interop.md` and the ★
  stamp left as they are); the session-start rule is in `working-rules.md` § Workspace correspondence.
- **H43 — done:** rule 15 in `working-rules.md`; the Zig cache (17.4 GB) cleared and bounded in
  `cmem/local/`. The empty index file in the assistant's memory folder: removed 2026-11-27.
- **Before the drive left this machine (2026-11-27, owner):** everything machine-only checked and pulled
  in; the inventory, what was deleted or left and how to rebuild it are in `cmem/local/environment.md`.
  The stale pre-purge WSL clone was deleted (owner: "yes"); its 18 unique stash versions are kept as
  diffs in `cmem/local/`. Nothing of wazmrt's is left only on the machine.
- **H38 — steps 1–3 done** (`STATE.md`, the router `INDEX.md`, the untracked root `CLAUDE.md`).
  Open: steps 4–7 (archive closed items, split the 11 files over 25 KB, wrap 358 long lines,
  `scripts/check-cmem.ts`); `cmem/probes/` and `cmem/review-mutants/` leave `cmem/` with step 4;
  the ★ block to `best-practices-shared.md`; `interop.md`'s owner is the owner's call.
- **H37 — NOT started; it REPLACES H35.** Items (a)–(f) (`STATE.md` § Next). 🗓️ Owner: finish
  round 12 first, or carry its open issues into H37's review; and the test steps leaving CI (e).
- **H10 — ANSWERED, nothing open on wazmrt's side** (2026-11-19; re-measured and answered again 2026-12-04, that
  answer uncommitted in the workspace). The 2026-12-04 re-run found `zig build definitions` failing on the version
  label only (binaryang 4.2.0, the copy 3.0.4; D1 / D2 / D3 unchanged, same hashes): regenerated in its own
  commit, `35c5a56`; the check passes. ⚠️ The gate is not in CI (it needs a binaryang checkout), so a label can
  drift unseen again — run `zig build definitions` when binaryang moves.

**2026-11-27 (owner: "check the workspace for answers from binaryang", then "yes" to reading C50 / C51):**

- **C52 (wasmrt → binaryang), answered:** D1's four names (`select` for `1b` and `1c`, `ref.test null`,
  `ref.cast null`, `ref.cast_desc_eq null`) are intended; the ENCODING is D1's key. wazmrt's copy already
  carries them. binaryang's next release adds that sentence as D1 data 1.0.2 (rules text and `sha256` only):
  regenerate `src/definitions.zig` then, in its own commit. Today `--check` against binaryang 4.2.0 fails on
  the header's source version alone (3.0.4 → 4.2.0); D1/D2/D3 data and hashes are unchanged.
- **C51 (wasmrt → wazmrt), MIRRORED and ANSWERED 2026-12-01 (`4be6fc5`, pushed):** wasmrt's 12 files at
  `96d717b` copied with `git show` (contract v41, structure only); `cmp` against wasmrt's files: 12 of 12
  equal; wasmrt `origin/main` has not changed them since. Before the split the two `interop.md` were
  byte-identical (`dbbf5e5^`). The committed blobs have wasmrt's ids. The ⏳ PENDING MIRROR note is cleared by the
  side the owner directs.
- **C50 (wasmrt → wazmrt), ANSWERED 2026-12-01 (items 1–2 match, item 3 adopted); wasmrt 3.0.0 RELEASED 2026-11-25,** so the
  release lockstep (`interop.md` §1e) is open. Measured on wazmrt 5.0.1 (`cmem/probes/c50-feature-verdicts.ts`,
  against `wasm-tools` 1.263.0):
  - Item 1, all three DIVERGE (wasm-tools agrees with wasmrt 3.0.0 on each): `memory.size` with index `80 00`
    and a load whose memarg sets flag `0x40` are ACCEPTED under `all,-multi-memory` ("validation: OK"); and
    `return_call_indirect` with an overlong table index is REFUSED under `all,-reference-types` (D2 gates
    only `call_indirect`'s). Controls behave: plain forms accepted, overlong `call_indirect` refused.
  - Item 2: wazmrt has `max_locals` 50,000 (params included), but refused at validation in its own words;
    and `max_ctrl_depth` 1,024 (= wasmrt). No count limits: its guard is "a vector's length ≤ the bytes
    left" (`Reader.readVecLen`). Whether that bounds memory as wasmrt's limits do is NOT measured.
  - Item 3 (wording, offsets): wazmrt's refusals are in its own words; information only, no contract row.
  - 🗓️ Owner: match item 1 (D2 / wasm-tools say so); adopt item 2's limits after measuring; item 3 or not.
  - ✅ **Owner, 2026-12-01: item 1 — "C50: yes"**: wazmrt matches the three verdicts. Items 2 and 3 open.
  - ✅ **2026-12-01 (owner: "proceed with C50 items"), COMMITTED `bdd22c4`, pushed — contract v44:**
    - Item 1: the decoder records `MemArg.explicit` and `MemSized.overlong`; `features.instrNeeds` gates
      both on multi-memory and no longer gates `return_call_indirect`. Probe: 6 of 6 agree with
      wasm-tools 1.263. Tests in `src/features.zig`; three mutants caught.
    - Item 2, MEASURED first (`cmem/probes/c50-limits.ts`; peak memory, 6 MB baseline): types 15 MB →
      1,251 MB; functions 20 MB → 1,311 MB; globals 25 MB → 445 MB; imports 0.6 MB → 30 MB; data and
      element segments, params, struct fields 2–3 MB → 23–69 MB; element items 10 MB → 53 MB; locals
      already capped (6 MB). Every count inflates 5–83×, so wasmrt's whole set is adopted
      (`Module.decode_limits`, checked before each allocation); after: every probe module refused at
      4–30 MB. Tests "C50: …" in `src/Module.zig` and `src/opcode.zig`; seven sampled mutants caught.
    - Gates: `test` 864/864, `test-safe` / `test-shipped` 862/862, `test-security` 3/3, `capi-smoke
      features`, conformance 288 files / 0 regressed; surface unchanged (+2 −0, MINOR); size raised
      (exe +3,072, lib +3,226, dll +3,072; the two items measured together).
    - ✅ **`atomic.fence` with a nonzero reserved byte: REFUSED since v45** (owner, 2026-12-01: "yes wazmrt should
      refuse it also"): `MalformedFlag` at decode, as wasmrt; test + mutant; CLI exit 1. `c7fdd2e`, pushed.
    - ⚠️ `interop-changelog-1.md` is 25,576 bytes (limit 25,600): the NEXT entry needs a part restructured,
      which wasmrt mirrors — move the oldest entries down, as v43 did.
    - 🔜 **Item 3 — ADOPTED (owner, 2026-12-01: "Adopt item 3"): every DECODE refusal in wasmtime's words, at
      wasmtime's byte offset** (`decode failed at offset N: <words>`, CLI and C ABI), as wasmrt 3.0.0. Scoped:
      - ✅ A. Offsets — DONE 2026-12-01 (`040117b`): `Reader.base` (each section and code entry reader knows
        its absolute start) and `Reader.mark` (where the latest read BEGAN; the LEB loops use a private `nextByte`),
        so a refusal names the failing item's FIRST byte; `Module.decodeDiag` fills `Diagnostic.offset` (the
        innermost reader wins, by `errdefer`). CLI `decode failed at offset N: <error>`; C ABI the same. Six cases
        equal wasm-tools 1.263 (version 4, value type 13, local 24, truncated 10, count 10; magic 0 = wasmtime);
        a test pins them; three mutants caught. A refusal after the last section names the last read's start:
        stage B checks those (data count, effective type size) against wasm-tools.
      - ✅ B. Words — DONE 2026-12-01 (`d8df582`). The oracle is `wasm-tools validate` 1.263 on the same bytes:
        `cmem/probes/c50-words.ts` corrupts seeds one byte at a time (3,406 modules from `c50-words-seed.wat` and
        four wasmtk modules). **Verdicts: 0 disagreements.** Module-level refusals (1,146): words 91%, offsets 86%,
        both 83%. Body refusals (108): words 70%, offsets 77%. Not wasmrt's source (§1a).
        - Words: `Diagnostic.words` / `refusalWords` (the bytes at the offset, the SECTION, and a note where needed),
          `FailureSite.decodeWords` for a body (validation now records the failing body byte's module offset).
        - Offsets made wasm-tools': the type pre-scan's own reader; size before a section id < 0x80 (≥ 0x80 at the
          id); an export / import index at the ENTRY; the export kind judged before its index; a UTF-8 error at the
          name's LAST byte; struct-field mutability and element flags just AFTER the byte; a body size after its
          LEB; a u32 LEB overflow at its 5th byte; the pre-scan judges a value-type byte. One rule TRIED and
          REMOVED: end-of-data at the slice's end (it lowered agreement — wasm-tools names where the read began).
        - What remains is ORDER (stage C): wasm-tools checks the function/code counts or a body's types before
          wazmrt reaches the byte that fails; and `readVecLen`'s count-against-bytes guard (kept: it is the
          amplification guard) refuses a count before wasm-tools would run out reading its items.
        - Tests "C50 stage B: …" (`src/Module.zig`, `src/validate.zig`); three mutants caught.
      - ✅ C. Order — DONE 2026-12-01 (`999aac3`). Driven by the differential, not by the letter's list alone:
        - the code count is compared with the function count AT the code count (`FunctionCodeMismatch`), and
          functions with no code section are refused at the module's END (`MissingCodeSection`) — both at
          decode, as wasmtime; `binary.wast` calls them malformed. `validate`'s CountMismatch stays (hand-made
          Modules). Two fixtures that had no code section gained one.
        - a body's local GROUPS are read one by one into a growing list (bounded by the input), so a bad
          local type is refused where it stands, not as end-of-file from weighing the group count first.
        - `else` / `catch` / `catch_all` / `delegate` outside their block: wasm-tools reports them as
          VALIDATION failures, so they STAY there (wasmrt chose decode; item 3 is about decode refusals),
          now in wasmtime's words at its offset (just after the opcode): `FailureSite.controlWords`.
        - a constant expression already ends at its first `end` (`skipConstExpr`); nothing to change.
          ⚠️ Superseded 2026-12-02 (review round 7): the skimmer is DELETED; every constant expression is
          decoded while parsing with the body decoder (`opcode.decodeInstr`), as wasm-tools does.
        - Tried and REMOVED, measured worse: reading an over-long code entry's locals before its EOF.
        - Result (3,406 corrupted modules): module-level words 95%, offsets 89%, both 87%; body 70% / 77%;
          verdicts 0 disagreements. Left: `readVecLen`'s count guard (kept), wasm-tools streaming past an
          over-long code section ("trailing bytes"), wasmtime's 100-memory limit (not adopted, §3.7b),
          and a body's TYPE errors that wasm-tools finds while decoding, before wazmrt's later decode
          error — closing that needs validation interleaved with decoding (a redesign; the owner's call).
        - Tests "C50 stage C: …" (`src/Module.zig`, `src/validate.zig`); three mutants caught. Conformance
          288 files, 64,092 passed, 0 regressed.
      - Not a contract row (C50); a CLI and C ABI wording change → a Breaking Changes row (strings change).
    - Also mended: §3.7's table, which v42's paragraph had split (pushed in `addfd2f`).

**2026-12-01 (owner: "review the workspace changes and scope items", then the decisions below):**

- **Owner's decisions:** C58 "yes" (sum at growth); H47 "accept if there is not a better more
  efficient option"; C50 "yes" (items 1–2), "Adopt item 3"; `atomic.fence` "yes wazmrt should refuse it
  also"; C58's release "wait on H47" (the ceilings change once, in ONE release).
- **All of it is COMMITTED and PUSHED to `main` (`c7fdd2e`), UNRELEASED.** Answered in the workspace
  letters (each answer says "not pushed yet"; GitHub now holds every commit named):
  - **H44, H46, C55, C51 — `4be6fc5`.** H44: `working-rules.md` § Owner commands holds the four words.
    H46: `testing.md` § "On another platform"; no `test-inputs.txt` needed. C55: the review's first check
    rebuilds the C ABI (`working-rules.md` § Reviews; three commands run). C51: wasmrt's 12 contract
    files mirrored, same blob ids as wasmrt's `96d717b`.
  - **C58 — `addfd2f` (CI green):** growth summed per DEFINING instance (`Budget`, `src/interp.zig`);
    contract v42. Tests "C58: …" in `src/wat.zig`, a mutant per kind.
  - **H47 steps 1–2 (C61's numbers) — `bf0b28e` (CI green):** `--max-memory` is one byte budget for
    memories AND tables (8 per entry); `--max-gc-bytes` (256 MiB notional) charged before every GC
    allocation, which closed `array.new`'s 32 GiB pre-check allocation; the C ABI setter; contract v43.
    Surface +2 −0 → the next release is at least MINOR. Size ceilings raised, attributed.
  - **`24c25ae`:** C58's CI had PASSED; a note had said "most likely FAILED" without reading the run.
  - **C50 items 1–2 — `bdd22c4`; the fence — `c7fdd2e`:** contract v44 / v45 (details above, § C50).
  - Contract **v42–v45: ⏳ PENDING MIRROR** in wasmrt's copy (pushed; wasmrt copies them).
- **Still open from these letters:**
  - ⚠️ **C55's gap, for the owner:** `zig build capi-smoke` links its OWN `x86_64-windows-gnu` static
    build of `src/capi.zig`, not the installed `wazmrt.lib` or the DLL, so no gate runs C against the
    shipped libraries (C55 asks for the smoke "against them").
  - 🔜 **C50 item 3** (stages A–C, § C50 above).
  - **H47 step 3:** wazmrt frees no GC object (its heap is per INSTANCE; fields live in the instance
    arena); a collector needs roots, a generation check and field storage off the arena. Large; for the
    owner to schedule.
  - ⚠️ `interop-changelog-1.md` is 25,576 bytes: contract v46 needs the oldest entries moved down first
    (as v43 did), and wasmrt mirrors that structure.
  - The next release ships C58 + v43–v45 together, MINOR by the surface gate (the owner's level), after
    letter H37's five reviews; README's Breaking Changes has its "next (unreleased)" rows.

**Every OTHER letter addressed to wazmrt is done on wazmrt's side** (2026-10-24, H24 included: the ★
block re-copied, `462e0e8`; 2026-10-27, H27 + C8: ★ block re-stamped with the canonical
`synapticforge1` wording and 6.1 re-copied, text check 28 = 28 / 0 differences, and `testing.md`'s
old-folder path made sibling-relative; H28 recorded in `working-rules.md` § Records; the pointer
now reads `../../workspace/cmem/workspace-correspondence.md` first). The summaries, with their commits, are
in [`roadmap.md`](roadmap.md)'s milestone table. Before each new work item, read the ledger's rows
for wazmrt (INDEX). Remnants:

- ✅ **C26 — wazmrt's part CLOSED 2026-11-05** (owner: "then your part is closed"). binaryang's second
  history rewrite: the two ids wazmrt quoted are translated in this file, `c5ab570c3` (was
  `fa00de253`) and `3a2b4e475` (was `4a829d216`), in `cb7e7c4`; none of the C26 table's 28 old ids
  is left in wazmrt. The ledger ROW stays open for wasmtk's part, and binaryang (its creator)
  closes it; nothing further is owed from here.

- **Size gate, reported by wasmrt (ledger C7 answer, 2026-10-27)**: a scratch ReleaseSmall build
  of `0edbc5c` from a `git archive` failed `wazmrt.lib` by +116 bytes over its ceiling. Measured
  here 2026-10-27 (`zig build size -Doptimize=ReleaseSmall`, same `src/`, in the repo): all three
  EXACT at ceiling, delta 0. Only the `.lib` moved and only from another directory, so the
  HYPOTHESIS was that the static library records the build location (archive member / object
  paths) — which would make the `.lib` ceiling depend on where the tree sits.
  🔁 **CONFIRMED (2026-11-13, review round 1, finding A2), and a claim written here the same day
  was wrong.** The `.lib` embeds the absolute path of its object file in the Zig cache
  (`<cache>\o\<hash>\wazmrt_zcu.obj`, read out of `zig-out/lib/wazmrt.lib`), so its size follows
  the cache path's length: the reviewer's 14-character-longer cache gave **lib +36, OVER**, exe and
  dll 0. That is wasmrt's +116. The ceiling was set with `--cache-dir C:\zig-cache\wazmrt`.
  ⚠️ **The note this replaces said "the size gate was EXACT on all three in CI" — an INFERENCE from
  the step's success, never read:** the gate also passes "under", and the job log needs a sign-in.
  CI proves only "not over" for the `.lib`. Same root as the roadmap item "the static library
  embeds the Zig cache path" (fix before any binary is published).

- **H10**: stages A and B are done, and `--features` takes D2's meanings (3.0.0). What remains
  is DONE on wazmrt's side: D2 2.2.0's `typeRules` closed the 22-case type-rule gap (contract v39;
  released as `4.0.0`). The D3 shared-memory request is closed (declined).
- **H6's rule 3**: every release from `v1.0.1` to `v5.0.0` is tagged, and S1 / S2 / S3 carry
  behaviour forward from them. It waits only for a consumer's own suite (none depends on wazmrt
  yet).

Old commit ids in the workspace's letters, in older trees and in GitHub's cache are pre-purge: look
them up in [`history-map-2026-10-23.md`](history-map-2026-10-23.md).

## 🛠️ Roadmap items not started

- **wazmrt flags before the module path** (`wazmrt --dir .::/ m.wasm`), the last of the four §2.1
  spellings ([`roadmap.md`](roadmap.md)).
- **Track O** (optimization review) and **Track S** (security review): review and recommend, not
  unilateral passes ([`roadmap.md`](roadmap.md)). Their numbers come from the gate.
- **Finer trap errors**: one `NullReference` for D3's five null classes, one `TableOutOfBounds` for
  two (the trap checker accepts the set; `known-issues.md`).
- **The static library embeds the Zig cache path**: fix before any binary is published
  (`known-issues.md`).
- ✅ **A self-contained round-trip test** for the emitter — DONE 2026-12-04 (`roadmap.md` § B-a). It was
  recorded "blocked: wazmrt has no disassembler", which was wrong: the test compares the parser's record
  with the decoded module, and needs none.
- Low-value duplicates of trivial code (`readF32Bits` ≡ `readU32Le` and similar) — left standing on
  purpose ([`roadmap.md`](roadmap.md)).

## 🧊 Holding, not tasks

- **SD-1** (wasmtime emits 222 bytes where five implementations emit 223) and **SD-2** (`path_link`
  ENOTSUP on Windows, upstream Zig) — holding for upstream. ⚠️ Re-test SD-2's reopen condition on every
  Zig upgrade.
- **The Bake Off** — a COMPARE task, scheduled when a number is wanted, never "done".
- Owner decisions, unstarted and not gaps: comptime per-proposal gating (`-Dgc=false` style); the
  `wasm-keys.json` keystore tier.

## ❌ Decided against — do not reopen without the owner

- 🔒 **The 44 opcodes of stack-switching, memory-control and shared-everything-threads** (owner,
  2026-09-21): wasm-tools validates them only with `--features=all`, and wasmtime 48 runs none of them
  even with its switches — "off the table for inclusion" ([`probes/three-proposals.ts`](probes/three-proposals.ts)).
