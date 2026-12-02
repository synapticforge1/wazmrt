# Releasing & Versioning

How wazmrt is versioned. **Set by the owner 2026-08-19**, together with the four review tracks in
[`roadmap.md`](roadmap.md). This file is the authority on the number; `roadmap.md` is the authority on
what earns it.

---

## 🔖 THE VERSION IS `5.0.1` — released 2026-11-12 by CI (`5.0.0` 2026-10-24; `4.0.1`, `4.0.0`, `3.0.0` and `2.0.1` the same day; `2.0.0` and `1.0.4` 2026-10-23; `1.0.3` and `1.0.2` 2026-09-21; Track H was `1.0.1`, 2026-08-19). It was SET to `1.0.0` before the first track, on purpose

> 📦 **The per-version records moved to [`release.md`](release.md) § "Release History"** (2026-11-12;
> owner D3, workspace letter H33: every project records releases in ONE place, newest first). This
> file keeps the rules: the number, the gate, the checklist.

> 🗄️ **Lockstep ENDED 2026-10-23** (owner: "officially out of lock step now due to differences";
> gate 11). Kept as it was recorded:
> 🤝 **LOCKSTEP ENGAGES WHEN wasmrt REACHES `1.0.1` (owner, 2026-09-21)**, and from then neither
> runtime releases alone (`interop.md` §1e, gate 11 below). 🔒 **`1.0.2` ships BEFORE that** (owner,
> same day), under the ordinary checklist. ⚠️ *A same-day draft said wazmrt must hold at `1.0.1` so the
> numbers would match. That was an inference, not a decision, and it is withdrawn.*

wazmrt was `0.1.0` from 2026-07-02 until today, which had stopped being true long before it was changed.
What `1.0.0` asserts is **complete on wazmrt's own terms**, and every clause of that is already measured,
not aspirational:

| claim | evidence, as of 2026-08-18 |
| --- | --- |
| every in-scope proposal implemented | Tracks F, P, D, L, A all complete; memory64 was the last unimplemented one, 2026-07-27 |
| conformance at its ceiling | **284 files · 63,934 passed · 0 failed · 0 skipped · 0 unrun**, and the baseline file is **EMPTY** |
| the suite is green | 758/758 unit · `test-safe` 758/758 · `test-security` 3/3 · `features` all four combinations |
| the artifacts are pinned | exe 990,208 · lib 1,053,320 · dll 900,608 — all three EXACT against `tools/size-ceilings.txt` |
| self-owned, zero dependencies | `third_party/` holds no code, `.dependencies` is empty, binaries import only `ntdll`/`KERNEL32` |
| the C ABI is stable | `abi_version() == 2`, header and library pinned together by a test |

🎯 **Why before the tracks and not after them.** A hardening pass, a bug hunt, an optimization review and
a security review are all **reviews of finished code**. Their value comes from the code under them being
done — `design-decisions.md` states the rule directly (*"prove the concept BEFORE hardening"*), and a
review of code that is still moving audits something that will not ship. Numbering these reviews `0.x`
would say the runtime is incomplete when every gate says it is not; numbering them `1.0.x` says exactly
what is happening — **a complete runtime being made harder, smaller, faster and more defensible.**

⚠️ **This is not a claim that nothing is left.** SD-1 and SD-2 are open and holding for upstream, and the
Bake Off is a compare task that can never be "done". Neither is a gap in wazmrt; see `INDEX.md`.

---

## 📐 THE NUMBER — Semantic Versioning 2.0.0, and the GATE sets the floor (owner, 2026-09-20; adopted 2026-10-23, letter H6)

🔒 **Plain SemVer 2.0.0: no digit cap, no carry** (`../../workspace/cmem/layout-and-packaging.md` § "Versioning",
binding on every repo). The owner's reason: it pulls the repos together, and it is what every registry
requires.

| release contains | bump | resets |
| --- | --- | --- |
| fixes only, nothing added, nothing broken | `+0.0.1` | — |
| a new capability, backward compatible | `+0.1.0` | patch → 0 |
| anything backward-incompatible (the four kinds below) | `+1.0.0` | minor, patch → 0 |

- **Components are unbounded**: `1.0.9` is followed by `1.0.10` or `1.1.0`, never `2.0.0` unless something
  broke. **The major IS the break signal**; the README's **⚠️ Breaking Changes** table is the migration guide.
- **"Backward compatible" is a gate result, never a judgment** — `zig build surface` (`tools/surface.zig`,
  the next section). It refuses a bump below the floor the surface diff demands.

🗄️ **RETIRED 2026-10-23: the single-digit odometer** (owner, 2026-08-19 → superseded 2026-09-20). It
said every component stops at `9` and rolls into the one on its left (`1.0.9` → `1.1.0`, `1.9.9` → `2.0.0`),
so a major line held exactly 100 releases. The workspace retired every repo's odometer the same day,
because a carry into a new major tells every caret consumer "this broke" when nothing did. Its one
surviving rule — *a breaking change takes the next major immediately* — is SemVer's own.

## 🚦 THE COMPATIBILITY GATE — `zig build surface` (2026-10-23, letter H6)

`tools/surface.zig` (a build-step tool, so Zig: owner, 2026-10-23) generates the PUBLIC SURFACE from
the sources, never by hand:

| kind | read from | one line per |
| --- | --- | --- |
| `c` | `include/wazmrt.h` | prototype, typedef, `#define` (incl. `WAZMRT_ABI_VERSION`); enum MEMBER with its ordinal, since C integers are frozen |
| `zig` | `src/root.zig` | `pub` declaration (signature, not body) |
| `cli` | `wazmrt --help`, run by the build | usage shape, flag definition, subcommand shape (descriptions excluded; `argv[0]` → `wazmrt`) |
| `beh` | `tools/behaviour.zig` over `tests/behaviour/` (S1) | module ACCEPTED under one `--features` config |
| `run` | `tools/cli_behaviour.zig`: the built exe over `tests/cli/cases.txt` (2026-10-24) | command line ACCEPTED, with its exit code (host exit 1–9 = refused = no line) |

🔒 **`run` — the gate covers the CLI's BEHAVIOUR** (owner, 2026-10-24: *"the gate should cover the
CLI"*). `2.0.1` refused `--pins missing.txt` and `--env A`, which `2.0.0` ran, and the gate said
patch: `cli` saw only the help text's syntax. Now each case of `tests/cli/cases.txt` (56 command
lines over the run modes, subcommands, positions, `--env`, `--dir`, the ceilings, `--features` and
verification) is run against the built exe; an accepted one is a line with its exit code, so
accepted → refused or a changed exit code is a MAJOR. ✅ **Inverted by replay:** `v2.0.0` built in
a worktree and run through the corpus differs from `2.0.1` by exactly five lines, all removals or
changes (`--env =x`, `--env A`, `--env A=1 --env A=2`, and the two missing-`--pins` cases), so the
floor would have been major. `2.0.1`'s `released.txt` gained its 34 `run` lines by the BOOTSTRAP
path, honest because `src`, `include` and `build.zig.zon` are unchanged since the `v2.0.1` tag.
🎁 The same corpus run against wasmrt (`cfeee31`) gives identical verdicts on all 56, so it is a
swappability check too.

Two committed snapshots in `tools/surface/`, and three rules:

1. **`current.txt` must equal the sources' surface, or `zig build test` is RED.** An intended change is
   re-baselined **in its own commit with the reason**: `zig build surface -Dsurface=update`.
2. **`released.txt` (`# released-as: X.Y.Z`) is the last release's surface; the diff against it is the
   FLOOR**: anything removed or changed → major, additions only → minor, nothing → patch. Once
   `root.version` moves past `released-as`, a bump below the floor (or one that does not reset the lower
   components) is refused, with the lines that set the floor.
3. **After the release commit, record it**: `zig build surface -Dsurface=release`, its own commit.

✅ **Inverted 2026-10-23** in a throwaway clone (results in the commit that added it): a removed export,
an added export, an appended enum member, two swapped enum members, `WAZMRT_ABI_VERSION` 2 → 3, a
renamed CLI flag, a removed `pub` decl, a non-resetting bump and a backwards version each go red for
their own reason; re-indenting the header and rewording a help description do not.

⚠️ **What the gate CANNOT see, said plainly:**
- **Kind 4, "accepting less"** (below) is behaviour, not surface. Until rule 3 can run, the person
  bumping classifies it against the list below, and the Breaking Changes row is mandatory.
- **A change INSIDE a re-exported Zig module** (`root.zig` re-exports whole files); only the
  declarations in `root.zig` itself are diffed.
- **Parseable output text.** Exit codes are seen for the command lines in `tests/cli/cases.txt`
  (`run`, 2026-10-24), and only for those: a flag or a case the corpus lacks is not watched. What a
  command PRINTS is not recorded; the `interop.md` contract rows carry output text for the runtimes.
- **Rule 3, "the previous tag's tests pass against the new `src/`"**: the tags exist since
  2026-10-23 (`v1.0.1`–`v1.0.3`), but the rule does not apply AS WRITTEN. wazmrt's tests are Zig
  inline `test` blocks INSIDE `src/`, so a tag's tests cannot run against another commit's code.
  The equivalent is **behaviour carried forward from the tag**, SCOPED below. Consumers' suites wait
  for a consumer: none depends on wazmrt yet (the `1.0.2` decision).

### 🔁 Rule 3 as behaviour carried forward — SCOPED 2026-10-23 (owner: "scope the spec-test fixtures carrying forward")

**The idea:** the surface gate diffs what a consumer can NAME; this diffs what a consumer can
RELY ON. At each release, record the released binary's VERDICTS over a fixed corpus; before the
next bump, the new binary's verdicts are diffed against them and the floor rises to match:

| verdict change since the released snapshot | floor |
| --- | --- |
| refused → accepted (accepting more) | minor |
| **accepted → refused (accepting LESS, kind 4)** | **major** |
| ran → different exit code or output | classified by hand: a listed fix, or major |
| no change | patch |

**Measured on real history before proposing it** (a one-time probe, 2026-10-23): the three tags
were rebuilt in throwaway worktrees, and each exe matched its recorded release size to the byte
(`v1.0.2` 1,022,976, `v1.0.3` 1,027,584), so a snapshot can be taken from a tag after the fact.
Every module of wasmtk's corpus (1,189) was then judged under `default` / `mvp` / `wasm1` /
`wasm2`:

- **`v1.0.2` → `v1.0.3`: 1,549 changed verdicts.**
  - 1,522 were refused → accepted, as the new presets and fixes came in.
  - **13 modules (24 rows with their `.wat`) were accepted → refused under `mvp`, every one for
    `mutable_global`**: exactly the rule-4 change `1.0.3` shipped as a patch. The check would
    have caught it, and it flagged nothing unexplained.
  - 3 were an exit code 1 → 3.
- **`v1.0.3` → HEAD: 0 changed verdicts**, consistent with the surface floor (patch). The two trap
  fixes are runtime-only.
- The spec corpus's per-file summaries did not move in either step.

**What the probe also showed, which a design has to answer:**
1. **`wazmrt <module>` RUNS a module that has `_start`** (511 of the corpus's 584 `.wasm`), so a
   "verdict" mixed validation with execution. The exit-1→3 cases were a WASI program
   (`18_DenoExitNonZero`) refused in `v1.0.2` for an unknown preset and RUN in `v1.0.3`, exiting
   3 on purpose. A validation verdict needs a validate-only path.
2. **The corpus is not ours to pin.** wasmtk's modules are 332 MB, and only 160 of the 1,189 are
   tracked in wasmtk's git; the rest are its gitignored build output. Its spec corpus (288
   `.wast`, 77 MB) is fully tracked, so it can be pinned by a wasmtk commit. wazmrt itself
   tracks 10 fixtures.

**The proposed stages** (each its own commit, inverted before trusted):

- **S1: the in-repo snapshot, runnable on any clone.** A build-step tool (Zig, by the owner's
  ruling) links the library and asks decode + validate, never run, under each preset and each
  single feature. The corpus is the minimal per-feature modules that `probes/feature-matrix.ts`
  already generates (one per feature, plus the minimal pairs and per-instruction cases; the matrix
  that found `mvp` ≠ `wasm1`), plus the repo's own fixtures. `tools/behaviour/released.txt` holds
  the snapshot, with `released-as`, beside the surface snapshot. Its floor joins
  `zig build surface`'s (the higher wins), on `zig build test`. Bootstrapped from `v1.0.3` by
  building the tag, and inverted by replaying `v1.0.2` → `v1.0.3`, which must report the
  `mutable_global` refusals.
- **S2: the spec corpus, pinned.** Per-file pass / fail / skip of `wazmrt wast` over wasmtk's
  `testsuite-main` at a recorded wasmtk commit and file-list hash, compared on the intersection
  when either side moves. It needs the sibling checkout, so it is a release-checklist step, not
  part of `test`.
- **S3, optional: wasmtk's module corpus by content hash.** Local only, because it cannot be
  pinned. It is the widest net, and the one that ran today. Run outcomes (exit code, stdout hash)
  for deterministic WASI programs only, with an explicit exclusion list for clocks and randomness.

**Owner calls in this scope — DECIDED 2026-10-23:**
- ✅ **S1 and S2 agreed** (owner: "I agree with S1, and S2"), as COMPLEMENTARY layers, not one
  broader than the other. S1 asks whether a module is ACCEPTED, under every preset and single
  feature, without running it. S2 asks whether code RUNS correctly (the spec scripts, at each
  script's own features). Measured: `1.0.3`'s break was caught by S1 and missed by S2.
- ✅ **S3 agreed for testing** (owner: "I agree with S3 on testing"): local-only, a wide net, not a
  binding gate.
- 🔒 **The stages run IN ORDER and STOP at the first one that finds an issue** (owner: "If S1 runs
  and finds issues we will not run S2 or S3 until those issues are resolved and the same for S2").
  Cheapest and narrowest first, and an S1 change would also perturb S2's and S3's results.
  ⚠️ **"Resolved" includes INTENDED**: an issue that is the correct new behaviour (a refusal like
  `1.0.3`'s) is resolved by a deliberate re-baseline in its own commit, with the major version (or
  the owner's explicit call) and the Breaking Changes row it demands. Otherwise an intended break
  would block the later stages forever.

**✅ S1 BUILT 2026-10-23, on `zig build test`.** The accept verdicts are a FOURTH kind of line in
the surface snapshot, `beh <config> accepts <module>`, ACCEPTED modules only. Accepted → refused
removes a line, which the existing rule already reads as MAJOR; refused → accepted adds one, read
as minor. So the snapshots, the re-baseline commands, the floor and the bump refusal are reused,
not written a second time beside them.

- **How it judges:** `tools/behaviour.zig` (a build step, Zig) links a host-built library and asks
  decode + `validateWith` for each module of `tests/behaviour/` (47, from `feature-matrix.ts`)
  under 32 configs: the 7 presets, plus `-all,<feature>` for each of the 25 features. That is
  1,504 judgements, about 7 s including the build. It never runs anything. The CLI's
  `--features` parser moved into `features.zig` so both judge with ONE parser. The move was proven
  by `feature-matrix.ts` byte-identical on the CLI before and after, and nine malformed lists
  identical in text and exit code.
- **Proven equal to the CLI**, both ways: the tool's 198 accepted pairs equal what the `v1.0.3`
  CLI and HEAD's CLI accept for the same 32 × 47. So `released.txt`'s `beh` lines ARE `v1.0.3`'s
  behaviour, and HEAD has changed none of it (floor: patch).
- **Inverted, both directions:**
  - with `mutable_global` dropped from the `wasm1` preset (1.0.3's break class), the build goes
    red naming the lost pairs; re-baselined, `1.0.4` is refused (major) and `2.0.0` accepted;
  - with `mutable_global` added to `mvp`, `1.0.4` is refused (minor) and `1.1.0` accepted.
- **Known limit:** it sees acceptance, not execution: that is S2's job. The corpus is what
  `feature-matrix.ts` built; widening it is a deliberate re-baseline (`tests/behaviour/README.md`).

**✅ S2 BUILT 2026-10-23, inside the conformance step** (checklist step 4). `tools/conformance.zig`
keeps a RELEASE's per-file results in `tools/conformance-released.txt`: one line per `.wast`,
`<sha256 of its bytes> <passed> <failed> <skipped> <path>`, headed `released-as` and the corpus'
file count and list hash.

- **Pinned by CONTENT, not by a wasmtk commit**, so no `git` is needed and it is stronger: only a
  file whose bytes are the release's is compared. A moved corpus is reported (changed / new /
  gone), and compared on the unchanged files.
- **Compared by default** whenever `-Dtestsuite` is given (`-Dreleased=` empty opts out). A file
  that lost passes, gained failures or gained skips regressed SINCE THE RELEASE, and the step
  fails, saying so. `-Drecord-released=true` records after a release, and refuses to record one
  with failures.
- **The baseline is `v1.0.3`'s, proven:** the record's 288 per-file counts equal what the `v1.0.3`
  binary's own runner reports (288/288, built from the tag), and what HEAD's CLI runner reports.
- **Inverted, six cases:**
  1. clean: 288 compared, 0 regressed;
  2. the truncation fix reverted: `conversions.wast` 618 → 602 passed, the step fails;
  3. recording that as a release: refused, record untouched;
  4. a moved corpus (one edited, one removed): 286 compared, the moves named;
  5. a corpus matching nothing: a FAILURE, never a vacuous pass;
  6. a missing record: a failure.
- **What S2 adds while the expected-failure baseline stays EMPTY is mostly the pinning and the
  record**: a regression here also fails the baseline check (case 2 tripped both). It matters
  once a baseline holds known failures, or when the suite moves. Effort, roughly: S1 is a day's
increment, S2 an afternoon on top of S1, and S3 mostly a list of exclusions.

### The ladder from here

| version | what earns it |
| --- | --- |
| **`1.0.0`** | ✅ set 2026-08-19 — the state in the table above |
| **`1.0.1`** | ✅ **Track H** — hardening (shipped 2026-08-19) |
| **`1.0.2`** | ✅ **Track B** — bug hunt + code hygiene (shipped 2026-09-21, with the `--dir` grammar, the POSIX resolver fix and letter H13) |
| **`1.0.3`** | ✅ **fixes for four `1.0.2` defects + legacy EH + wasm-tools' feature vocabulary** (shipped 2026-09-21, owner: "release 1.0.3 now") — the number Track O had reserved |
| **`1.0.4`** | ✅ **two wrong-trap fixes, the first release under SemVer and the compatibility gate** (shipped 2026-10-23, owner: "release 1.0.4"). Its number is the gate's patch floor |
| **`2.0.0`** | ✅ **a 64-bit table needs `memory64`**: accepting less, so the gate's MAJOR floor, taken by the owner ("2.0.0 is fine", shipped 2026-10-23) |
| next | **Track O** — optimization review. 🔒 **Revised when we get there** (owner, 2026-10-23). The number is whatever `zig build surface`'s floor says: `2.0.1` if Track O changes no surface, `2.1.0` if it adds some |
| after | **Track S** — security review, likewise **revised when we get there**. ⚠️ A tightening it finds is kind 4 (accepting less), so expect a MAJOR unless the owner scopes it otherwise |

### What counts as BREAKING — the only thing that takes the next major

The major bump is reserved for changes an existing consumer cannot absorb without editing code. For
wazmrt that surface is concrete and small; `universalWasmLoader-*`, wasmtk and rsxtk are the consumers.

1. **The C ABI in `include/wazmrt.h`** — a removed or renamed export, a changed signature, a changed
   struct/enum layout, or a changed ownership rule for a handle. ⚠️ **This also bumps `abi_version`**
   (currently `2`), which is a **separate number**: a `2.0.0` library does not imply ABI 2, and the two
   have already diverged — ABI 2 shipped while the library still said `0.1.0`.
2. **The Zig public surface** — `src/root.zig`'s exported decls changing incompatibly.
3. **A CLI contract change** — a removed flag or subcommand, or one whose meaning changes under an
   unchanged spelling. Adding a flag is not breaking.
4. **A behavioural change a consumer could be relying on** — a module wazmrt used to accept and now
   refuses, or a different default feature set. ⚠️ Note the asymmetry: *accepting more* is additive;
   **accepting less is breaking**, even when the refusal is the correct behaviour. Track F's enforcement
   work was exactly this shape, and a tightening found by Track S will be too.

**Not breaking:** a bug fix that turns wrong output into right output, a newly accepted proposal, a new C
export, a size or speed change, or anything visible only in the test suite.

---

## 🔢 WHERE THE NUMBER LIVES — four places, and only a grep keeps them honest

`root.version` is the single source of truth *in code*; the rest are copies that nothing checks.

| place | what it is |
| --- | --- |
| `src/root.zig` | `pub const version: [:0]const u8` — **the one truth**; the C ABI returns `root.version.ptr` |
| `build.zig.zon` | `.version` — the package manifest, a hand-kept copy |
| `include/wazmrt.h` | the `/* e.g. "1.0.1" */` example on `wazmrt_version_string` — cosmetic, but embedders read it |
| `cmem/overview.md` | the tree diagram's `v1.0.1` annotation |

✅ **THREE OF THE FOUR ARE NOW PINNED BY A TEST** (2026-09-20, Track B category 5 —
`src/version_agreement.zig`, its own target on `zig build test`). `root.version` is compared against
**`build.zig.zon`** and **`include/wazmrt.h`**, and the header's `#define WAZMRT_ABI_VERSION` against
`abi_version`. A bump that misses one of them is now a red build.

⬜ **The fourth — `cmem/overview.md`'s tree annotation — is deliberately NOT pinned.** It is project
memory rather than public surface, and reaching into `cmem/` from `src/` would make renaming a memory
document a compile error in the runtime. **So step 9 below still applies to that one**, and the grep
is still the way to find it:

```
grep -rn '<old version>' src include build.zig.zon cmem
```

*(This section used to end "adding a pinning test is a legitimate Track B finding" — it was, and this
is it. ⚠️ The paragraph it replaced said "no test asserts these agree", which stayed true for exactly
as long as nobody acted on the note directly underneath it.)*

---

## ✅ PER-RELEASE CHECKLIST (binding)

🆕 **How the steps run since 2026-11-12** (letters H32 / H33; the slot table is `release.md`): the
release notes go into `release.md` § Release History on `main` first; then
**`bun tools/release/bump.ts <level>`** does step 9 (the four places, the surface floor, the bump
commit) and **`bun tools/release/push.ts`** pushes `main`. CI (`.github/workflows/release.yml`) then
re-runs steps 2–7 and the RUN half of step 8 on that commit — conformance from a pinned sparse
clone of wasmtk's corpus; the exe in an empty directory with a reduced `PATH` — and only when they
are green tags it, makes the Release page and builds the tag as a user. **No local tag, ever.**
⚠️ **Step 8's import check (only `ntdll` / `KERNEL32`) is NOT in CI** — it stays a local step
before the bump (🔁 review round 4, C: this paragraph said CI re-ran "steps 2–8"). Step 9a stays a
local commit after the release. The steps below remain the definition of the gate, and are still
run locally before the bump.

Every gate below already exists as a build step; this list adds no machinery, it only says which gates a
version bump requires. ⚠️ **Run with `ZIG_LOCAL_CACHE_DIR` on NTFS** — a `D:` cache is poisoned after
exactly one build. A `D:` cwd is fine since 2026-10-27 (it used to cost 4 unit tests and 2 of the 3
security tests; the symlink fixtures now live in the OS temp dir — `working-rules.md`).

1. **The track's own gate passes**, as written for that track in `roadmap.md`.
2. **`zig build test`, `zig build test-safe` and `zig build test-shipped`** — all three, and **diff the
   OUTPUT counts** against the pre-change baseline. An exit code of 0 does not prove no test was
   dropped. 🆕 **`test-shipped` (added Track H, 2026-08-19) runs the suite under `ReleaseSmall`** — the
   config that is actually distributed, with Zig's safety checks **off**. `test-safe` asks whether any
   input reaches a bad cast or index; `test-shipped` asks whether the **shipped** build behaves the
   same, and a miscompile or optimizer-exposed UB appears there and nowhere else.
3. **`zig build test-security`** — 3/3. A **skip here is a failure** (`WAZMRT_SECURITY_STRICT=1`).
4. **`zig build conformance -Dtestsuite=… -Dbaseline=…`** — locally, `-Dtestsuite` is the spec
   corpus in a checkout of `wasmtk` (`<wasmtk>/tests/module/wasm_wast/testsuite-main`; CI fetches
   the same folder pinned by commit and tree, `release.yml` — round 12: the local need was unsaid) —
   and read **four** numbers: passed, failed,
   skipped, **and the count of files with failures or errors**. 🔒 **The baseline file is EMPTY and stays
   empty.** A line added there to make a release green is the failure mode that file invites.
5. **`zig build features`** — all four `-Dwat`/`-Dwasi` combinations compile.
6. **`zig build size -Doptimize=small`** (`ReleaseSmall` before Zig 0.17) — all three ceilings EXACT. A release that moves a byte
   says so, with the reason, in the commit that moves it (`tools/size-ceilings.txt`).
7. **`zig build capi-smoke`** — the ABI-2 symbol and smoke gate.
8. **The shipped binary is STANDALONE** — copy `wazmrt.exe` to an empty directory, run it with a reduced
   `PATH`, and confirm it prints the new version; its imports must be only `ntdll`/`KERNEL32`. ⚠️ Not a
   formality: wasmrt's CLI silently needed a toolchain DLL for weeks while every dev-box test passed.
9. **Bump the four places**, then grep for the old string. 🆕 **Then `zig build surface`** (also part of
   `zig build test`): it must accept the new number against `tools/surface/released.txt`'s floor. A
   refusal is answered by a bigger bump, never by editing a snapshot. **The real order** (🔁 review
   round 3, C6 — the round-2 text hid the retry): the level is the owner's, and whether a release
   breaks anything is first SEEN when `bump.ts` runs the surface gate. So: (1) the owner's level;
   (2) run `bun tools/release/bump.ts <level>`; (3) if the gate refuses the level, `bump.ts` has
   already restored the four files — merge the **⚠️ Breaking Changes** row (`README.md`) and the
   bigger level's notes to `main` in their own commit, then (4) run `bump.ts` again with the bigger
   level. A release known to be breaking beforehand lands its row before step (2). The bump commit
   is the four places and nothing else (workspace U2; `push.ts` refuses a fifth file).
   *🔁 2026-11-13 (round 2, B4): this once said the row went "in the same commit" as the bump.*
9a. 🆕 **Only after CI's run is read back GREEN** (the tag peels to the bump commit, the page exists,
   the read-back passed — the same condition as step 10's second commit, and in that order: 9a's
   commit first, then step 10's; 🔁 review round 4, C: the order was implicit, and a baseline
   recorded before a red run would bake an unreleased surface in) — **and held back on a red run**
   until the fix is released — **in its own commit: `zig build surface -Dsurface=release`** and
   **`zig build conformance -Dtestsuite=… -Dbaseline=… -Drecord-released=true`**, which record the
   released surface (S1 included) and the released per-file conformance results (S2) as the next
   release's baselines. 🔒 **Order (owner): S1 (`surface`, inside `test`) → S2 (step 4) → S3 (the
   local wide net, `cmem/probes/carry-forward.ts`). Stop at the first that finds an issue until it is
   resolved; an INTENDED change is resolved by a deliberate re-baseline with the major it demands.**
10. **Memory, in two commits around the release** (🔁 review round 3, C6: the round-2 text had memory
    say "released" before CI had passed):
    - **BEFORE the bump, with the release notes:** `release.md`'s entry (its summary is the Release
      page), `testing.md`'s score, this file's ladder. Nothing here claims the release happened.
      🔒 **The entry's exact shape** (`github.ts` `releaseNotes`): a heading line exactly
      ``### `X.Y.Z` `` or that followed by a space (` — …`); then the summary — every non-blank
      line up to the first blank line, blank lines right after the heading skipped, ending early at
      a line starting `>` (column 0) or a heading. Write it as ONE plain paragraph: the summary is
      the top of the Release page. Enforced (review 2026-12-01, R12-B7/B4/B5): a line starting as a
      list item, table row, fence or HTML is refused, so is any further text before the `>` block or
      the next heading (it would be left off the page), and so is a summary over 1,000 characters
      (`SUMMARY_MAX`); CRLF line ends read the same as LF. `bump.ts` refuses a bump without it, `push.ts` refuses a bump
      commit without it, and CI's "Is this a release?" fails `checks` without it — all BEFORE any
      tag (review round 11: CI used to read it only after making the tag, which then had no page).
    - **AFTER CI's run is read back** (the tag peels to the bump commit, the page exists, the
      read-back passed), in a memory commit of its own, as 9a is: the run's record in `release.md`,
      `roadmap.md`'s row, and `open-work.md`'s Status line saying it is released (the only one —
      letter H3, 2026-09-21). A red run means this commit is not made (U12):
      - a FLAKE (the same commit would pass): re-run the failed jobs;
      - a REAL defect in the bump commit's code: a fix pushed on top is NOT a release (CI releases
        only the commit titled `bump to vX.Y.Z` — review round 5, C1), and `bump.ts` refuses while
        that version is untagged. 🔒 **The way out (review round 6): `git revert` the bump commit**
        (the version returns to the released one), land the fix, then run steps 9–10 again — the
        new bump commit has the released parent `push.ts` requires.
    🆕 **How these local commits reach GitHub** (review round 11: unsaid): with a plain
    `git push origin main` — `push.ts` pushes only a `bump to vX.Y.Z` commit. A push to `main` runs
    `checks` (a rehearsal) and is not a release, since only the bump commit is. Commits made
    between `origin/main` and a bump go up WITH the bump (CI checks HEAD, which holds them).
    A doc pass scheduled for anything else "after the release" is a doc pass that does not happen.

### 🆕 What the release tools refuse, and need (review rounds 11–12)

How a run ENDS: a refusal is one `REFUSED:` line (exit 1) — except `bump.ts` with no or a wrong
level (a usage line, exit 2); a second Ctrl-C during `bump.ts` (it restores the files, exit 130);
a restore that did not work (`RESTORE FAILED — …` with the fix by hand); and, in `push.ts` after
the push has run, `PUSH ATTEMPTED, then: …` or `ALERT: origin's tags changed …` (never `REFUSED`).

- **`bump.ts`** needs the network: it reads `origin` with `git ls-remote` (it does not fetch), and
  `origin` must hold the tag of the version it bumps FROM (`vX.Y.Z` of the current `src/root.zig`;
  bumping an unreleased version would skip a number). It reads `src/root.zig`, `cmem/release.md` and
  the four places from the working tree. It refuses: no level or a wrong one; a dirty
  tree (untracked files count); any branch but `main`; `src/root.zig` without its version line; a
  missing or MISSHAPEN release-notes entry
  for the NEW version (the shape: step 10); a place whose old version does not occur exactly once;
  `zig` not on PATH; a failing `zig build test`; a place that did not move cleanly; a failing
  `git commit` (unless the commit was in fact made — then it says so and is done); an interrupt.
  Any failure after the first write restores the four files and says whether that worked.
- **`push.ts`** needs the network: it runs `git fetch origin` and `git ls-remote`. `origin` must
  hold the tag of the PARENT version (the one bumped from) and must NOT hold the new version's tag.
  `--dry-run` runs every guard — the whole `zig build test` gate included — and pushes nothing.
  It refuses: a dirty tree; not on `main`; `origin/main` not an ancestor; HEAD's `src/root.zig`
  without its version line; HEAD not the bump commit `bump to vX.Y.Z`; the parent's `src/root.zig`
  missing or without its version line; a version not ONE level up from the parent's; the parent
  version never released, or its released commit not in the history; the bump commit with no
  `cmem/release.md`, or its entry missing or misshapen; a bump commit that is not EXACTLY the four
  version edits (a fifth file, a changed file mode, a place missing from it or its parent, more
  than the version line); the new tag already on `origin` or local; `origin`'s push URL not its
  fetch URL; `zig` not on PATH; a failing gate; HEAD or the tree changed during the gate. It pushes
  the checked commit BY ID; after the push, a failed push or a read-back that disagrees ends in
  `PUSH ATTEMPTED, then: …` naming where `origin/main` is.
- **Every child program on Windows** (`tools/release/spawn.ts`) is resolved from `PATH` before it
  runs, and refused: not found on PATH (`<name>: not found on PATH`); a PATH shape cmd.exe reads
  differently by machine or from Node — an entry with leading or trailing spaces or tabs, an empty
  FIRST entry, a quoted empty entry `""`, an entry ending in `.`, an unclosed quote; a PATHEXT entry
  that is not a plain `.EXT` (spaces, an empty entry — a trailing `;` included —, an inner dot); a
  relative, drive-relative or batch-file (`.cmd` / `.bat`) resolution; a resolved file whose
  extension is not in PATHEXT; a resolved path holding `"` `%` `!`; an argument cmd would change
  (`"` `%` `!`, a line break, a trailing `\`); a command line over 8000 characters; a `cmd.exe`
  that cannot be started (check `ComSpec`).
11. 🗄️ **RETIRED 2026-10-23** (owner: *"we are officially out of lock step now due to differences"*;
    `interop.md` v33, §1e). wazmrt releases on its own checklist. The contract stays the shared
    reference, and a coordination pass is still the right move before a change to an in-scope row,
    but it no longer blocks a release. The gate as it stood:
    🤝 **THE LOCKSTEP GATE — once wasmrt reaches `1.0.1`** (owner, 2026-09-21; `interop.md` §1e).
    From that point neither runtime releases alone, and **two things must be true before the bump**:
    the **coordination pass** has run in full (`interop.md` §1b — compare copies, diff every in-scope
    row, **verify by running both on the same bytes**), and the **contract mirror is current**, meaning
    `interop.md` is identical in both trees. ⚠️ **Until wasmrt reaches `1.0.1` this gate is NOT armed**
    — it is listed now so that arming it is a one-line state change rather than a remembered intention.
    🔒 **Before then wazmrt releases on its own:** `1.0.2` ships ahead of wasmrt's `1.0.1` (owner,
    2026-09-21).

## What this project deliberately does NOT have

No `CHANGELOG.md`, no root `ROADMAP.md`, and no publish step — wazmrt is not on a registry and its
consumers build from source. `README.md` is the only public-facing doc and it carries **no version
string** (checked 2026-08-19), which is why it is absent from the four-places table. If wazmrt is ever
published, the release process grows a publish step and this section is where it goes.
