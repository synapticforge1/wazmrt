# Known Issues — deferred fixes + their surfacing conditions

Findings from the **2026-07-09 code audit** ("look for code issues") that were **reported but not
fixed** — each is safe *today* but will bite a specific future integration. The point of this file is
the **"Surfaces when"** field: before starting one of those integrations, grep this file for the
milestone and fix the listed items first.

The audit's *fixed* items are in git (commit `67eb427` — table-export index, instantiation-path leaks,
`parseGlobal` OOB, `table.size/grow` `@intCast` panic, dead `ExportNotFunction`, stale doc comments).
This file tracks only what's left.

Line numbers are hints (they drift) — the function/construct name is the durable anchor.

---

## 🔧 FIXED 2026-12-04 — re-review round 15 of the H37 review (a round-14 regression)

Licensing and privacy empty; basic, hardening and security found the same bug in round 14's device-name fix, each
measuring wasmtime 51 on Windows 11. Tests and mutants: `review-mutants/mutants-r27-round15.json` 6/6, r26
re-pointed 6/6, r22–r25 20/20. Full record: `review-issues.md` § round 15.

- **Round 14's rule lost output silently** (R15-1): it took ANY extension as the device, so `wat -o nul.wasm`,
  `pin --db nul.db` and `sign … nul.wasm` reported success and wrote nothing — and `keygen --out nul` (`nul.key`)
  said "wrote private key" and lost it; `con.txt` / `COM1.txt` were refused. Round 14 had guessed the Win32 rule.
  Now as MEASURED: only a bare name is a device (trailing dots, spaces and one `:` dropped). `NUL` discards;
  `CON`, `PRN`, `AUX`, `CONIN$`, `CONOUT$`, `COM1`–`9`, `LPT1`–`9`, `COM¹²³`, `LPT¹²³` are refused. Same exit code
  and files as wasmtime on 16 paths, except `CON` / `CONOUT$` (wasmtime writes to the console; wazmrt refuses).
- **`pin --db NUL` said "pinned N module(s) to NUL"** (R15-2): now silent, as wasmtime is.
- Left: Windows 10 reads `NUL.txt` as the device too (not measured here).

---

## 🔧 FIXED 2026-12-04 — re-review round 14 of the H37 review

Licensing, privacy and basic empty; round 13's refusals held. Two findings, both checked against wasmtime 51. Each
has tests and mutants (`review-mutants/mutants-r26-round14.json`, 6 caught; r22–r25 20/20). Full record:
`review-issues.md` § round 14.

- **`pin --db -h` / `--db -x` wrote a DB of that name** (R14-1): rounds 12–13 left it on a guess; measured,
  wasmtime refuses any option value starting with `-` except a lone `-`. Now refused.
- **On Windows, an output path naming a device made a real file of that name** (R14-2; older than the review;
  ⚠️ the extension rule below was WRONG — corrected in round 15):
  `pin --db NUL`, `wat -o`, `keygen --out`, `sign`'s output — a file most Windows tools cannot open or delete.
  wasmtime's `--output NUL` discards. Now `NUL` (any case, any extension) discards; `CON`, `PRN`, `AUX`, `COM1`–`9`,
  `LPT1`–`9` are refused (`deviceOut` in `main.zig`).
- Left: `--help` after an earlier error loses to it (as wasmtime); `keygen --out NUL` says "wrote" though discarded.
- The exe grew 512 bytes; its ceiling RAISED, the reason in `tools/size-ceilings.txt`.

---

## 🔧 FIXED 2026-12-04 — re-review round 13 of the H37 review

Licensing, privacy and basic empty; hardening and security found one bug, security one older. Each fix has a test
case and a mutant (`review-mutants/mutants-r25-round13.json`, 2 caught; r22–r24 18/18). Full record:
`review-issues.md` § round 13.

- **A second `--db` replaced the first, with exit 0** (R13-1): `pin a.wat --db x1.db --db=x2.db` wrote only `x2.db`.
  Now refused, as wasmtime ("cannot be used multiple times").
- **`pin ''` pinned the current directory, with exit 0** (R13-2; older than the review): now refused, as wasmtime.
- Left: `--db=--x`, `--db=-` and `--db -x` write a file of that name (wasmtime's `--output=--x` does the same);
  escape bytes in an argument are echoed raw in error messages (older, cosmetic).

---

## 🔧 FIXED 2026-12-04 — re-review round 12 of the H37 review

Licensing, privacy and basic empty (basic: one cosmetic, a doc comment moved back to `runWasi`); hardening and
security found the same bug. Each fix has a test case and mutants (`review-mutants/mutants-r24-round12.json`, 5
caught; r22/r23 re-pointed for the rewritten loop, 18/18 caught). Full record: `review-issues.md` § round 12.

- **`pin` dropped what it did not know, with exit 0** (R12-1; older than the review): `pin a.wat --dbb z.db`,
  `pin a.wat --db=x.db` and `pin a.wat b.wat` pinned and recorded nothing for the rest. Now, as wasmtime: an unknown
  flag or a second path is refused (exit 1); `--db=<path>`, `--` and `--help` work.
- **An empty `--db` path** (R12-2): refused before any output.
- Left: `pin x --db -` writes a file named `-` (`-` means nothing special to `pin`).
- The exe grew 3,072 bytes; its ceiling RAISED, the reason in `tools/size-ceilings.txt`.

---

## 🔧 FIXED 2026-12-04 — re-review round 11 of the H37 review (cosmetic only)

Four classes empty; two cosmetic fixes, each with a test and mutants (`review-mutants/mutants-r23-round11.json`, 3
caught). Full record: `review-issues.md` § round 11.

- **`proc_exit(256)` printed `(exit 256)` beside a status of 0** (basic F1): the note was gated on the raw code. Now
  `(exit 256: status 0)` (`guestExitStatus`, which gives the note and the status a unit seam).
- **`pin x --db --x` wrote a DB named `--x`** (security, cosmetic): a flag is not a path; refused, as wasmtime does.

---

## 🔧 FIXED 2026-12-04 — re-review round 10 of the H37 review

Each fix has a test and a mutant (`review-mutants/mutants-r22-round10.json`, 10 caught) except two with no unit seam
(the `(exit N)` note's write failure, `wasi`'s export list on stderr), re-run by hand. Full record:
`review-issues.md` § round 10.

- **The CLI's WASI path never ran a module's START function** (basic F1; older than the review): `runWasi` called
  `_start` only, so a `(start …)` function's output never appeared and its `proc_exit` was lost. wasmtime, the
  C ABI and the wast runner run it. Fix: `runStart` first; a `proc_exit` there ends the run with its status.
- **`proc_exit(256)` exited 1** (basic F2): a checked cast with a fallback; §2.3 says `n & 0xff`. Fix: `@truncate`.
- **Round-9 regressions** (hardening H1–H3): a closed stderr turned the guest's status into 1 (the `(exit N)` note's
  write was `try`); a dead stdout made every guest stderr write fail (`fd_write` returned EIO for the OTHER stream's
  flush); the guest's stderr was unbuffered (26× slower through a slow reader). Fixes: the note's error kept, the
  other stream's flush error ignored there, the guest's stderr buffered and flushed by `diagOut`.
- **The round-trip check** (basic F3, F4): four index comparisons had no test; `ref.func` items were compared by
  count. Fix: a tamper per comparison; items compared by function index.
- **`pin`** (basic F5, F6): a trailing `--db` with no path exited 0 and skipped the write — now an error;
  `pin <dir>` exited 0 when it skipped files it could not assemble — now exit 1, the good files still pinned
  (🔒 owner 2026-12-04: align with wasmtime; `wasmtime compile bad.wat` exits 1).

---

## 🔧 FIXED 2026-12-04 — re-review round 9 of the H37 review

Each fix has a test and a mutant (`review-mutants/mutants-r21-round9.json`, 12 caught) except two with no unit seam
(the CLI's own streaming writers, `diagOut`'s flush), re-run by hand. Full record: `review-issues.md` § round 9.

- **Every stdio writer and reader was POSITIONAL** (security F1, hardening F1 / F3): `Io.File.Writer.init` keeps its
  own offset from 0. `wazmrt … >> log` overwrote the log from its first byte (older than the round); `> f 2>&1`
  let stdout and stderr overwrite each other; through the C ABI, instances on a file overwrote each other and the
  host's own output, and two instances read one stdin file from its start. Root cause: std's default writer is
  positional, right for a file the program owns and wrong for a handle it inherits. Fix: `initStreaming`.
- **Merged streams reordered** (hardening F2): stderr flushed before stdout's buffer. Fix: an unbuffered
  diagnostic writer, stdout flushed first; `fd_write` flushes the other stream.
- **`pin` / `sign` / `keygen` exited 0 on failure; `--features` and usage diagnostics on stdout** (basic F1 / F2).
- **The round-trip check compared presence, not indices** (basic F3): a wrong start function passed. Now indices.
- **A double free under allocation failure** in `TypeRegistry.internModule` (hardening F4; older).
- **C ABI: `proc_exit` in a start function was a trap** (hardening F5).

---

## 🔧 FIXED 2026-12-02 — re-review rounds 7 and 8 of the H37 review (`71dda5e`)

Each fix has a test and a mutant (`review-mutants/mutants-r16…r19`, 71 caught). The full record, with every
reproducer and measurement, is the gitignored `review-issues.md` § rounds 7–8. All on `main`, unreleased.

- **`memory.grow` could reach 2^32 one-byte pages** (round 7, hardening): its cap was 2^addr / page_size, one
  past decode's `MemoryType.maxPages`; `memory.size` then panicked in `pagesAsI32`. Root cause: the cap was
  written twice. Fix: grow uses `maxPages`, the one definition.
- **A Git Bash pipe crashed every stdio writer** (round 7, passed on by basic): MSYS opens its pipes for
  ASYNCHRONOUS I/O; Zig std's `File.stdout()` always says synchronous, so a pending write hit `unreachable`.
  Fix: `src/stdio.zig` reads the handle's real mode (`NtQueryInformationFile`).
- **Wrong verdicts under `--features`** (rounds 7–8): no instruction-carried type was gated (block types,
  `select t`, `ref.null`'s heap); a type-index block type did not need multi-value; a non-null `(ref noexn)`
  was gc's (`valTypeNeeds` lacked `.nullexnref_nn`). `select t` accepted internal tag bytes 0x54–0x67.
- **A valid constant expression 17 values deep failed instantiation** (round 8): the evaluator's fixed
  `[16]Value`. Fix: the stack is sized from the expression (each pushing instruction is ≥ 2 bytes).
- **C ABI: a WASI guest's output was never flushed, and `inherit_stdin` was ignored** (round 8, hardening):
  "hi\n" never appeared, 200,000 lines lost the last 4 KiB, every call reported success. Root cause: `Wasi`
  flushes only on `fd_sync`, and the CLI flushes at process exit — a path a library never reaches, so every
  test through the CLI passed. Fix: `WasiState.flush` whenever guest code returns.
- **The CLI exited 0 when its output could not be written, and printed every diagnostic on stdout** (round 8,
  F3; owner: "we need to be able to write the output"): `>&-` and `| head -1` were silent successes, and an
  error was lost exactly when stdout failed. Fix: `outputVerdict` (`Io.File.Writer.err`), `diagOut` (stderr).
  Contract v47.
- **Malformed constant expressions were skimmed, not decoded** (round 7): wasm-tools decodes them while
  parsing; wazmrt's hand-kept skimmer called them validation failures or misread the rest of the section.
  Fix: decoded with the body decoder (`opcode.decodeInstr`), bytes kept. Left by scope: 19 VALIDATION-class
  shapes worded at validation with no offset (verdicts agree).

---

## 🔧 FIXED 2026-12-01 — four defects found while answering wasmrt's letters (C58, C61, C50)

None was found by a wazmrt test; each now has one, held by a mutant. All on `main`, unreleased.

- **Growth ceilings checked ONE object** (C58, found by rsxtk in wasmrt): `memory.grow` / `table.grow`
  compared the growing object alone with the per-instance total, while instantiation summed. Root cause:
  the run-time check was written as "the same budget", but read a different quantity. Fix `addfd2f`.
- **`array.new` / `array.new_default` allocated before any ceiling** (found reading the code for C61):
  a guest-chosen length up to 2^32 − 1 was allocated and FILLED (32 GiB of slots) before `allocObject`
  checked the object count. Root cause: the only GC ceiling counted objects, so it could only run once the
  object existed. Fix `bf0b28e`: notional bytes charged BEFORE the fields are allocated.
- **Decode had no count limits** (C50 item 2): 15 MB of types took 1,251 MB, 20 MB of functions 1,311 MB.
  `readVecLen`'s "length ≤ bytes left" bounds a COUNT by the input, not what each entry costs. Fix `bdd22c4`.
- **`atomic.fence`'s reserved byte was read and ignored** (found writing C50's contract row): a nonzero
  byte decoded as a fence; wasmrt refuses it. Fix `c7fdd2e`. ⚠️ The row was first written "refused, as on
  wasmrt" from memory; reading the decoder showed the opposite.

---

## 🔍 REVIEW 2026-11-13, round 12 — then CLASS BY CLASS (owner: "fix C and retest for that class … then Class B then Class A")

Round 12's three reviewers (`checkPath` measured against cmd.exe; the release-notes checks and the
write messages; the documents and the portability rule) found three classes. 🔒 **The owner changed
the method** (2026-11-13: the open-ended rounds had become "a never ending loop of checks"): fix ONE
class's findings, re-check THAT class only with a fresh reviewer until clear, then the next —
`working-rules.md` § "Reviews". Order: **C → B → A**.

| class | what it is | state |
| --- | --- | --- |
| **C** | tests or evidence tools that do not prove what they claim; documents that do not match the code; project knowledge outside this folder | IN PROGRESS — round 12's C fixed; re-check 1 found six, fixed (committed `fb855fa`); re-check 2 found three minor (the runner passed an EMPTY list; the manifest said "the newest" commit; round 12's three new tests had no kept list), fixed, committed and pushed; **next: re-check 3** |
| **B** | loud: correct work refused, misleading messages | ➡️ OPEN, MOVED 2026-12-01 to the gitignored `review-issues.md` (H37 review; R12-B1…B8) — a trailing `;` in PATHEXT refused (cmd accepts it); the page job's first tag read not lag-retried (says "does not exist" falsely); paths over 260 characters; an over-long summary passing every check then failing after the tag; a CRLF heading read as "no entry"; "Zig ?"; the summary rule not enforced; "a draft is invisible" stated as fact |
| **A** | silent | ➡️ OPEN, MOVED 2026-12-01 to `review-issues.md` (R12-A1): a `D.\` PATH entry runs D's program; the lookup does not |

**Class C, fixed** (`bun test tools/release` 217 → **223**; `RELEASE_TESTS_MIN` 223, the pin moved):
- 🔒 `tools/mutants.ts` could report success falsely: ANY failing exit counted as "caught" — a mutant
  that only broke a module's syntax (bun reports `1 fail` + `1 error`, measured) or a suite already
  red (re-check 1) read as caught. Now: a green BASELINE first (exit 2 otherwise); CAUGHT only with
  ≥1 failing test and no `N error`; ERROR otherwise. Held by `tools/release/mutants.test.ts` and
  mutants R14C1–C4 (`cmem/review-mutants/mutants-r14-c.json`). Its Ctrl-C handler is now reachable
  (an async wait) but ⚠️ NOT proven by a test (a test cannot send a console Ctrl-C on Windows) —
  said so where it used to be claimed.
- Tests added: PATHEXT order, lower case and a duplicate in the DIFFERENTIAL test against the real
  cmd.exe (both modes); a 500 exactly; a bump commit with no `cmem/release.md`.
- Documents: `releasing.md`'s refusal section rewritten — it said `push.ts` needs `origin` to hold the
  CURRENT version's tag; it needs the PARENT's and refuses the new one — with every refusal and
  ending of `bump.ts` / `push.ts` / `spawn.ts`; the release-notes entry's exact shape; the local
  `wasmtk` checkout spec conformance needs; `release.md` U3 / U4; the `bump.ts` / `push.ts` headers.
- Portability: the privacy rule and the review rules copied into `working-rules.md` (their only copy
  was outside the repo); the mutation runner and ALL 54 mutant lists in the repo
  (`cmem/review-mutants/`, with a README and a `manifest.json` — each list's file, tests and
  commit, found by matching every list against every commit; two lists match no committed code).

---

## 🔍 REVIEW 2026-11-13, round 11 — round 10's fixes, and the documents against the tools (owner: "yes")

Three fresh reviewers on Sonnet: the PATH lookup MEASURED against cmd.exe; `github.ts` whole; and
an axis no round had covered — **do `releasing.md` and `release.md` still describe the tools?**
**No wrong tag, page or verdict.** All fixed. `bun test tools/release` 207 → **217**;
`RELEASE_TESTS_MIN` 217, the pin moved (the diff: that one line); 14 mutants, all caught (run by
the committed `tools/mutants.ts`). Committed and pushed 2026-11-13.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | 🔒 imitating cmd.exe is impossible on some PATH shapes | MEASURED: cmd reads the first entry's leading spaces and an empty first entry DIFFERENTLY by machine — the variable `NoDefaultCurrentDirectoryInExePath` (set here, unset on GitHub's runners) flips them, so round 10's rule ran a different program than cmd where it is unset; a quoted empty entry `""` ENDS cmd's search; cmd finds `D.` (Win32 drops the dot), Node does not; spaces in PATHEXT make cmd find nothing; a dangling junction is skipped by cmd. The tools no longer imitate cmd there: `checkPath` REFUSES those shapes by name; on every shape accepted cmd reads PATH alike in both modes; a dangling link is not a program (only an access-denied `stat` — an App Execution Alias — counts) | a DIFFERENTIAL test runs the real cmd.exe on 12 accepted shapes (a quoted `;` folder and a dangling junction among them) with the variable SET and UNSET and requires the same program; the refusals by case; R13S1–S7 |
| **A2** | 🔒 the release notes were read only AFTER the tag | the `release` job reads `cmem/release.md` from the bump commit after `tag` has published the tag: a missing or misshapen entry left a tag with no page and no clean way back. Now checked BEFORE any tag, three times: `bump.ts` (before writing), `push.ts` (the bump commit's own file), and CI's "Is this a release?" (fails `checks`) | cases for each; the CLI end to end from a folder without, then with, the entry; R13K1, R13P1, R13G5 |
| **B** | successful writes the run did not report | the PAGE's own read-back after a 201 (a reset, a 404 — a draft — or an empty body that crashed) now says the page WAS created and to re-run; a 5xx answer to any write says it may have been done (a 4xx does not); a 422 on the tag reads the racing run's tag with lag retried (a lagging 404 said "no such tag exists") | R13G1–G4; cases |
| **C** | the documents | `releasing.md`: the S3 script's path (`cmem/probes/…`); the release-notes entry's exact shape and where it is checked; how the post-release commits reach GitHub (a plain `git push`); a new section listing every refusal and need of the tools (network and `origin`'s tag; push URL; the tag ALERT; `PUSH ATTEMPTED`; `--dry-run` runs the gate; the PATH shapes). `release.md` U7 | the reviewer checked every other claim TRUE |

**Not fixed:** a request that never left (a bad URL, DNS) is still labelled "may have been done"
— harmless, and Bun cannot tell it from one cut off in flight; the all-timeouts worst case can
pass the 15-minute job limit.

🏠 **And the owner's portability rule (2026-11-13, mid-round):** everything about this project lives
in this folder — `working-rules.md` § "Everything about this project lives IN this project folder".
The one fact kept in a per-machine assistant memory (report only on this project) moved into
`working-rules.md`; the mutation runner moved from a session scratchpad to `tools/mutants.ts`
(two fixes on the way: the replacement inserted literally, the file restored on Ctrl-C).

---

## 🔍 REVIEW 2026-11-13, round 10 — round 9's fixes (owner: "Fix A, B and C")

Three fresh reviewers on Sonnet (the PATH resolver, measured against cmd.exe; `github.ts`; the
streamed CI step and the cold-compile limits). **No wrong tag, page or verdict; one way to run a
program cmd itself would skip; failures that hid what had already happened; tests not holding
their guards.** All fixed. `bun test tools/release` 199 → **207**; `RELEASE_TESTS_MIN` 207, the pin
moved (the diff: that one line); 9 mutants, all caught. Committed and pushed 2026-11-13.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A** | 🔒 a different program than cmd.exe would run | measured with stubs against cmd: cmd KEEPS spaces in PATH entries — `X; D;Y`, `D ;X`, `"D" ;X` find nothing in D — so round 9's trim ran D's program where cmd runs a LATER folder's. Spaces now kept, except the first entry's leading ones (cmd ignores those, measured); a PATH that STARTS with an empty entry (`;D`: cmd found nothing, cause not pinned down) is refused instead of guessed | R12S1–S3; padded-entry and empty-start cases |
| **B1** | a real install read as missing | measured: an App Execution Alias (`…\WindowsApps\winget.exe`) is a reparse point `stat` cannot open (EACCES), yet cmd runs it. A non-folder `lstat` sees now counts | R12S4; a case where such an alias exists |
| **B2** | a created tag or page, then a bare read error | a read-back that fails after a write says the tag / page WAS CREATED and that a re-run finishes or reports done (exit 1) | R12G2; three cases |
| **B3** | a write cut off another way, unlabelled | not only a timeout: a reset, a body broken mid-read — any failed WRITE says it may have been done; a read is thrown as it is | R12G1; reset cases for a write and a read |
| **B4** | a new .exe's slow FIRST run under a 5 s limit | each stub is run once inside its setup hook (the first run measured 11.5 s here, likely the antivirus scan) | the hooks; ⚠️ the runner's first-run cost is CI's half |
| **C** | guards no test held; a weak case; a gap | the read-back retry's `$` anchor (now `LAGGING`, with its own cases); both `landed()` cases now require `REFUSED: git commit`; the CLI's end-to-end test kills a hung child, shows its stderr, ignores an inherited proxy, runs from the repo root; a resolved file whose extension is not in PATHEXT (`z.ps1`, opened by file association) is refused | R12G3, R12K1, R12S5; cases |

**Not changed:** a GET that times out gets one try, then the run is red — as before, as the tests
require. 🔁 Round 9's B3 row and A2's 5.1 note are corrected in place.

---

## 🔍 REVIEW 2026-11-13, round 9 — round 8's fixes, and CI read by the owner (owner: "proceed")

Three fresh reviewers on Sonnet (`github.ts`; `push` / `bump` / `spawn`; the workflow's summary
check) — **no wrong tag, page or verdict** — and **two CI facts only the owner could read**: round
6's push went RED in "Release-tool self-tests" (`1 tests failed: (unnamed) [120037.98ms] — a
beforeEach/afterEach hook timed out`), and the round-8 run looked stuck in that step. All fixed.
`bun test tools/release` 185 → **199**; `RELEASE_TESTS_MIN` 199, the pin moved (diff reviewed);
13 mutants, all caught. Committed and pushed 2026-11-13 after the owner's pause (gate green on
resume) — that push's CI run is the first pwsh 7 run of the streamed step.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | 🔒 CI red for correct work: a Zig compile against a COLD cache | CI's self-test step runs before any build, so Zig's cache is empty; the stub builds (and the one real `zig build` case) had 120 s. Measured here, 32 logical processors: a cold `zig cc` of a C stub 12.1 s (it builds the C library first), 0.1 s warm; a Zig-only stub 4 s cold; a windows-latest runner has 4. Every case or hook that waits on a Zig compile now has 10 minutes (`ZIG_COLD_MS`), the reason beside it. The log names no file, so WHICH hook timed out is inferred | the owner's log; the measurements; ⚠️ CI's next run is the proof |
| **A2** | the self-test step was SILENT for minutes (captured whole) | a hang would show nothing until the job's 60 minutes. The output now streams through `Tee-Object` and is kept for the summary check; the step has `timeout-minutes: 20` (held by the structure table) | 5.1: lines stream, `$LASTEXITCODE` survives the pipeline (3 / 0), `$t` holds every line — 🔁 (round 10) measured under `$ErrorActionPreference = 'Continue'`: under `'Stop'` 5.1 THROWS on the first redirected stderr line, pwsh 7 does not; ✅ pwsh 7: CI GREEN on `a00a150` (owner, 2026-11-13) |
| **B1** | a timeout while reading the BODY escaped bare | the body is read under the same handling as the request | R11G1; a case where headers arrive and the body stalls |
| **B2** | the tag read-back retried only an ABSENT ref | a 404 / 5xx inside the peel (the ref or the tag object) is a lagging read too; the last error stands; a non-lag error is not retried | R11G2–G3; four cases |
| **B3** | a quoted PATH entry holding `;` read as missing | measured: cmd.exe finds a program in `"C:\a;b"`. `Bun.which` takes PATH as one `;`-joined string and cannot express that, so the lookup is now our own, as cmd does it: `splitPath` (split outside quotes; outer spaces dropped — 🔁 WRONG, round 10 measured cmd KEEPS them but for the first entry's leading ones; spaces inside quotes kept — cmd finds nothing in `" C:\dir "`), then each folder × each PATHEXT extension in order (`whichWin`) | R11S1–S3; an end-to-end run from a folder named `a;b`. A freshly copied .exe's FIRST run took 11.5 s here (likely the antivirus scan): that case has 60 s |
| **C** | guards no test held | `landed()`'s subject and parent (two cases that move HEAD wrongly during a "failed" commit); the 5xx retry; the page's second tag read; `GITHUB_OUTPUT` appended — now run end to end: the CLI against a local fake GitHub (`Bun.serve`), an earlier step's line kept | R11K1–K2, R11G4–G6 |
| **D** | small | a committed `bunfig.toml.` / `bunfig.toml ` (Windows drops the dot or space at checkout) is caught, the pattern held by its own cases; three leading separators is no UNC path | R11W1, R11S4 |

**Not fixed:** a future test printing a bare "N fail" line AFTER bun's summary would be read as the
summary (nothing prints one; it would be a loud refusal, not a silent pass).

🎓 **The owner's CI log found what nine rounds of review could not**: the reviewers and this
session see only one machine with a warm cache. "CI's half" is not a footnote — it is the only test
of anything that depends on the runner.

---

## 🔍 REVIEW 2026-11-13, round 8 — round 7's fixes and the last two items (owner: "fix all")

Three fresh reviewers on Sonnet (`spawn` / `bump` / `push` / `gate`; the workflow and its new
self-test step; `github.ts` read whole). **No tag or page for an unchecked commit, no failure read
as a pass; endings that still claimed nothing happened, checks no test held, and false failures.**
All fixed. `bun test tools/release` 169 → **185**; `RELEASE_TESTS_MIN` 185, the pin moved with it
(the workflow diff reviewed: the summary check and that value); 11 mutants, all caught. Committed
and pushed 2026-11-13.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | REFUSED after a push (round 7 fixed only the thrown errors) | a failed push and a read-back mismatch still printed `REFUSED:`. Every refusal after `git push` ran now opens `PUSH ATTEMPTED, then:` | R10P1–P2; a case where the tags read BEFORE the push fails still says REFUSED |
| **A2** | REFUSED and a false RESTORE FAILED after a commit that LANDED | git can write the commit and report a failure (a Ctrl-C mid-commit). On a failed `git commit` HEAD is read: a new commit `bump to v<to>` on the old HEAD means the bump is done — no restore, exit 0, said so | R10K1; a case |
| **B1** | guards no test held | the final `git log` guard for a runner that THROWS; where `push.ts` sets its flag; the exact (case-sensitive) tag match in `findRelease`; the subject's trim | R10K2, R10P2, R10G4, R10G5; cases |
| **B2** | the self-test summary could be read wrong | it took the FIRST `N pass` line and could not see past colour codes. Now colour codes are dropped and the LAST pass and fail lines (bun's own summary) are read, fail exactly `0` | by hand on real and crafted captures: real 185 accepted, 186 refused; coloured accepted; a test printing ` 999 pass` / ` 0 fail` before a FAILING summary refused; an early exit refused |
| **B3** | a bun config could hollow the suite unseen | a committed `bunfig.toml` preload could make every test pass with the count unchanged. The commit must hold no `bunfig.toml` / `.bunfig.toml` (`git ls-tree`) | a case (by reasoning: it reads the committed tree) |
| **C1** | a red run for correct work from a lagging read | a read right after a write (the tag, the page) or of a commit just pushed (the subject, the compare) now reads again on 404 / 5xx, 2 + 5 + 10 s, before it counts | R10G1–G2; lag cases for each read; a never-settling read still fails after three retries |
| **C2** | a timed-out write said only "timed out" | it may have been done: the message says so, and that a re-run is safe (each job reads first) | R10G3; read and write cases |
| **C3** | small | `GITHUB_OUTPUT` appended, never rewritten (a failed read dropped earlier outputs) — not seen by a test (the CLI's `main`); a QUOTED PATH entry read as cmd reads it (measured: `Bun.which` ignored it); a path rooted without a drive refused | R10S1–S2; cases |

**Not fixed:** "PUSH ATTEMPTED" when the push process never started (cmd.exe gone) — it errs toward
caution. ✅ **CI's half, read by the owner 2026-11-13: the run for `9067e03` is GREEN** — pwsh 7
runs the self-test step's capture, exit-code check and summary check as written (the 120 s stub
builds also got through on that run; round 9 makes that margin ten minutes).

---

## 🔍 REVIEW 2026-11-13, round 7 — round 6's fixes and the three items (A1: "Check the summary")

Three fresh reviewers on Sonnet (`spawn.ts` + `gate.ts`; the workflow pin; `github.ts` /
`push.ts` / `bump.ts`). **No tag or page for an unchecked commit; five ways a failure or a wrong
program could pass, each needing a planted file or an unusual setup; four misleading endings.** All
fixed. `bun test tools/release` 154 → **164**; 9 mutants, all caught (R8S3 survived first — its
test matched only the message's tail, which the mutant kept; the test now names the command).
Committed and pushed 2026-11-13 — the push is also the CI rehearsal of the new self-test step.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | 🔒 the CI self-test could run NOTHING and pass | RUN by the reviewer: a test file calling `process.exit(0)`, or a `bunfig.toml` preload, ends `bun test tools/release` with exit 0 and no test run — the pin check inside it never runs either; no check INSIDE `bun test` can stop that. **Owner's option: check the summary** — the pinned self-test step keeps the output and throws unless it shows `0 fail` and at least `RELEASE_TESTS_MIN` passes (a pinned workflow value, raised with the tests) | the step's check run by hand (Windows PowerShell 5.1) on real captures: the real suite accepted at 164, refused at 165; an early-exit suite (bun exits 0, prints only its banner) refused. ⚠️ pwsh 7's `2>&1` capture and `$LASTEXITCODE` there are CI's half — rehearsed by the push |
| **A2** | the single-workflow check read the DISK | `RELEASE.yml` beside `release.yml` checks out as ONE file on Windows, but GitHub runs both. The commit's own tree is now listed (`git ls-tree -r HEAD -- .github`): exactly `release.yml` | a case (case-colliding tree by reasoning + the reviewer's run) |
| **A3** | a batch file runs INSIDE our cmd line | RUN: a `.cmd` shim doing `exit 256` ends cmd before the mapping → read as a pass. A resolved `.cmd` / `.bat` is refused (zig, git and bun are `.exe`) | R8S2; an end-to-end case with a real `.cmd` on PATH |
| **A4** | a relative PATH entry ran ANOTHER file | RUN: `Bun.which` resolves `.` against this process's directory, the child ran in another. A non-absolute resolution is refused | R8S1 |
| **A5** | `restore()` could throw past its own message | a runner that throws (cmd.exe gone) skipped RESTORE FAILED and the handler removal. Each git call in the restore is caught as a failed step; the handler is removed in its own `finally` | R8K1; a case |
| **B1** | `push.ts` said REFUSED after a push that may have landed | a read failing after `git push` now says PUSH ATTEMPTED and how to read `origin/main` | R8P1; a case where the push lands |
| **B2** | `bump.ts` said REFUSED after the commit was made | a failing `git log` after the commit only loses the summary line; exit 0 | R8K2; a case |
| **B3** | gate.ts's missing-zig refusal untested | a case: no zig on PATH → exit 2, named, before the frame | R8A1 |
| **B4** | an install path holding `%` / `!` refused generically | still refused (cmd would change it), now naming the resolved path | R8S3 |
| **C** | small | a 422 is a page race only for `already_exists` on `tag_name`; `pathOf` takes the first NON-EMPTY spelling | R8G1, R8S4 |

**Left at first, then closed (owner: "fix the last two items", after the round-7 push; uncommitted):**
- **A tag held by an IMMUTABLE release** — GitHub's 422 for it is unmeasured (no API call made
  here). Which 422s concern the tag is now decided by the FIELD (`tag_name`, any code) or the words
  "immutable release" anywhere in the body; either re-reads the listing, and "done" still needs a
  page for THIS tag. R9G1–G3 (G1 survived first: its case also said "immutable", so a case with a
  bare custom code was added); five cases. `RELEASE_TESTS_MIN` 164 → 169, the pin moved with it.
- **A real Ctrl-C through a batch shim** — closed by A3: a batch target is refused before anything
  runs (an end-to-end case with a real `.cmd` on PATH), so no batch file runs inside our cmd line.

---

## 🔍 REVIEW 2026-11-13, round 6 — round 5's fixes (owner: "then round 6"; B: "Pin all of it")

Three fresh reviewers on Sonnet (`spawn.ts`; `workflow.test.ts` + `release.yml`; `github.ts` /
`push.ts` / `bump.ts`). **The third found nothing silent; the first found one latent silent
alteration; the second found the workflow rule test still bypassable, the fifth round running.**
All fixed. `bun test tools/release` 142 → **148**; 18 new mutants, all caught (workflow 14,
`spawn.ts` 4), plus the second-workflow check inverted by hand. Committed and pushed 2026-11-13.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A** | an argument ALTERED in transit (latent: no caller passes one) | measured with a stub that prints its argv: a TRAILING backslash escapes the closing quote — `C:\dir\` arrives as `C:\dir" next`, two arguments merged. Now refused | R6S1; an end-to-end case |
| **B** | 🔒 the workflow rule test, bypassed again | a line rewriting the value a check compares (`$sha = $h`), a check made unreachable (`if ($false) {…}`), `[Environment]::Exit(0)`, `$(exit 0)`, `(Get-Variable …).Value =`, `set`, `-=`, bash `exec true`, a job's `outputs` / `defaults`, workflow `env` values — all green. **Owner's option: pin all of it** — the test holds release.yml's sha256 (CRLF as LF); ANY edit fails until the pin moves in the same commit, which that commit's review must approve; release.yml must be the only workflow file. The structure tables and rules stay as layers 2 and 3; the header says a crafted edit is caught only by the review of the commit that moves the pin | R6W1–W14 (every bypass the reviewer ran); a stray second workflow file fails (by hand) |
| **C1** | an undocumented dead end | checks red on the bump commit for a REAL defect: a fix on top is not a release (round 5, C1) and `bump.ts` refuses while the version is untagged. The way out — revert the bump, fix, bump again — written in `releasing.md` step 10 and U12 | an end-to-end case runs exactly that and pushes |
| **C2** | a red re-run after a force-push of `main` | intended (round 5, C3) and now said in U12 | 🔁 in place |
| **C3** | `spawn.ts` refused too much; unclear messages | measured: `( ) & \| < > ^` arrive unchanged inside the quotes → allowed (`Program Files (x86)` was refused); a line past cmd's limit refused BY NAME; a cmd.exe that cannot start (`ComSpec`) is said so, not reported as "`zig` is not on PATH" | R6S2–S4; an end-to-end case passes 12 awkward arguments exactly |

**Left at first, then fixed (owner: "fix the three items", after the round-6 push):**
- **A real exit of 9009 (or 127 on Linux) read as "missing".** "Missing" is no longer read from
  any exit code: on Windows the command is RESOLVED first (`Bun.which`, given the PATH the child
  inherits — measured, its default did not see a PATH changed at run time) and cmd is handed the
  absolute path, so a same-named file in the current directory is never run; elsewhere it is the
  spawn's ENOENT. R7S1–S4; end-to-end cases for 9009 / 127 and the current directory.
- **Any 422 from `POST /releases` was read as "another run made the page".** Only GitHub's
  `already_exists` is; any other 422 is a failure even if a page exists. R7G1; three cases.
- **A failed git command left `main` by an error, not a refusal** (the reviewer's "stack trace" was
  not reproduced, but the ending differed from every other refusal). `push.ts` and `bump.ts` now end
  every failure in one `REFUSED:` line. R7P1, R7K1.

🎓 **A rule list cannot hold a language as large as pwsh** — five rounds each found a new spelling.
Pinning the whole file turns "find the bypass" into "get the pin moved past a review", which is
where a deliberate change belongs.

---

## 🔍 REVIEW 2026-11-13, round 5 — round 4's fixes (owner: "proceed"; fixes: "Fix all")

Three fresh reviewers on Sonnet (`github.ts`; `bump.ts` + `push.ts`; `release.yml` +
`workflow.test.ts` + `gate.ts`). **Findings in three groups; none tagged or released a wrong commit
in the normal flow, but two could turn a FAILURE GREEN.** All fixed. `bun test tools/release`
111 → **142**; 60 mutants, all caught (workflow 32, `github.ts` 9, `spawn.ts` 7, `push.ts` 6,
`bump.ts` 4, `gate.ts` 2). Committed and pushed 2026-11-13.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | 🔒 **a child's failure read as success** — Bun reads only the LOW BYTE of an exit code | measured (Bun 1.4.4, Windows 11): `process.exit(256 \| 512 \| 0xC0000100)` exits 0, and `spawnSync`, `spawn` and `Bun.spawn` alike read a child's 256 as **0** (PowerShell sees 256) and `STATUS_CONTROL_C_EXIT` as **58** — so `bump.ts`'s check for zig's Ctrl-C exit could NEVER match (round 4's `childInterrupted`). The reviewer found the `gate.ts` half; the class was every child of these tools. New `tools/release/spawn.ts`: on Windows each child runs through `cmd.exe`, which reads the whole code and maps it — 0 → 0, Ctrl-C → 130, not found → 127, any other → 1 (58 = cmd itself ended by Ctrl-C); an argument cmd would read as syntax is REFUSED. `gate.ts`, `bump.ts`, `push.ts` use it; `gate.ts`'s own exit maps a zero low byte to 1 | `spawn.test.ts` runs a real stub exe exiting 256 / 512 / 0xC0000100 / 0xC000013A through the real runner; `gate.test.ts` end to end with a stub zig exiting 256 and 512; `scripts.test.ts` runs `bump.ts` with a REAL stub zig ending in Ctrl-C. R5S1–S7, R5A1–A2 |
| **A2** | the workflow rule test did not hold the workflow | `continue-on-error`, `if: false`, `if: always()`, a dropped `needs` or timeout, a deleted step, a hash / HEAD / tree check turned into `Write-Host` — all passed. Now held EXACTLY: top-level keys and triggers; each job's runs-on / needs / if / timeout and allowed keys; each job's steps by name and order, their `if`, `env` and allowed keys; every CHECK line by its exact text, and every line that throws or verifies must be on that list. Plus: braced `${…}` overrides, the `variable:` drive, any `-ErrorAction` spelling, session-state APIs, Invoke-Expression, `exit` / `return` in pwsh, any bash `exit` but `exit 1`. The header says what it holds and what it cannot | R5W1–W32 |
| **A3** | `bump.ts` removed its Ctrl-C handler BEFORE restoring | a Ctrl-C during the restore then took Bun's default action and could leave the files edited, unsaid. The restore now runs with the handler installed | R5K1–K3 (K2: a stale handler catches a later case's Ctrl-C and ends the run with 130 — red by crash, not by an assertion) |
| **B** | guards no test could see | `github.ts`: the release-listing cap, the second peel after the page, the read-back's `tag_name`, the listing's array check, the hop limit; `bump.ts`: the handler removal, "restore only if not committed" (a good bump printed a false RESTORE FAILED), zig's interrupt wiring | R5G5–G9, R5K2–K4 |
| **C1** | a red run for correct work | `isRelease` said "release" for ANY commit at an untagged version; after a bump whose checks failed, every later push to `main` went red at `tag`. Now only the bump commit is a release (said in the log); an unreadable commit is an error, never "no" | R5G1, R5G2 |
| **C2** | `push.ts` pushed the branch NAME after a minutes-long gate | a commit made meanwhile went up unchecked. Now every check reads one commit id taken at the start, the gate must leave HEAD and the tree unchanged, and THAT id is pushed; the version must move ONE level from the released parent version, whose released commit is in its history; a failed push says where `origin/main` now is | R5P1–P6 |
| **C3** | `release()` | the bump check now comes before the early "already there" too (as in `tag`); GitHub's 422 for a page made concurrently is re-read (done if the page is there, draft or not); the mock now answers 422 for an existing page, as GitHub does | R5G3, R5G4 |
| low | the "fix by hand" line | names a stale `.git/index.lock` | — |

**Not fixed, with reasons:** the compare against bare `main` (GitHub's acceptance of `heads/main` is
unmeasured, and no tag `main` exists); a false ALERT if CI tagged during the push window (CI checks
for many minutes first); ⚠️ a real console Ctrl-C is still unseen by any test (simulated with
`process.emit`; the stub-zig case covers zig's own Ctrl-C exit).

🎓 **Measure the platform, not just the code**: the reviewer's finding was `process.exit` in one file;
the measurement showed Bun's child APIs truncate too, which made round 4's Ctrl-C check dead code
that every test passed (its tests injected `interrupted: true`). A fake runner cannot see what the
real one reads.

---

## 🔍 REVIEW 2026-11-13, round 4 — round 3's fixes (owner: "Fix everything"; A2: "2")

Three fresh reviewers on Sonnet. **12 findings; none tags or releases an unchecked commit through
the normal flow — but two came from round 3's own fixes.** All fixed (A2 by the owner's option 2).
`bun test tools/release` 95 → **111** (measured at the commit).

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | a write path skipped the bump check (made by round 3's A1) | `tag`'s early "done" and `release` now run `bumpOnMain` first: a hand-pushed tag on a non-bump commit gets no page | R4A-1a/b; three cases |
| **A2** | a re-run republished a page retired on purpose | 🔒 owner's option 2: retire = switch to DRAFT; the page check LISTS releases (drafts included, every page) | R4A-2a–d; four cases. Rule in `release.md` U12 |
| **B1–B3** | Ctrl-C (made by round 3's fix): a synchronous `main` let no handler run before it returned; outside the gate a Ctrl-C killed Bun mid-write; a second Ctrl-C was swallowed | `bump.ts` `main` async with checkpoints after the writes, after the gate, before the commit; the handler over the whole window; zig's own Ctrl-C exit status counts; a second Ctrl-C restores and exits 130 | K9–K17; the tests deliver Ctrl-C ASYNCHRONOUSLY (`setImmediate`), as a console does |
| **C1** | the rule test passed accident-shaped and crafted bypasses | case-insensitive, scope-prefixed override detection; only the exact wazmrt.exe run line may turn the setting off, followed by an exact throwing exit check; no `*-Variable`, `$PSDefaultParameterValues`, non-stopping `-ErrorAction`, `trap`, block comments; `try` only around `Invoke-WebRequest` with a re-throwing `catch`; no folded `run: >`; bash: no `\|\| true`, `set +e`, `trap`; one-liners chain nothing | W19–W33 |
| **C2** | the checklist overstated CI; 9a's order implicit | intro: step 8's import check stays local; 9a only after a GREEN read-back, before step 10's second commit, held back on red | 🔁 in place |
| low | a signal-killed child's exit; the "git refused to unstage" branch | `exitCode()`; a case | G15, G16; a case |

🎓 **A fix is new code — and two of round 3's opened round 4's findings** (A1's re-run rule opened
the unchecked page path; the Ctrl-C handler could not run in a synchronous `main`). The rounds
caught both, which is what the rounds are for.

---

## 🔍 REVIEW 2026-11-13, round 3 — round 2's fixes (owner: "fix all")

Three fresh reviewers, **on Sonnet** (owner's `/usage` decision, the same day). **11 findings; none
tags or releases a wrong commit, none in the new pwsh logic.** All fixed; every mutant from three
rounds caught (**github.ts 24, gate.ts 14, push.ts 21, bump.ts 11, workflow 18 + the `shellOf`
helper**). `bun test tools/release` 85 → **95**. Uncommitted.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **A1** | a re-run could not finish a half-done release | tag made, page failed → the re-run read "released", skipped `tag`/`release`, green with no page. "Is this a release?" is now also yes when the tag peels to THIS commit; the jobs are re-run safe | R3A-1a/b; two `isRelease` cases |
| **A3** | a partial last line swallowed the resume | `frame` ends an unterminated line before `::<token>::` | G10; stub-zig end to end |
| **B1** | the content check compared TRIMMED text | raw `git show` output compared (`runner().raw`) | P19; a whitespace-only case |
| **A2** | the mock ignored most of the POST body | the whole body asserted; the mock honours the requested `draft` | R3A-2a–d |
| **A4** | the spawn wiring held by a source-text match | an end-to-end test with a stub `zig` (built by `zig cc`) first on PATH, which reports any withheld variable it can see | G11 |
| **A5** | the build still saw runner tokens and the command-file folder | `ACTIONS_*`, `GITHUB_TOKEN`, `RUNNER_TEMP` withheld too (case-insensitive) | G12–G14 |
| **C1–C5** | `workflow.test.ts` still foolable (workflow-level `defaults.shell` unread; exit-code checks unpinned; native-command detection with gaps; textual setting checks; a weak bash rule) | every multi-line pwsh step must OPEN with the two settings and nothing later may undo them; every scriptblock exe run must be followed DIRECTLY by its exit-code check; multi-line bash opens with `set -euo pipefail`; one-liners chain nothing; `shellOf` reads workflow defaults. Its header states what it cannot do | W11–W18 |
| **C6** | the checklist hid a retry and said "released" too early | steps 9/10: the bump-refusal retry spelled out; memory in two commits — notes before the bump, "released" only after CI's run is read back | 🔁 in place |
| edge | Ctrl-C mid-bump skipped the restore; an unreadable file crashed the restore; `push.ts` didn't check the parent was released; a missing parent root crashed `push.ts` | a SIGINT handler during the gate (refuse + restore); an unreadable file counts as still edited; the parent's tag required; a clean refusal | K9–K11, P20, P21 |

🎓 **Two of my own tests passed with their guard removed** this round (K11: the assertion matched a
file name the fix-by-hand line always prints; P16 in round 2: the mutant removed the wrong line).
A test is only proven by the mutant that re-creates the BUG it names — write that mutant, not the
easiest one. ⚠️ Still unseen by any test: the stream-level UTF-8 decoding (B6, round 1); a real
console Ctrl-C (simulated with `process.emit`).

---

## 🔍 REVIEW 2026-11-13, round 2 — round 1's fixes (owner: "proceed with round 2 fixes")

Three FRESH reviewers on round 1's uncommitted fixes: `github.ts` + `gate.ts`; `push.ts` +
`bump.ts`; the workflow + `workflow.test.ts` + the size gate. **13 findings, none tags or releases a
wrong commit; the theme: guards and TESTS that checked less than they claimed.** All fixed as their
class; every mutant from both rounds is caught (**github.ts 18, gate.ts 9, push.ts 19, bump.ts 8,
workflow 10**). `bun test tools/release` 64 → **85**. Uncommitted.

| # | class | found → fixed | proof |
| --- | --- | --- | --- |
| **B1** | a guard reports success it did not check | `bump.ts`'s restore said "restored" while a held `index.lock` left the files edited → it re-reads the four files against their originals and says RESTORE FAILED (with the fix-by-hand command) otherwise | K7; a case with a failing reset/checkout |
| **B2** | a failed push skipped the tag comparison | origin's tags compared whether or not the push succeeded (a hook can publish and then fail) | P16′ (the old order re-created); a hook case |
| **B3** | "the four places" checked by NAME only | the bump commit must equal the parent with exactly its four edits, file by file, and change no mode | P14, P15; a smuggled-code case, a chmod case |
| **A1** | the frame on stdout, the build's errors on stderr — two pipes, no order between them | the child's stderr goes to our stdout | G7; end to end: zig's stderr arrives on stdout inside the frame |
| **A3** | the mock answered any path | the mock answers only `GET /compare/<sha>...main` and `GET /git/commits/<sha>` | R2-M1–M3 (accept "behind", reversed compare, wrong commit): all caught now |
| **C1** | `workflow.test.ts` passed on broken workflows | every Windows-job step must be `pwsh`; the two settings on uncommented lines BEFORE the first native command; `;` one-liners count as multi-command; `write-all` counts as write; job-level `uses:` refused | W6–W10 |
| **B5** | guards with no test; tests on the machine's git config | read-back, ancestor, fetch, branch (both scripts), the pattern-mismatch "nothing written" path, the restore failure — each with a case; git isolated (`GIT_CONFIG_GLOBAL` empty, `GIT_CONFIG_NOSYSTEM`); setup commands checked | P10–P13, K6 |
| **B4** | the checklist contradicted the guard | `releasing.md` steps 9/10: the Breaking Changes row and the memory sync land BEFORE the bump (U2) | 🔁 marked in place |
| **A2** | the build could write the runner's command FILES | `GITHUB_ENV/PATH/OUTPUT/STATE/STEP_SUMMARY` withheld from the child; the header claims only what holds | G8, G9; a source check of the wiring |
| **C2/C3** | an exe's exit code hidden by a pipe; checks made dead, output lost | each exe run in a scriptblock with the setting off, output kept, exit code checked; dead lines removed | verified on 5.1: exit 3 caught, output kept |
| **A4/A5** | a misleading log; an overclaiming comment | a 422 with no tag says so; `make_latest` quotes GitHub's own sentence | a 422-no-tag case |
| **B6** | misleading messages, a push elsewhere | origin's tag checked before the local one; push URL must equal fetch URL; a missing `zig` named; "unpushed commits ride along" stated | P17, P18 |

**Not fixed, said:** a false ALERT if someone else pushes a tag in the seconds of a push (loud,
harmless); the four-places content check compares git's trimmed output, so a change made ONLY in
trailing whitespace is invisible to it; the UTF-8 stream decoding is still unseen by any test.

---

## 🔍 REVIEW 2026-11-13, round 1 — `v5.0.0..v5.0.1` (owner: "review"; fixes: "proceed with A, B, and C")

Three fresh read-only reviewers (workspace `review-process.md` § 2): **A** the Zig 0.17.1 migration
+ `osTmpDir` + the CLI-gate fix; **B** `tools/release/*.ts`; **C** `.github/workflows/release.yml`.
17 findings; none releases an unchecked commit; the engine, validator, C ABI and sandbox code came
through the migration clean (A checked every rename). Each finding re-verified before any change;
each fix made as its CLASS, with a test that fails without it: **35 mutants, every one caught**
(github.ts 15, push.ts 9, bump.ts 5, gate.ts 6) + 5 on the workflow (`workflow.test.ts`), and A1
inverted by a real gate run. `bun test tools/release` 23 → **64**. Uncommitted at the time of
writing (a review never commits).

| # | class | found → fixed | test |
| --- | --- | --- | --- |
| **B1** | a push publishes more than `main` | `push.followTags=true` published every local annotated tag (reproduced: a stray `v9.9.9` went out). `push.ts` pushes `refs/heads/main` alone with `--no-follow-tags`, and alerts if origin's tags changed at all | `scripts.test.ts`, P1, P2 |
| **C1** | a failing native command mid-step is not the step's result (pwsh) | every multi-command pwsh step sets `$PSNativeCommandUseErrorActionPreference = $true`; the read-back's `zig build` also checks its code | `workflow.test.ts` (W1) |
| **C2** | `-ne` on an array filters instead of comparing | both `hello from wasi` checks compare joined text | W2 |
| **B3** | a release with no notes | `releaseNotes` throws on a missing or empty entry; only a real heading ends the summary | M13–M15 |
| **B2** | `POST /releases` could create the tag elsewhere; "Latest" forced | `target_commitish` = the checked commit; `make_latest: "legacy"` | M11, M12 |
| **A1** | the size gate grades a directory the artifact was not installed to | `.install_bin` / `.install_lib` (follow `--prefix-exe-dir` / `--prefix-lib-dir`) | real run: fixed → exe 1,042,944 `ok`; old line → the planted 5-byte file `under` |
| **B8** | guards no test could see | each guard has a failing case; `push.ts` / `bump.ts` driven end to end in a throwaway repo; `gate.ts` end to end with real zig | the 35 mutants |
| **C4** | a checked but WRONG commit tagged | `tag` refuses unless the commit is `bump to vX.Y.Z` AND still on `main` (compare API) | M7, M8 |
| **C5** | a pending `main` run cancelled by a push of the same commit elsewhere | concurrency per ref + commit | W3 |
| **C3** | the corpus moved under the checks | pinned by wasmtk commit `eae9f1c` AND the folder's tree `76c86c6`, both verified | W4 |
| **B7** | two runs racing to create one tag | a 422 re-reads: same commit → done, elsewhere → refused | M9, M10 |
| **B4** | `bump.ts` left half-done | restore (unstage + checkout) on EVERY failure path; the last check is per place (new once, old gone); a git failure is a refusal | K1, K3, three cases |
| **B5** | build output acting as workflow commands | output wrapped in `::stop-commands::<random>`, resumed by token before the annotations | G1, G2 |
| **B6** | title escaped as a message, not a property; UTF-8 split across chunks | `escapeProperty` (`:` `,`); decoding at the stream | G3; ⚠️ the stream decoding is **unseen** by any test (a split character is not reproducible here) |
| **C6** | `clone --branch` prefers a branch over the tag | the read-back fetches `refs/tags/<tag>` | W5 |
| **A3** | pre-0.17 mode names in instructions | `size-ceilings.txt` header, three step descriptions | — (text) |
| minor | `push.ts` checked only the subject; `bump.ts` could skip a number | the bump commit must change exactly the four places; a bump refuses while the current version has no tag | P3, P4, K2 |

**Found and NOT fixed (owner's scope):** **A2** — the `.lib` embeds the absolute path of its object
file in the Zig cache, so its size follows the cache path's length. **Reproduced here 2026-11-13:**
this machine's environment sets `ZIG_LOCAL_CACHE_DIR` to a path other than the one the ceilings were
measured in, and `zig build size -Doptimize=small` reads **lib +22, OVER**; with `--cache-dir
C:\zig-cache\wazmrt` (the `working-rules.md` convention) all three are EXACT. Same root as the
roadmap item "the static library embeds the Zig cache path". Until it is fixed, run the size gate
with that `--cache-dir`.

🎓 **A repair the round needed:** a one-time verification script round-tripped `build.zig` through
Windows PowerShell 5.1 (`Get-Content -Raw` → `WriteAllText`), which decoded UTF-8 as ANSI and wrote
the mojibake back. Caught by its own check ("restored: False"); `build.zig` was restored from `HEAD`
and the round's edits re-applied with the editor. **Never round-trip a source file through PS 5.1's
default encodings; edits go through the editor** (`working-rules.md` § Tooling already says it).

---

## ✅ FIXED 2026-11-12 — `zig build test` failed in any checkout without an absolute local cache

**What it was:** the CLI-behaviour gate (`tools/cli_behaviour.zig`, inside `zig build test` since
2026-10-24) runs each case with its cwd set to `tests/cli`, and received the built `wazmrt.exe` as
whatever path `zig build` passed. With a RELATIVE local cache — a fresh clone with no
`ZIG_LOCAL_CACHE_DIR`, every CI runner, any consumer building from source — that path is relative,
resolved from `tests/cli`, and the first case failed to spawn: "`wazmrt ok.wat` did not complete:
FileNotFound", 16/19 steps. Fixed (`c8f5382`): the tool resolves the exe with `realPathFileAlloc`
before running anything. 19/19 with a relative cache and with an absolute one.

**How it hid:** 19 days of green runs, all on this machine, which sets `ZIG_LOCAL_CACHE_DIR` to an
absolute path in the user environment — so even a repro "without `--cache-dir`" was absolute. The
first CI rehearsal found it, and only after the job published its errors (`tools/release/gate.ts`):
the job log needs a sign-in. 🎓 *A gate that has only ever run on one machine is evidence about
that machine. Run it the way a stranger would — fresh clone, empty environment — before trusting it.*

---

## ✅ FIXED 2026-10-26 — a `(@custom "name" …)` got a generated `name` section beside it (workspace I8)

**What it was:** `(module $m (func $f) (@custom "name" "hand-written"))` assembled to 60 bytes with
TWO `name` sections, the hand-written 12 B and a generated 10 B. wasm-tools 1.262, wasmrt 2.0.0 and
binaryang 2.2.0 all emit 43 bytes with only the hand-written one, whatever the annotation's anchor
and however many there are. A section with another name (`"names"`) is not it, and still gets the
generated one beside it, on all four.

**How it hid:** it was RIGHT when written. On 2026-09-21 (`5f82c94bf`) wasm-tools 1.259 emitted both,
and wazmrt matched it byte for byte. wasm-tools 1.262 changed. wasmrt adopted the new rule
2026-10-23, so a `.wat` carrying the annotation pinned differently in the two runtimes, and the
603/603 `.wat` pin parity (`interop.md` §3.1) could not show it: no file in wasmtk's corpus has the
annotation. binaryang and wasmrt each re-ran I8 on 1.262 and named wazmrt's re-run as the one
outstanding. 🎓 *An agreement with an oracle is dated by the oracle's version.*

**The fix** (`852ff84`, lib +34 B by attribution): `assembleModule` skips its generated section when the text wrote a
`@custom "name"`. A unit test holds wasm-tools 1.262's bytes for one and two annotations, and that
`"names"` keeps the generated one. Probe: `probes/four-assemblers.ts` on `probes/h8-fixtures/`, now
equal to wasm-tools on both.

---

## ✅ FIXED 2026-10-24 — a table INITIALIZER was accepted with function-references off (found by wasmrt)

**What it was:** `(table 1 funcref (ref.null func))` (binary `0x40 0x00 tt e`) validated on wazmrt
under every `--features` configuration, `-all` and `mvp` included. wasmrt 1.0.0, wasm-tools 1.262
and binaryang 2.2.0 refuse it with function-references off, and D2 2.2.0's `encodingRules` gives "a
table initializer expression" to function-references. `features.firstViolation` never looked at
`TableType.init_expr`, and it did not walk the initializer as a const-expr either, so a GC
instruction there was not gated by gc.

**How it hid:** contract v39 claimed wazmrt "already met" the encoding rules, on the strength of a
D2 matrix reading 0. No module in S1's corpus had a table initializer. 🎓 *A comparison that agrees
everywhere has proved agreement over its corpus, not over the rule.*

**The fix**, done in the gate's order:
1. `tests/behaviour/table-init.wat` joined S1 at 4.0.1's behaviour, accepted under all 32 configs
   (`4aa4e15`).
2. The gate requires function-references for an initializer, and the const-expr walk covers table
   initializers as the fourth place a const-expr lives.

S1 −30, so the floor is MAJOR. A unit test pins the gate, the 1.0 table without an initializer,
and the walk; it fails with the gate removed. The D2 matrix on 49 modules is 2,401 / 0 differ,
against binaryang and against wasmrt.

---

## ✅ FIXED 2026-10-24 — two validator defects, re-measured on 4.0.0 (first reported by wasmrt's fuzz)

**The fixes** (owner: "fix the issues"):
1. The const-expr operand stack is a growable list, so depth is bounded only by the expression's
   bytes.
2. The element decoder refuses `flags > 7` as `MalformedFlag` before reading any bit.

Each has a test that fails with its defect put back:
- the const-expr test covers depths 8, 9, 64 and 200, plus a 9-field `struct.new` and a 9-element
  `array.new_fixed`, both of which the old stack also refused;
- the flags test covers flags 8, 0x0d, 0x41, 0x4b and 0x7f, each with a VALID flags-0 tail.

**Re-run on four tools** (`probes/constexpr-elemflags.ts`): every row now agrees with wasmrt 1.0.0,
wasm-tools 1.262 and binaryang 2.2.0. The surface gate is +0 −0 (no S1 or `run` line moved), and
conformance is unchanged. This is a wrong verdict made right, so a patch. The original entry
follows.

wasmrt's differential fuzz of wazmrt's 2026-09-21 build reported both (wasmrt's
`cmem/shared-definitions.md`). Re-measured on **4.0.0** with `cmem/probes/constexpr-elemflags.ts`,
the same `.wasm` bytes through wazmrt, wasmrt 1.0.0, wasm-tools 1.262 and binaryang 2.2.0, every
feature on. wazmrt is the only one that differs, in both.

1. **REFUSE-VALID: a constant expression deeper than 8 operands.** A global initializer pushing N
   `i32.const` and adding them (extended-const) is VALID at every depth measured (1, 8, 9, 16, 64,
   65, 128) on the other three. wazmrt accepts 1 and 8 and refuses 9 and up with
   `ConstantExpressionRequired`, a wrong verdict *and* a wrong reason.
   - **Cause:** the const-expr validator's operand stack is a fixed `var stack: [8]V`
     (`validate.zig`, the const-expr walker), and a push past it returns that error.
   - **Fix:** a growable stack, or a bound no real module reaches with a distinct error. Add depths 9
     and 64 to a test, both inverted.
2. **ACCEPT-INVALID: element-segment flags above 7.** The spec defines flags 0–7. Flags `8`
   followed by flags-0's layout (an offset and a vector of function indices) VALIDATES on wazmrt;
   the other three refuse it. The fuzz's `0x0d`, `0x41` and `0x4b` are now refused, but only
   because their low three bits select a layout the following bytes do not match.
   - **Cause:** the element-section decoder (`Module.zig`, after `const flags = try
     r.readVarU32()`) tests bits 0–2 and never rejects the rest, so `flags & 7` is what it decodes.
   - **Fix:** refuse `flags > 7` as malformed before the bits are read. Test flags 8, 0x0d, 0x41
     and 0x4b with a VALID tail each, so the refusal comes from the flags and not from the layout.

**Surfaces when:** any producer that emits deeper initializers (a compiler folding constants with
extended-const), and any fuzzer or conformance sweep comparing wazmrt against another validator.

---

## ✅ FIXED 2026-10-23 — a 64-bit TABLE was accepted under EVERY `--features` list (found by wasmrt)

**What it was:** `(module (table i64 1 funcref))` validated under `--features all,-memory64`, where
wasm-tools refuses it. S1 showed it was worse than that: it was accepted under ALL 32 configs, `-all`
and `mvp` included. The 64-bit table index type (table64) is part of the memory64 proposal, but
`features.zig` checked `is64` on memories only, trusting a `Module.zig` comment that said `is64` was
"always false for tables". wasmrt reported it from wazmrt's 1.0.2 build (its §2.2m annex), and it
still held on 1.0.4.

**The fix** (owner: "fix the 64-bit table issue now"): the tables loop requires `memory64` for an
`is64` table, imported or defined, and the comment is corrected. A unit test covers both, plus a
32-bit table as the no-false-positive check.

**Done in an order the gate can see** (`f57e68b`, then the fix):
1. `tests/behaviour/table64.wat` joined S1's corpus at 1.0.4 behaviour, src unchanged since the
   tag. That also exposed an S1 wiring bug: the build cache served stale verdicts for a NEW corpus
   file, and the behaviour run now always re-judges.
2. The fix then REMOVED 29 accepted pairs: still accepted only where `memory64` is on (`all`,
   `wasm3`, `-all,memory64`). S1 reports "since 1.0.4: −29, so the next bump is at least
   MAJOR".

⚠️ **That is kind 4, "accepting less", breaking even though correct.** 🔖 **Shipped in `2.0.0`**
(owner: "2.0.0 is fine"), with the README's Breaking Changes row.

## 🆕 `wazmrt.lib`'s size depends on the Zig CACHE PATH: the static library embeds it (found 2026-10-23)

**What:** at the same commit, from the same directory, `zig build size -Doptimize=ReleaseSmall` puts
`wazmrt.lib` EXACTLY on its ceiling (1,075,946) with `ZIG_LOCAL_CACHE_DIR` under the user profile
(`<user-profile>\.cache\zig-local\wazmrt`, the machine's setting, and the path the ceiling was
recorded with). It puts it **22 bytes under** with `C:\zig-cache\wazmrt`, the value
`working-rules.md` recommends: the difference in the two paths' lengths. A worktree in another
directory moved it 4 bytes more. The exe and the dll do not move. Measured while attributing the
H10 commit, which moved no byte.

**Why it matters:** (1) the size gate is exact only under the cache path the ceiling was set with,
so "under" can be the path and not the code, and an honest-looking shrink must not be locked in
from it; (2) a shipped static library carrying the builder's absolute path is personal
information in an artifact. That is moot today, because wazmrt publishes no binaries, but it
binds the moment it does.

**Surfacing condition / fix:** before any binary is published, find the embedded strings and the
flag that strips them (archive member names, or debug info). Until then, quote lib sizes with the
cache path they were built under.

**🔬 Second measurement, 2026-10-23 evening: it is not ONLY the cache path.** With the same
`ZIG_LOCAL_CACHE_DIR` and the same repo directory, the gate at `2fa6b2c` read `wazmrt.lib` **78
bytes UNDER** a ceiling that was EXACT at `27e5f93` four hours earlier. It was reproducible, twice.
Building `e5ecf91`, `e991b33` and `2fa6b2c` in ONE worktree directory gives the IDENTICAL size for
all three, so no commit moved a byte; the lib varies with build-environment state the gate does not
pin. **The ceiling is NOT lowered for it**: locking in a number that moves without a code change
would make the next environment shift look like a regression. The exe and dll stay exact through
all of it, so the size gate is evidence about those two, and about the lib only within a byte
range, until the embedded strings are stripped.

## ✅ FIXED SAME DAY — `assert_trap` was satisfied by ANY runtime trap, and it hid TWO wrong-trap defects (2026-10-23, letter H10)

**What it was:** `wast.zig`'s `assert_trap` passed on any error `isRuntimeTrap` admits and never
read the expected text, so a module trapping with "integer overflow" where the spec says "integer
divide by zero" scored as a pass. `isRuntimeTrap` stopped a BUG satisfying `assert_trap`; nothing
asked whether the trap was the RIGHT one.

**The fix** (🔒 owner, 2026-10-23: "start checking against binaryang's trap classes"): the expected
text is classified by D3 (`src/definitions.zig`, generated from binaryang, longest-prefix rule), and
the trap must report that class (`trapClasses`). A text with no D3 class FAILS. `assert_exhaustion`
is held to D3 the same way.

**What the first class-checked conformance run found** (288 / 64,050 passed / **42 failed**; both
are wrong-TRAP defects, invisible until the class was checked):

| defect | assertions | fix |
| --- | --- | --- |
| a float→int truncation OUT OF RANGE (infinities included) trapped as `InvalidConversionToInt`; the spec says "integer overflow" and keeps "invalid conversion to integer" for NaN | 35, `conversions.wast` | `truncFloatS` / `truncFloatU` return `IntOverflow` for the range check |
| `ref.get_desc` on a null OBJECT trapped as `NullDescriptor`; the spec says "null reference" (the descriptor class is for a null descriptor OPERAND) | 7, `ref_get_desc.wast` | `NullReference`. A unit test encoded the same misreading and was corrected with a note |

After both: **288 / 64,092 / 0 / 0**, the original count, now class-checked.

**Still open, and recorded rather than hidden:**
- **The map is not one-to-one.** `NullReference` is one error for D3's five null classes, and
  `TableOutOfBounds` serves both "out of bounds table access" and "undefined element". The map
  accepts the set. A finer interpreter error would make each class exact.
- **`atomic.wait` on a non-shared memory has no D3 class**, because the spec testsuite never
  asserts it. Its unit test checks `error.ExpectedSharedMemory` at the trap. A class for it is a
  REQUEST to binaryang, never an edit to the copy.

## ✅ FIXED SAME DAY — three feature-gate defects found while adding wasm-tools' names (2026-09-21)

Found while making `--features` match wasm-tools (`interop.md` v30); each is fixed, pinned by
`features.test "gating: the six wasm-tools bits…"`, and inversion-proven (`probes/features-invert.ts`).

| defect | since | consequence |
| --- | --- | --- |
| 🚨 a plain **`funcref` TABLE** was refused under `--features mvp` ("uses the 'reference_types' proposal") | shipped in **1.0.2** and earlier | every module with a function-pointer table — i.e. most C programs — was refused by the flag meant to admit WebAssembly 1.0. The element type went through the VALUE-type rule |
| function **LOCALS** were never feature-checked | every release with `--features` | `(local v128)` ran under `mvp`; so did an `f64`/`externref` local. Same shape as `extended_const`: a place a gated type lives that no walk visited |
| `opcode.freeBody` did not free `try_table`'s catch list | since `try_table` | a leak on every restricted `--features` pass over a module using `try_table` |

**Surfaces when:** already fixed. Recorded because the first shipped in a release (`1.0.2`) — a
user of `--features mvp` on 1.0.2 should upgrade.

➕ **A fourth, the same day, from the letter-H8 opcode sweep: the twenty UNASSIGNED `0xFD`
sub-opcodes decoded and VALIDATED** (shipped in 1.0.2 and earlier). A module containing one —
malformed by the spec, rejected by wasm-tools as "unknown 0xfd subopcode" — passed
`wazmrt_module_validate` and trapped only when run. 🎓 **The guard for this exact defect already
existed** (`max_simd_sub`, with a comment describing it word for word) — **and covered only the range
ABOVE the table, never the gaps inside it.** *A range check is not a membership check.* Fixed with
`opcode.unassigned_simd_subs`, pinned both ways against the assembler's mnemonic table.

---

## ✅ FIXED SAME DAY — 🐧 The WASI resolver applied WINDOWS path rules on POSIX — silent WRONG-FILE opens (2026-09-21)

> ✅ **FIXED 2026-09-21, owner-directed.** A new `src/path_rules.zig` holds the one `PathRules` type,
> shared by `main.zig`'s `--dir` grammar and the resolver. `resolve`, `walkFull`, `pushReversed` and
> `isAbsoluteTarget` take the **host's** rules. Symlink **creation** takes the **union** of both rule
> sets (`plantsLandmine`), because the next reader of a planted link may be on another OS. That half
> is deliberately stricter, not looser. **Re-measured end to end on Linux after the fix:** `x\y`,
> `a:b` and `c:` open themselves, including via symlinks. `../../../../etc/passwd` is still
> `NOTCAPABLE`, and the backslash spelling of it is `NOENT` (one odd filename), never `/etc/passwd`.
> Windows is unchanged by the same guest run. Gates: unit **808/812 Windows, 812/812 Linux**;
> `test-security` **3/3 on both** (Windows from an NTFS cwd, where the D: exFAT drive cannot create
> the symlink fixtures); `features` 4/4 combos; size lib +204, ceiling raised. The analysis below is
> kept as the record of what was wrong and how it hid.

**Anchor:** `resolve`, `isAbsoluteTarget` and `pushReversed` in `src/wasi.zig` (`escapesRelative` has
the same shape, read but not run). None has a platform branch. On Windows `\` is a separator and `:`
means a drive or an alternate data stream, so refusing and splitting on them is correct there. On
POSIX both are **ordinary filename bytes**, and WASI guest paths are POSIX-style by spec.

**Measured on the FIRST NATIVE LINUX RUN** (WSL2, Ubuntu 26.04, ext4, Zig 0.16.0). A `wasm32-wasi`
guest opened names whose file contents say which file they are, so a mis-resolution shows as the
wrong content, not as a success:

| guest opens | on Linux | class |
| --- | --- | --- |
| `x\y` (one legal file) | **opens `x/y`**, SUCCESS | 🚨 **silent wrong file** — a write overwrites `x/y` |
| symlink → `x\y` | **opens `x/y`**, SUCCESS | 🚨 **silent wrong file** (`pushReversed` splits targets) |
| symlink → `a:b` | **opens `b`**, SUCCESS | 🚨 **silent wrong file** — `isAbsoluteTarget` reads `t[1] == ':'` as a drive and strips `a:` |
| `a:b`, `c:` | `NOTCAPABLE` | over-refusal (fail-closed) of legal names |

⚠️ **No escape was observed and none is expected:** every wrong file sat inside the preopen, and the
extra splitting only ever counts *more* `..` components. The strict security gate passes 3/3 natively.
**This is data integrity, not confinement** — but it is the silent-wrong-output class, the worst one.

🎓 **How it hid:** the unit suite **could not even compile on Linux** until the same day
(`securityStrict` used Windows' `.global` environ block), and `zig build -Dtarget=x86_64-linux-gnu`
exits 0 without compiling a single test. There is no CI. *A clean cross-compile was the only
evidence, and it was evidence about the wrong artifact.* macOS runs the same code, so it is affected
**by construction**, but has not been measured.

**The fix, same shape as `splitPreopen`'s (v27):** make the separator set and the `:` checks
platform-gated. On POSIX the separator is `/` alone and `:` is ordinary. Every Windows guard stays
exactly as it is on Windows. ⚠️ **A change to the sandbox resolver: `security-model.md` governs it**,
so it needs a native Linux run of `test-security` under `WAZMRT_SECURITY_STRICT=1` plus these four
cases pinned as tests. Not started, pending the owner.

**Surfaces when:** any POSIX guest touches a filename containing `\` or `:`. Both are common in the
wild (Windows-origin archives, URL-derived names, `host:port` caches).

---

## 🆕 `(@name "…")` is REFUSED on eleven name-bearing forms the canonical toolchain accepts (2026-09-20)

**Anchor:** `honoured_name_forms` in `src/wat.zig`. wazmrt honours the override on **`module`, `func`
and `tag`** and refuses it — `BadAnnotation`, deliberately — on `type`, `table`, `memory`, `global`,
`elem`, `data`, `param`, `local`, `block`, `loop` and `if`. All eleven were **measured** as accepted by
wasm-tools; the placement rule itself (`rejectMisplacedName`) already treats all fourteen as
name-bearing, so this is purely about which name subsections can carry an override.

**Why refused rather than accepted-and-dropped:** accepting would emit a module byte-identical to one
that never carried the annotation, which is the exact silent-drop this pass removed. `tag` sat in that
state mid-pass and produced 19 bytes where the canonical encoder produced 32, *while reporting
success*. Refusing is narrower than canonical and visible; dropping is wrong and invisible.

**Surfaces when:** a real-world `.wat` from wasm-tools carries `@name` on any of the eleven — wazmrt
refuses a file the canonical toolchain assembles. ⚠️ **No corpus file does today**: conformance is
288/64,092/0/0 and both byte-differentials are unchanged, which is the only reason this could be
deferred rather than fixed.

**The fix:** each of the eleven needs an override list index-aligned with its `*_names` list, merged at
emit through `nameMapPayloadFinal` (never `nameMapPayload` — `identText` would eat the `$` of a name
that legitimately begins with one). `func_name_annots` and `tag_name_annots` are the two worked
examples. 🔑 **A third instance of that shape is the signal to factor it** into one keyed override
table rather than an eleventh parallel list.

**Pinned by:** the refusal list in `test "@name is legal ONLY in a name-bearing form's identifier
slot"`. Each line moves to the accept list above it the day its subsection learns the override, so the
gap is a shrinking list rather than a silence.

---

## 🆕 `pin <dir>` writes its skip WARNINGS to STDOUT, interleaved with the pin lines (2026-09-20)

**Found while building the cross-runtime digest comparison** (`testing.md`). `wazmrt pin <dir>` prints
`warning: skipping '<path>': cannot assemble (ObsoleteKeyword)` on **stdout**, between the
`<digest>  <path>` lines. The subcommand's documented purpose is to *"print its pin line(s) for a
root-owned allow-list"*, so the obvious use is `wazmrt pin C:\apps > pins`, and that file then
contains three lines that are not pins.

⚠️ **What makes it worth an entry rather than a shrug:** the pin DB is the verification root. A parser
that is lenient about junk lines silently accepts them; one that is strict fails the whole DB on a
file wazmrt itself wrote. Either way the operator is surprised by output that looked fine on screen.
The sibling prints the same warnings on **stderr**, which is why its listing is clean.

**Surfaces when:** an installer pipes `pin <dir>` into a DB file, which is exactly what the `--db`
flag's absence invites. **Fix:** write warnings to stderr. **Not done here** because it is a CLI output
change with no test around it yet and B-c2 was a digest item; filed for Track B's own sweep.

---

## 🧭 STANDING DELTAS — ⚠️ **TWO, not three: SD-3 was RETIRED 2026-08-18** (`delegate` shipped)

**A Standing Delta is a known, understood difference between wazmrt and some reference, which stays
open because closing it is not ours to do or not answerable.** They are distinguished from every
other entry in this file, and from the conformance baseline, by that last clause: a deferred item is
*work not yet done*; a Standing Delta is *work that has no owner here*.

🔑 **Why they get a name.** Each has now been re-raised more than once as "what's left to fix", and
each time it costs a re-investigation to arrive back at the same answer. Naming them makes the answer
citable. ⚠️ **The name is not a licence to stop looking.** A Standing Delta must carry (a) what the
difference IS, (b) why it cannot be closed *here*, and (c) **the condition that would reopen it**. An
entry that loses (c) has become an excuse; delete it or fix the thing.

### SD-1 — wasmtime emits one byte fewer than five other implementations

`wasmtk/tests/wasi/wasm_wasi/27_string-formatting.wasm`: wazmrt, wasmrt, wazero, wasmer and **V8**
all emit 223 bytes (`true\n123`); **wasmtime 47.0.3 emits 222** (`true123`). Everything else in the
output is byte-identical — only the newline differs.

**Why it stays open:** ⚠️ **THE CAUSE IS NOT TRACED, and there is NO PRIVILEGED ORACLE.** wazmrt sits
with the majority, including the reference engine, which is *evidence* and not a verdict. Declaring
wasmtime wrong on a 5-to-1 vote is exactly the reasoning `best-practices.md` §2 warns about — finding
a difference at a layer is not proof of which side is defective.
**Reopens when:** anyone traces the divergence to a specific WASI call or format path, or wasmtime
changes behaviour on this file. Full write-up in `tests/differential/README.md`.

### SD-2 — `path_link` returns ENOTSUP on Windows (upstream Zig)

`Io.Dir.hardLink` is `return error.OperationUnsupported` on Windows in Zig 0.16
(`Threaded.zig:9509`) — std simply does not implement hard links there. POSIX is unaffected.

**Why it stays open:** unlike its sibling `Dir.setTimestamps` (which we DID work around by using the
fd-based call — see #18's family), there is **no existing `Io` function that creates a hard link on
Windows**. The fix is raw `NtSetInformationFile(FileLinkInformationEx)` with WTF-16 and NT-path
handling: a large, error-prone, Windows-specific lift out of all proportion to `path_link`'s value.
**Reopens when:** Zig implements `Dir.hardLink` on Windows — so **recheck on every Zig upgrade**,
along with the other two holes in that family.

🔁 **RE-TESTED 2026-08-19 (Track H, zH6) — condition still NOT met, and it was checked at the SOURCE.**
Zig is still `0.16.0`, but a version number is not the condition and the SD-3 lesson below is exactly
that: `lib/std/Io/Threaded.zig:9509` still reads `if (is_windows) return error.OperationUnsupported;` —
**the same line this entry cites, unchanged.** SD-2 stays open. *(Method note: `hardLink` no longer
appears in `Threaded.zig` under that name — the vtable entry is `dirHardLink`, and grepping for the
public `Io.Dir.hardLink` spelling alone finds nothing and could easily be misread as "it's gone,
therefore reopened". Follow the vtable, not the public name.)*


### 🔬 zH1 — INVESTIGATED 2026-09-20 at the owner's direction. **The entry said TWO. There are 23.**

🔒 Owner, 2026-09-20: *"The third delta needs to be investigated further. The wasmrt project doesn't
seem to have that issue."* Findings, all measured:

**1. The count was wrong by an order of magnitude.** A census of `src/*.zig` (excluding test blocks,
and excluding the WASM **opcode** also spelled `unreachable`, which is a different thing and would
have inflated the number this census exists to make honest) gives **23 `unreachable` sites in shipped
code** — 11 of them `else => unreachable` switch defaults — across 10 files. wat.zig 6, types.zig 3,
validate.zig 3, interp.zig 3, capi.zig 2, and one each in sign/opcode/wast/wasi/Module. 🎓 *The entry
named the two that a specific audit happened to walk past, and the shape of the entry — a table with
exactly two rows — made that read as the population.*

**2. The two named sites are not the whole family even within their own files.** zH1-a cites
`types.zig` `refHeap`; its invariant is actually enforced one level up in **`concreteRefEx`**, which
has an `else => unreachable` of its own. zH1-b cites the memory dispatch; `interp.zig` also has
**`fieldFromBytes`** switching on `bytes.len` over 1/2/4/8 with the same shape. Neither was listed.

**3. ⚠️ zH1-a IS REACHABLE — not from module input, but from the PUBLIC API.** Traced both ways:
- **From a module: no.** The only input path is `refTypeValType` → `Module.refHead`, whose `.concrete`
  arm switches on `comp_types[ti].kind()` (always func/struct/array) and bounds-checks `ti` first. A
  malformed module cannot get there.
- **From an embedder: yes.** `root.zig` exports `pub const types`, so `ValType.concreteRefEx` is on the
  supported surface, and `concreteRefEx(true, .any, 0, false)` reaches `else => unreachable` — **UB in
  ReleaseSmall, where `unreachable` compiles to nothing.** 🔑 *"Safe by construction" was a claim about
  the 40 in-tree call sites; the constructor is `pub`, so the callers are not a closed set.*

**4. The cost argument was an assertion; here is the measurement.** The entry said converting the
invariant to a check *"costs bytes in a build whose size is gated to the byte"*. Adding
`@setRuntimeSafety(true)` — which turns `unreachable` into a panic in ReleaseSmall — and rebuilding the
shipped config:

| what | exe | lib | dll |
| --- | --- | --- | --- |
| all four family sites | +2,560 | +4,186 | +1,536 |
| **the three small ones** (`refHeap`, `concreteRefEx`, `fieldFromBytes`) | **+512** | **+1,064** | **+0** |

🔑 **So `execMemory` alone is ~80% of the price, and the other three cost 512 bytes on the exe and
NOTHING on the DLL.** The blanket "it costs bytes" was true only of the one site nobody would start
with. 📌 **Recommendation: take the three.** A cheaper fix exists for `concreteRefEx` specifically —
narrow its `kind` parameter to a 3-value enum so the illegal state is **unrepresentable** and both
`unreachable`s disappear at zero runtime cost — but it touches 40 call sites and is a Track O shape.

**5. On "wasmrt doesn't seem to have that issue."** Not verified, and **not verifiable under the rule
as it stands**: reading the sibling's source for design guidance is off-limits by default (§1, narrow
scope settled the same day), and no behavioural probe distinguishes "panics" from "is UB" without a
module that reaches the site — which finding 3 says a module cannot. ⬜ **If the owner wants that
comparison, it needs a scoped exception**, like B-e and the `@custom` review. 💭 The likely mechanism,
stated as a hypothesis and not a finding: Rust's `unreachable!()` panics in release builds, where
Zig's `unreachable` is UB in ReleaseSmall — so the same invariant expressed the same way fails safe
there and unsafely here.

### 🟡 zH1-a / zH1-b — two `unreachable`s that are safe TODAY by construction, not by check (Track H, 2026-08-19) — *the original entry, superseded above*

**Neither is a defect and neither is reachable now.** They are logged because both are one edit away
from being silent UB in the **shipped** build — `ReleaseSmall` compiles `unreachable` to nothing, so
the failure mode is not a panic but undefined behaviour.

| # | site | why it holds | what would break it |
| --- | --- | --- | --- |
| **zH1-a** | `types.zig` — `refHeap` switches a **2-bit** kind field (4 possible values) over **3** arms with `else => unreachable` | `concreteRefEx` is the **only** constructor of a concrete ref and it writes 0/1/2 | any second constructor, or a future heap kind (`exn`, `cont`) taking a concrete form |
| **zH1-b** | `interp.zig` — `else => unreachable` closing the memory-op dispatch | the caller pre-narrows `op` to the memory set | a **new memory opcode** added to the set without an arm — the shape that has bitten this project four times as "the emitter dropped a fact nobody read" |

**Deliberately NOT "fixed" by turning them into errors.** Both are genuine invariants, and converting a
a real invariant into a runtime branch costs bytes in a build whose size is gated to the byte, for a case
that cannot occur. ⚠️ **The cost of being wrong is asymmetric, though**, which is why they are written
down rather than left implicit.

**REOPEN CONDITION — check zH1-a when adding any `RefHeap` variant or any second concrete-ref
constructor; check zH1-b when adding a memory opcode.** Both are grep-able in seconds: `concreteRefEx`
and the memory-op switch respectively.
### ✅ SD-3 — RETIRED 2026-08-18. `delegate` is implemented; **there are only TWO Standing Deltas**

**The legacy exception-handling `delegate` instruction executes.** Track L shipped it the same day
the delta was priced, and the corpus went to **63,870 passed / 0 failed / 0 SKIPPED** — zero skips
as well as zero failures, across all 284 files.

🎓 **THE LIFE OF THIS ENTRY IS THE LESSON, AND IT IS NOT ABOUT EXCEPTION HANDLING.** It ran:

1. **A refusal with a good reason** — `delegate` can skip handlers, we could not verify the label
   arithmetic, and a guessed implementation would be a wrong answer wearing a feature's clothes.
   All true.
2. **Promoted to a named Standing Delta** carrying a reopen condition: *"an oracle appears — a
   reference implementation whose routing we can differentially check against."*
3. **Priced** (2026-08-18): 25 skips, the last cause in the corpus.
4. **The pricing prompted a re-test of the condition** — and it had been met the whole time. wabt's
   interpreter implements exactly this routing and sits one sibling directory away
   (`wabt-ts/upstream/src/interp/`), because wabt is the canonical tooling for precisely the legacy
   encoding wasmtime and V8 dropped.
5. **Implemented in one pass**, ~512 bytes, four inversion-tested arms.

⚠️ **The condition was false the day it was written, and nothing about the entry could notice.** A
Standing Delta is a *durable* claim, so it needs a durable habit: **re-test the reopen condition
whenever you price the entry** — those are the two moments anyone looks at it, and pricing is the
one that already involves reading the code. "We cannot" and "we have chosen not to" are different
claims and only the first one ages.

**What the routing turned out to be** — eight lines, once read off wabt rather than inferred:
`delegate d` resumes the handler search at label depth `d + 1` (one outside the delegating try) and
scans outward; blocks and loops in between contribute nothing, so a plain linear resume *is* wabt's
"nearest enclosing try". Past the outermost frame, the exception leaves the function. Full write-up
and the risk analysis in `roadmap.md` → Track L.

🔒 **And the risk that mattered was not in the layer anyone would have guessed:** the blanket
validator refusal was masking a MISSING RULE. The assembler accepts a bare `(func (delegate 0))`,
which the spec calls malformed; removing the refusal without adding the enclosing-frame check would
have turned a malformation into an accept-invalid. **A blanket refusal can hide a missing rule —
deleting it is what reveals the rule was never written.**

### Not a Standing Delta, and the distinction matters

- **`annotations.wast`** (runner error) is an untargeted proposal — baseline group 1. It closes the
  moment custom-annotations is targeted, so it has an owner: us, later. It is the ONLY baseline
  entry left.
- **Out-of-scope `.wast` harness command forms** are neither: not a bug, not in scope, no delta.
- ⚠️ *(CORRECTED 2026-08-18: this list also named "the 2 conformance failures
  (`exact-func-import.wast`, `exact.wast`), baseline group 4". **Both were fixed on 2026-08-17 and
  the corpus has had zero failures since.** The distinction they illustrated — a debt is not a
  delta — is why the bullet is corrected here rather than deleted.)*

---

⚠️ **READ THE C-ABI ENTRIES AS HISTORY.** `#20`, `#21`, `#22` and every other `wasm_c_api.zig` item is
about a file **deleted on 2026-08-11**. They are kept because they are the *evidence* for the
replacement's design: value handles exist precisely so that class cannot recur. See
`design-decisions.md`.

## 🎯 TASK-TO-FIX LIST — from the proposal-dir spec runs (2026-08-11)

⚠️ **Updated 2026-08-12: T1 is fixed, T2 dissolved with it, and T5 was never a defect.** The "62" below
is the original triage's count and is now wrong in both directions — T1 was **68** assertions, not 43
(25 of them in the *main* suite, which the proposal-dir framing hid), and T5's 2 were miscounted
symptoms. **T3 and T4 remain.** Read the per-item sections for what actually happened.

Ran wasmtk's `tests/module/` corpus: **427 files, 60,568 assertions passed / 525 failed / 3,038
skipped**. 164 of those failures sit in `testsuite-main/proposals/` + `legacy/`. Classified every one
by its first-failure text:

- **102 are BY DESIGN** — the module cannot be built because it uses a proposal wazmrt does not
  target. `custom-descriptors` (99: `BadValType`/`BadType`/`BadModuleField`/`BadImmediate` — exact
  refs and descriptors), `wide-arithmetic` (2: `UnknownInstr`), `legacy/try_delegate` (1:
  `UnsupportedInstr` — `delegate` is *deliberately* refused because nothing routes it). **Refusing to
  build a module you do not implement is the correct behaviour; no action.**
  > ⚠️ **STALE 2026-08-18 — ALL THREE named here are now IMPLEMENTED**: custom-descriptors (Track
  > D, 2026-08-17), wide-arithmetic and legacy `delegate` (Track L), both 2026-08-18. Nothing on
  > this by-design list is still by design. Left in place because the classification method is
  > what this section is for; the list is a 2026-08-11 snapshot.
  > 🎓 **"By design" ages badly by definition** — every line of it is a statement about scope on
  > one date, so a by-design list needs its date read as loudly as its contents. ⚠️ **And this
  > note is itself the proof: written earlier on 2026-08-18 saying "only `legacy/try_delegate` is
  > still refused", it was stale within the hour.** A correction is a dated claim too.
- **62 are DEFECTS.** They are listed below in priority order.

⚠️ **The pattern that matters: every HIGH item is wazmrt being TOO PERMISSIVE, not too strict.** The
project's own rule — *a runtime that executes an invalid module is over-permissive, not authoritative*
— is being broken in a corner nobody had run before.

### 🔴 ✅ EMIT-INVALID — wazmrt ASSEMBLED NON-STANDARD BINARIES — FIXED 2026-08-17

**Every module wazmrt assembled containing a non-null abstract reference — `(ref func)`, `(ref any)`,
`(ref eq)`, `(ref i31)`, `(ref struct)`, `(ref array)`, `(ref extern)`, `(ref none)`, `(ref exn)`,
`(ref nofunc)`, `(ref noextern)`, `(ref noexn)` — was INVALID to every other runtime.**

`emitValType` wrote `@intFromEnum(v)` for any non-concrete type. That is correct for the numeric and
*nullable* reference types, whose enum values genuinely are their valtype bytes, and wrong for the
twelve non-null forms, whose values are **synthetic internal tags sitting on real valtype bytes**
(`i31ref_nn = 0x62`, `funcref_nn = 0x68`, …). So `(ref i31)` assembled to the single byte `0x62`.
**The spec has no single-byte shorthand for a non-null reference** — every shorthand
(`0x69`–`0x6e`, `0x70`–`0x74`) is a nullable form, and a non-null ref is `0x64 heaptype`, always.

**Confirmed against wasmtime, which is the only thing that could have caught it:**

```
wazmrt's old output   00 61 73 6d 01 00 00 00  01 05 01 5f 01 62 00
  → Error: failed to parse WebAssembly module
    Caused by: unexpected exact type (at offset 0xd)
fixed output          00 61 73 6d 01 00 00 00  01 06 01 5f 01 64 6c 00   → compiles clean
```

⚠️ **Read that error message.** wasmtime does not say "bad byte" — it says **"unexpected exact
type"**, because `0x62` is the `Exact` heap-type prefix in the custom-descriptors proposal
(binaryen `wasm-binary.h:418`). The synthetic tag had grown into a real spec byte. **This is why
the defect BLOCKED Track D**: D1 cannot encode `(ref (exact $t))` while 0x62 means `(ref i31)` here.

🔑 **THE REASON IT SURVIVED, AND THE TRANSFERABLE PART: THE DEFECT IS ASYMMETRIC, SO NO TEST WE
OWN COULD SEE IT.** Our decoder reads the standard `0x64 ht` form correctly *and* accepts our own
raw tags, so wazmrt round-trips its own output and reads everyone else's. **The whole conformance
corpus is blind to it** — the run before and after this fix is byte-identical at 63,248 / 79 / 604,
because every `.wast` module goes out through our assembler and back in through our decoder. Fifth
occurrence of *"our assembler is not an oracle for our decoder"*, and the first where the damage
LEAVES THE PROCESS: `wazmrt_wat_to_wasm` is a shipped C-ABI entry point whose entire purpose is
handing these bytes to an embedder, and running `.wat` directly is a stated differentiator.

**Fix:** `emitValType` emits `0x64` + the heap-type byte, derived through `nullable()` rather than
from a second hand-written table (for all twelve, the nullable form's valtype byte *is* the heap
type byte — a second copy of a lookup table is a second place to be incomplete). The decoder still
ACCEPTS the raw tags, deliberately: older wazmrt output exists and refusing to read it would turn
one bug into two. **We stopped writing them; we did not stop reading them.**

**Regression test asserts the BYTES**, over all twelve types, looping on the type rather than a
hand-written byte list — a round-trip test is structurally incapable of failing here, and a
hand-written list would share the blind spot of the code it checks. Inversion-verified (build
succeeded, test failed).

⚠️ **Open follow-up:** any `.wasm` in the wasmtk / `wasm_wast` corpora that was produced BY wazmrt
is suspect and should be re-generated. Not audited yet.

### 🔴 ✅ T1 — ACCEPT-INVALID — FIXED 2026-08-12 (and it took T2 and T5 with it)

Corpus **525 → 455 failures**, 86 → 82 files with failures, **zero regressions** (every baseline entry
decreased or vanished). `testsuite-main/binary.wast` and the `custom-descriptors` copy are both
**completely clean**.

⚠️ **THE TRIAGE MISLOCATED IT AND THE HYPOTHESIS WAS WRONG.** Two lessons, both expensive to relearn:

1. **It was a CORE-SPEC defect, not a proposal one.** The *main* `testsuite-main/binary.wast` carried
   **the same 25 failures** as `proposals/custom-descriptors/binary.wast` — the two files differ by one
   import-kind byte. Grouping the run's failures by directory made a core-decoder hole look like a
   proposal gap. **When a proposal-dir file fails, diff it against its main-suite original before
   believing the label.**
2. **The suspected cause did not exist.** The guess was "an ignored reserved bit in the memory-limits
   flag" — but `readLimits` already rejected `flag > 0x07`. Right instinct (*sweep for the sibling*),
   wrong sibling.

**Method that found it:** the conformance runner only records each file's FIRST failure, so 25 defects
looked like one. Splitting `binary.wast` into 127 one-form files and running the directory gave all 25
at once, and they fell into three obvious classes immediately. **That splitter is worth rebuilding any
time a single file shows a double-digit failure count.**

**The four gaps — each one hid the next:**

| | rule | missed | where |
| --- | --- | --- | --- |
| 1 | §5.5.2 section **order + at-most-once** | 16 | `Module.decode` |
| 2 | §5.5.1 section **size consumed exactly** | 7 | `Module.decode` |
| 3 | §5.5.16 **data-count section required** for `memory.init`/`data.drop` | 2 | `validate` |
| 4 | trailing forms in a WAT `(memory …)` field | 18 | `wat.zig` |

- ⚠️ **`sectionRank` is NOT the section id.** `tag` (13) belongs between *memory* (5) and *global* (6);
  `data_count` (12) between *element* (9) and *code* (10). Both proposals appended an id to the end of
  the range while inserting the section into the middle of the grammar. Ordering by raw id would have
  refused every valid EH and bulk-memory module — a gate wrong in the over-refusing direction, the
  same shape as ABI-2 near-miss #3.
- 🔴 **Gap 3 had a mirror-image half in our own assembler: it emitted the data-count section NEVER.**
  Landing the decoder check alone turned **~96 previously passing corpus assertions red**. Every
  `(data …)` module wazmrt assembled was malformed the moment a body touched a segment, and nothing
  caught it because **the two halves of the same gap agreed with each other**. *A producer and a
  consumer that share an author share their blind spots; conformance only bites when one of them is
  someone else's.*
- 🟠 **14 hand-written test fixtures were malformed** — code section before export, `tag`/`memory`
  before `function`. They had decoded happily for the life of the project. This is the FOURTH sighting
  of the ABI-2 lesson #6 shape. `ehModule` now asserts spec section order so the class cannot recur.
- The duplicate-section half was the worse one: a second section just **reassigned** the field
  (`imports = try decode…`), so the module built from the last copy and the first vanished silently.

**Honesty note.** `(pagesize …)` is now `error.UnsupportedProposal`, listed in `isOurLimitation`, so
those assertions score as **SKIPS, not passes** — the modules are valid under a proposal wazmrt does
not target, so refusing them is our gap, not a verdict. That is why passes only rose 32 while failures
fell 70. Fixing this also exposed the missing our-limitation arm in `assertUnlinkable`, the same
green-washing hole `assertRejected` had already closed.

### ✅ T2 — SILENT WRONG ANSWER on custom page sizes — DISSOLVED BY T1 (2026-08-12)

`custom-page-sizes.wast` returned `0xffffffff` from `memory.grow` because the WAT assembler **dropped
`(pagesize N)` on the floor** and built an ordinary 64 KiB-page memory. The module never matched its
own source. It now refuses to build (`UnsupportedProposal`), so the silent wrong answer — the worst
failure mode in this codebase's taxonomy — is gone. The file's remaining failures are the by-design
class: a proposal wazmrt does not implement. If it is ever implemented, grow semantics need their own
test.

### ✅ T5 — RESOLVED (2026-08-12): investigated, and there was NO DEFECT to fix

`memory_max.wast` / `memory_max_i64.wast` reported `assert_unlinkable: non-link error InvalidLimits`,
which read as a stage misclassification. **All four assertions in each file use `(pagesize …)`.** With
the pagesize dropped, `(memory 0xFFFF_FFFF (pagesize 1))` became a *default*-page-size memory of 4 G
pages, which legitimately overflows → `InvalidLimits` at decode. The stage was never wrong; the memory
was. Both files went clean with T1.

⚠️ **The transferable lesson: a defect classified by its error message can be a shadow of a defect
three layers up.** T5 was triaged as its own item, in its own severity band, from a symptom that had
nothing to do with limits.

**Re-verified 2026-08-12** after all the T-work landed, because "not a defect" is a claim that should
be re-checked rather than trusted: `memory_max.wast` and `memory_max_i64.wast` do not appear in the
failing set at all, and the corpus contains **zero** `assert_unlinkable: non-link error` failures in
any of its 284 files. The class is empty, not merely these two files.

### 🟠 ✅ T3 — legacy `rethrow` — FIXED 2026-08-12. It was TWO defects, not one.

`legacy/rethrow.wast` is now **completely clean**; corpus 455 → 452. The triage saw only the first of
its three failures, because the runner records one failure per file. **Splitting the file revealed a
second, different defect** — and unlike T1, the module here is shared, so each assertion had to be
re-paired with it rather than split off alone.

**1. Runtime — a stale workaround (1 failure).** `rethrow-recatch` trapped with `UncaughtException`
instead of returning 23. `rethrow l` popped the label stack down past `l` before re-raising, to stop
the target's own handler from re-matching and looping. **`throwException` has done that properly since
2026-07-27** — it skips any try whose `caught` is set — so all the pop still did was destroy the
INTERVENING trys, which are exactly the ones that must catch. The label selects *which exception*;
propagation starts *where the rethrow is*.

⚠️ **The guard's own comment described the obsolete division of labour** ("`rethrow` avoids this by
popping the try before re-raising"), so the code that made the pop redundant documented it as still
load-bearing. **A workaround whose replacement lands elsewhere does not announce itself** — this is
audit-trigger category 1, found only because a spec test disagreed.

**2. Validation — accept-invalid (2 failures).** `rethrow l` must name a `catch`/`catch_all` block;
nothing else binds a caught exception. We checked only that the label *resolved*, so
`(func (rethrow 0))` and `(func (block (rethrow 0)))` were **accepted**, and at run time re-raised
whatever the enclosing frame had left in `handler_exn`. Same accept-invalid class as T1, in a feature
wazmrt does implement. Now `error.InvalidRethrowLabel`.

### ✅ T4 — was the TAIL-CALL proposal, IMPLEMENTED 2026-08-12

Corpus **288 → 275**, +176 passing. `return_call.wast` and `return_call_indirect.wast` are clean;
`return_call_ref.wast` 7 → 1; `legacy/try_catch.wast` (the file that produced the original symptom)
went 5 passed / 2 failed / 33 skipped → **31 passed / 1 failed / 7 skipped**.

⚠️ **The interesting part is `return_call_ref`, which had "shipped" with function-references.** It was
implemented as *call the callee, then jump to the epilogue* — semantically correct, and it passes
every shallow assertion. But a tail call's entire purpose is that **depth is unbounded**, and that
version grew the native stack per hop, so `return_call_ref.wast`'s deep-recursion assertions died at
the ~900-frame cap with `CallStackExhausted`. The real implementation reuses the frame:
`Frame.tail` reports the callee and `Instance.callFunction` LOOPS instead of recursing.

- **The buffers must be reused, not re-allocated.** `callFunction`'s allocator is an ARENA, so a
  fresh `locals`/args per hop would retain a million allocations for one invocation of
  `count(1_000_000)`. `locals_buf` and `Frame.tail_buf` grow and are reused; self-recursion keeps
  the same sizes, so after the first hop the loop allocates nothing.
- An **imported** callee still degrades to call-then-return — there is no frame of ours to reuse,
  and the host boundary is a real native call either way.
- Results are matched by **equality**, not subtyping: the callee replaces the frame, so its results
  *are* this function's results.

✅ **The `features.zig` COVERAGE PIN earned its keep.** Adding two opcodes broke the build with
*"opcode.Op has 240 members, features.zig was written against 238"* before the gate could silently
pass them. A new `tail_call` feature (14) was added to `Feature`, `opFeature`, and
`WAZMRT_FEATURE_TAIL_CALL` in `include/wazmrt.h` — the C enum casts straight across and must not
drift. **This is the pattern the three producer/consumer blind spots lacked: a mechanical check that
fails closed when a new case appears.**

**Still open:** `return_call_ref.wast` 1 and `legacy/try_catch.wast` 1, both cross-module type/tag
identity (see the GC section). ⚠️ *(This sentence also read "`try_delegate.wast` remains the
deliberate `delegate` refusal" — **it is not; `delegate` shipped 2026-08-18 and that file is
25\/0\/0.** And the two "still open" items above it are from an older snapshot; the corpus has had
zero failures since 2026-08-17.)*

#### The original misdiagnosis (kept — it is the lesson)

`legacy/try_catch.wast` fails to build with `UnknownInstr`, and the triage read that as "some legacy
`try`/`catch` variant we do not decode". It is neither legacy nor EH: lines 155 and 165 use
**`return_call` and `return_call_indirect`**. Opcodes **`0x12`/`0x13` do not exist anywhere in
wazmrt** — no `opcode.zig` entry, no feature flag. The instructions merely happen to live in an EH
test file.

So T4 is the **by-design class** (a proposal wazmrt does not target), *not* a defect — unless the
owner decides to target tail calls. **Scope decision, deliberately left open.** Note the cost is
lower than it looks: `return_call_ref` (function-references) is already implemented, and its tail-call
mechanism — `pc = ir.len` at `interp.zig` — is exactly what the other two need.

⚠️ **Third mislabelled item in this list** (T1's location, T5's existence, now T4's subject). The
triage classified 164 failures by their *first-failure text* alone, and that text names the symptom,
never the cause.

### 🟡 T5 — wrong error STAGE for oversized memory limits (2 failures)

`proposals/custom-page-sizes/memory_max.wast` and `memory_max_i64.wast` — first failure:
`assert_unlinkable: non-link error InvalidLimits`.

wazmrt raises `InvalidLimits` at decode/validate where the spec expects the failure at **link** time.
The module is correctly rejected, so this is a classification defect, not a safety one — but
`assert_unlinkable` deliberately refuses to green-wash a non-link error, and it is right to.

### Not on this list, but do not lose it

**3,038 skipped assertions** across the corpus are *not* failures and *not* passes — they are
assertions that never ran (`wast.zig` skips unhandled command forms, and cascades a skip to everything
depending on a module that failed to build). ⚠️ `utf8-invalid-encoding.wast` is **0 passed / 0 failed /
176 skipped** — UTF-8 name validation is entirely unverified by this corpus despite the 13th pass
recording it as fixed. Worth a separate look at whether the skip is the runner's gap or ours.

## 🔢 table64 (2026-08-12) — memory64's other half, missing for 16 days behind a "COMPLETE" claim

Corpus **372 → 288 failures**; `table_copy64` alone went from 22 build failures + 14 skips to **1,635
passing assertions**; `table_{init,fill,get,grow,set,size}64` are clean. 2,957 → 2,826 skipped, i.e.
~130 assertions that had never RUN now run.

`Module.readTableType` carried `if (limits.shared or limits.is64) return error.MalformedFlag; //
tables are 32-bit`, so a 64-bit table was refused at the first byte. Everything downstream then
hard-coded `.i32` for every table index, length and count operand. What it took:

- `tableAddrTy` in `validate` (the twin of `memAddrTy`) applied to `table.get/set/size/grow/fill`,
  `table.copy`, `table.init`'s **dst only** (`src`/`n` index the element *segment*, always 32-bit),
  and `call_indirect`'s callee index.
- `Instance.Table.max` widened `?u32 → ?u64` plus an `is64` field; `table.grow`'s overflow made
  saturating, since a 64-bit delta overflows the sum outright.
- Active-elem offsets take the **table's** index type, exactly as active-data offsets take their
  memory's.
- Entry ceiling is 2^32-1 for a 32-bit table and 2^64-1 for a 64-bit one (so only the 32-bit case
  actually bounds).

⚠️ **Two failures here were nowhere near where they pointed:**

1. `isOffsetForm` listed `offset` / `i32.const` / `global.get` — **not `i64.const`**. An
   `(elem (table $t) (i64.const 2) …)` offset was therefore not recognised as an offset *at all*,
   fell through to the element list, and was parsed as a **function index** → `BadImmediate`, an
   error about immediates raised from a place that had nothing to do with the actual mistake.
2. `limitsFit` compared only min/max, so a 32-bit table/memory satisfied a 64-bit import and vice
   versa — all eight cross-width imports in `memory64-imports.wast` linked when the spec requires
   them unlinkable. **The index type is part of the type**, not a detail of the limits: every index
   operand changes width, so the importer would have driven the object with wrong-width operands.
   `shared` was unchecked there too, and is now.

**Still open in this family:** `table64.wast` 2 (a `(module quote …)` → `BadCommand`, a runner gap,
plus its cascade).

## 🧬 GC type identity (2026-08-12) — three gaps, all mutually concealing

`type-subtyping` + `type-rec` + `type-equivalence`: **64 → 26 failures**, corpus 420 → 372.
`type-subtyping` alone went 43 → 12 (24 → 50 passing). Zero regressions.

**1. Declared supertypes were never checked (19 accept-invalid).** The decoder recorded
`supertypes[i]` and the validator trusted it, so a module could declare *any* type the supertype of
*any* other — `(array i32)` under `(array i64)`, a struct under a func, `(func)` under `(func (param
i32))`. `isSubtype`'s chain walk then agreed. ⚠️ **This is not a tidiness bug: it makes `ref.cast`
unsound.** The cast succeeds and the interpreter reads the value at a type it does not have. Now
`error.InvalidSubtype`, implementing §3.3.9 matching (params contravariant, results covariant, struct
fields extendable-but-positional, mutable fields INVARIANT).

**2. Finality was decoded and thrown away.** `0x50` (open) and `0x4f` (final) took the same branch, so
extending a final type was accepted. The assembler had the mirror bug: it emitted the sub form **only
when a supertype was present**, so `(type $e0 (sub (array i32)))` — `sub`, no supertype — went out as
a bare composite and came back FINAL. Fixing only the validator therefore rejected valid modules.

**3. Rec groups were flattened by the assembler (the big one).** `(rec …)` members were emitted
ungrouped, and the decoder had no group boundaries either — so every member became its own singleton
group. Types are canonicalised **by whole-group isomorphism plus position**, so this silently rewrote
the module into a different one: `(rec (func) (struct))` and `(rec (struct) (func))` define four
distinct types, but flattened they collapse to two. wazmrt now records rec extents and interns each
group's serialised form — internal references rewritten as positions, external ones as the target's
canonical id — in `Module.canonicalizeTypes`. `isSubtype` compares canonical ids.

⚠️ **THE THIRD PRODUCER/CONSUMER BLIND SPOT IN TWO DAYS**, after the data-count section (T1) and the
`0x50` wrapper above. Each time, `wat.zig` dropped something and `Module.zig` did not require it, so
the two halves agreed and the round trip looked clean. **Our assembler is not an oracle for our
decoder.** Any conformance failure that reaches the WAT path should be checked at BOTH ends before the
runtime is suspected — and a decoder rule with no matching emitter rule is a bug that hides itself.

## 🧬 ✅ Cross-module type identity — R1, FIXED 2026-08-12 (the 4th gap, and the largest)

Corpus **275 → 237**, 61,115 → 61,152 passing, **6 fewer SKIPS**, zero regressions across three
commits. `type-equivalence`, `type-subtyping`, `type-rec` and `imports` are all **clean**.
Triaged at 25 failures; it was **38**, because the triage counted the failures whose *message* named a
type mismatch and the same root cause was also emitting `TypeMismatch` at validation, silent
`assert_invalid` acceptances, and two wrong *encodings*.

**The defect.** A concrete `(ref $t)` is a `ValType` carrying a **module-local type index**. Link
matching compared two modules' expanded signatures with `std.mem.eql`, i.e. compared index numbers that
mean different things on each side. ⚠️ **Wrong in BOTH directions, and the accept side is a soundness
hole, not a conformance score:** `(ref $A)` at index 0 in one module and an unrelated `(ref $B)` at
index 0 in another compared EQUAL, so an import linked to an export of a type it never agreed to and
the guest received values it would read as something else. **Type confusion across a module boundary,
reached by ordinary linking.**

**The fix.** New `src/typematch.zig`: structural comparison walking both modules' type sections in
step, under *iso*-recursive rules (§3.3.10) — the unit of identity is the rec group, and two types
match only at the same position in equivalent groups. Equi-recursive comparison (unfold both to
infinite trees) is the tempting simplification and is **too permissive**: it equates a self-referential
group of one with a mutually referential group of two, which the spec keeps distinct. Import matching
uses subtyping (§4.5.3); globals are invariant when mutable, table elements always, tags always.
`Module` now keeps `rec_start`/`rec_len` and the type index of every function and tag — `Extern.func`
kept only the expanded signature, and **a signature is not an identity**.

**Three of the four defects were not "type comparison" at all**, which is why the estimate was low:

1. **`call_indirect` compared signatures, not index subtyping.** §4.4.8 wants the entry's type to be a
   *subtype* of the named one. Equality rejected valid calls; comparing signatures accepted invalid
   ones — `(sub (func))` and `(sub final (func))` have identical params and results and are **different
   types**, so a final type answered a call naming the extensible one and no trap fired.
2. **The assembler dropped element-segment types.** Two of the eight elem encodings have `funcref`
   baked in and carry no type byte (the func-index form's elemkind; flag 4). The assembler chose them
   by *shape*, so any other element type was silently discarded and every
   `(table (ref null $t) (elem $f))` rejected its own initializer.
3. **Inline function types were identified with rec-group MEMBERS.** §6.6.12 allows only a singleton,
   final, no-supertype type; `internSig` matched on params/results alone.

⚠️ **A FOURTH producer/consumer blind spot** (after the data-count section, the `0x50` wrapper and the
flattened rec groups above). Same shape every time: `wat.zig` dropped something, `Module.zig` did not
require it, the round trip looked clean. The tally is now four in three days — treat "our assembler is
not an oracle for our decoder" as a standing rule, not an observation.

⚠️ **A CACHE KEY MUST NAME EVERYTHING THE ANSWER DEPENDS ON.** The matcher memoises rec-group pairs.
Keyed on the two *start indices* alone it cached a statement about no particular modules, so one link's
verdict was served to an unrelated later link — 32 import assertions flipped. **It was caught only
because `imports.wast` regressed 5 → 21; every file R1 was aimed at improved either way.** A win in the
target files is not evidence the change is correct — diff the WHOLE per-file summary, every run.

✅ **CLOSED 2026-10-27 — `zig build test-security` cannot pass from this repo's cwd.** `D:` is **exFAT**, which has no
symlinks, and those tests plant symlink fixtures under the cwd's `.zig-cache/tmp` — hence the step's
"run from an NTFS cwd" note. Verified by running the same test binary from a `C:` cwd: 3/3 OK. **Not a
regression, and not something to "fix" in `wasi.zig`'s resolver.** *(Closed by moving the FIXTURE, not
the resolver: the two tests scratch in the OS temp dir via `osTmpDir`, as wasmrt's tests always did with
`std::env::temp_dir()`. From `D:`: `test` 842/842, 0 skipped; `test-security` 3/3.)*

⚠️ **THE SAME DEFECT WAS IN THE SHIPPED C ABI, AND ALMOST GOT WRITTEN OFF.** `capi.zig`'s
`define_instance` path — one guest module's import bound to another's export — compared the two
expanded signatures with `a != b`, i.e. exactly the module-local-index comparison this whole entry is
about, in the path an *embedder* actually uses. It now goes through `typematch`. Two things about how
it was found are worth more than the fix:

- A first grep for `funcTypeEq|matchExtern|TypeMismatch` in `capi.zig` returned nothing, and that was
  nearly recorded as "the C ABI does no import type checking at all". It does check — just under
  different names, inline, with raw `!=`. **A grep for the names you expect finds the code you
  expected to exist, not the code that is there.**
- The path had **no behavioural test** (only a symbol-existence entry in `wazmrt_abi_symbols.c`), so
  nothing would have caught either the original defect or a bad fix. A test now pins both directions:
  the same type reached through a different index must LINK, and a different type at the same index
  must be REFUSED. Verified discriminating by inverting the assertion and watching it fail — **a new
  test that has never failed has not been shown to test anything.**

## 🔗 ✅ Reference identity across a link — R2, FIXED 2026-08-13 (five causes, 44 failures)

Triaged as 35 failures in `elem` / `linking` / `instance` / `linking0` / `linking3`; closing them
took 44 out of the corpus (**237 → 193**, 61,152 → 61,187 passing, 2,649 → 2,637 skipped) because
three of the five causes were also failing files nobody had attributed to R2. Programme state and the
method lessons are in `roadmap.md` → "R2 IS DONE"; this entry is the defect record.

**C1 — a `funcref` was a bare function index (17).** `interp.zig`'s `call_indirect` carried the
comment `// funcref value = function index` and resolved it against `self.inst`. A funcref that
crossed an instance boundary — a shared table, a `funcref` global, a param, a result — therefore
named *a different function*: whatever sat at that index in the reader's module.

- **It stayed self-consistent, which is why it read as correct.** `checkIndirectType` also read the
  callee's type from the reader's module, so the type check agreed with the wrong function.
- **It was reachable by ordinary linking**, not by anything adversarial: an imported table exists to
  be written by one module and read by another.
- The `linking.wast` `$Mt`/`$Ot` pair predicts six observations exactly under the hypothesis (Mt
  reads slot 1 as its own `h` = −4, Ot reads slot 3 as its own imported `$h` = −4, …). Constructing
  that prediction *before* touching the code is what identified the cause in one pass.
- ⚠️ **The symptom was already written down as acceptable.** A comment in the active-element loop
  described "the importer chooses the function indices, and the *owning* module reinterprets them"
  as a consequence of a *rejected* module — the general defect was in the sentence and went unread.
- Fix: `interp.Store` holds the instances that share reference values; a funcref is
  `(slot+1)<<32 | func_index`. Slots are tombstoned on `deinit`, never reused, so a stale funcref or
  an arbitrary integer from the C ABI is a clean `UndefinedFunc`, never a dangling pointer.
  Cross-store linking is `error.CrossStoreLink`. Cross-instance `call_indirect` compares types
  through `typematch`, as R1 made imports do.
- ⚠️ **`Instance.init`/`initWithImports` are gone**, replaced by `instantiate`/
  `instantiateWithImports` taking a destination pointer: an instance's ADDRESS is part of its
  identity, and element segments create funcrefs naming it before instantiation returns.

**C2 — an imported global was copied by value (1).** `Imports.globals: []const Value`, so a
`(mut i32)` import was a snapshot and the exporter's `global.set` was invisible. `Instance.Global` is
a shared cell now, like `Memory` and `Table` already were. ⚠️ **The C ABI had the same defect on a
path the corpus does not reach**: `define_instance` read a published instance's global once at link
time, commented as "a snapshot, which is what the ABI can carry". Same shape as R1's `define_instance`
finding, one release later.

**C3 — the §5.5.6 typed-table form did not decode (8).** `0x40 0x00 tabletype expr` gives a table an
explicit initializer; `0x40` is not a valtype byte, so the whole form failed `BadValType`. It is the
*only* way to declare a non-nullable element type — there is no null to start the slots from. Two
more defects sat behind it: the active-elem/table type check compared families with nullability
erased instead of subtyping (§3.5.11), and once that became real subtyping it rejected four valid
modules because the decoder recorded elem forms 0–3 as `funcref` when §5.5.12 gives them `(ref func)`.
⚠️ The type check carried a `Don't "fix" it again` retraction: right about the mechanism, wrong about
the rule.

**C4 — `(module definition)`/`(module instance)` unimplemented (8) — a HARNESS gap hiding a real
defect.** `instance.wast` scored 0 passed / 8 failed / 12 skipped and *every* failure was the runner.
With the commands implemented it read 10/2, and the 2 were genuine: `Exception.tag` was the throwing
module's tag INDEX compared against the catching module's index. `instance.wast` imports one tag
twice and throws with the second, catches with the first — one tag, two indices, no match, so the
exception fell through to `catch_all`. **An exception routed to the wrong handler**, and `wast.zig`
returned no identity at all for a tag import ("just a local identity in this module's tag index
space"). Tags now carry a store-wide identity: defined tags get a fresh one, imported tags adopt the
provider's. That also took `try_table` 6 → 4, `tag` 1 → 0, `legacy/try_catch` 1 → 0.

**C5 — active data segments were applied before active element segments (1).** §4.5.5 runs the
element inits (steps 9–12) before the data inits (13–14). A module with an out-of-bounds data segment
aborted before its element segments ran, so entries the spec requires to persist in an imported table
were never written (`linking0.wast` slot 7). `linking.wast` hid this: an earlier module had already
written that slot, so the read looked right for the wrong reason. Second half: a
partially-instantiated instance was thrown away, killing the funcrefs its segments had already
stored. Instantiation is now `allocate` (§4.5.4) + `applyActiveSegments` (§4.5.5), and the store
adopts an instance whose segment init traps. ⚠️ The first cut left the allocation errdefers in scope,
so the same storage was freed twice — caught immediately by the existing "a rejected module cannot
leave entries in another module's table" test.

**Every fix has a `.wast`-level regression test, and the two most important were confirmed to FAIL
against the restored old behaviour before being kept** — the funcref-in-a-table one, and the
funcref-in-a-global one, which reproduced `elem.wast`'s `CallStackExhausted` symptom exactly.

## 🚧 ✅ First-module failures that blacked out whole files — R10, FIXED 2026-08-13 (416 assertions)

Nine core spec files failed on their FIRST module and took every remaining assertion into
`NoTarget`. Thirteen failures, ~420 suppressed assertions, and +1,536 bytes to fix — the best ratio
of the series. Programme state is in `roadmap.md` → "R10 IS DONE"; this entry is the defect record.

**C1 — `extern.convert_any` / `any.convert_extern` existed only in constant expressions (172).**
`validateConstExpr` and `evalConstExpr` both implemented `0xFB 0x1a`/`0x1b`; there was no `Op`, so a
function BODY using one was `UnknownInstr` at the assembler and undecodable after it. `ref_test`,
`ref_cast`, `br_on_cast`, `br_on_cast_fail` and `extern` all open with such a module. **A feature
implemented for one of its two contexts reads as implemented.** The internal tags went in the
unassigned `0x16`/`0x17` slots, so the raw-byte guard is now three ranges.

**C2 — `br_table` carried a cross-label rule the spec does not have (161).** A "#2f" audit finding
added a pairwise subtype check between each label and the default, reasoning that `popVals` cannot
catch a mismatch once the stack is polymorphic. True, and beside the point: §3.3.5.9 wants one `[t*]`
that is a subtype of every label's type, and after `unreachable` the stack supplies ⊥, which is a
subtype of everything. `br_table.wast` names the case `meet-bottom` and requires it ACCEPTED.

- ⚠️ **Deleted, not narrowed.** In reachable code the pops already catch a genuine mismatch, because
  the first label leaves a concrete type the next label's pop must satisfy. What remains is the
  Appendix algorithm verbatim: arity equality plus `push_opds(pop_opds(label_types(l)))`.
- ⚠️ **A unit test encoded the invented rule** and had to be inverted with the code. Its comment
  claimed the check "never rejects a valid subtyped `br_table`".

**C3 — `popVals` + `pushVals` is not `push_opds(pop_opds(…))`.** The probe pops ⊥ and pushes back
CONCRETE declared types, so probing label 0 poisoned label 1's probe — `meet-bottom` then failed
"expected f64, found f32" for a second, different reason. `popPushVals` puts back what it took.

**C4 — flat `else $l` / `end $l` unconsumed (5).** §6.5.2 lets a block's label be repeated at its
`else`/`end` as a redundancy check. Unconsumed, the id was assembled as the next instruction and came
back `UnknownInstr` naming a label, killing `stack.wast`. It is now consumed *and verified against
the open block*, which is the only reason the form exists.

**C5 — `br_on_non_null` popped the label's types wholesale (33).** The label's last type is the
non-null `(ref ht)` and the operand is `(ref null ht)`, so popping `lt` asked the stack for the
non-null form — "expected anyref_nn, found anyref" — and rejected the canonical idiom the
instruction exists for. Two files.

**C6 — `br_on_cast_fail` carried `src` instead of `src \ dst` (25).** With a NULLABLE target a null
matches and takes the fall-through, so the value reaching the label is non-null. The subtraction was
already implemented eleven lines below, for br_on_cast's fall-through — **the same rule applied to
one of the two paths that need it.** `br_on_cast_fail.wast` names the case `null-diff`.

**Also fixed: `nullexnref` was modelled as `nullref`**, the ANY-family bottom. Harmless until
`(ref.null noexn)` started decoding to the exn head, at which point the two spellings of one type
disagreed and `(global $nullexn nullexnref (ref.null noexn))` was a `TypeMismatch` against itself.

**Residue (32 assertions), diagnosed and left:** `ref_null.wast` 27 needs distinct BOTTOM types —
we fold `nullfuncref`/`nullexternref` onto `funcref`/`externref`, losing the bottom-ness that lets
them flow into a concrete `(ref null $t)`, and fixing it is a `types.zig` lattice change with wide
blast radius. `id.wast` 5 is a lexer gap on exotic and quoted identifiers.

## 📜 ✅ The runner could not build a quoted module — R5, FIXED 2026-08-13 (1,291 assertions)

A single `return error.BadCommand` in `wast.zig`'s `moduleBinary`, commented
`// (module quote …) not supported yet`, was suppressing **1,291 assertions — more than half of every
skip in the suite**. A `(module quote "…")` gives the module as SOURCE TEXT, which is how the spec
tests anything about text: malformed literals, bad tokens, invalid names. Programme state is in
`roadmap.md` → "R5 IS DONE"; this entry is the defect record.

- The fix is small: concatenate the string pieces (the lexer has already resolved escapes to bytes,
  so `"\80"` really is byte 0x80 — the point of the whole UTF-8 corpus), wrap in `(module …)` unless
  the text already opens one, and assemble.
- ⚠️ **The wrapping test has to be exact.** Wrapping an already-complete module yields
  `(module (module …))`, which fails to assemble — and would then score a malformed module as
  correctly rejected **for the wrong reason**. Same false-pass shape as R4's `StackUnderflow` case,
  which is why the check looks for `(module` followed by a delimiter rather than a bare `startsWith`.
- `assert_exception` was skipped as an unknown keyword too — 41 assertions across `throw.wast`,
  `throw_ref.wast`, `try_table.wast` and the legacy EH files, i.e. exactly the ones that check
  exceptions ESCAPE.

**R8 was a subset of this and was filed as its own item.** `utf8-invalid-encoding.wast` is 176
`assert_malformed (module quote …)`; all 176 now run and **pass**. UTF-8 name validation was correct
all along and had simply never been executed — the item's own question ("is the skip the runner's gap
or ours?") had the right shape and the answer was "the runner's".

**What it revealed is larger than what it fixed: 215 accept-invalids in the WAT assembler**, the
class R4 had just closed for the binary decoder, in a surface nothing could previously reach.
~146 are fixed here because they are one theme:

- **`std.fmt.parseInt`/`parseFloat` were being used as the wasm literal grammar.** Zig accepts `_`
  where wasm forbids it (`0x_100`, `0x00_`, `0xff__ffff` — the separator must sit *between* digits)
  and `parseFloat` takes a leading-point form (`.0`, `.0e0`) that wasm requires a digit before.
  Replaced by `validIntLit`/`validFloatLit` over §6.3.1.
- **Out-of-range constants were silently TRUNCATED.** `i32.const 0x100000000` compiled to `0`;
  `v128.const i8x16 0x100 …` to sixteen zero bytes; `f32.const 0x1p128` to `+inf`. These are wrong
  VALUES from source that looks fine, not merely missed assertions. Each `v128` lane is now bounded
  by its own width, and a float literal that rounds to infinity is refused unless it *is* `inf` —
  a guard that, written as a bare `isInf`, rejects `inf` itself.
- **A bare `-nan` lost its sign bit** (applied only on the `nan:…` path). NaN sign is observable via
  `reinterpret`/`copysign`, so this was a wrong value too; it had been failing since before R5.
- **`(f32.const nan:arithmetic)` assembled.** Those two spellings are result MATCHERS for an
  assertion, never values in a module; `wast.zig` recognises them itself because it must compare a
  *class* of NaNs rather than a bit pattern.

**The remaining 88 are R9** — see `roadmap.md`. They are core-file accept-invalids in the text front
end: type-use ordering (35), token separation (15), SIMD lanes (8), and a spread of ~30.

## 🛡️ ✅ Accept-invalid in core spec files — R4, FIXED 2026-08-13 (five causes, core class now ZERO
## when measured through the paths the corpus could then reach — see R5 above, which found 88 more)

The class the whole T1 → R4 arc was about: modules the spec calls invalid that wazmrt accepted and
would then happily execute. **Every one in a core spec file is closed.** Programme state and the
method lessons are in `roadmap.md` → "R4 IS DONE"; this entry is the defect record.

**C1 — a table with a non-defaultable element type and no initializer (5).** `(table 0 (ref func))`
declares slots that have no starting value, and no length saves it: even at 0 entries `table.grow`
would have to invent one. Unchecked. **And the exemption was unchecked too** — a table using
§5.5.6's `0x40` initializer form could name a const-expr of any type, with only the interpreter
finding out at instantiation.

- ⚠️ **Why it was invisible: the assembler erased the distinction.** `(table N reftype initexpr)` was
  lowered to a synthetic active element segment of N copies of the initializer, recorded at the site
  as safe because the resulting table state is observably identical and the `0x40` encoding "is not
  required for the execution assertions". The state is identical; the module is not. A table with an
  initializer and a table with an element segment differ in precisely the property the rule needs.
  The assembler now emits the real form, and the N-copy allocation (plus the
  `max_table_init_copies` cap that existed only to bound it) is gone.

**C2 — `try_table` catch labels resolved one frame too deep (3, plus 1 false reject).** A catch
clause's label indexes the try_table's ENCLOSING scope (EH proposal §3.4 validates the catches in
`C`, only the body in `C, labels [t2*]`). `wat.zig` pushed the try_table's label before resolving
catch targets, `validate.zig` resolved them after `pushCtrl`, and `interp.zig` branched to
`d + c.label`.

- ⚠️ **All three were wrong in the same direction, so they agreed and the corpus was green.** This is
  the producer/consumer blind spot with three parties instead of two, and no test could have found it
  — the round trip is self-consistent. Only the spec rule exposes it.
- ⚠️ **It produced an accept-invalid and a false reject simultaneously.**
  `(func (result exnref) (try_table (catch 0 0)) (unreachable))` was accepted (label 0 is really the
  function block `[exnref]`; a plain `catch` delivers `[]`), and
  `(func (result exnref) (try_table (catch_ref $e 0)) …)` was rejected (the same label fits exactly).
- Fixing it required updating six in-repo tests that encoded the old convention — four hand-built EH
  binaries and two WAT modules.

**C3 — a block type naming an out-of-range type index (2).** `(block (result (ref 1)))` in a module
with one type must be "unknown type". `readBlockType` could not decode the canonical multi-byte
valtype (`0x63/0x64 heaptype`), so the assembler interned a function signature and emitted a type
INDEX instead — **manufacturing index 1 as the block's own signature**, self-referentially, which
made the module valid. Both halves are canonical now; `BlockType` gained a `.ref` variant because the
decoder cannot resolve a concrete heap type to its family head without the module's kinds.

- ⚠️ **The `if` form of the same test was already "passing" — for the wrong reason.** It failed
  `StackUnderflow` on an unrelated malformation, scoring as a correct rejection. A negative assertion
  satisfied by the wrong error is a false pass, the same family as `isOurLimitation`.

**C4 — an imported tag's result type unchecked (1).** The tag-section walk iterated `module.tags`,
which is the DEFINED tags only; imported tags lead the index space. Half a space is not a space —
the same shape as the imported/defined splits in the funcref and global work.

**C5 — the start function treated as declaring a `ref.func` (1).** §3.5.1 builds `C.refs` from
`funcidx(module with funcs = ε with start = ε)`: `start` is erased along with the function section,
so "the module runs it" does not double as "the module may take its address".

- ⚠️ **The wrong rule was written down three times** — in the code, in the comment above it ("a
  global initializer, an element segment, an export, **or the start function**"), and in a unit test
  asserting the start case valid under the heading "each of the four declaring positions". There are
  three. A test that restates the code's misreading is not evidence.

**Two more, found after the five landed, both false rejects.** `exnref_nn` was defined in `types.zig`
and taught to `opcode.readBlockType` but never to `Module.readValType`, so `(ref exn)` worked as a
block type and was `BadValType` in every other position; and `checkCatch` compared the materialized
exception reference as the nullable `exnref` when `catch_ref` produces a non-null `(ref exn)`. Fixing
the first only changed the second's error message — **a failure's cause count is not known until it
passes**, third pass running.

## 🧮 ✅ GC array bulk ops — R3, FIXED 2026-08-13 (six ops missing, 225 assertions unblocked)

Triaged as "four ops absent from `opcode.zig`, ~10 failures". It was **six** ops and 16 failures, and
the failure count was the least interesting number in the item. Programme state and the method
lessons are in `roadmap.md` → "R3 IS DONE"; this entry is the defect record.

**The six.** `array.new_data` (`0xFB 0x09`), `array.new_elem` (`0x0a`), `array.fill` (`0x10`),
`array.copy` (`0x11`), `array.init_data` (`0x12`), `array.init_elem` (`0x13`). `array.fill` and
`array.copy` were never named in the triage because their files died on the first instruction and
reported one failure each having run **nothing**.

**Where they died was the ASSEMBLER, not the decoder.** Every failure message read `UnknownInstr`,
which `wat.zig` raises — the `.wast` corpus reaches the decoder only through the text path. The item
was filed against `opcode.zig` (correctly, as the root) but the *observable* was one layer up. Same
producer/consumer pair as the four incidents in the section below, in the direction that is easier to
miss: the emitter had no rule because the op did not exist.

**Three semantic traps the ops themselves carry.**

- ⚠️ **`array.new_data`'s two operands are in different units** — offset in *bytes*, size in
  *elements* — so the segment bound is `offset + size × width`. Unscaled, a 12-byte segment would
  serve twelve `i32`s: **36 bytes past the end**, on a path the unvalidated runner also uses.
- ⚠️ **`array.copy` may name the same array twice**, so it is `memmove`. Every non-overlapping case
  passes with a forward copy; a backward overlap smears one element across the range.
- ⚠️ **`array.copy`'s element check cannot compare `unpacked()` types.** Packed `i8` and plain `i32`
  both project `i32` onto the operand stack, so the projection says `(array i8)` and `(array i32)`
  are compatible — and the copy then moves values between different storage widths. Storage forms are
  compared first, and only then value-type subtyping.

**Two defects found INSIDE the R3 files that were not R3.** ("A failure's cause count is not known
until it passes" — twice in one item.)

1. **`isRefType` (assembler) listed only `funcref`/`externref`** while `shorthandRefType`, twenty
   lines away, held all ten abstract heads. `(elem $e i31ref …)` therefore fell through to the
   func-index form and read `i31ref` as a function name → `BadImmediate`, three steps from the cause.
   Deduplicating onto `shorthandRefType` closed **R6 entirely** (`i31.wast` 8 → 0) and took
   `br_on_cast`/`br_on_cast_fail` 5 → 2 (core) and 6 → 3 (`custom-descriptors`).
2. **`call_indirect $t` with no type annotation would not assemble.** The table index was consumed
   only if a `(type …)`/`(param …)`/`(result …)` followed, but the type use is optional (absent =
   `[] -> []`), so `(call_indirect $t (i32.const 0))` left `$t` to the operand loop, which tried to
   assemble a *table name* as an instruction → `UnknownInstr`. `isIndexAtom` is the correct
   predicate, and the flat `br_table` fix had already learned this.

**🔴 An accept-invalid found by reading, not by a test: a raw `0xC5` byte executed as
`i32.trunc_sat_f32_s`.** Found while looking for free `Op` values. `0xc5..0xcc` are internal tags for
the saturating-truncation ops (real wire form `0xFC` + sub-opcode), and `immediateKind` classifies
`0x45...0xcc` as `.none`, so eight bytes that are **not wasm opcodes at all** decoded and executed as
real instructions. The guard that exists precisely to stop this covered `0xd7..0xfa` only — the range
its author was debugging — and `0xc5..0xcc` already existed when it landed. Now two ranges,
`0xc5..0xcf` and `0xd7..0xfa`, because `0xd0..0xd6` are genuine single-byte ops in between; the
regression test asserts both the rejections and the acceptance of `0xc0..0xc4` and `0xd0..0xd6` on
either side.

**Tests.** Six in-repo tests (`wat.zig`, `opcode.zig`) rather than corpus-only, because the `.wast`
suite lives on removable media and cannot gate a commit. Three were confirmed to FAIL against
deliberately broken implementations — width scaling removed, `memmove` reduced to `memcpy`, the
packed-storage comparison disabled — before being kept.

## 🧾 ABI-2 build (2026-08-11) — bugs and near-misses found while replacing the C ABI

None of these shipped; all were caught by a gate or a test. Recorded because each is a **shape** that
will recur, and four of them compile perfectly.

1. 🔴 **`ArenaAllocator` moved after `allocator()` was taken → dangling allocator.** Instance slots were
   stored by value in an `ArrayList`; the list grew, the arena moved, and the interpreter kept
   allocating through the old address. **Compiles cleanly, crashes on the second instantiation** (four
   tests, allocator panic). `interp.Instance` embeds an arena and has the same constraint. Fix:
   heap-allocate, store pointers. → invariant in `design-decisions.md`.
2. 🟠 **`zig build-obj` on a library file proves almost nothing.** `features.zig` "compiled" standalone
   while referencing `Module.types`, a field that does not exist — an unreferenced `pub fn` is never
   analysed. Only building it into the test target found it. **Never treat a standalone object build as
   a check that a library file is correct.**
3. 🟠 **Near-miss: a gate wrong in the FALSE-POSITIVE direction.** The first feature-gating draft
   flagged `comp_types.len > 0` as GC, but that slice holds function signatures too — it would have
   refused **every** module under a disabled-GC config. Caught before commit. A gate that over-refuses
   is how a feature gets turned off and stays off.
4. 🟠 **A gate demonstration that tested the wrong mechanism.** Proving the symbol gate by renaming
   `wazmrt_bytes_delete` failed at Zig *compile* time — `module_new_wat` calls it internally — so it
   never reached the linker. Use a symbol nothing calls internally, or you have demonstrated the
   compiler.
5. 🟡 **`ffi-demo` passed its script as a RELATIVE path**, resolved against the process cwd. It worked
   from the repo root and failed everywhere else — including `zig build --build-file` from another
   drive, which is exactly how the sandbox tests must be run here. Fixed with `addFileArg`. The old
   step had the same defect and nobody had run it from elsewhere.
6. 🟡 **Hand-assembled wasm fixtures were wrong three separate times** — a reused type index that gave
   a function a parameter it never read, and two custom/section size bytes miscounted. Each surfaced
   only as "failed to decode module". Byte counts now sit in comments beside each section so the next
   edit is checkable by reading.
7. 🟠 **PowerShell `Set-Content` corrupted a `cmem/` file** — added a BOM and mojibake'd every em-dash
   and emoji. ⚠️ **Invisible in a terminal**, which renders the damage back as the same glyphs; caught
   only by reading raw bytes. Reverted with `git checkout` and redone with the editing tool. **On this
   machine, never write these files through PowerShell redirection or `Set-Content`.**

## 🔴 ✅ Fixed 2026-08-10 — `--ro-dir` DID NOT PREVENT SYMLINK CREATION (real security hole)

**A guest could plant symlinks inside a read-only preopen.** Found by the owner asking a design
question — *"we do not want the wasm runner creating symlinks at runtime"* — not by any test.

Three failures, each sufficient on its own:

1. **There was no `rights.path_symlink` constant at all.** The bit list jumped `1 << 23` to `1 << 25`;
   bit 24 simply did not exist.
2. **So `write_mask` could not contain it**, and `--ro-dir` (`all & ~write_mask`) therefore never
   stripped it.
3. **`wPathSymlink` demanded `rights.path_open`** — a READ right, which survives `--ro-dir` by design.

⚠️ **The existing read-only test passed throughout.** It asserts `ro & write_mask == 0`, which is
**trivially true for a right that is not in write_mask**. A mask test only covers the bits someone
remembered to define — so the guard and the gap had the same blind spot. The regression list now names
`path_symlink` explicitly; mutation-verified (removing it from the mask fails with *expected 0, found
16777216*).

**Fixed:** the constant exists, it is in `write_mask`, and the handler demands it. `493/493` and
`test-security` 3/3 after.

⚠️ **The Rust port had this right all along** — `PATH_SYMLINK = 1 << 24`, in `WRITE_MASK`, and
`path_symlink` demands it. Another instance of the same shape as the validation gap: **the property
held in one implementation and not the other, and nothing compared them.** A cross-runtime diff of the
rights masks would have found it in a minute; that is now a T12 item in the port.

**What was NOT affected:** an escaping target (absolute, or lexically climbing) was already refused at
creation in both runtimes, and the resolver refuses to follow one out at open time. So this was
"a guest may plant an in-sandbox link in a directory declared read-only" — a rights/authority breach
and a landmine for a later privileged reader, not a direct sandbox escape.

## ✅ Fixed 2026-08-10 — invalid-module diagnostics now match wasmtime

An invalid module reported a bare `TypeMismatch`: no offset, no function, no expected/found. Now:

```
error: 'x.wasm' is not a valid module at offset 33 (function 0): type mismatch: expected i32, found i64
```

🔒 **Matched against the real tool, not from its docs.** wasmtime 47.0.2 on the same module says
`Invalid input WebAssembly code at offset 33: type mismatch: expected i32, found i64`. **The offset is
byte-identical** because both count from the start of the module, so the two tools' numbers are directly
comparable on one file — verified on two modules (offsets **33** and **61**). The function index is ours
to add; wasmtime omits it, and it is what makes a twenty-body module tractable.

**A side channel, because a Zig error set carries no payload** — `error.TypeMismatch` is a bare tag, so
there is nowhere on the error to put the two types. `validate.FailureSite` is `threadlocal`, cleared on
ENTRY so a module-level failure reports no location rather than inheriting the previous module's.

**The offset costs nothing on the happy path.** `popExpect` already knew both types and the driver loop
already tracked `pc`; the byte offset is derived **only on failure** by re-decoding that one body with
`opcode.decodeBodyTracked` and adding `code.body_offset` — the same cold-path trick
`Instance.frameOffset` uses for trap frames. So nothing is stored per instruction. (The Rust port keeps
a `u32` on `Instr` instead, which is free in its existing padding — different trade, same result.)

Both CLI paths share one formatter, so they cannot drift into describing the same module differently.
A non-type failure keeps the offset and honestly reports no types.

⚠️ `ValType` is a **non-exhaustive** enum, so `` would be undefined on a value outside its
fields; `std.enums.tagName` returns null and the report falls back to the bare error name.

**Measured:** `zig build test` **489/493 in all four modes**; wasmtk WASI corpus **376/376 unaffected**;
`.wast` runner untouched (`if.wast` 216/0, `start.wast` 10/0).

## ✅ Fixed 2026-08-08 — **the two paths that EXECUTE were the two that never validated**

Found from the wasmrt side, while resolving a port punch-list item carried since T7 as "wazmrt runs
this module and wasmrt refuses it, so the *port's* type-checker is wrong". It was not. The module is
ill-typed and **wazmrt's own validator says so** — it simply never ran on that path.

| CLI path | validated before? | now |
| --- | --- | --- |
| `wazmrt <module>` (summarize) | ✅ | ✅ |
| `wazmrt <script.wast>` | ✅ | ✅ |
| `wazmrt <module> <export>` | ❌ **executed unvalidated** | ✅ |
| `wazmrt <module>` → WASI `_start` | ❌ **executed unvalidated** | ✅ |

⚠️ **The asymmetry was the bug: the paths that actually run code were the ones that did not check it.**
The help text has always advertised "decode, validate, execute".

**It was not theoretical, and half of it was already known.** `runFunction` still carries the comment
recording the cost: an export index the decoder never cross-checks against the function space reached
a `.?` and was *undefined data in ReleaseFast — a segfault from a 31-byte module*. That was patched
**defensively at the one site where it was noticed**, and the root cause left in place; every other
site that assumes validation has run had the same exposure.

**The fix** is one guard in `run()`, on the **`will_execute`** predicate that already existed to gate
pin verification — so a third execute path added later inherits it rather than having to remember.
Placed **after** the pin gate deliberately: authorization first, so an unauthorized module is refused
as unauthorized rather than having its contents inspected and reported on.

**Measured, and it refuses nothing legitimate:**
- `zig build test` — **489/493, 4 skipped, 5/5 steps**: identical to the frozen baseline.
- wasmtk WASI corpus — **376/376 modules unaffected**, zero refused.
- `.wat` corpus — **534 files, exactly 2 refused**: the byte-identical `39_JstyperMixed` round-trip
  artifacts, genuinely ill-typed (`if (result f64)` with both arms pushing `i32`). wasmrt refuses the
  same two, so the runtimes now agree exactly — **532 valid, 2 invalid**.
- The `.wast` runner is untouched (`if.wast` 216/0, `start.wast` 10/0).

🔒 **This is deliberate oracle drift.** wazmrt was frozen at `d0deab4` as the reference oracle for the
Rust port; the owner authorized the change in both repos concurrently, and wasmrt's
`scripts/wazmrt-baseline.txt` was re-baselined in the same breath rather than left for
`check-wazmrt.sh` to report later as an accident.

⚠️ **Lesson for anyone citing this runtime as an oracle: name the subcommand.** "wazmrt runs it" was
never evidence of validity while the run path skipped validation, and a runtime that *executes* an
invalid module is over-permissive, not authoritative. That mistake cost the port two releases of
carrying a phantom defect.

*(Build note for this machine: `zig build` on the `D:` drive fails with `error: Unexpected` — a Zig
cache/filesystem interaction, not a code problem. Build with
`--cache-dir C:\…\zigcache --global-cache-dir C:\…\zigcache\g`.)*

## 13th audit pass (2026-07-21) — the pass where we finally RAN the official spec testsuite

**The lens that mattered: stop reasoning about the code and run the oracle.** Twelve passes had reviewed
this code; none had executed the upstream `WebAssembly/spec` testsuite. Doing so found a crash and two
wrong-value classes within minutes, all in files the suite has always contained. *Standing lesson, now
demonstrated twice: an unexecuted oracle is not coverage. The recorded reason the SIMD `min`/`max` bug
survived eleven passes was "no `simd_*.wast` has ever been run" — and that was still true.*

Run it with `zig build conformance -Dtestsuite=<spec>/test/core` (shallow sparse clone of `test/core` is
enough). **Score: 57 827 passed / 752 failed / 4 507 skipped over 258 files.**

### Found by the testsuite

- **Guest-controlled STACK OVERFLOW.** A guest `call` recurses natively, so `max_call_depth` is all that
  stands between a runaway module and a dead process. It was 1024, calibrated against ReleaseFast frames
  — but **Debug's larger frames exhaust the native stack at ~878 guest frames**, so the guard never fired
  and the process segfaulted. `call.wast`'s `runaway`/`mutual-runaway` cases exist precisely to test this.
  Lowered to **512** (~1.7× headroom in the most expensive build) so every build mode behaves the same: a
  program must not trap in one build and run in another. The frame count is only a proxy for the real
  resource (host stack bytes) — a C-ABI embedder calling in on a small thread stack can still run out.
- **Names were never validated as UTF-8** (§5.2.4) — 528 accept-invalid assertions across
  `utf8-import-module`/`utf8-import-field`/`utf8-custom-section-id`. The check belongs in `readName` (the
  one place every name flows through) plus the custom-section id, which reads its name inline.
- **Hex float literals were parsed by `std.fmt.parseFloat`, which TRUNCATES** a hex mantissa longer than
  ~17 digits instead of rounding. The **assembler** therefore emitted a constant one ULP low: the same
  number written in decimal and in hex compiled to *different modules*. `wat.parseFloatLit` now parses hex
  itself (u128 significand + sticky bit, round-to-nearest-ties-even) and `wast.zig` shares it, so an
  `assert_return` expectation and the module it checks can never disagree about what a literal means.
  **Third upstream Zig issue** this project works around — unlike the other two, cheaply.
- **`v128.const` was rejected in constant expressions**, so every `(global v128 (v128.const …))` — the
  form LLVM emits for any SIMD global — failed to validate. It hid behind the CLI's invoke path, which
  does not validate.

### The `.wast` runner had no v128 support at all

A v128 is **two** result slots, so every SIMD assertion failed as `arity 2 != expected 1` and **none had
ever run**. Added v128 literal parsing for all six shapes (arguments *and* expectations), lane-wise float
matching so per-lane `nan:canonical`/`nan:arithmetic` work, and slot-aware arity.
**SIMD went from 848 passed / 23 985 failed to 24 951 passed / 2 failed**; the two remaining are assembler
feature gaps, not wrong answers.

*Method note, twice-earned:* the first round-trip check was **vacuous** — argument and expectation go
through the same parser, so a consistent mis-parse still agrees. Re-checked against an independent oracle
(node), which cleared the parser and redirected the search to `parseFloat`. Then the conformance oracle
caught a hazard introduced *by that fix*: `@intCast(k-1)` to `u7` is out of range when `k > 128`, silently
wrong in ReleaseFast. Having the oracle paid for itself immediately.

### Found by parallel audit agents (four fresh lenses)

- **A REJECTED module could install entries in another module's table.** The active-element loop
  bounds-checked *per entry*, so an over-long segment wrote a partial prefix and only then failed
  instantiation; the active-**data** path 60 lines above already hoisted the check. For an *imported*
  table that storage belongs to the exporter and outlives the rejected instantiation — so a module that
  **failed to instantiate** made another module dispatch through slots it never populated (importer picks
  the indices, owner reinterprets them). `call_indirect`'s type check still applies, so wrong-function
  dispatch rather than memory unsafety. Verified by reverting the fix: the victim returns `1337` instead
  of trapping.
- **v128 slot-vs-index conflation in BOTH out-of-module consumers.** `slotWidth` was private, so each had
  independently written `for (results, ft.results)`. `wasm_func_call` returned **3 instead of 22** for the
  third result of `(result i32 v128 i32)` and handed the v128 back as `WASM_ANYREF` whose `.of.ref` was
  the low half punned as a pointer (a wild free). The CLI's multi-object `for` over unequal lengths is
  *illegal behaviour*: it panicked in Debug/ReleaseSafe and in the **shipped ReleaseFast build** printed
  raw slots and **exited 0**, silently dropping the other results. `slotWidth` is now `pub` and documented
  as the shared authority; `wasm.h` has no v128 valkind, so such signatures are refused explicitly.
- **`dropSelectWidths` swallowed `OutOfMemory`** along with validation errors. The "everything after the
  error is unreachable" argument holds for a bad instruction but **not** for OOM: the widths stay at their
  default, a v128 `drop`/`select` pops one slot instead of two, and the operand stack desyncs for the rest
  of the function — a **silently wrong answer** from an `Instance.init` that still reports success.
  Reachable by any memory-capped embedder, because a *budgeted* allocator fails transiently. **Sticky
  `FailingAllocator` sweeps structurally cannot see this class**, which is why prior sweeps missed it.
- **`nearest` returned a SIGNALING NaN** unchanged; the spec requires a quiet one. It is the only rounding
  op we hand-wrote rather than getting from hardware, so scalar *and* SIMD were wrong together. Found by a
  differential oracle against **V8 over ~121 k assertions**, which cleared every other numeric op — the
  earlier `min`/`max` fix included, plus `pmin`/`pmax`'s deliberately non-NaN-propagating semantics.
- **`makeTrap` returned null on OOM, and null means "no trap"** — so a host allocation failure was
  reported to the embedder as a **successful call**, which then read its own uninitialised results buffer.
  Now falls back to a preallocated static trap every delete path skips. Same shape as the old `Wasi.init`
  bug, one layer out.
- **`exn_store` was unbounded and never released** (`gc_heap` and linear memory both have caps).
  `shrinkRetainingCapacity` pinned the historical peak — ~124 MiB after a catch-heavy loop on an instance
  holding nothing. Capped at `max_exn_boxes`; buffer returned once empty and large.
- **A module-linked callee's trap trace was never reset** — only `invoke` resets, and a cross-module call
  never goes through it. The callee's trace grew monotonically until it pinned at 16 frames from
  *unrelated* traps, leaving `trapTruncated()` permanently true; the caller's backtrace was meanwhile
  missing the frame that actually faulted. Reset on entry; callee frames adopted as the caller's innermost.
- **`sign --key` / `keygen --out` were silently ignored**, making `sign` unreachable from the CLI in any
  argument order. `flagValue` searches only `flagRegion`, which stops at the first non-run-mode flag —
  deliberately, so a guest's argv cannot smuggle in `--no-verify`. Subcommand flags now use a separate
  reader that scans the whole list (safe: these subcommands take no guest argv).
- **Undocumented allocator invariants** on the public `Instance.Memory`/`Table`: `bytes` must come from
  `allocGuestMemory` and `entries` from the importing instance's `gpa`, because the grow paths free and
  realloc through those. Cross-allocator guest memory has been a bug here three separate times; the
  invariant now lives on the type.

**Verified clean by the agents** (empirically, not by reading): all six bulk ops (`memory.fill`/`copy`/
`init`, `table.fill`/`copy`/`init`) are bounds-check-**before**-write, including zero-length-at-boundary
and `u32`-overflow cases; a trap leaves no partial state, leaks no `reentry_depth`, and does not corrupt
the value stack; segment-drop and grow state persisting across invocations is spec-correct, not a bug;
`Module.decode`/`wat.assemble`/`Instance.init` are leak- and double-free-clean under OOM sweeps; the C ABI
matched the native API across 813 modules with zero disagreements; and name resolution round-trips
correctly across every index space over 666 real `.wat` files.

### Assembler gaps — the reported list is now CLOSED (2026-07-21)

Measured against the real `.wat` corpus at `wasmtk/tests` (**493 files**): assembly went from ~468 to
**488/493**. All committed with regression tests, and — the point of the pass — each was verified by
*executing* the result, not just assembling it.

- **`(tag $t (export "e") (param …))` silently dropped BOTH the export and the params** — the tag field
  loop `break`s on any non-`type`/`param`/`result` field, so an inline `(export …)` terminated parsing
  and left an empty `() → ()`, in a module that still validated. 15 corpus files lost an `__exn_tag`
  export this way. Fixed; tags also gained an arm in the top-level `(export "e" (tag $t))` form (extern
  kind 4).
- **Module-level exports now resolve AFTER all fields**, so a forward reference works — binaryen emits
  every export *before* the funcs they name, the single largest corpus blocker (`UnknownIdentifier` 9→1).
- **`(export "mem" (memory $name))`** — memories have no name table (single memory), so a `$name` was a
  hard `UnknownIdentifier` even though 0 is the only answer. The one declared name is recorded and
  matched; an undeclared name still rejects, so "unresolved `$name` → 0" does not return.
- **Flat non-folded `br_table`** — the label scan accepted any atom and swallowed the following
  instructions as labels. `isIndexAtom` fixes it (wasm2wat's default shape).
- **Data-segment names** — `memory.init $d`/`data.drop $d` were `BadImmediate` while the sibling
  `elem.drop $e`/`table.init $e` resolved; data now has a name table.
- **The memory-index immediate was emitted as 0 WITHOUT being read**, so `(memory.size 7)` and
  `(memory.size $nope)` ran against memory 0 — the sole silent acceptor among index spaces. Now: unknown
  name → `UnknownIdentifier`, non-zero index → `UnsupportedInstr`.
- ✅ **CLOSED 2026-08-14 — references cross the C ABI as HANDLES now, like every other value kind.**
  `Store.ext_refs` interns the internal value; the host gets `(store_id << 32) | (slot+1)`, with
  **null as handle 0** so a `memset`-zeroed `wazmrt_val_t` is null by construction. An inbound
  handle is looked up and **refused if this store did not issue it** — never reinterpreted.
  `wazmrt_ref_is_valid` completes the set beside the instance/func/memory/global checks.
  **Boxing is complete rather than best-effort because the ABI has no API for a host to CREATE a
  reference**: every handle an embedder holds came from a guest value crossing the boundary, so an
  unknown one is unambiguously an error. That fact is also what dissolved the objection this entry
  was parked on — there is no "host-invented value" case to round-trip.
  ⚠️ **The real argument was never the security one.** The header promised *"opaque to the host"*
  while handing over the interpreter's private encoding: bit 63 an i31, bit 62 a host reference,
  all-ones null, a structured high half an (owner, index) pair. **An undocumented forbidden value
  space is an interop bug before it is a security one**, and there was no `is_valid` for refs as
  there was for everything else. The ABI already boxed instances, funcs, memories and globals —
  refs were the one kind left out, *the same enumeration failure as R2 converting only funcrefs*.
  Verified in `tests/capi_smoke.c` (a reference round-trips unchanged; an invented handle is
  refused), because this is the surface the corpus cannot reach — R1's lesson.
  Size: **+0 exe / +828 lib / +1,024 dll** — nothing in the CLI, which never crosses a reference
  through the C ABI. *(Original report:)*
  **Surfaces when:** an embedder passes a `WAZMRT_EXTERNREF` value it invented (a small integer
  handle, the natural choice) into a guest that does `any.convert_extern` and then
  `ref.test`/`ref.cast`/`struct.get`.
  **What it is:** the runtime's `any`-hierarchy value space is `null_ref` | i31 (bit 63) | **GC heap
  index**. S1 added `interp.host_tag` (bit 62) and applies it in `wast.zig`'s `internExtern`, which
  closed the whole class for the corpus — but `capi.zig`'s `valToSlots` still does
  `.funcref, .externref => slots[0] = v.of.ref`, a raw pass-through, and `wazmrt.h` invites exactly
  that (*"opaque to the host: pass it back unchanged"*). A host value of `2` therefore internalizes
  to GC object #2. `gcObject` bounds-checks, so a LARGE value is a clean `GcOutOfBounds`; a small
  one is inside the heap and `ref.cast` succeeds against a real object.
  **Why it is not fixed here:** the fix is to BOX — intern the host's `u64` into a tagged handle on
  the way in and unbox on the way out, which is invisible to a host that only passes values back
  (the documented contract) and is what `internExtern` already does for the runner. But it changes
  what a `wazmrt_val_t` externref *is*, needs a per-store intern pool with a cap (cf.
  `max_gc_objects`), and must not break a host passing back a value the GUEST produced
  (`extern.convert_any` of a struct) — that one has to round-trip as the same reference. **Changing
  a shipped ABI's value model is an owner decision, not a conformance-pass side effect.**
  ⚠️ **This is the R1 shape for the third time: the defect existed in both the interpreter and the
  C ABI, the corpus could only ever see the interpreter half, and fixing that half does not sweep
  the other.** Do not read "S1 closed 12 failures" as "the class is closed".

  **↳ RESEARCH, 2026-08-14 — what the sibling projects do, read from their code, not assumed:**
  - **`wasmtk` does not use `externref` AT ALL.** One mention in the whole repo (`src/utils.ts`), an
    entry in a **binaryen type-ID table**, and `getTypeName` does not even map it — it falls through
    to `"unknown"`. wasmtk runs wasm via `WebAssembly.instantiate` (V8) with i32 offsets into linear
    memory through the bindgen codegen. **The primary consumer is indifferent to this decision.**
  - **`wasmrt` has the IDENTICAL design** — `WASMRT_EXTERNREF = 5 /* likewise */` with the same
    *"opaque to the host: pass it back unchanged"* wording, and `Value::from(v.of.ref_)`, a raw
    pass-through. Its `ref_matches` is structurally identical to wazmrt's pre-S1 version: null →
    nullable, `I31_TAG` → i31, else `store.gc_heap.get(idx)`. **No host tag.**
  - ⚠️ **But `wasmrt` does not implement `any.convert_extern` / `extern.convert_any` at all** (empty
    grep across `wasmrt-core`), so the collision is present in its DESIGN and not reachable in its
    behaviour. **wazmrt did not introduce the flaw — R10 made the shared flaw reachable** by
    implementing those two ops (they had existed only in const-exprs). wasmrt inherits the reachable
    version the moment it implements them, which its "full browser-standard parity" scope requires.
  - **No consumer needs externref today.** The `universalWasmLoader-*` family reads guest memory
    through a caller handle (`wasmtime_caller_export_get` + `memory_data`) — i32 offsets, not
    externrefs. `wasmrt/cmem/known-issues.md` already reasons this way about wazmrt's deferred
    externref residual: *"likely moot: none of the loaders need them."*
  - **Consequence for sequencing:** this is a TWO-PROJECT representation decision, not a wazmrt bug
    fix. The `wasmrt_*` alias header exists so a consumer can A/B the engines by swapping a DLL, so
    boxing in one and not the other makes the two surfaces differ semantically. Best taken in both
    at once, and *before* wasmrt implements the convert ops — otherwise wasmrt ships the reachable
    bug and the surfaces diverge under pressure rather than by design.

- ✅ **FIXED 2026-08-14 — a GC reference crossing an INSTANCE boundary read the wrong object.**
  A GC reference is now `gcRefValue(owner_slot, index)` — R2's entity model applied to the `any`
  hierarchy — resolved through `Store.resolveGc` at every access. **+452 bytes** (lib), and the
  corpus is byte-identical (62,889 / 104 / 951) because it barely crosses GC references between
  instances, which is why nothing caught this for months. Regression tests:
  `tests/gc_cross_instance_repro.wast` (9 assertions) and an in-repo `wast.zig` test, the latter
  because the `.wast` corpus lives on removable media and cannot gate a commit.
  ✅ **AND THE RESIDUAL IS CLOSED TOO (same day) — a store-wide `TypeRegistry`.** The fix above left
  concrete `(ref $t)` against a FOREIGN object as a deliberate loud false negative, because the
  indices mean different things in the two modules (R1) and deciding it needed `typematch`, which
  needs an allocator `refMatches` lacks on the cast path. Rec groups are now **interned as each
  module joins the store** — content-addressed, with outside references keyed by their
  already-assigned store id (available because groups intern in index order and outside refs point
  strictly backwards, which `Module.checkTypeRefScope` already guaranteed). A cross-module cast is
  an integer compare plus a supertype walk; the structural work happens once, at instantiation.
  ⚠️ **The key must reference outside groups by ID, never inline them** — inlining is the obvious
  way to make keys self-contained and blows up exponentially on chained groups, a DoS surface on
  exactly the untrusted path. ⚠️ **And it must still REFUSE a structurally different type**: the
  regression test pins both directions, because replacing a false negative with a false positive is
  R1's failure mode and the dangerous one. Cross-module declared subtyping travels too.
  ⚠️ **Startup cost: none measurable (+0.01 ms median), and the first measurement said +40%** — see
  `best-practices.md` on interleaving A/B runs.
  *(Original report:)*
  **Surfaces when:** two linked instances pass a `structref`/`arrayref`/`anyref` between them — an
  exported global, a shared `anyref` table, or a call parameter.
  **What it is:** a GC reference value is a **bare index into the READER's per-instance
  `gc_heap`** (`interp.zig` — `Instance.gc_heap`, by design, `design-decisions.md` §2b). It carries
  no owner identity, so the reader indexes *its own* heap with a foreign index. Reproducer, run
  through the `.wast` runner:

  ```
  (module $A (type $ta (struct (field i32)))
    (global (export "g") anyref (struct.new $ta (i32.const 111))))
  (register "A" $A)
  (module $B (type $tb (struct (field i32)))
    (global $fromA (import "A" "g") anyref)
    (global $mine (mut anyref) (ref.null any))
    (func (export "seed") (global.set $mine (struct.new $tb (i32.const 222))))
    (func (export "readA") (result i32)
      (struct.get $tb 0 (ref.cast (ref $tb) (global.get $fromA)))))
  (assert_return (invoke $B "seed"))
  (assert_return (invoke $B "readA") (i32.const 111))   ;; -> got 222
  ```

  ⚠️ **The `ref.cast` SUCCEEDS.** `refMatches` reads the object's type index out of the reader's own
  heap entry and checks it against the reader's own `comp_types`, so it is self-consistent and
  cannot notice the substitution. **A check that reads the same wrong table as the thing it checks
  is not a check** — R2's C1 said this about `checkIndirectType` and funcrefs, in almost these
  words. This is that bug for the `any` hierarchy.
  **Severity, stated precisely:** *not* memory unsafety — both `gcObject` and `refMatches` bounds-check,
  so an index past the reader's heap is a clean trap or a false `ref.test`. It is **reference
  substitution**: the guest silently gets a different, validly-typed object. That breaks the GC
  proposal's core guarantee (references are unforgeable and identity-preserving) across a module
  boundary, and it is a *wrong answer*, which this codebase ranks above a crash.
  **Why the corpus never caught it:** the spec suite crosses GC references between instances almost
  nowhere, and `i31` — the one GC reference it does pass around — is TAGGED (bit 63) and therefore
  immune. The failure needs a heap object, two instances, and the reader holding an object at the
  same index.

  ⚠️ **THESE TWO ENTRIES ARE ONE DESIGN ISSUE, and that is the useful framing.** wazmrt's
  `any`-hierarchy value space is `null_ref` | i31 (bit 63) | *everything else*, and "everything
  else" is a bare `usize` with no kind and no owner:

  | value | tagged? | owner-scoped? | status |
  | --- | --- | --- | --- |
  | `i31` | yes (bit 63) | n/a (immediate) | fine |
  | host `externref` | **since S1** (bit 62) | n/a | fixed in the runner; **raw at the C ABI** |
  | GC heap object | **no** | **no** — per-instance index | **broken across instances** |
  | `funcref` | n/a | **yes** — store slot, biased by 1 | fixed by R2 |

  **R2 already solved this exact problem for funcrefs**: a reference value names an ENTITY, not an
  index, and the entities live in an `interp.Store` shared by everything linked together
  (`design-decisions.md`, invariant 1). GC objects never got the same treatment. **The principled
  fix is one change, not two** — give `any`-hierarchy references the same owner-carrying encoding,
  which subsumes the externref question because a host value then simply is not one of them.
- **The LEGACY bare memory/table index in a segment** — `(data 0 (i32.const 10) "…")` and
  `(elem 0 (i32.const 1) $f $g)`, the pre-bulk-memory / pre-reference-types spellings of
  `(data (memory 0) …)` / `(elem (table 0) …)`. Accepted deliberately (R7, 2026-08-14), because the
  era-pinned `proposals/threads` corpus writes them and refusing would leave six assertions failing
  either way. ⚠️ **Bounded so it cannot loosen anything else: a bare index is a memuse/tableuse ONLY
  when an offset form immediately follows it.** An offset is always a list and data bytes are always
  strings, so no modern spelling collides, and a passive `(elem 0 $f)` is untouched. ⚠️ **The reason
  this had to be fixed rather than merely rejected: unrecognised, the data form did not fail — the
  index and the offset were both dropped and the segment assembled ACTIVE-in-source /
  PASSIVE-in-binary.** Unlike `anyfunc` below, no spec assertion contradicts this one, so the
  legacy spelling is still accepted: a pre-standard form is only a deviation once the suite says so.
- **`anyfunc` — CLOSED 2026-08-17. wazmrt now REFUSES it, and has zero deliberate spec
  deviations.** It used to assemble byte-identically to `funcref`; `obsolete-keywords.wast` L40
  (`(global $g anyfunc (ref.null func))`) asserts the module is malformed, which made this the last
  accept-invalid in any core spec file. The owner took the trade. Refusal is `error.ObsoleteKeyword`
  — a DEDICATED error, not `BadValType`, so the message can name `funcref`: the input is legacy, not
  nonsense, and the compatibility hint survives even though the acceptance does not. Cost paid: the
  two MVP-era inputs that motivated it (`ArtOfWebAssembly_tests/Chapter3/table_export.wat` and
  `table_test.wat` in the wasmtk corpus) now need `funcref`; they sit in an optional corpus that no
  `zig build` step gates, which is what made the trade cheap — **check whether a compatibility
  affordance is actually load-bearing before pricing its removal.**
  ⚠️ **`isRefType` still answers TRUE for `anyfunc`, deliberately.** Returning false routes
  `(table 4 anyfunc)` down the func-index path, where `anyfunc` parses as a function NAME and fails
  as `UnknownIdentifier` — which `wast.zig` banks as OUR limitation. The deviation would have come
  back disguised as a SKIP and the baseline would have gone green for the wrong reason. **A rejection
  has to be routed to the code that knows WHY, or it lands in the wrong bucket.**
- **Legacy folded `try`/`catch` — assembler AND validator.** The interpreter has executed legacy
  (older-LLVM) EH since Phase 6.3, but the assembler had no text form for it (`(try (do …) (catch $t …)
  (catch_all …))` was `UnknownInstr`) and the VALIDATOR had no arms for `try_`/`catch_`/`catch_all`/
  `rethrow` — so a legacy-EH module ran on the raw interp path yet was rejected by `validate` (and thus
  the `.wast` runner and the summarize path). Both closed: `emitFoldedTry` emits the flat legacy encoding
  the decoder already reads; the validator gained `try_legacy`/`catch_legacy` control frames and now
  *rejects* an ill-typed legacy-EH module (new `MismatchedCatch`). A compiled WASI program using
  try/catch (`15_recover.wat`) prints its recovery output through the normal CLI path. **`delegate` is
  deliberately rejected at assembly** (`UnsupportedInstr`): `precomputeControlFlow` records its label but
  `throwException` never routes through it, so emitting it would validate yet silently mis-run — the
  "bytes don't match the source" failure the assembler refuses elsewhere. No corpus file uses it.

**`gc-linked-list.wat` CLOSED (2026-07-21):** `struct.get`/`struct.set` resolved the field operand against
an *empty* name table, so only the numeric form worked — `struct.get $Node $val` was `UnknownIdentifier`.
Field names were parsed then discarded; now they are kept per-type (index-aligned with each struct's
fields), threaded through `encodeBody` into the emit `Ctx`, and consulted by `.gc_field` (numeric form
passes through, unknown name rejected). Verified the names map to the RIGHT indices — a `{val:11,next:22}`
struct read back as `val + 100*next = 2211` — and the named form assembles byte-identically to the numeric.

## "Open items 1–7" batch — CLOSED 2026-07-22 (owner walked the remaining list)

The seven-item list that had been "still open" after the assembler batch was worked through end to end.
Six were fixed (one was a non-bug); each verified by *executing* the result and, where a proposal has a
live reference implementation, cross-checked against **wasmtime**.

- **Item 7 — the 2 malformed corpus files: NOT a bug.** The top-level `SumSquared.wat`/`loop.wat` have
  stray line-number digits injected into the source (`(export 1"SumSquared")`, `(6local.get`); any
  conformant parser rejects them. Correct rejection, nothing to fix.
- **Item 6 — import order preserved** (`5d39728`). The assembler collected imports into four per-kind
  lists and emitted them grouped; a source order interleaving kinds was lost, and that order is the
  positional linking ABI a C-ABI embedder builds its extern vector against. A source-order tag list now
  drives the section emit; per-kind indices are unchanged.
- **Item 5 — `delegate` uniformly REFUSED** (`d99b9bb`). Still not *routed* (no oracle — wasmtime and V8
  dropped legacy EH; its parser rejects `(try …)` outright), but the earlier inconsistency is closed: the
  validator rejects `delegate` and the runtime traps if one is reached while unwinding, matching the
  assembler's rejection. No "validates yet mis-runs" gap remains.
- **Item 4 — GC constant expressions** (`a9238c1`). `struct.new`/`struct.new_default`/`array.new`/
  `array.new_default`/`array.new_fixed`/`ref.i31` in const-exprs, end to end (decoder `skipConstExpr` now
  skips their immediates; the validator type-checks them; the evaluator allocates into the instance's
  under-construction GC heap at instantiation). **This closes the old `skipConstExpr` GC/SIMD-immediate
  gap** — it is no longer a latent scan gap, it is a supported feature. Also fixed a `.wast`-runner gap it
  exposed: the abstract GC ref matchers (`(ref.struct)`/`(ref.array)`/`(ref.i31)`/…) were unhandled and
  *aborted the whole file*; they now match "non-null reference". Values cross-checked against wasmtime;
  gc/ spec dir 149→204 passed.
- **Item 2 — multi-memory TEXT assembly** (`5fcd36b`). The runtime supported multi-memory since Phase 7;
  only the assembler deferred it. Now: multiple `(memory …)`, the bit-6 memarg form (`i32.load $m …`),
  `memory.size/grow/fill $m`, `memory.copy $dst $src`, `memory.init $mem $data`, `(data (memory $m) …)`,
  and `(export … (memory $m))`. Also fixed a `.wast`-runner linking bug it exposed —
  `resolveMemoryImport` returned `memory0()`, linking every imported memory to the exporter's FIRST one.
  Multi-memory spec dir: full rejection → 764/4 (the 4 are pre-existing table/import-limits edges).
- **Item 1 — threads/ATOMICS (`0xFE`)** (`e43c7d6`). The whole ~66-op family, from scratch across all four
  layers (mirrors SIMD's `Op.simd` + sub-opcode): notify/wait32/wait64, `atomic.fence`, atomic
  loads/stores (all widths), rmw/cmpxchg (add/sub/and/or/xor/xchg/cmpxchg), plus the `shared` memory
  flag. Single-threaded semantics: every rmw is trivially atomic, fence is a no-op, a misaligned access
  traps (`UnalignedAtomic`), `wait` on non-shared memory traps (`ExpectedSharedMemory`), notify wakes 0,
  wait returns 1 on mismatch / 2 (timed-out) on a match. **The entire threads `atomic.wast` suite passes:
  302/0**; values cross-checked against wasmtime (`-W threads=y`).

- **Item 3 — memory64 (i64 memory addresses)** (`b18b7b5`, 2026-07-27). The last unimplemented proposal,
  now end to end. A memory declared `i64` uses 64-bit addresses; its `memory.size`/`grow` operate in i64.
  The address *type* is per-memory, so every memory instruction consults the target memory's index type.
  - **`Module.zig`**: `readLimits` parses the 64-bit flag (bit 2); `Limits`/`Memory` carry `is64` and page
    counts widen to **u64** (a 64-bit memory may declare up to 2^48 pages). Tables reject the shared/64-bit
    flags. `Reader.readVarU64` added for the 64-bit LEB page counts.
  - **`validate.zig`**: a `memAddrTy(index)` helper drives the address/size/grow/fill/copy/init operand and
    result types off the memory's index type; the 2^48 page ceiling; active-data offsets take the memory's
    type; the atomics arm's address follows suit.
  - **`interp.zig`**: `popAddr`/`popMemU64` pop i64 addresses for 64-bit memories; load/store/bulk-ops/
    atomics use **overflow-safe u64 bounds** (`memRange` + `std.math.add`); memory.size/grow push/pop i64
    and cap at 2^48 pages. This overflow-safe arithmetic also fixed edge cases in the BASE memory tests.
  - **`wat.zig`**: the `(memory i64 …)` index type (declarations + imports), u64 limits (`parseU64`), the
    64-bit section flag (`emitLimits`), and i64 offsets for the inline `(memory i64 (data …))` form.
  - **`wasm_c_api.zig`**: saturating u64→u32 casts at the C-ABI limits boundary (wasm.h is u32).
  Every value cross-checked against **wasmtime** (`-W memory64=y`): i64 store/load, memory.size, grow
  success/failure, large offsets, an OOB trap at 2^32. memory64 spec files (address64/align64/
  memory_trap64/memory_grow64/memory_redundancy64) pass 100%; memory64.wast is 59/1 (the 1 is a
  `module definition` module-linking harness command, out of scope). +3 regression tests in `wat.zig`.

**Net:** full core spec suite 57,909 → **59,705 passed / 394 failed** across the session (the overflow-safe
memory64 bounds lifted base-suite edge cases: 58,639 → 59,705). Local tests grew to **475**, green under
Debug AND ReleaseSafe; c-smoke 319/319.

**Still open — every targeted proposal is now implemented; only two non-feature items remain:**
- **#8** (upstream Zig 0.16 Windows `Io`) — cannot fix here; only an upstream fix helps.
- ✅ ~~**Runtime `delegate` routing** stays deliberately unimplemented (refused everywhere — no
  oracle).~~ **SHIPPED 2026-08-18 (Track L).** The oracle existed all along — wabt's interpreter,
  one sibling directory away — and SD-3's own reopen condition asked for exactly that.
- ✅ ~~Out-of-scope `.wast` harness command forms (`module definition`/`module instance`
  module-linking) — not a bug, not in scope.~~ **Implemented 2026-08-13 (R2)**; the cross-instance
  descriptor tests depend on them.
- 🎯 **What is actually left: `annotations.wast` does not PARSE** (custom-annotations — roadmap
  Track A), and the two remaining Standing Deltas. ⚠️ **This list said "only two non-feature items
  remain" and both of them had already closed** — a "still open" list decays exactly like a
  "by design" one.

> ⚠️ **SUPERSEDED 2026-08-17 — read the STANDING DELTAS section at the top of this file instead.**
> Two of the three above became **SD-2** and **SD-3** and carry a reopen condition, which this list
> never did. The third line was wrong by omission rather than by fact: `module definition` /
> `module instance` were implemented on 2026-08-13 (R2) and are exercised by the cross-instance tests
> D3 and D4 depend on — "not in scope" outlived its own truth by four days. And "every targeted
> proposal is now implemented" was true of 2026-07-27's target list, not of the one that then grew
> custom-page-sizes and custom-descriptors; both shipped 2026-08-17. **A dated claim is only about
> its date.**

### Remaining LOW items (current, verified in code 2026-07-27)

After the memory64 audit, the assembler audit, the four noted-LOW fixes, and the s33 sweep, there are **no
open LOW *defects*** — what remains is by-design limitations, one advisory-only behavior, and the
upstream-Zig class. (The older "deferred LOW" lists further down are dated records; almost all were closed
by the 2026-07-21 batches — annotated as since-fixed at each site.)

*By-design (intentional mirrors / documented representability caps):*
- **`table.grow` budgets per-table, not summed** (`interp.zig`) — N defined tables can each grow to
  `max_table_elems`, so total up to N×budget. Deliberately mirrors `memory.grow`'s per-memory check against
  the whole `max_memory_bytes`; each allocation is still capped and each new table costs module bytes.
- ✅ ~~**C-ABI represents a memory64 memory as 32-bit**~~ — **CLOSED 2026-09-21, checked against the
  code** (letter-H3 follow-up). It described `wasm_c_api.zig`, deleted 2026-08-11. ABI 2 (`capi.zig`)
  has **no** memory-type introspection at all (import/export report name + kind only), and its memory
  calls are 64-bit: `wazmrt_memory_size_pages` returns `uint64_t`, read/write take `uint64_t` offsets
  bounds-checked in u64 before any pointer math. The limitation cannot recur. 🚨 **But reading that
  code found a LIVE ABI 2 defect**: `wazmrt_memory_size_pages` divided by the fixed 64 KiB
  `interp.page_size` instead of the memory's own `page_size`, so a custom-page-sizes memory of 100
  bytes (`(pagesize 1)`) reported **0 pages**. Fixed; pinned by `capi.test "wazmrt_memory_size_pages
  counts in the memory's OWN page size"` (bytes from `wasm-tools parse`), inversion-proven.
- **`wat.parseTagType` with only `(type $t)`** doesn't verify the referenced type is a func type — deferred
  to a downstream `BadType`, same as every other typeuse site.

*Cosmetic / advisory:*
- **Trailing-value-missing on any two-arg CLI flag** (`--max-memory`, `--max-table-elems`, `--dir`, …) →
  the flag is consumed as the module path rather than a targeted "expected a value" error. Pre-existing
  pattern shared by all two-arg flags — the only item here worth a small, safe fix if desired.
- **`fd_advise` returns success without validating the fd** (`wasi.zig`) — deliberate; `fd_advise` is
  advisory-only, so success is honest.

*Upstream-Zig-blocked (tracked with #8, not fixable here):*
- **#18** — Windows `Io.openFile(.follow_symlinks=false)` returns a broken async handle; worked around in
  `wPathOpen`, leaving #17's final-component TOCTOU residual. Rechecked on every Zig upgrade.

## Post-memory64 audit (2026-07-27 "look for code issues") — 4 fixed (`85275c2`)

Four parallel investigators over the fresh memory64 code found two real gaps the feature commit's own
tests didn't reach — both the memory64×{u64-offset, SIMD} intersections, i.e. exactly the combinations no
single-feature test exercises — plus two minor finds. Each fix was verified by EXECUTING it and
cross-checking values against wasmtime (`-W memory64=y`).

- **HIGH — memarg offset decoded as u32.** `readMemArg` used `readVarU32`, but memory64 widens the static
  offset to u64 for a 64-bit memory. A valid `i64.load offset=0x1_0000_0000` was *rejected at decode*
  (`LebOverflow`) — and the assembler already emitted u64 offsets, so it was a self-inflicted round-trip
  break. `opcode.MemArg.offset` is now u64, read via `readVarU64` (one fix covers scalar + atomic + SIMD,
  which all share `readMemArg`). Widening the *decode* would have opened an accept-invalid hole on 32-bit
  memories (offset ≥ 2^32), so a new validation rule closes it: `validate.checkMemOffset` →
  `InvalidMemArgOffset`, wired into the `.mem`, `.atomic`, and `.simd` arms. *Lesson: a field's width is
  part of a proposal's ABI — widening `Limits` for memory64 but leaving `MemArg.offset` at u32 was the
  sibling-missed-again pattern, one field short.*
- **MEDIUM — SIMD (v128) memory ops were memory64-blind.** `simdSig` hard-coded an i32 address and the
  `.simd` validate arm never consulted `memAddrTy`; `simdMemEA` popped i32. Validator and interpreter
  *agreed* (so memory-safe, no crash), but a valid `v128.load (i64.const 0)` on a 64-bit memory was
  rejected, the i32 form wrongly accepted, and SIMD could never address past 4 GiB. The `.simd` arm now
  types the address off the memory's index type (mirroring the scalar `.mem` arm's pop-trailing-then-addr
  idiom); `simdMemEA` pops via `popAddr` with overflow-safe u64 bounds; the two inline v128.load/store
  cases (which had their own non-overflow-safe `base + offset` math) now route through `simdMemEA` too.
  *Found independently by two of the four agents. Survived because no `simd_*.wast` uses a 64-bit memory
  and no memory64 test uses SIMD — the intersection had zero coverage.*
- **LOW — `opcode.max_atomic_sub` was dead** (decodeAtomic hard-coded the `0x4e` bound). Wired the constant
  into the range pattern so the exported bound and the decoder can't drift.
- **LOW — `sexpr` `\u{…}` wrapping multiply.** `\u{100000041}` truncated mod 2^32 to a valid scalar
  (`'A'`) instead of erroring; now overflow-checked → `BadEscape`. Text-path only, not memory-unsafe.

Verified: memory64 SIMD store/load returns 6789 and a >2^32 offset decodes+validates on i64 / is rejected
on i32 (both cross-checked vs wasmtime); +3 regression tests in `wat.zig`. **479 local tests green under
Debug AND ReleaseSafe; c-smoke 319/319. SIMD spec suite 24,956/1; memory64 spec 601/1** — the two "1"s are
pre-existing/out-of-scope, not regressions.

**All four deferred items CLOSED same day (`09d6bae`)** — all `wat.zig` assembler surface, each verified by
executing the result (values cross-checked vs wasmtime where a live oracle exists):
- **Multi-memory SIMD text** — `v128.load8_lane $m 1 …` / `v128.store $b …` now assemble (the leading
  explicit memory index emits the bit-6 memarg form). memidx and laneidx are both bare numbers, so the
  parse collects the whole leading atom run: the last atom is the lane, a plain non-`offset=`/`align=` atom
  is the memory index. Fixed the one `simd_memory-multi.wast` failure → **SIMD spec suite 24,956/0** (was
  /1). Values: store32_lane→40, extract of a v128.load→300 (both match wasmtime `-W multi-memory=y`).
- **WAT index-type ordering** — the index type is now accepted in its canonical position (after the inline
  `(export …)`/`(import …)` clauses), not only right after the name; `(memory (export "m") i64 1)` no
  longer rejected.
- **De-duplicated the memory-limits parser** into one `parseMemLimits` helper (was three copy-pasted
  sites), which is also where the canonical index-type position is handled. Same one-home treatment for the
  memarg encoding (`emitMemArgBytes`, shared scalar+SIMD) and the SIMD lane byte (`simdLaneByte`).
- **`uleb` widened to u64** so `emitLimits` no longer `@intCast`s a memory64 page count to u32 on the
  wasm32 self-host build.

Net of closing the deferred list: full main testsuite 60,310 → **60,668 passed / 608 → 569 failed** (the
delta is these changes; no regression), memory64 dir unchanged at 601/1. +4 regression tests; **483 local
tests green under Debug AND ReleaseSafe; c-smoke 319/319.**

**Then the last assembler gap — `tag` imports — was closed (`1474219`).** The WAT assembler now emits
imported exception tags in both abbreviations: `(import "m" "n" (tag $id? (param …)*|(type $t)))` and the
inline `(tag $id? (import "m" "n") (param …)*)`. Tag imports already worked at the binary/runtime level
since Phase 6.2; only the text form was missing. `ImportedTag`/`tag_imports` mirror the memory-import
pattern (imported tags take the low tag indices, `tag_names` spans both, `tag_types` stays defined-only);
the import section emits kind 0x04 + attr 0x00 + type index in source order (`import_order` now 5-wide);
`parseTagType` is the shared descriptor parser. Verified by executing both forms (throw the imported tag,
catch by its index-0 identity → 42; the two forms are byte-identical) and cross-checked against wasmtime
`wast` (cross-module tag import → 42). +2 tests; **485 local tests green (Debug + ReleaseSafe); c-smoke
319/319; full main testsuite 60,668 → 60,670 passed.** **The WAT assembler now has NO remaining known
gaps** — every construct across every proposal wazmrt targets has text-assembly support.

## Assembler audit 2026-07-27 ("look for code issues") — 3 fixed (`858c984`)

Four parallel investigators over the fresh assembler code. **interp/validate came back clean** (13+ prior
passes have saturated the numeric/control/GC/typing classes — verdict re-confirmed by an end-to-end trace).
**The memory64 u64 ripple through the decoder + C ABI came back clean** (`readVarU64` bounded, offset never
re-narrowed, `limitsOf` saturates not corrupts). Three real bugs, all in THIS session's own `wat.zig`
changes, each verified by executing the result:
- **HIGH (a regression from `09d6bae`)** — a **flat-form** SIMD memory op swallowed the FOLLOWING
  instruction. The multi-memory memidx change made the atom-run collection greedy (`while
  items[j].asAtom() != null`), but in flat/stack form `items` is the whole sibling sequence, so `v128.load
  drop …` ate `drop` as a memidx → `BadImmediate` (false-**rejection** of valid WAT, not wrong bytes).
  *Folded form and the folded-heavy SIMD suite hid it — 0 failures there.* Now the loop stops at the first
  non-`offset=`/`align=`, non-index-like atom, mirroring the scalar `.mem` flat loop. *Lesson: when
  borrowing a parse shape, borrow its STOP condition too — the scalar loop had `is_memarg or is_memidx`
  with `break`; the SIMD copy dropped the break.*
- **MEDIUM** — a defined tag before an imported tag was silently **mis-indexed** rather than rejected.
  `isDefKind` omitted `tag`, so the imports-before-defs guard (`ImportAfterDefinition`) never fired for tags
  and the inline `(tag (import …))` form wasn't recognized as an import — unlike the memory path this was
  modeled on. Since a tag import takes a low tag index but `tag_names` is source-order, `throw $d` could
  encode the wrong tag. Fixed by adding `tag` to `isDefKind`. *Sibling-missed-again: the tag-import feature
  copied the memory-import data model but not memory's `isDefKind` membership.*
- **LOW** — `parseMemLimits` accepted a doubled index type (`(memory i64 i64 1)`); a `type_seen` flag now
  blocks the canonical-position consume when one was already taken after the name → `BadImmediate`.

+2 regression tests; **487 local tests green (Debug + ReleaseSafe); c-smoke 319/319; SIMD spec suite
24,956/0; full main testsuite 60,670 (no regression).**

**All four noted-LOW items CLOSED same day (`f21c63a`):**
- **Table-entry OOM amplification** — a defined table's `min` (up to 2^32-1) was allocated eagerly with no
  budget, so `(table 0xffffffff funcref)` demanded ~32 GiB. Added a per-instance `max_table_elems` ceiling
  (default 2^27 ≈ 1 GiB of `Value` slots), summed across defined tables at instantiation and enforced again
  in `table.grow` (the runtime twin) — mirroring the linear-memory budget. New `--max-table-elems` CLI flag
  + `TableLimitExceeded`; verified end to end (refuse → exit 1; raise → runs).
- **C-ABI memory64-as-32-bit** — `wasm_memory_size`/`grow`/`type` now use **saturating** u64→u32 casts (the
  `@intCast` was latent UB past 256 TiB) and `grow` caps a no-max memory64 memory at the u32 page max, not
  65536; `wasm_memory_type` carries `is64`.
- **s33 over-long leniency** — block types (§5.3.6) and heap types (GC) are s33 but were read via
  `readVarI64` (up to 10 bytes, s64 sign semantics). New `Reader.readVarS33`: at most 5 bytes, bit 32 is the
  sign, value in [-2^32, 2^32-1] — rejects over-long encodings and out-of-range values as malformed. **No
  change for any valid input** (full spec suite 60,670 unchanged, incl. all control flow + GC heap types).
- **`parseTagType` typeuse check** — a tag giving BOTH `(type $t)` and inline `(param …)` now rejects a
  mismatch via a shared `resolveTagSig` (covers imported AND defined tags — the first attempt missed the
  defined-tag path, which inlines its own parsing).

+3 regression tests; **491 local tests green (Debug + ReleaseSafe); c-smoke 319/319; full main testsuite
60,670 / memory64 601/1 (no regression).**

### Follow-up audit of the noted-LOW fixes (2026-07-27, `c8c8bdf`) — the fixes verified clean, 1 consistency item

Three parallel investigators over the four noted-LOW fixes. **The riskiest change — `Reader.readVarS33`,
on the hottest decode path (every block/heap type) — was verified CORRECT bit by bit** (mask `0x1f`, sign
bit `0x10`, `~0 << 33` sign-extension, and the over-long/out-of-range rejection all traced against concrete
encodings; **no silent value-change vs the old `readVarI64` for any valid input** — only accept→reject on
malformed s33). The **table-entry budget** (overflow-safe sum, alloc-after-check ordering, errdefer
interaction, Instance-field wiring, CLI plumbing) and the **C-ABI saturating casts + `resolveTagSig`** were
all confirmed correct; sign/pin/`wasm_c_api` refcounts/wasi narrowing-casts came back clean and (sign/pin)
fail-closed. **One actionable item:** the s33 strictness added in `f21c63a` had not been applied to the
OTHER three genuine s33 reads in the decoder — `Module.readHeapTypeRef` (type-section `(ref null? ht)`),
`skipConstExpr` (`ref.null`), and `skipValType` (`(ref ht)`) — which still accepted over-long/out-of-range
s33 via `readVarI64`. Now all three use `readVarS33`, so s33 rejection is uniform across every decode
surface. No change for any valid input (full main testsuite 60,670 unchanged; 491 local tests green Debug +
ReleaseSafe; c-smoke 319/319). *Lesson (again): when a strictness fix lands on one reader, sweep for its
siblings — the same class of read on a different section.*

### Legacy `try`/`catch` infinite loop — FIXED 2026-07-27 (`7b27485`, found by the wasmtk WASI corpus)

Running the full wasmtk WASI corpus (then 397 runnable files across `wasm_wasi` + `wasm_wasi_bundle`;
`wasm_wasi_dync`'s 3 were out of scope at the time — wasmtk's dynamic-runtime host, which wasmtime also
refused — but the owner regenerated them self-contained the same day, so all **400** now run, see
testing.md) surfaced **one real bug**:
`15_LexicalShadowing_Stress.wasm` **infinite-looped** (1.86 billion identical "Inner Catch:" lines in
ReleaseFast). The legacy re-throw idiom `try { … } catch (e) { …; throw e; }` compiles to a raw `throw`
inside a legacy `catch` handler. wazmrt correctly keeps the try label on the stack while its handler runs
(for `br`/`rethrow`), but `throwException` then **re-matched that same handler** on the re-throw — the inner
catch caught its own re-throw endlessly instead of propagating to the outer try. Per legacy-EH semantics a
throw from within a catch handler is OUTSIDE the try's protected region and must reach the *enclosing*
handler. Fix: `throwException` skips a legacy try whose `caught` is already set (its handler is executing) —
consistent with `rethrow`, which had avoided this by popping the try before re-raising (a raw `throw`
doesn't pop, so it needed the guard). Only the legacy path is touched; `try_table`/exnref is unaffected
(`.legacy` is null there). +1 regression test (a raw re-throw in an inner catch reaches the outer catch →
7); the fixture now prints the correct Inner/Outer/Shadow sequence. **Legacy EH is the one EH sub-feature
with no independent conformance suite and no validator-then (Phase 6.3 was execute-only), so exactly the
corner that hid this — real-corpus execution was the oracle.** 493 local tests green (Debug + ReleaseSafe).

## Code audit 2026-07-19 ("look for code issues") — 8 fixed, a few deferred

**FIXED in git (`6f55ff2`)** — 3 parallel auditors (security / SIMD / sweep): **decodeSimd lane-bounds guard**
(out-of-range extract/replace/load_lane/store_lane lane → was an OOB read, and an OOB **stack write** for
replace/load_lane, since the CLI run path does NOT re-validate); **`sub_sat_u` unsigned-wide underflow**
(→ 255/panic instead of 0); **`i64x2.all_true`/`bitmask`** (0xc3/0xc4 missing from `execSimd` → trapped);
**demote/promote opcodes swapped** vs spec (0x5e/0x5f — interop break with external binaries);
**`f32x4/f64x2.nearest`** (validated but unimplemented → trapped); **WAT `memory.size`/`memory.grow`**
(no `.mem_index` emit arm); **`sign.findSignature` `payload_end - p` underflow** guard; dead `wStubBadf`
removed. +2 regression test blocks.

**#24 — `--pins`/`--verify` could weaken a root-owned enforce — RESOLVED 2026-07-19**
`verifyGate` now reads the **root-owned default path FIRST**; if it mandates `# mode: enforce`, `--pins`
is ignored and `--verify` downgrades are skipped — both the pin set and the policy come from root, so no
runtime flag can weaken it. When the default DB does **not** enforce (dev/unmanaged machines), `--pins`/
`--verify` work as before. Owner chose "root enforce is absolute" (2026-07-19). E2E-verified: root-enforce
+ legit-pinned runs; root-enforce + `--pins attacker.pins` → **denied** (flag ignored); `--no-verify` still
refused; root-`warn` + `--pins` still honored; bare build still runs everything.

**Run-path memory-safety hardening — DONE 2026-07-19** (second "look for code issues" pass)

Reaffirms the standing goal: *"maintaining memory safety is a massive project goal"* / *"never introduce
exploitable holes."* The CLI **run path** (`runFunction`/`runWasi`) does **not** validate the module before
executing — only the inspect path does. So the interpreter trusted immediates and stack values a malicious
module controls. Owner chose **"harden the interpreter"** (vs. validate-before-run). Fixes, all in
`src/interp.zig`:

- **`checkStaticIndices`** — a load-time pass run once per function body in `initWithImports` (zero
  per-execution cost). Bounds-checks every *static* index immediate against its module index space:
  local, global, table, elem, data, `table.init`/`table.copy`, `call_indirect` (table + type),
  `memory.init` data, struct/array `gc_type` (with struct-vs-array kind), `gc_field` (type **and** field
  index — the field is bounded vs the STATIC type), `gc_type_n`, `tag`, and `block_type` type index.
  Rejects with `UndefinedLocal`/`UndefinedGlobal`/`NoTable`/`UndefinedElement`/`UndefinedData`/
  `UndefinedType`/`GcOutOfBounds` before the hot loop ever runs. *Gotcha fixed during dev:* `array.len`
  carries `imm = .none` (not `.gc_type`) — reading `.gc_type` for it was a wrong-union panic; excluded.
- **`gcObject`** (the critical one) — bounds-checks the *dynamic* GC ref before indexing `gc_heap`. Was an
  **arbitrary-write primitive** via `struct.set`/`array.set` with a bogus/i31 ref → `GcOutOfBounds`.
- **`throw_ref`** — bounds-checks the exnref against `exn_store` before indexing.
- **`branch`** (now `Error!usize`) + **`rethrow`** — bounds-check the label depth (`n < labels.len`)
  before indexing the label stack; label depth is control-flow-relative so it can't be a static count →
  checked at its cold use site. Traps `UndefinedLabel`. Covers `br`/`br_if`/`br_table`/`br_on_*`/
  try_table catch-branch and legacy `rethrow`.
- **Stack-underflow bases** (`struct.new`/`array.new_fixed`/`throw`) — `len - N` used `std.math.sub` so a
  too-short stack traps `StackUnderflow` instead of a *wild* OOB read. (Plain `pop()` remains
  `pop().?` — panics-clean on empty, the interp's accepted stack-*height* baseline; these three were worse
  because the wild base reads far away.)
- **Core#6 `has_v128` gate** — the drop/select 2-slot width annotation was gated only on this function's
  params/locals/simd-ops, missing a v128 arriving via `global.get` of a v128 global or a call **returning**
  v128 → drop/select mis-sized on a *valid* module (stack desync). Now OR'd with a module-level
  `module_has_v128` (any v128 global or any signature with v128 in results).

All guards are cross-target-safe (`std.math.cast`, not `u64 >= usize`) so the freestanding wasm32 build
still compiles. 4 regression tests in `interp.zig` (`test "hardening: …"`) prove each malicious module
**traps** (not OOB): `local.get`/`global.get` OOB rejected at load; `br 5` traps at run; `struct.set` via
an i31 ref → `GcOutOfBounds`. Verified in **ReleaseFast** (shipped mode) via CLI: `add.wasm` runs (30);
`local.get 9` module → `error: instantiate: UndefinedLocal` (clean, no crash). WASI gate untouched
(`main.zig` unchanged; the pin/verify path is orthogonal to execution).

### Run-path hardening, 2nd pass — the stack-HEIGHT class — DONE 2026-07-19 (3rd "look for code issues")

A follow-up 3-auditor pass found that the *stack-height* underflow the 1st pass only fixed for three
opcodes (`struct.new`/`array.new_fixed`/`throw`) **survived in many more sites of the identical
`vstack.items[items.len - N ..]` wild-base pattern** — and one was worse than anything the 1st pass
touched. Lesson: the run path assumes a validated operand stack for *height*, and every `items.len - N`
used as a slice/index base is a wild-pointer hazard on the unvalidated CLI path. All fixed in `interp.zig`
via a `Frame.stackBase(n)` helper (`std.math.sub … catch error.StackUnderflow`) + a `peek()` helper:

- **CRITICAL — the call opcodes (`call`/`call_indirect`/`call_ref`).** `args = items[items.len - np ..]`
  underflowed to a wild base; `callFunction` then did `@memcpy(locals[0..args.len], args)` with **no
  `args.len` check** — an unbounded out-of-bounds **WRITE** into the small `locals` buffer (arbitrary
  memory corruption). Trigger: `(func (call 0))` calling a `(param i32)` function with an empty stack.
- **HIGH — `branch` arity + block/loop/if/try_table entry `stack_base`.** `from = items.len - arity` and
  `stack_base = items.len - params` underflowed → wild read/write on `br`/block-entry with too few
  operands.
- **MEDIUM — the call epilogue** (`@memcpy(res, items[items.len - n ..])`) and **`local.tee`** — OOB
  reads on an under-producing function / short stack.
- **LOW — `ref.cast`/`br_on_cast`/`br_on_cast_fail` peeks** (`items[items.len - 1]` on an empty stack).
- **`@intCast` of attacker-controlled ref/func values** — `call_indirect`/`call_ref` cast a `u64` funcref
  to `u32` (native ReleaseFast UB for a value ≥ 2³²) and `refMatches`/`definedFuncType` cast to `usize`
  (wasm32 UB); all switched to `std.math.cast(… ) orelse trap`.
- **`precomputeControlFlow` (load-time)** — a bare `else`/`catch`/`delegate` with no matching opener
  underflowed the precompute control stack → OOB. Now `error.UnbalancedControl` at instantiation.

+5 regression tests (`test "hardening: …"`): the call wild-write, epilogue under-produce, branch-arity,
and bare-`else` cases all trap `StackUnderflow`/`UnbalancedControl`. Also fixed **`opcode.zig` raw byte
`0xDA`** — it decoded to `memory_fill` carrying the wrong `Imm` union (`.mem_reserved` vs the real
`.mem_index` from the `0xFC 0x0B` path), a latent wrong-union read (was defanged only by `memBytes`'
downstream bounds check); the raw byte is now rejected `UnsupportedOpcode`. All targets (native
Debug/ReleaseFast + freestanding wasm32) build; 372→380 printed tests.

**DEFERRED from the 3rd pass (real but lower severity, not yet fixed):**
- **`wat.zig` — MEDIUM, memory-safety on the *host*.** The WAT assembler assumes well-formed s-expression
  shape: unchecked `items[N]` indexing + `.asList().?`/`.asAtom().?`/`.string` wrong-union unwraps
  throughout (`assembleModule`/`parseFunc`/`parseGlobal`/`parseTable`/`parseInstr`). Malformed `.wat`
  (e.g. `(module (export "x"))` — missing the index target) → OOB read / wild-union deref / null-unwrap,
  which is UB in the shipped ReleaseFast build. Reached **before** any verify gate via `wazmrt <file.wat>`,
  `wazmrt sign <in.wat>`, and `wazmrt pin <dir>` (assembles every `.wat` found).
  **FIXED 2026-07-19** (owner chose shape-checked accessors): added `wantList`/`wantAtom`/`wantStr`/`nth`/
  `fieldStr`/`strAt` helpers to `wat.zig` and routed **every** parser-derived access through them — all
  `.asList().?`/`.asAtom().?`/`.string` wrong-union derefs (35 sites) and the ungated `items[N]`/`target[N]`/
  `desc[N]`/`body[N]`/`[1]`-after-unwrap indexes across the module/import/export/tag/memory/type/func/global
  parsers now return `error.BadModuleField`. A `test "assembler rejects malformed forms …"` runs 8 malformed
  inputs; verified in ReleaseFast via CLI (`wazmrt evil.wat` → `error: cannot assemble … : BadModuleField`,
  no crash). *(Discovered while testing: a bare `(tag)` is a VALID empty tag `()→()`, not malformed — the
  old code crashed on it; the fix makes it assemble.)*
- **`sexpr.zig` parseList/parseValue — LOW (DoS). FIXED 2026-07-19.** Added a `max_depth = 1024` nesting cap
  (`Parser.depth` + check in `parseList`) → `error.NestingTooDeep`; a `((((…`-bomb no longer overflows the
  host stack. Regression test with 5000-deep parens.
- **`Module.zig`/`opcode.zig` alloc-before-read OOM amplification — LOW (clean fail). FIXED 2026-07-19.**
  Added `Reader.readVecLen()` (reads a vec count and rejects `> remaining()`, since each element needs ≥1
  byte) and applied it at every pre-alloc count read: import/export/function/tag/element/data/code sections,
  valtype/local/funcvec/exprvec/GC-field vectors (`Module.zig`), and `try_table`/`br_table`/`select_types`
  (`opcode.zig`). Byte-vec/name readers were already safe (`readBytes` precedes their alloc). A tiny module
  can no longer force a huge alloc *attempt*.
- ~~**STILL DEFERRED (strictness / impractical, not memory-safety):** `opcode.zig` other raw internal-tag
  leniency (`0xE3–0xE5`, `0xED`, `0xF0–0xF2`, etc.) — accepted as non-standard single-byte encodings, but
  they land on the *correct* union, so over-acceptance only. **`Module.zig:1023`/`opcode.zig:766`**
  `@intCast` of a byte offset truncates for a >4 GiB module (impractical; only a wrong trap-backtrace
  offset).~~ **BOTH FIXED 2026-07-21 (cleanup batch, verified in code 2026-07-27):** the raw internal-tag
  bytes `0xd7..0xfa` (which include `0xe3–0xe5`/`0xed`/`0xf0–0xf2`) are now rejected, and the offset lists in
  `Module`/`opcode` saturate instead of `@intCast`.

### Run-path hardening, 3rd pass — verifying the 2nd pass's own refactor — DONE 2026-07-20 (4th "check for code issues")

A follow-up 3-auditor pass reviewed the code the 2nd/3rd passes *changed* (the sed-driven `wat.zig` accessor
refactor, the `Frame.stackBase`/`peek` interp refactor, `readVecLen`, and the CLI `-h`/`-v`). It found the
hardening was mostly sound but had **left holes of its own kind** — the sed and the underflow-guard both
closed one variant and missed a sibling:

- **`interp.zig` `branch` — HIGH, OOB WRITE.** The 2nd pass guarded the branch **source** base
  (`from = stackBase(arity)` ⇒ `arity ≤ items.len`) but not the **destination**:
  `copyForwards(dst = items[label.stack_base..][0..arity], …)` needs the stronger
  `stack_base + arity ≤ items.len`. `label.stack_base` is the *absolute* height recorded at block entry;
  on the unvalidated path a block can reach its `br` with fewer than `arity` operands above that base
  (`from < stack_base`), so the destination re-slice writes past the value stack — an amplifiable OOB
  **write** (K-result block ⇒ ~K slots). Trigger: `(func (result i32) (i32.const 7) (block (result i32)
  (br 0)))`. Fixed: `if (from < label.stack_base) return error.StackUnderflow;` (on a VALID module
  `from == stack_base`, so it never fires). Covers `br`/`br_if`/`br_table`/`br_on_*` + the try_table catch
  branch. +1 regression test.
- **`interp.zig` EH unwind — LOW.** `throwException` (try_table + legacy catch) and `rethrow` shrink the
  value stack to a caught label's `stack_base` without checking it's ≤ the current height; if the body
  popped below the base, `shrinkRetainingCapacity` *grows* `items.len` (its assert is compiled out in
  ReleaseFast), resurrecting stale slots as live values. Not an OOB write (within capacity; a bogus
  resurrected ref is caught by `gcObject`), but now traps `StackUnderflow` at all three sites.
- **`wat.zig` — 4 more raw-index holes the sed refactor MISSED** (malformed `.wat`, reachable pre-gate via
  `wazmrt file.wat`/`sign`/`pin <dir>`; each a wild `Sexpr`-union read → deref of a garbage `[]const u8`):
  (1) `parseGlobal` `gt[0]`/`gt[gt.len-1]` on an empty type list — the **sibling `parseImport` GOT this
  exact guard in the refactor but `parseGlobal` was left out** (`(global ())`); (2) the memory-limits
  fall-through `else` `parseIndex(items[mi])` — its `items[mi+1]` twin was guarded, this one wasn't
  (`(memory)`); (3) `parseElem` active-table `(wantList(items[i]))[1]` — the `.asList()` was wrapped but
  the `[1]` left raw (`(elem (table))`); (4) folded-`if` `then_form[1..]`/`ef[1..]` on an empty form
  (`(if () ())`). All now `error.BadModuleField`/`BadImmediate`; +4 test cases.
- **`main.zig` CLI `-h`/`-v` — CLEAN.** No verify-gate bypass (help/version `return` before any read/decode/
  execute), no OOB arg indexing (`args.len < 2` guard + short-circuit/slice access), guest argv still can't
  inject verify flags (`flagRegion` truncates at `--`), help text matches real flags. Only note: a file
  literally named `-h`/`-v`/`--help`/`--version` in cwd is shadowed (standard flags-vs-files tradeoff).

Lesson reinforced: a mechanical (sed) or single-variant fix closes the case it targets and leaves its
mirror — always sweep for the *sibling* pattern (source vs dest, twin index, guarded-here-not-there).
198 distinct tests; native Debug/ReleaseFast + wasm32 all build.

### Un-swept-surface audit — DONE 2026-07-20 (5th "check for code issues")

Prior passes intensely covered the run path + assembler; this pass aimed 3 auditors at files **untouched
this session**: `wast.zig`, `wasm_c_api.zig`, and `wasi.zig`/`validate.zig`/`sign.zig`/`pin.zig`.

- **`wast.zig` (the `.wast` runner, reachable via `wazmrt file.wast`) — 9 shape-safety holes, FIXED.** It
  shares the `sexpr` front-end with `wat.zig` but was **not** touched by the assembler hardening — the
  *sibling file* — so it kept the same unchecked pattern: every `assert_*` handler indexed `form[1]`/
  `form[2..]` unchecked, and `runAction`/`parseConst`/`matches`/`register` indexed `list[0]`/`list[i]`/
  `list[1]` and deref'd `.string` (wrong-union) on parsed input. Added `nth`/`asStr` accessors + `form.len`
  guards → `error.BadCommand`/`BadValue`; `@intCast(ref.func idx)` → `@bitCast` (a negative index is
  bogus-not-UB). +1 test (12 malformed shapes). Valid `.wast` unaffected (inline conformance tests pass).
- **`wasm_c_api.zig` (embedder C ABI) — import-extern USE-AFTER-FREE (HIGH), FIXED.** The Instance wrapper
  retained a handle on its Module (#20/#21/#22) but **not on the backed import externs** — the exact
  lifetime mirror. A func import stored the `*Ref` as trampoline ctx; memory/table imports borrowed the
  Ref-owned `*Memory`/`*Table`; none retained. The canonical callback.c pattern (delete the import externs
  right after `wasm_instance_new`) freed them while the running instance still borrowed them → UAF on the
  next call / any guest memory access. Fix: store `import_refs` on the wrapper, `retain` each in
  `wasm_instance_new`, `refDelete` each in `wasm_instance_delete` (symmetric with the module handle);
  globals are copied by value. Also **MEDIUM**: `wasm_table_get` `@intCast(u64→u32)` on an externref slot
  (host pointer > u32) → ReleaseFast UB → now `std.math.cast → null` (funcref-only contract); **LOW**:
  `wasm_func_call` null-`data` deref on a `size>0` vec; `wasm_importtype_new`/`wasm_exporttype_new` leaked
  moved-in args on null/OOM early-returns. +1 regression test (import a host memory, delete it, then
  `i32.load` → 42; the #22 fuzz only ever used the import-free `add` module).
- **`pin.zig` `modeFromDb` — MEDIUM security, FIXED.** A present `# mode:` with an unrecognized value
  (typo `enfroce`, casing `Enforce`, inline comment `enforce # prod`, empty) returned `null` =
  indistinguishable from "no directive", so `verifyGate` saw no enforce and `--no-verify` could override
  the armed default-deny — silently downgrading the **absolute** root enforce (#24). Now fails **closed**
  → `.enforce` (strictest), matching the hash lines' `InvalidPinLine` posture. +4 test cases.

**CLEAN (examined, no real defect):** `sign.zig` (`findSignature`/`verify` bounds-safe, can't wrongly
authenticate), `wasi.zig` sandbox core (`resolve`/`walkFull` escape-resistant, rights only narrow, no
fd-pointer-across-realloc), `validate.zig` (no accept-invalid / OOB), `pin.zig` apart from `modeFromDb`.

**DEFERRED LOWs from the 5th pass** (not memory-safety / not run-path) — **⚠ ALL FOUR SINCE FIXED
(verified in code 2026-07-27):** the `array_new_fixed`/locals inspect DoS is now bounded (instruction-count
cap + `max_locals`); `br_on_non_null` accepts any reference label (validator-correctness batch, items 1–3);
the `wasi` u32-offset formation goes through `Wasi.arrayOffset` (u64 arithmetic, whole-element fit); and the
C-ABI trap frames retain their instance (`copyFrame` retain, balanced in `wasm_trap_delete`). The original
entries are kept below as the dated record of when each was open:
- **`validate.zig array_new_fixed` (`:744`) + locals expansion (`:191`) — inspect-path CPU/OOM DoS.** A huge
  `array.new_fixed n` (up to 2³²) in **unreachable** code makes the validator's `popExpect` loop spin ~4e9
  times (`popVal` returns `.unknown`, never underflows); likewise a huge `local` run-length drives a
  multi-GB append. Only on the **inspect** path (`wazmrt <module>` summary), never the run path (which
  self-defends in `interp`, not the validator) — so CPU/memory exhaustion inspecting a hostile module, not
  a safety/execution issue. **Fix if wanted:** cap the count (mirror `readVecLen`).
- **`validate.zig br_on_non_null` (`:815`) — reject-valid (conformance).** Hard-codes the label's last type
  to `funcref`/`externref`, wrongly rejecting a valid GC/typed-ref label (`i31ref`/`anyref`/`(ref $t)`/…).
  Inspect-path only, no safety impact. Fix: accept any last-type reference the popped ref subtypes.
- **`wasi.zig` (`:748`/`:823`/`:1557…`) — hardening.** `gatherIovecs`/`fd_read`/`poll_oneoff` form a guest-
  controlled byte offset in **u32** before the (correct, widening) `readU32`/`slice` bounds check. Contained
  today (the pre-alloc size check / the subsequent fault check bound the reachable index below overflow), so
  **not exploitable** — but deviates from the file's widen-then-check discipline. Compute those offsets in
  `u64`.
- **`wasm_c_api.zig` trap frames (`makeTrapFrom`) — LOW.** A `Trap`'s snapshotted frames store a borrowed
  `*Instance` without retaining it; `wasm_frame_instance` after `wasm_instance_delete` hands back a dangling
  pointer. It's a *borrowed* accessor (header doesn't mark it `own`), so arguably caller error — the one
  spot departing from the "a stored `*Instance` owns a handle" discipline. Retain in the frame + release in
  `wasm_trap_delete` if airtight is wanted.

### Integer-overflow-UB sweep — DONE 2026-07-20 (6th "check for code issues", memory-safety-only)

Targeted pass ("fix any memory-unsafe issues"): 3 auditors re-checked the C-ABI import-ref lifecycle
(commit `9dd9139c`), the `wasi.zig` guest-memory paths, and the `interp.zig` exec/instantiation memory ops.
Two of the three came back **clean** (see below); `wasi.zig` had a real class the earlier "contained-u32-
offset" note missed — **unchecked `@intCast`/`+` narrowings of 64-bit byte counts → ReleaseFast integer UB**
on the *shipped native* target. All FIXED:

- **`wasi.zig` `fd_write`/`fd_read`/`fd_pread`/`fd_pwrite`** — the `nwritten`/`nread` value is `@intCast(total)`
  → `u32`, but `total` is a `u64` sum of (possibly **overlapping**) iovec lengths / a file byte count, which
  can exceed `u32` (trigger: a 64 MiB memory + 64 overlapping 64 MiB iovecs → `total = 2³²`; or a >4 GiB
  file). Now `std.math.cast(u32, …) orelse errno.fbig`. The paired `f.offset = at + total` / `+= total`
  (u64 add) → `std.math.add … catch errno.fbig`.
- **`wasi.zig` `fd_seek`** — `f.offset = @intCast(target)` (i128→u64) was guarded only for `target < 0`; a
  `CUR` seek with `delta = i64.max` **compounds** `f.offset` past `u64` → `@intCast` UB. Added the upper
  guard → `errno.inval`.
- **`interp.zig` memory alloc + `memoryGrow`** — `min * page_size` / `(old_pages+delta) * page_size` are fine
  on 64-bit (`2³² × 2¹⁶` fits `u64`) but overflow on the **wasm32** build (`usize = u32`), and `memoryGrow`'s
  `limit` didn't clamp an unvalidated `m.max` to the architectural 2¹⁶-page cap. Now `std.math.mul(usize, …)
  catch OOM/-1` and `limit = @min(m.max orelse 65536, 65536)`. Harmless on 64-bit (allocation of an oversized
  memory just fails); closes the wasm32 UB and is spec-correct (memory ≤ 2¹⁶ pages).

These trigger only at multi-GB scale or on wasm32, so a native Debug unit test would need impractical huge
allocations — verified by code review (a checked cast replaces each unchecked one), the clean full suite, and
all three targets building. **CLEAN this pass:** the C-ABI `9dd9139c` retain/release is balanced (no
`vec_owned`/export-handle ref enters `import_refs`; error paths leak-free; delete ordering correct; no
`destroyRef` recursion), and the `interp.zig` data/element-segment init, bulk `memory.*`/`table.*`, load/store
EA, GC-heap/`exn_store` lifecycle, and SIMD lane indexing are all overflow-safe (`@as(u64,x)+n>len` form,
arena-backed `.fields`, by-value label/exn capture).

### `@intCast` census — DONE 2026-07-20 (7th "check for code issues", memory-safety-only)

A systematic sweep of **every `@intCast` in `src/`** (classify each: comptime-safe / bounds-checked-before /
attacker-controlled-unchecked) plus a deep-arithmetic re-audit of `validate.zig` + `sign.zig`. Found and
FIXED two attacker-reachable `@intCast`-out-of-range UB (ReleaseFast illegal behavior):

- **`wat.zig` SIMD lane/shuffle** (`emitSimd` `.lane`/`.shuffle`/`.mem_lane`, 3 sites) — a `.wat`-parsed lane
  or shuffle index was `@intCast(u32→u8)` with **no mask or bound**, so `(i32x4.extract_lane 999)` /
  `(i8x16.shuffle 999 …)` (reachable via `wazmrt file.wat`/`sign`/`pin <dir>`) was cast-out-of-range UB. Now
  `std.math.cast(u8, …) orelse error.BadImmediate` (an index in `[laneCount,255]` still flows to the
  decoder's lane-bounds check; the `i8x16.const` case at `parseV128Const` already masked with `& 0xff`, and
  the other const shapes use `@truncate` — all safe). +2 test cases.
- **`interp.zig` try_table catch** (`throwException`, `:1106`) — `branch(@intCast(d + c.label))` where
  `c.label` is an unvalidated `u32` catch-clause label and `d` the try depth: a `c.label` near `u32max` made
  `d + c.label` overflow (add-overflow on wasm32; cast-out-of-range on 64-bit) **before** `branch`'s own
  bounds check. Now `std.math.cast(u32, @as(u64,d)+c.label) orelse error.UndefinedLabel` (verified by
  review; a hand-built try_table with a `u32max` label is impractical to encode for a unit test).

**CLEAN (verified):** `validate.zig` (deep arithmetic re-audit — `n_imported_globals` can't underflow;
`popVal`/`popCtrl`/`labelTypesAt` guard the frame stack; `dropSelectWidths` `w[pc]` in-bounds since both
passes `decodeBody` the same bytes deterministically; all type/index immediates flow through bounds-checking
accessors); `sign.zig` (`findSignature`/`canonicalVerify`/`readUleb` bounds hold adversarially — no
start>end excluded range, no over-shift). `Module.zig`/`opcode.zig` `@intCast` all guarded or the logged
>4 GiB truncation; `wasi.zig` remaining casts are widening (`u64→i96` nanoseconds), host-bounded (argv), or
impractical (4-billion fds); `wast.zig`/`wasm_c_api.zig` casts are widening or page/entry-count-bounded.

### Latent-class census — DONE 2026-07-20 (8th "check for code issues", memory-safety-only) — NO NEW ISSUES

After 7 fix-heavy passes the explicit-bounds/`@intCast` surface was saturated, so this pass censused the
memory-unsafety *classes* the prior passes hadn't systematically swept. **All clean — nothing to fix:**

- **`std.debug.assert`-as-guard — ABSENT.** Zero `std.debug.assert`/`assert(` in `src/` (an assert guarding a
  bounds op would be a no-op in ReleaseFast — the class simply doesn't exist here).
- **Pointer/slice held across an ArrayList/HashMap mutation (use-after-realloc) — CLEAN tree-wide** (agent
  sweep). There are **zero** `getPtr`/`getOrPut`/`addOne`/`getLast` calls and no `&list.items[i]` captures in
  the tree; the two `for (…) |*x|` captures (`wat.zig:406` mutates only *other* lists; the interp call-arg
  slices `vstack.items[base..]` are `@memcpy`'d into the callee's fresh `locals` before the callee runs and
  the caller only grows `vstack` *after* the call returns) are safe. Re-confirmed with fresh reasoning:
  `gc_heap`/`exn_store`/`vstack`/`labels` (arena-backed `.fields`, by-value `exn`, build-then-append order),
  the WASI `fds` table (`ResolvedPath.dir` is an `Io.Dir` *value*, no `*FdEntry` held across `put()`), and the
  `sigs`/`ctx.out` assembler lists.
- **`unreachable`/`orelse unreachable` — none reachable on attacker input.** Every non-test site is dead by
  construction (the interp load/store `else` and `instr.imm.mem` access are gated by the main-loop op-dispatch;
  `wat.zig`'s `switch (kind∈0..3)` / `emitRefCast` op switches are exhaustive over what's dispatched) or a
  caller-guaranteed type invariant (`types.zig refHeap`'s `else`s can't fire — concrete-ref kind bits are only
  ever 0/1/2, and all callers guard `isRef` first: `wasm_c_api.zig:354` `if (!v.isRef()) return 0;`,
  `validate.zig` `isSubtype` guards its operands).
- **Residual wrong-union `.?` / pointer casts — none on untrusted input.** The only `.asList().?` outside the
  hardened `wat.zig`/`wast.zig` are in `sexpr.zig` *tests*; every `@ptrCast(@alignCast(ctx))` in `wasi.zig`
  casts the **wazmrt-supplied** host-func context (`&wasi`), never guest data; the C-ABI `@ptrCast`/
  `@fieldParentPtr` were verified in the 6th pass.
- **Byte-copy primitives (`@memcpy`/`@memset`/`copyForwards`/`copyBackwards`) — CLEAN** (added 2026-07-20).
  `@memcpy` is UB on unequal lengths or overlap; every site uses `dst[..][0..n]`/`src[..][0..n]` (equal `n`,
  bounds-checked `x+n>len` first) with distinct buffers, or the overlap-safe `copy{Forwards,Backwards}` for a
  same-buffer `memory.copy`/`table.copy`. `callFunction`'s `@memcpy(locals[0..args.len], args)` can't OOB-slice
  because `args.len = typeSlots(callee params) ≤ num_local_slots = locals.len`. `@memset` always fills a whole
  slice. `sign.zig`'s copies into `loc.key`/`loc.sig` are guarded by `content.len == 104`.

Conclusion: no new memory-unsafe issue this pass. The run path, decode, assembler, `.wast` runner, C ABI,
WASI, validator, and crypto have each now been swept for memory safety multiple times from complementary
angles (bounds/OOB, `@intCast` overflow, lifecycle/UAF, use-after-realloc, `unreachable`/assert). Remaining
open items are the previously-logged **non-memory-safety** LOWs (validator inspect-path DoS, `br_on_non_null`
reject-valid, C-ABI trap-frame borrowed instance).

**Low-priority notes (safe today):**
- `wasi.zig Wasi.init` — `w.fds.appendSlice(...) catch {}` swallows OOM registering the 3 stdio fds (init
  then reports success with no stdio). Near-impossible; propagate for cleanliness someday.
- `Module.zig skipConstExpr` — the byte-level const-expr skipper's `else => {}` would misread a `0xFB` GC
  const-op *immediate* (e.g. `struct.new $t`) as opcodes; the "operand can't be mistaken for the
  terminator" doc claim is overstated. Not triggerable (interp rejects GC const-exprs anyway; Reader is
  bounds-checked). **Surfaces when:** GC const-expr support is added.
- `wat.zig naturalAlign` and `validate.zig naturalAlignLog2` are byte-identical duplicated helpers (both
  live). Could share; no correctness issue.

### Untrusted-input DoS + name-bound-import class — DONE 2026-07-20 (10th "check for code issues") — 10 FIXED

The first pass in a while to find **crashes reachable from a handful of bytes**. The prior nine passes had
saturated the *explicit-index* surface; this one's finds all sit in classes those sweeps structurally could
not see: a **parser that fails to advance** (no index involved), **imports bound by name without checking the
declared type**, and **two parallel arrays the decoder never cross-checks**. Four auditors (interp/opcode ·
new uncommitted work · wat/sexpr/Module/Reader · wasi/c-api/main/pin/sign/validate), each finding traced to a
concrete input and re-verified against the rebuilt CLI.

**The one that matters most — `sexpr.zig` lone `;` → infinite loop. CRITICAL.**
`skipTrivia` consumes `;;` and `(;` but **not** a bare `;`; `parseAtom` treats `;` as a terminator, so it
returns an **empty** atom **without advancing `pos`**, and `parseAll`/`parseList` append empty atoms forever.
`(module) ; x` — **12 bytes** — hung the shipped CLI at **10.4 GB RSS in 12 s**. Reachable pre-gate from
`wazmrt file.wat`, `file.wast`, `sign`, and `pin <dir>` (which assembles every `.wat` it walks). Fixed:
`parseValue` rejects a lone `;` → `error.UnexpectedChar`, **plus** a zero-progress guard (`at.len == 0`) so no
future `parseAtom` delimiter can reintroduce the class. *Lesson: the `NestingTooDeep` fix (3rd pass) hardened
this same file against a `((((`-bomb — but a depth cap only sees recursion, not a loop that never advances.
`;;` and `(;` were handled; the single-char case fell between them.*

**`wasi.zig` — host imports bound by NAME only, declared arity never checked. HIGH (host segfault).**
`main.zig` wires `wasi.hostFunc(imp.name)`; `interp.callFunction` sizes the `args` slice from the **module's**
declaration. So `(import "wasi_snapshot_preview1" "fd_write" (func))` — zero params — made every
`argU32(args, 0..3)` read past the end of the value stack. **Verified: exit 139 from a 4-line `.wat`.** Also
reproduced via `path_open`/`poll_oneoff`/`fd_seek`/`random_get`/`args_get`; a *partly*-short arity doesn't
crash but silently leaks one stack slot into guest-visible results (`fd_seek`'s `delta`/`whence`). Fixed with
a comptime `guardArity(f, n)` wrapper on every entry in `callFor`'s map, `n` = the preview-1 parameter count;
short call → `false` → `error.HostTrap` (hard abort, per the project rule), never a silent errno. Arities were
cross-checked against the highest index each implementation actually reads, so none can be under-declared.

**`main.zig:767` — `module.funcType(fi).?` on an export index the decoder never cross-checks. HIGH (segfault).**
`Module.decode` enforces no section-order/no-duplicate rules: a **second** `function` section *appends* to
`func_space` but *replaces* `module.functions`, so an export index the decoder accepted can be out of range for
`funcType`. The run path never validates, so it reached a null unwrap → **exit 139 from a 31-byte module**
(verified). Fixed: `orelse` → a named error. *Note this fires before `Instance.init`, so the CountMismatch
guard below does not cover it.*

**`interp.zig initWithImports` — `for (module.functions, module.code, bodies)` with unequal lengths. HIGH.**
Zig requires equal lengths; unequal is illegal behavior, and in **ReleaseFast** it iterates the *first*
object's length — reading `Module.Code` structs past the end of the code slice and handing their garbage
`body` ptr/len straight to `decodeBody`. Only `validate.zig:62` compared the two section counts, and the CLI
run path never validates. Fixed: `error.CountMismatch` at the top of `initWithImports`. (Left `Module.decode`
alone deliberately — rejecting there would reclassify an *invalid* module as *malformed* and could move
`assert_invalid`/`assert_malformed` conformance results.)

**`interp.zig checkStaticIndices` — `try_table`'s block type was never bounds-checked. HIGH.**
The `.block_type` arm covers `block`/`loop`/`if`/legacy `try`, but `try_table` carries its block type *inside*
the `.try_table` immediate, so it fell to `else => {}`. `blockArity` then `.?`-unwrapped a null `funcSig` and
iterated a garbage slice, whose length became the label arity that `branch` copies with. Fixed: a `.try_table`
arm mirroring the `.block_type` one. **The sibling-of-a-fixed-site pattern again** — exactly what the 4th pass
warned about.

**`wat.zig parseTable` — two unguarded `items[i]`. HIGH (wrong-union deref in ReleaseFast).**
`(module (table))`, `(table $t)`, `(table (export "x"))` leave `i == items.len` at the `isRefType(items[i])`
probe; `(table 1)` / `(table 1 2)` run out at the element-type read after min/max (the *max* probe was
guarded, its twin was not). The sibling paths had all been hardened in the 3rd/4th passes — `parseTable` is
the mirror the sweep missed, **for the third pass running**. Fixed via `nth`.

**`wasm_c_api.zig wasm_ref_copy` — use-after-free + double-free. HIGH.**
`RefApi.copy` (the typed `wasm_X_copy`) *duplicates* a `vec_owned` export handle because
`wasm_extern_vec_delete` calls `destroyRef` unconditionally, ignoring the refcount. `wasm_ref_copy` — the base
`wasm_ref_t` copy the header declares — was a plain `retain`, so
`wasm_ref_copy(wasm_extern_as_ref(exports.data[0]))` then `wasm_extern_vec_delete` then `wasm_ref_delete`
released into freed heap and could destroy it twice. All header-sanctioned calls, no misuse. Fixed by applying
the same dup rule. *Why #22's fuzzer missed it: it only ever obtains refs from `wasm_table_get`, never from
`wasm_extern_as_ref` + `wasm_ref_copy`.*

**`wasm_c_api.zig hostTrampoline` — uninitialized heap disclosed to the guest. MEDIUM.**
`resvec` comes from `wasm_val_vec_new_uninitialized` and **every** slot is read back, but `wasm_instance_new`
never checks the host functype against the import it backs — so a callback declaring fewer results (or leaving
a slot unwritten) handed the guest raw host heap. Fixed: zero the vec first, plus null-`data` guards on both
vecs (OOM would have dereferenced null).

**`wasm_c_api.zig freeExternType` — `wasm_tagtype_delete` was a silent no-op. MEDIUM (unbounded leak).**
`EXTERN_TAG` fell into `else => {}` while `wasm_tagtype_new`/`copyExternType` both allocate a TagType **and**
an owned FuncType with two valtype vecs. The only `wasm_X_new` in the file with no working destructor. Fixed.

**`main.zig flagRegion` — guest argv could disable signature verification. MEDIUM (security).**
The doc comment already stated the rule ("a guest arg that happens to read `--no-verify` is never mistaken for
one of ours") but the code only truncated at an explicit `--`. The common WASI form has no `--`
(`wazmrt prog.wasm install --yes`), so the **guest's own arguments** were scanned and `--yes`/`--no-verify`
anywhere in them set `opt_out` → `pin.decide(...)` returned `.run`. Bounded by root `# mode: enforce`, so it
failed open only in armed-default and `warn` modes — i.e. the ordinary deployment. Fixed: `flagRegion` now
consumes only the **leading run of recognized wazmrt flags**, mirroring exactly what `runWasi` consumes.

**DEFERRED — owner decisions, deliberately not taken unilaterally:**
- ~~**Eager memory commit — a 38-byte module costs 4 GB.**~~ **FIXED 2026-07-20** (owner chose *lazy pages +
  a cap*, default 1 GiB with `--max-memory`) — see "Linear memory: lazy pages + a budget" below.
- ~~**`random_get` is not a CSPRNG.**~~ **FIXED 2026-07-20** — `std.Random.DefaultCsprng` (ChaCha) seeded
  lazily from **`io.randomSecure`**; `Wasi.init` no longer takes a seed. `randomSecure` (not `io.random`,
  which falls back to "a less secure mechanism" and is `noRandom` = **all zeros** on an `Io` without
  randomness); entropy failure → **`EIO`**, never weak bytes. Seeding through `Io` rather than
  `std.crypto.random` kept the freestanding-wasm target building; lazy seeding kept cold-start at
  1.11 µs/run. Details in `security-model.md`.
- ~~**`.wast` bypasses `verifyGate` entirely.**~~ **FIXED 2026-07-20** — `verifyGate` now runs on the script
  bytes before `runScript`. Hashing the *script* is the right granularity: every module it executes is
  contained in those bytes, so authorizing the script authorizes exactly what it can run. E2E-verified:
  unpinned `.wast` under enforce → refused; `wazmrt pin <f>.wast` → runs; bare build (no DB) → unchanged.
  *Lesson: the gate was attached to the "module" path, not to **every path that executes** — when adding an
  input form to `main.zig`, ask "does this execute?", not "is this a module?".* See `security-model.md`.
- Still-open LOWs from earlier passes, re-confirmed: `validate.zig` inspect-path DoS (`array_new_fixed`,
  locals expansion, **plus** a newly-measured `pushCtrl` `dupe(bool, local_init)` per control frame — a 512 KB
  module drove **767 MB** peak, ~1500× amplification), `br_on_non_null` reject-valid, C-ABI trap-frame borrowed
  `*Instance`, `wasi.zig` u32-before-widening offsets (add `writeStringVec` to that site list), `keygen`
  writing the Ed25519 seed with default (world-readable) permissions, `--verify <bad>` silently ignored,
  `wasm_instance_new` import-loop `host_funcs` OOM leak, `wat.zig` `(table N …)` unbounded `alloc(Sexpr, min)`
  (clean OOM fail). *(`Frame.pop`'s unguarded `vstack.pop().?` was on this list; **FIXED 2026-07-20** — see
  "Operand-stack underflow" below.)*

**Verification:** `zig build test` **389/393 (4 skipped)** and `zig build test-safe` (ReleaseSafe — where
out-of-range `@intCast`/OOB/null-unwrap panic instead of being silent UB) **389/393**, both matching the
pre-change baseline; `c-smoke` OK (319/319 symbols); `wasi-gate` exit 0; every reproducer re-run against the
rebuilt CLI; `examples/*.wat` and a comment-heavy `.wat` still assemble (the `;` fix does not touch `;;`/`(;`).

**Environment note (not a code defect):** the repo's local `.zig-cache` was corrupt — *every* `zig build`
invocation, including `zig build --help`, failed with a bare `error: Unexpected`. It looks exactly like a
build break. `rm -rf .zig-cache` clears it; this pass worked around it with `ZIG_LOCAL_CACHE_DIR`.

### Linear memory: lazy pages + a budget — DONE 2026-07-20 (10th-pass deferred item #1)

**Was:** `Instance.init` allocated *and eagerly zero-filled* every declared memory minimum, so a **38-byte**
module declaring `(memory 65535)` cost **4054 MB RSS / 2.85 s**, and multi-memory multiplied it. **Owner
chose "lazy pages + a cap"** (1 GiB default, `--max-memory` to change).

**Now:** linear memory comes from `std.heap.page_allocator` instead of the instance allocator. Fresh OS
mappings are **demand-zero** (`NtAllocateVirtualMemory(.COMMIT)` / `mmap(MAP_ANONYMOUS)`; `PageAllocator`
goes straight to those and back with **no free-list**, verified in std source), so a declared minimum costs
*address space*, not resident memory, and needs no `@memset`. A per-instance budget
(`Imports.max_memory_bytes`, default `default_max_memory_bytes` = 1 GiB) is summed across **all** memories
and enforced again in `memory.grow` (which reports failure as `-1`, per spec, not a trap).

Measured: 4 GiB declaration **2.85 s / 4054 MB → 0.05 s / ~0 MB** (`MemoryLimitExceeded`); a 1 GiB
declaration (at the cap) instantiates in **0.15 s at ~0 MB RSS** and the guest reads **0**; `hello_wasi`
unchanged.

**The trap that nearly shipped — `std.mem.Allocator.alloc` poisons.** The first version used
`memory_allocator.alloc`, and the 1 GiB probe came back **1029 MB RSS with the guest reading
`0xAAAAAAAA`**. `std.mem.Allocator.allocBytesWithAlignment` does `if (runtime_safety) @memset(byte_slice,
undefined)` — so under Debug/ReleaseSafe every allocation is filled with `0xAA`. That both touched every
page (destroying the laziness) **and** made the guest observe `0xAA` where the spec requires zero — a
wrong answer *that differs by build mode*, which is the worst kind to ship. Fixed by going through
`rawAlloc`/`rawFree`/`rawRemap` (`allocGuestMemory`/`freeGuestMemory`/`growGuestMemory`), which skip the
poison. **`test "hardening: guest linear memory is zero-initialized, in every build mode"` pins it, and is
meaningful precisely because the suite runs in Debug.** *Lesson: "the allocator returns zeroed pages" is
false for `Allocator.alloc` under safety — measure the bytes the guest actually sees, don't reason about
it.*

### Operand-stack underflow: `Frame.pop` — DONE 2026-07-20 (10th-pass deferred item #4)

**Was:** `fn pop` was `self.vstack.pop().?`. `(func (export "f") drop)` consumes an operand it never
produced, so on the unvalidated run path this reached a **null unwrap** — panic in Debug/ReleaseSafe,
**undefined behaviour in the shipped ReleaseFast build** (the optimizer may assume the stack is non-empty).

**Now:** underflow yields a *defined* `0` and sets `Frame.underflowed`, which the end of `run`'s dispatch
loop turns into `error.StackUnderflow`. Converting `pop` to `Error!Value` was rejected: **237 pop-family
call sites** in the hot loop.

**Why deferring the trap to the end of the loop is safe:** the substituted `0` cannot escape the sandbox —
every consumer of a popped value (memory addresses, table/GC/element indices, branch depths) is
independently bounds-checked, so the interim value is *wrong, never unsafe*. The end-of-loop check catches
both exits (falling off the last instruction, and `return`, which sets `pc = ir.len`); the other ways
control leaves a frame — call arguments, `branch`, the epilogue — already trap via `stackBase`/`peek`.

**Perf — measured, and the reason for the shape (`zig build bench`, ReleaseFast):**

| variant | steady-state |
| --- | --- |
| baseline (`.?`, UB) | 248–252 Mops/s |
| flag, no `@branchHint` | 218–226 Mops/s (**−12%**) |
| flag + `@branchHint(.cold)` | **244–250 Mops/s (parity)** |
| + per-instruction check (hinted) | 212–216 Mops/s (−13%) |

Two non-obvious results: `.?` is *fast* because it lets the optimizer elide the length check entirely, so
any real check costs — but **`@branchHint(.cold)` on the underflow arm recovers all of it**. And a
per-instruction `if (underflowed)` in the dispatch loop costs ~13% *even hinted*, which is why the check
lives at the loop exit, not inside it. **Rule: when adding a guard to the interpreter's hot loop, mark the
failure arm `@branchHint(.cold)` and benchmark — this is the same lesson as the `noinline recordTrap` result
in #19.**

### Deferred-item cleanup — DONE 2026-07-20 (closing the 10th pass's "still open" list)

**Resource caps (`validate.zig` + `interp.zig`).** Three amplifiers a tiny module could trigger:
- **Control nesting** — every `pushCtrl` `dupe`s the whole local-init vector, so cost is depth × locals: a
  512 KB module (2 000 locals, 262 144 nested blocks) drove **767 MB** peak. Now `max_ctrl_depth = 1024`
  → `NestingTooDeep` (also matching `sexpr.zig`'s parser cap, so nothing reachable from text can exceed it).
- **Locals** — the run-length form lets a few bytes ask for billions; the old loop appended one at a time.
  Now summed in u64 and capped at `max_locals = 50 000` (wasmtime's own default). **The two caps must be
  read together: the snapshot cost is their PRODUCT**, so a generous locals cap silently reinstates the
  amplification (2²⁰ × 1024 would still be ~1 GB); 50 000 × 1024 bounds it at ~51 MB.
- **The run path had the same hole** — `interp` expanded locals with no cap, and `local_count` is `usize`,
  which on the **wasm32 build is 32 bits and would wrap**. Now summed in u64 against the same
  `validate.max_locals` (exported for this) → `error.TooManyLocals`.
- **`array_new_fixed`** — `n` is an unvalidated u32 and in *unreachable* code `popExpect` returns
  `.unknown` instead of underflowing, so the loop could spin ~4e9 times. Bounded by the body's instruction
  count, which **cannot reject a valid module** (every operand needs ≥1 instruction to produce it).

**`wat.zig` `(table N reftype initexpr)`** synthesized `N` `Sexpr` copies — `(table 4000000000 …)`, 48
bytes, asked for ~96 GB. Capped at 2²⁰ → `BadImmediate` (0.095 s, was a 96 GB alloc attempt).

**`wasi.zig`:**
- **`path_symlink` now refuses a lexically escaping relative target** (`../../x`) at *creation*, not just
  absolute ones — `security-model.md` requires this so the guest cannot plant a landmine for the next
  privileged reader (host `tar`, `cp -L`, the next pipeline stage). `escapesRelative` tracks depth, so an
  in-sandbox `a/../b` is still allowed. **Does not affect `examples/wasi_symlink_traversal.zig`**, which
  plants its links externally via `ln -s` and tests *following*, not creation.
- **`writeStringVec`** (`args_get`/`environ_get`) formed guest offsets in u32 before the widening bounds
  check — the 4th site of the logged class. Now computed in u64 and narrowed only after checking.

**`wasm_c_api.zig` `wasm_instance_new`** leaked the `host_funcs` buffer on the import loop's
`catch return null` paths. Fixed with a plain `defer host_funcs.deinit(alloc)` — sound because
`toOwnedSlice` empties the list on success — and the two now-redundant explicit `deinit`s on the later
error paths were removed (they would have been double-deinits).

**`main.zig` `--verify <garbage>` now fails closed** instead of being silently ignored. It can only *raise*
strictness, so ignoring a typo silently dropped the user's intended extra strictness — the opposite posture
to `modeFromDb`'s 5th-pass fix. **`keygen` writes the Ed25519 private seed 0600** on POSIX (was 0644 after
umask — world-readable, for the one file in the project that must not be). Windows has no mode bit here, so
the file inherits the directory ACL; the honest mitigation there stays the documented one (HSM / don't put
the key on a shared path).

**A 10th-pass finding that was WRONG — recorded so it is not "fixed" again.** The audit reported
`validate.zig`'s active-element/table check as accept-invalid, claiming
`elem.elem_type.nullable() != tet.nullable()` compared two booleans. **`ValType.nullable()` returns the
*nullable form of the type*, not a predicate** — so the line already compared heap types with nullability
normalized away, which is correct. Verified empirically: an `externref` segment against a `funcref` table
is rejected `TypeMismatch`. A comment at the site now says so. *Lesson: an audit finding is a hypothesis;
this one survived a plausible-sounding write-up and died on a two-minute check.*

**Conformance gate is now usable.** `zig build conformance` gated on **zero** failures, which upstream has
never satisfied here (this file's own snapshot records linking 37, return_call_ref 9, …) — a forever-red
step gates nothing and teaches people to ignore it. Added `-Dbaseline=<file>` (expected failures per file;
`error <path>` for files the runner cannot parse) and `-Dwrite-baseline=true` to generate one. It now fails
only on **regressions**, reports improvements, and with no baseline explains why it is strict and how to
adopt one. All five paths verified on a synthetic corpus: no-baseline → fail; write → generate; check →
pass; a new failure → fail; a fixed failure → pass + "improved".

**Fuzz targets now detect allocation amplification.** They `catch` `OutOfMemory` (a malformed input
legitimately producing one is not a bug), which made the whole amplification class — the very thing
`readVecLen`, the memory budget and the table cap exist to prevent — **invisible by construction**. The
sweep now runs under a 64 MB `Budget` allocator and asserts it was never exceeded, and that `live` returns
to **0** (a leak check independent of the testing allocator's). Both hold today.

**Verification:** `test` and `test-safe` now print **407 (403 pass, 4 skip)** = **209 distinct** (198 core
+ 11 C-ABI), up from 403/207 — the resource-cap regression test and the symlink-escape test, plus the
budget/live assertions folded into the existing sweep. `c-smoke` 319/319, `wasi-gate` + freestanding `wasm`
green, steady-state ~240 Mops/s.

### Cleanup batch (items 9–13 of the remaining list) — DONE 2026-07-21

Owner sequenced the leftovers 9–13 → 1–3 → 4–6, deferring **#8** (the Zig 0.16 Windows `Io` bug) since
only an upstream fix can close it. This is the first batch.

- **`opcode.zig` raw internal-tag leniency — now REJECTED.** `0xd7..0xfa` are wazmrt's internal `Op` tags
  for ops whose real wire form is `0xFB`/`0xFC` + a LEB sub-opcode, so a **raw** byte in that range is not
  a valid single-byte opcode — yet it was accepted and executed as, e.g., `table.grow`. The pre-existing
  guard rejected by *immediate kind*, which structurally could only catch tags whose kind is unreachable
  from a genuine single-byte op; it could never catch `0xe3–0xe5` (`.table`) or `0xed`/`0xf0–0xf2`
  (`.none`), whose kinds are legitimately reachable. Replaced with the property that actually holds — a
  **byte-range check** (`0xd0–0xd6` are real ops; `0xfb–0xfd` are prefixes consumed earlier; both sit
  outside the range). +1 test covering the previously-uncatchable tags, the range endpoints, and that the
  real ops just below the boundary still decode. *Lesson: the earlier fix guarded a proxy for the property
  (kind) instead of the property itself (encoding), so it was silently partial.*
- **Duplicated align helpers consolidated.** `wat.zig naturalAlign` and `validate.zig naturalAlignLog2`
  were byte-identical, and the `wat.zig` name was **wrong** — it returns a log2 exponent, not a byte count.
  Now one `opcode.naturalAlignLog2` (both files already import `opcode`), which is also the right home:
  the assembler defaults a missing `align=` from it and the validator rejects `align=` above it.
- **`@intCast` of a byte offset → saturating.** `Module.body_offset` and `opcode`'s per-instruction offset
  list are `u32` fed from `usize`; a >4 GiB module made both casts out-of-range — illegal behaviour in
  ReleaseFast. Unreachable via the CLI (64 MB read cap) but the **C ABI takes arbitrary embedder bytes**.
  Now `std.math.cast(...) orelse maxInt(u32)`: these offsets only label trap backtraces, so clamping is
  cosmetic where the cast was UB.
- **`tools/conformance.zig` no longer abandons a run on one bad directory.** `try walker.next(io)`
  propagated, discarding every result gathered so far; per-*file* errors were already handled. Now counted
  like a bad file, and the walk stops keeping what it has.
- **The two fuzz targets are split.** They shared one `std.testing.fuzz` call and therefore one coverage
  corpus — an input interesting to the binary decoder is noise to the text assembler, so roughly half the
  guided budget was spent on inputs that could not improve the target being fed. Now `fuzzBinary` and
  `fuzzText`, two corpora.

**Verification:** `test`/`test-safe` **411 printed (407 pass, 4 skip) = 211 distinct** (200 core + 11
C-ABI) — +2 this batch: the internal-tag rejection test and the split-out text fuzz target. `c-smoke`
319/319, `wasi-gate` + freestanding `wasm` green, and the conformance baseline flow re-checked end to end.

### Validator correctness batch (items 1–3) — DONE 2026-07-21

All three were **`validate.zig` not meaning what an embedder would assume it means**. None is a
memory-safety issue — the interpreter self-defends on the run path — but `wasm_module_validate` is the
gate a C-ABI embedder calls, so "the validator accepts it" has to be worth something.

- **`br_on_non_null` was reject-VALID.** It hard-coded the label's last type to `funcref`/`externref`,
  so every valid GC/typed-ref label (`i31ref`, `anyref`, `eqref`, `structref`, `arrayref`, a concrete
  `(ref $t)`) was rejected. Spec is
  `br_on_non_null l : [t* (ref null ht)] → [t*]` where `C.labels[l] = [t* (ref ht)]` — the last type must
  be a **reference**, any reference. Now `isRef()` plus a `subtypeOf` check that the operand is the
  nullable form of what the label expects (`.unknown` in unreachable code matches anything). Verified:
  `funcref` still OK, `i31ref`/`anyref` now OK, a non-reference label still `TypeMismatch`.
- **SIMD memory ops and `memory.size`/`memory.grow` had NO memory check.** The `.simd` arm never looked at
  memories at all, and `memory.size`/`grow` fell through to `simpleSig` — so both validated in a module
  with **no linear memory**. Added `requireMemory(index)`, which also fixes the multi-memory half the
  scalar path was missing: it only tested `memories.len == 0`, so `(i32.load (memory 7))` in a one-memory
  module passed. Which `0xFD` sub-opcodes touch memory now lives in `opcode.simdIsMemoryOp`, deliberately
  beside `decodeSimd` (whose switch is the authority) so the two cannot drift — the `Simd` immediate
  always carries a defaulted `mem` field, so its presence could not have distinguished them.
- **`ValType.concreteRef` silently truncated the type index to 28 bits.** Worse than "wrong output" as
  originally logged: an index just above the mask truncates to a small **valid** one, which is type
  confusion rather than a wrong number. The binary decoder was already safe (`readHeapTypeRef` bounds `ti`
  by the declared type count first); the **text** path had no bound, so `(ref 4294967295)` became
  `(ref 0x0fffffff)`. Added `ValType.max_concrete_index` and a check at the assembler boundary →
  `BadImmediate`.

**Verification:** `test`/`test-safe` **415 printed (411 pass, 4 skip) = 213 distinct** (202 core + 11
C-ABI) — +2 tests, each with both the newly-accepted and still-rejected cases so the fixes can't drift
into over-acceptance. `c-smoke` 319/319, `wasi-gate` (real compiled guests) + freestanding `wasm` green.

### Hardening batch (items 4–6) — DONE 2026-07-21 — the remaining list is now CLOSED

- **`wasi.zig` u32-before-widening offsets — the last three sites.** `gatherIovecs`, `fd_read`'s stdin
  path and `poll_oneoff` (×3) all computed `base + i * stride` in **u32**, which wraps — and a wrapped
  (small) offset then *passes* the bounds check it should have failed. Now one
  `Wasi.arrayOffset(base, i, stride)` doing the arithmetic in u64. It deliberately requires the **whole
  element** to fit, so callers can still form `iov + 4` for the length field in u32 without wrapping.
  This closes the class the 6th pass opened (`fd_write`/`seek`) and the 10th continued
  (`writeStringVec`) — the whole file is now widen-then-check.
- **C-ABI trap frames now OWN their instance.** A `wasm_trap_t` outlives the call that produced it and
  `wasm_frame_instance` hands the stored pointer back, but the frames only *borrowed* it — so
  `wasm_instance_delete` right after catching a trap (an ordinary embedder sequence) left every frame
  dangling. This was the one site departing from the file's "a stored `*Instance` owns a handle" rule.
  One `retain` covers the whole frame array (all frames name the same instance); `wasm_trap_delete`
  releases it.
  *Test-quality note worth keeping:* the first version of the regression test compared
  `wasm_frame_instance(origin)` to the original pointer — which **passes against freed memory**, because
  it never dereferences. Made non-vacuous by calling `wasm_instance_exports` *through* the frame's
  instance; verified by removing the retain and watching it crash (exit 3). **A lifetime test that only
  compares pointer values tests nothing.**
- **`Wasi.init` no longer swallows OOM** registering fds 0–2. It returned a `Wasi` that reported success
  while having **no stdio at all**, so every `fd_write(1)` would be `EBADF` — a host allocation failure
  disguised as a guest bug. Now `error{OutOfMemory}!Wasi`; three callers gained a `try`.

**Verification:** `test`/`test-safe` **416 printed (412 pass, 4 skip) = 214 distinct** (202 core + 11
C-ABI + the new trap-lifetime test). `c-smoke` 319/319, `wasi-gate` + freestanding `wasm` green.

**The remaining-issues list from the 10th pass is now closed** except two items that cannot be closed
here: **#8** (upstream Zig `Io` bug — only an upstream fix helps; it is also what holds #17's
final-component `path_open` TOCTOU open) and `Module.zig skipConstExpr`'s GC-immediate gap, which stays
latent until GC const-exprs are implemented.

### 11th pass — 2026-07-21 — NEW LENSES, and the first wrong-ANSWER bug

The memory-safety lens was exhausted (the 10th pass's list had just been closed), so this pass used four
lenses the prior eleven had never applied: stale comments, dead code, fall-throughs/swallowed errors, and
**silently-wrong execution**. That last one is the point: *every* prior pass hunted crashes; none had ever
asked whether the interpreter returns the **right value**.

**THE FIND — `interp.zig simdFloatBin`: `fNxM.min`/`max` returned the wrong number. HIGH.**
They used Zig's `@min`/`@max`, which are **minNum/maxNum** ("if one operand is NaN, return the other") and
leave the ±0 case unordered. wasm requires the lane-wise application of the same NaN-propagating
`fmin`/`fmax` the **scalar** ops use. Measured before → after:
`f32x4.min(nan,1.0)` **1.0 → NaN**; `f32x4.max(nan,1.0)` **1.0 → NaN**; `f32x4.min(+0,−0)` **+0 → −0**;
`f32x4.max(−0,+0)` **−0 → +0**. The scalar path was correct throughout, so **identical source compiled
with and without autovectorisation produced different results**. Fixed with a per-lane escape hatch
through the existing `fmin`/`fmax` (the shape `simdFloatUn(.nearest)` already used). `pmin`/`pmax` keep
`@select` — asymmetric NaN handling *is* their spec.
**Why eleven passes missed it: no `simd_*.wast` has ever been run** (see this file's snapshot list — i32,
func, f32/f64, … but no SIMD), **and every SIMD unit test used finite operands — exactly the region where
`@min` and `fmin` agree.** A test suite can be large and still have a shaped hole.

**A regression I introduced, caught by this pass.** The lazy-pages change moved guest linear memory to the
page allocator, but `wasm_memory_new`/`wasm_memory_grow`/`destroyRef` still used `alloc` (smp_allocator) —
and `memObj()` returns **instance** memories, so `wasm_memory_grow` did a **cross-allocator realloc** on
interp-owned pages. Fixed by exporting `allocGuestMemory`/`growGuestMemory`/`freeGuestMemory` and using
them for every `Memory.bytes`. *Lesson: changing who owns an allocation must sweep every other file that
frees or grows it — the C ABI was not in scope when the allocator changed, and nothing linked the two.*

**`interp.zig initWithImports` — `errdefer memories[imported_memories..built]` with `built = 0`** formed
`memories[1..0]` (start > end) when the *import* branch failed. A one-line `.wat` with an unbacked memory
import panicked in Debug, unchecked in ReleaseFast. `built` now starts at `imported_memories`.

**C-ABI `valToSlot`/`slotToVal`/`slotToValKind` — null inverted BOTH ways.** `ref.null` is the sentinel
`maxInt(u64)`, not 0, so punning the slot to a pointer meant a guest `ref.null` arrived **non-NULL** (the
embedder's null check failed) and a host **NULL became slot 0 = funcref #0** (so `ref.is_null` answered
false and `call_ref` would call function 0 instead of trapping). The *table* path always did this
correctly (`refFromTableValue`); only the `wasm_val_t` path punned. **Residual, deliberately asserted in
the test rather than hidden:** a non-null funcref slot is a function *index* punned as a pointer, so
**index 0 still collides with NULL**. Fixing that means routing `wasm_val_t` refs through the same
`wasm_ref_t` object model — an ownership decision, not a local patch.

**Comments that actively mislead (category 1) — a rich seam.** `interp.zig`'s header claimed imported
functions "still trap — host-function calls are the next execution slice" (false since WASI shipped);
`types.zig` listed SIMD and EH as remaining decode gaps; `wat.zig` listed `start`/imports/`table.init` as
"Deferred"; and **`Module.supertypes` was documented "unused by the current slice" while `isSubtype`'s
chain walk depends on it** — dead-code bait discovered *while a dead-code audit was running against the
same file*. Also re-homed three doc comments the earlier `naturalAlign` consolidation stranded on the
wrong functions (`valTypesEqual`, `imm0`, `simdNaturalAlign`) — the sibling pattern again, one per file.

**Verification:** `test`/`test-safe` **419 printed (415 pass, 4 skip) = 216 distinct**; `c-smoke` 319/319,
`wasi-gate` + freestanding `wasm` green.

**Process note (cost real time):** an auditor's cleanup ran `git checkout` on the working tree mid-pass and
**reverted uncommitted fixes**. Nothing committed was lost. **When fanning out agents that may build or
test, commit before and between batches** — do not leave verified work uncommitted while agents run.

**BACKLOG ITEM 1 — VERIFIED AND FIXED 2026-07-21: `assert_invalid`/`assert_malformed` counted OUR OWN
limitations as passes.** `assertRejected` scored **any** error as a pass, with no filter — while
`assert_trap` (`isRuntimeTrap`) and `assert_unlinkable` (`isLinkError`) both filter theirs. So a module we
simply could not **build** counted as evidence that the module was invalid. Verified: a file containing
`(assert_malformed (module quote …))` (unimplemented → `BadCommand`) and an unknown mnemonic
(→ `UnknownInstr`) reported **`2 passed, 0 failed, 0 skipped`**; both are now `skipped`, while genuinely
ill-typed and inconsistent-section modules still pass. Fixed with `isOurLimitation`, deliberately
conservative — an ambiguous error (e.g. `UnsupportedOpcode`, which could be a truly bad byte *or* an
opcode we haven't implemented) is classed as **ours**, because mis-classifying that way under-reports
passes (honest) whereas the reverse inflates them (the bug). +1 test covering both directions.

**⚠ CONSEQUENCE FOR THE RECORDED CONFORMANCE NUMBERS.** Every spec-testsuite snapshot in `testing.md`
was measured with the green-washing in place, so the pass counts are **upper bounds, not measurements** —
any `assert_invalid`/`assert_malformed` we failed to build was counted as a pass. This file's own note
that align.wast's cases "arrive via `(module quote …)`, still `BadCommand`" describes exactly that: those
were being counted as passes. **The snapshots must be re-measured before they are quoted again.**
*Lesson: a test harness that treats "we couldn't run it" as "it passed" reports the shape of its own gaps
as success — and the more gaps, the better the score looks.*

### BACKLOG CLEARED — 2026-07-21 — batches A–E

Everything below was verified against the built CLI before and after. Grouped by file.

**A — interp / decoder.** A **missing imported global silently read 0** while imported memories and
tables both `MissingImport` (asymmetric sibling; was `0`, now `MissingImport`). **`headMatches` folded
`nofunc`/`noextern` into their own TOPS** — `Module.refHead` maps `nofunc → .func`, so
`ref.test (ref nofunc)` on a funcref answered **1** where the spec says **0**, and the matching `ref.cast`
*succeeded where it must trap*, letting a value flow on with a type it does not have. (`none` was already
correct.) **`readHeapTypeRef` decoded an undefined heap type as `externref`** ("other → opaque"), so a
malformed type was indistinguishable from a real externref everywhere downstream; it also folded `exn`
into externref. **An undefined `0xFD` sub-opcode decoded AND validated** — `wasm_module_validate` lied,
and since an unknown sub consumes no immediate the following bytes were re-read as instructions.
**`i8x16.shuffle` lane indices ≥ 32 were accepted** and silently produced 0 (extract/replace and
load/store_lane were bounds-checked — shuffle was the missed sibling *again*).

**B — the assembler emitting wrong bytes.** Five silent drops, the canonical failure this protocol names.
An unrecognised **module field** (`(exprot …)` → the export simply vanished); an unrecognised part of
`(type (func …))`/`(struct …)` (`(parm i32)` → interned `() → ()`, so `call_indirect` checked the **wrong
signature**); an unrecognised **memarg atom** (`offest=4` → silently loaded address 0 — the flat path was
safe, only the folded path harvests every leading atom, and that asymmetry *was* the bug); **`(export "m"
(memory X))` returned 0 without looking at X** (the canonical "unresolved `$name` became index 0"); and a
second `(memory …)` **overwrote the first**, collapsing multi-memory onto index 0. *"Deferred" must never
mean "emits wrong bytes."*

**C — WASI answering the wrong question with ESUCCESS.** `clockOf` was `if (id == 0) .real else .awake`,
so `clock_time_get(2)` — what CPU-time profiling compiles to — returned since-boot **wall** time labelled
as CPU time, and undefined ids were accepted. `poll_oneoff` **swallowed sleep cancellation** then reported
the clock event as success, so `sleep(60)` returned instantly claiming it slept and `while (!done)
sleep(1)` became a 100 % CPU spin. `errnoFor` had no `NotLink` arm, so `readlink` on a regular file
returned **EIO** where the standard probe idiom expects **EINVAL**. `fd_fdstat_set_flags` stored flags it
never honours, so `O_DSYNC` returned success *and* `fd_fdstat_get` **confirmed** it while nothing synced.
`fd_sync`/`fd_datasync` returned ESUCCESS for directories and stdin with no rights check — `fsync(dirfd)`
after a rename is the standard durability idiom.

**D — C ABI.** `externKindToC`'s `else => EXTERN_FUNC` turned an exported **tag** into a function handle,
so `wasm_func_call` resolved `funcType(tag index)` and **executed a different, unrelated function** when
the arity matched. `wasm_instance_new` **silently mis-linked**: only `wasm_func_new` sets `Ref.host`, so an
extern from `wasm_instance_exports` — the canonical linking pattern — fell through to `unbackedTrap`
(instantiation succeeded, the call trapped later, blaming the guest), and an exported global substituted
**0**. `wasm_table_new` ignored `init` and filled with nulls against the header's contract. `valkindOf`
reported v128 as `WASM_I32` — a *plausible wrong* answer that also misaligned every following result,
since a v128 occupies two slots.

**E — CLI exit status.** `main` printed and `return`ed, so the process exited **0** for every failure
including a **verify-gate refusal** — `wazmrt --verify enforce prog.wasm && deploy` proceeded after wazmrt
refused. The body is now `fn run(…) !u8`; `main` flushes *then* `process.exit` (which skips defers).
Guest `proc_exit` codes pass through. *Two of the first readings were wrong for harness reasons — a pipe
masked the status, and flags before the export name made `will_execute` false — both re-tested properly.
Check the harness before believing a negative result.*

**Not reproduced, deliberately not "fixed":** a claimed unclosed-block infinite loop. The crafted module
exits cleanly with `validation: FAILED — ControlUnderflow`. Recorded so it is not re-reported.

**BACKLOG — the rest, reported by this pass, NOT yet verified or fixed.** The fall-through and dead-code sweeps
returned ~40 further findings. One that was checked **did not reproduce** (a claimed unclosed-block
infinite loop: the repro exited cleanly, `validation: FAILED — ControlUnderflow`), which is why the rest
are recorded as *claims* pending individual verification rather than as defects. Highest-value to check
first: `wast.zig assertRejected` counting **any** error as a pass for `assert_invalid`/`assert_malformed`
(if true it inflates the conformance numbers recorded in `testing.md`); a missing imported **global**
silently reading 0 while memories/tables correctly `MissingImport`; several `wat.zig` silent drops
(unknown module field, unknown `(type (func …))` part, unrecognised memarg atom, `(export … (memory $x))`
always index 0, multi-memory collapsing onto memory 0) — the assembler emitting **wrong bytes** is the
canonical failure the protocol names; `readHeapTypeRef` decoding an undefined heap type as `externref`;
an undefined `0xFD` sub-opcode decoding *and validating*; `i8x16.shuffle` lane indices ≥ 32 accepted;
`refMatches` folding `exn`/`nofunc`/`noextern` into the wrong hierarchy (`ref.test (ref nofunc)` on a
funcref answering 1 where the spec says 0); WASI `clock_time_get` treating every clockid as monotonic;
`errnoFor` mapping `NotLink` to EIO instead of EINVAL; and the CLI exiting **0** on every failure path
including a verify-gate refusal.

### 12th pass — 2026-07-21 — four new lenses, and the most productive pass yet

Lenses (all previously unused): **error-path resource management**, **instance state across invocations**,
**systematic validator conformance**, and **the comptime-GENERATED C-ABI surface**. Four agents, every
finding reproduced before fixing.

**The headline — `wasm_module_validate` NEVER VALIDATED.** It called `decode`, discarded the result and
returned `true`. So a host gating untrusted wasm on it got a green light for any decodable module, and —
the sharp part — **every fix in the 11th pass's validator batch was unreachable through the C ABI**, the
exact audience that batch was justified by. *Lesson: verify the call graph, not the function's name.*
Switching it on immediately exposed that `tests/c_smoke.c`'s own fixture was invalid (function section, no
code section) and had always passed. Fixture fixed.

**Unsound typing — a reference-forgery primitive that passed validation AND executed.** GC field accessors
popped the **family head** (`.structref`/`.arrayref`) instead of the immediate's concrete type, so any
struct ref satisfied any `struct.*`: `struct.get $b 0` on a `(ref $a)` reinterpreted an **i64 field as a
funcref** and `call_ref` then **called it** — verified printing `777` before, `TypeMismatch` after. Same
via arrays. `call_ref`/`return_call_ref` had the same shape (popped `.funcref`, ignoring the type index),
delivering an i64 result as i32. Contained memory-safety-wise (`gcObject` + the field bound), but it voids
what validation promises.

**A validator PANIC on valid input.** `memory_init` read `instr.imm.data` when the decoder gives it
`.mem_init{data, mem}` — "access of union field 'data' while field 'mem_init' is active". LLVM emits
`memory.init` for any passive data segment, so this crashed on ordinary compiler output. In ReleaseFast the
members alias at offset 0 and it silently read the right number: **UB that happens to work, differing by
build mode**. Found independently by two agents.

**Three siblings of MY OWN earlier fixes** — the recurring lesson of this project:
- `wast.zig spectestMemory` allocated guest memory from the runner arena. The 11th pass's cross-allocator
  fix swept `wasm_c_api.zig` but never `wast.zig`, **the other producer of `Memory` objects**. Reproduced:
  "incorrect alignment" panic on `memory.grow` of an imported `spectest.memory`, reachable from the
  official `imports.wast`.
- `copyFrame` handed out frames with **no retain**; the trap-frame fix covered the array held by the
  `Trap`, not the frames given to the embedder.
- `onCallError` did `pending_exn.?` where the exception lives on the **throwing** instance; a cross-module
  call left it null — UB in ReleaseFast, pushing a wild slice onto the operand stack.

**Reentrancy (both reproduced).** A host callback re-entering the same instance wiped the *suspended*
invocation's exception state — live exnrefs silently re-bound to the inner invocation's exceptions (`11`
became `22`, no trap) or vanished (`NullReference`). And each nested `invokeIndex` restarted the
call-depth budget at 0, so `max_call_depth` never fired while the **native** stack grew: host stack
overflow at ~600 re-entries. Both fixed by save/restore + a shared `reentry_depth`. **The trap trace is
deliberately excluded from the restore** — it must outlive the invocation for `trapFrames()`; restoring it
too broke a test immediately, which is exactly what that test is for.

**Also fixed:** `wasm_instance_new` never ran the **start function** (§4.5.5 — module init silently
skipped for every C-ABI embedder, and a trapping start reported success); `memObj` ignored the export's
index so `wasm_memory_grow(exports[1])` grew memory **0**; the `host_info` finalizer never ran for export
handles and was dropped by `copy`; `exnref` decoded as `externref` (two readers disagreeing, so valid EH
modules were rejected); `wat.zig internSig` interned a **struct's index as a function signature** (it
scans a list index-aligned with the type section) — the assembler-emits-wrong-bytes class again; bulk
memory ops ignored the memory index; and five reject-valid validator faults (`ref.as_non_null` and
`br_on_null` not removing nullability — the canonical null-check idiom was rejected; `call_indirect`
demanding exact `funcref`; `table.init`/`table.copy` using `!=` instead of subtyping) plus four
accept-invalid ones (tag types never validated, duplicate export names, §3.2.5 limits, SIMD memarg
alignment left open).

**Verification:** 421 printed / 417 pass, Debug **and** ReleaseSafe, `c-smoke` 319/319, `wasi-gate`,
freestanding `wasm`. Every fix has a before/after reproduction.

**The still-open list from this pass is now CLOSED (2026-07-21).** All eight, in order:

- **SIMD memarg alignment** — `simdNaturalAlign` lived in `wat.zig` while the scalar authority was
  `opcode.naturalAlignLog2`; moved to `opcode.simdNaturalAlignLog2` (one-authority rule, same reason
  `simdIsMemoryOp` sits next to `decodeSimd`) and wired into the validator's `.simd` arm.
  `v128.store align=64` → `InvalidAlignment`; plain `v128.store` still valid.
- **`ref.test`/`ref.cast` operand hierarchy** — `ref.test (ref func)` applied to an `externref` now
  `TypeMismatch` instead of type-checking against a disjoint hierarchy.
- **`br_on_cast` fall-through nullability** — was over-approximated, so a *valid* module
  (`(call $use (br_on_cast $l anyref (ref null i31) …))`) was rejected; now narrowed correctly.
- **`frameOffset` side allocations** — new `opcode.freeBody` frees the `br_table`/`select_types`
  arrays, so the path no longer leaks under a non-arena allocator.
- **`.wast` module memories** — guest memories are page-allocator bytes *outside* the runner arena, so
  the arena's `deinit` never touched them. `Runner.instances` now tracks every instance and `runScript`
  releases them (plus `spectest_memory`). An instance is registered *before* `runStart`, so a module
  whose start function traps still gives its memory back.
- **Cross-module exceptions are now CATCHABLE by the importer.** `pending_exn` hangs off `Instance`, so
  an exception unwinding out of an imported function was parked on the *callee's* instance where the
  caller's `onCallError` could never find it: a `try_table (catch_all …)` around the call silently
  failed to fire and the invocation trapped `UncaughtException`. `callFunction`'s `.wasm` arm now hands
  the exception to the caller's instance on the way out. The payload lifetime was never the problem —
  the callee already runs on the *caller's* invocation arena. The earlier `orelse return e` stays as the
  safety net. *(The regression test was checked by disabling the fix and confirming it fails — the
  lesson from the vacuous trap-lifetime test, applied up front this time.)*
- **`C.refs` now tracked for `ref.func`** (§3.4.10, "undeclared function reference"). We checked that
  the funcidx *existed* but never that it was *declared*, so a body could forge a reference to any
  function in the module — including one deliberately left unexported and unreferenced. The validator
  now builds a `DynamicBitSetUnmanaged` over the function index space from the four declaring positions
  (exports, start, global inits, element segments — a `ref.func` in any const-expr declares too) and the
  body validator's `.ref_func` arm rejects anything outside it with `UndeclaredFuncRef`. `refs` is
  `?*const`, and `dropSelectWidths` passes **null**: that pass is a *lowering*, not a verdict, and a
  C.refs rejection there would only truncate the width table it exists to fill. Enforcing this exposed
  **two of our own fixtures that were invalid per spec** — both fixed with `(elem declare func $f)`,
  which the assembler already supported end to end.
- **GC heap growth** — a tracing collector stays out of scope (the documented proposal-scope decision),
  but *unbounded* was the real exposure: `struct.new` in a loop is a guest-driven host allocation with
  no ceiling. Capped at `max_gc_objects` (2^24 = 16 Mi) → `error.GcHeapExhausted`, matching how every
  other guest-driven resource here is bounded. It is **deliberately not** in `isRuntimeTrap`: it is our
  limitation, not a §4.2 trap, and admitting it would let a merely-allocation-heavy module satisfy an
  `assert_trap`. Note it counts **objects**, not payload bytes — a backstop, not a budget.

**Verification after the closeout:** 425 printed / 421 pass (4 skipped = the 2 known skips × 2 runners).

## #23 — Zig 0.16 Windows `Io` filesystem gaps found in WASI 4.3 (2026-07-16)

Two more std holes on Windows, same family as #18 (which is the first). Both hit during 4.3; recheck all
three on every Zig upgrade.

**(a) `Io.Dir.setTimestamps` is `@panic("TODO implement dirSetTimestamps windows")`** (`Threaded.zig:8989`)
— the path form. A `path_filestat_set_times` call would **crash the host**. **WORKED AROUND:**
`wPathFilestatSetTimes` opens the file and uses the **fd-based** `File.setTimestamps`, which *is*
implemented on Windows (`NtSetInformationFile(FileBasicInformation)`). Opening with follow is safe — we
refuse a symlink final first — and dodges #18's openFile-nofollow crash too. When std implements the
path form, this can go back to a direct `Dir.setTimestamps`. Verified working via
`examples/wasi_leftovers.zig`.

**(b) `Io.Dir.hardLink` is `return error.OperationUnsupported`** on Windows (`Threaded.zig:9509`) — std
simply doesn't do hard links there. So **`path_link` returns ENOTSUP on Windows**; it works on POSIX
(std implements it). **DEFERRED, not worked around:** unlike (a) there is *no* existing `Io` function
that creates a hard link on Windows, so the fix is raw `NtSetInformationFile(FileLinkInformationEx)` with
WTF-16 + NT-path handling — a bigger, error-prone Windows-specific lift, out of proportion to path_link's
demand right now. The wazmrt logic (resolve both ends through the walk, refuse a symlink source) *is*
exercised — it reaches `hardLink` and returns its errno — so only the std backend is missing.
`examples/wasi_leftovers.zig` treats ENOTSUP as a skip. **If a real guest needs Windows hard links,**
implement the NT call in `wPathLink`.

**Anchor:** `wPathFilestatSetTimes` (workaround) and `wPathLink` (deferred), `src/wasi.zig`.

## #22 — C ABI lifecycle fuzz — **DONE 2026-07-16.** Found 2 more real bugs.

Built the randomized lifecycle fuzz the owner scheduled as the first item for 2026-07-16. The process —
studying the object model to build a faithful generator, then running it — turned up **two more real
memory-safety bugs**, both now fixed:

- **Module use-after-free (found by studying the model, before a line of fuzzer ran).**
  `interp.Instance` stores `&m.inner` and dereferences it on every call, but the wasm-c-api contract
  lets the embedder delete the module right after `wasm_instance_new`. So delete-module-then-call was a
  **segfault**. Fix: the C-ABI `Instance` now holds a handle on its `Module` (`retain` on new, release
  on delete) — invariant 5 in `design-decisions.md`. This is the #21-bug-2 pattern (a stored pointer
  with no owned handle) for a second object; worth remembering the *class*, not just the instance.
- **`wasm_trap_delete` ignored the refcount (found by the fuzzer, on seed 1).** #20 added
  `wasm_trap_copy` (which `retain`s) but the pre-existing `wasm_trap_delete` freed unconditionally, so
  `trap_copy` then `delete` was a **double free**. The seeded sweep caught it immediately: a trap gets
  copied (rc=2), one delete frees it while a handle remains, and a later `new` reuses the address. Fix:
  `wasm_trap_delete` calls `release` first — invariant 6, and all eight deleters were audited.

**The fuzz itself** (`fuzzStep` + `runFuzzSequence` + two tests in `src/wasm_c_api.zig`):
- A live-handle **pool** of *owned* handles only; a weighted op generator does
  new/copy/delete/host_info/cast/table-get/vec-transfer. **Ownership is respected, not papered over:**
  borrowed views (`as_ref`, `X_as_extern`) are used transiently and never deleted (deleting one is a
  contract violation, not a bug to report); handing objects to an extern vec removes them from the pool
  because the vec now owns them.
- **One driver, two decision sources** via a tiny `decider` interface: `RandDecider` (a seeded
  `std.Random`) runs **400 seeds × 250 ops in `zig build test`** — deterministic, a failure prints its
  seed; `SmithDecider` (`std.testing.Smith`) runs the *same* ops **coverage-guided under
  `zig build test --fuzz`**. Single-sourced so the fuzzer and the CI sweep can never diverge.
- **The allocator is the oracle** (the comptime `alloc` is `std.testing.allocator` under test): it
  asserts almost no expected values, only correct *lifetimes* — any leak / double-free / UAF fails.
- **Verified it actually fails** (a gate nobody has seen fail is decoration): reintroducing the trap
  bug, the module UAF, and #21-bug-4 each made the fuzz go red.

**Original problem statement, kept for the reasoning:**

**What:** #21 made C ABI memory safety *testable* — `wasm_c_api.zig`'s tests run the C entry points
under `std.testing.allocator`, which fails on double-free and leaks. But every one of those tests is a
sequence **a human chose**. Each encodes a bug that already shipped. Nothing explores the orderings
nobody imagined, which is precisely where the next double-free lives: the four #21 bugs were all
"obvious" *after* a test happened to hit them, and three of them shipped anyway.

**Why it's the priority:** the guard is only as good as its coverage, and the C ABI is the one place a
mistake is a *heap-corruption primitive* rather than a wrong answer (`design-decisions.md`). Hand-written
lifecycle tests are a floor, not a ceiling. This is cheap insurance on the surface that just grew from
~140 to 319 functions in one day (#20) — i.e. the coverage gap widened sharply and hasn't been probed.

**Shape:** a randomized/fuzz driver over object-lifecycle operation sequences —
`new` / `copy` / `same` / `as_ref` / `ref_as_*` / `set_host_info` / `delete` / vec `new`/`copy`/`delete`
across module, instance, func, global, memory, table, trap, foreign — run under `std.testing.allocator`
so any double-free, leak, or use-after-free fails the run. Prefer a **deterministic seeded PRNG** with
the seed printed, so a failure is reproducible from the log; consider `std.testing.fuzz` for
coverage-guided input. The oracle is the allocator, not an expected value — no need to model correct
results, only correct *lifetimes*. Worth asserting refcount invariants directly too (`rc == 1` after
`copy`+`delete`; `same(copy(x), x)`; a downcast of the wrong type is null).

**Watch for:** operations that are legitimately *not* safe to fuzz blindly — deleting a borrowed
`wasm_extern_as_func` handle is a contract violation, not a bug, so the generator must respect
`own`/borrowed. Encode that distinction rather than papering over the crashes it produces.

**Surfaces when:** it already has — we just can't see it. Absence of a failing test here is currently
absence of evidence.

**Anchor:** the test block at the bottom of `src/wasm_c_api.zig`; `cabi_tests` in `build.zig`.

## #21 — C ABI memory safety: 4 exploitable bugs, found and fixed — **DONE 2026-07-15**

Raised by the owner immediately after #20 landed: *"We do not want to create memory unsafe issues…
memory safety is a massive project goal"* / *"We do not ever want to introduce exploitable holes."*
The audit that followed found **four real bugs**, three of them shipped in #20 hours earlier. All are
fixed, and — more importantly — the reason none were caught is fixed.

**The bugs** (all in `src/wasm_c_api.zig`):
1. **Double free.** `wasm_extern_vec_copy` aliased element pointers while `wasm_extern_vec_delete`
   destroyed them outright, so `copy(&b,&a); delete(&a); delete(&b);` — a sequence the header invites —
   freed each `Ref` twice. Heap-corruption primitive. Fixed: copies take a real handle (retain, or
   duplicate for export handles, which are cheap views); vec_delete routes through `refDelete`.
2. **Use-after-free, no misuse required.** A `Ref` stores `*Instance` and dereferences it on every call,
   but never owned it: `exports(); instance_delete(); func_call();` read freed memory. Fixed: a `Ref`
   that names an instance retains it (`refRetainInstance`), released in `destroyRef`.
3. **Uninitialized refcount.** `wasm_instance_new` / `wasm_trap_new` assigned fields one at a time onto
   `alloc.create` memory, so `hdr.rc` was garbage — freeable at any moment, or never. Only a
   whole-struct literal picks up defaults. Fixed, plus a test asserting `rc == 1` for every ref-able
   constructor, which catches the whole class.
4. **Leak + unrun finalizer.** `wasm_extern_vec_delete` destroyed standalone `Ref`s directly, skipping
   their functype/host_global/finalizer. Fixed by the same routing as (1).
Also hardened `release` to drive `rc` to 0 rather than leave it at 1, so a double delete can't run a
host-info finalizer twice.

**Why nothing caught them — the actual finding.** `root.zig` doesn't import `wasm_c_api.zig` (the
dependency runs the other way), so **`zig build test` could not reach the C ABI at all**: it had zero
Zig tests and no way to have any. And `tests/c_smoke.c` runs on the real allocator, where a double free
silently corrupts the freelist and the test **still prints OK** — it did exactly that when run against
the bug. A C repro of the double free printed `deleted b -- no crash?` and exited 0.

**The fix for the class:** `alloc` in `wasm_c_api.zig` is now
`if (builtin.is_test) std.testing.allocator else std.heap.smp_allocator` (comptime — release builds
unaffected), and `build.zig` has a `cabi_tests` target on the `test` step. The C entry points now run
under an allocator that **fails the build** on double-free or leak. That is what turned all four bugs
from invisible into a red test in one run. **Anything that hands ownership across the boundary needs a
test there** — see the invariants in `design-decisions.md`.

**Surfaces when:** never again, ideally — but the guard is only as good as its coverage. New C ABI
surface without a lifecycle test in `wasm_c_api.zig` is unguarded.

## #20 — `wasm.h` declared 180 functions we didn't define — **DONE 2026-07-15**

**Was:** `third_party/wasm-c-api/include/wasm.h` is the standard header, installed verbatim next to our
library, and **180 of the functions it declares had no definition**. An embedder calling one got an
undefined-symbol link error (static lib) or a failed `dlsym`/`Deno.dlopen` (the DLL path — our actual
integration story, `vision.md`). Not "a missing feature": we advertised an API we didn't have.

**Now: 0 undefined — every function `wasm.h` declares is defined**, and
**`tests/c_abi_symbols.c` keeps it that way**. It takes the address of all 319 declared functions and
links into `zig build c-smoke`, so dropping one fails *our* build. Verified the gate actually fails by
un-exporting `wasm_table_grow` and watching c-smoke die on `undefined symbol: wasm_table_grow` — a gate
that can't fail is decoration. **Regenerate it after vendoring a new `wasm.h`** (command below); the
list must come from the *preprocessed* header, since `WASM_DECLARE_OWN/_VEC/_TYPE` generate most of the
API and a source grep misses them — which is exactly how this hid for months.

**What landed, and the one decision worth knowing:**
- **The ref object model.** `RefHeader` (tag + refcount + host_info) embeds in the 9 ref-able types;
  upcasts hand out `&obj.hdr`, downcasts recover it with `@fieldParentPtr` — no layout assumption,
  no allocation (the upcast is borrowed, so it *cannot* allocate). **`wasm_X_copy` refcounts rather
  than clones**, because `wasm_X_same(copy(x), x)` must be true: these are references. That also makes
  copy meaningful for an `Instance`/`Module`, which can't be deep-copied sensibly.
- **Type objects are the opposite** — values, so their `copy` really clones, and a vec copy must clone
  each element or two vecs free the same pointers.
- **`wasm_table_get`/`set`/`grow`** — deferred for months on "needs `wasm_ref_t`"; that blocker is gone,
  so they're implemented.
- **`wasm_module_serialize`** returns the original binary and `deserialize` re-decodes it. wazmrt
  interprets a decoded IR — there is no AOT artifact to emit, and a round-trip through the original
  bytes is honest and correct. **Cost: `wasm_module_new` now keeps a copy of the binary** (the decoder
  otherwise lets the input go). Paid only on the C ABI path, not the CLI.
- **`wasm_tagtype_t`** exists as a C-ABI type object; exception handling itself runs in the interpreter
  (both encodings), but throwing/catching stays inside a module — the C boundary only sees the tag type.
- ~86 ref functions and ~40 vec functions are **comptime-generated** from a table. That's the point:
  in that much near-identical bulk, a copy-paste slip (a `global` body under a `memory` name) compiles
  fine and stays invisible until an embedder hits it.

**Regenerate the gate after vendoring a new `wasm.h`:**
```sh
zig build                                   # produces zig-out/{lib,include}
printf '#include "wasm.h"\n' > pp.c
zig cc -target x86_64-windows-gnu -E pp.c -I zig-out/include -o pp.i   # expand the macros
grep -oE "\bwasm_[a-z0-9_]+[ ]*\(" pp.i | tr -d ' (' | sort -u > declared.txt
# then rebuild tests/c_abi_symbols.c from declared.txt (see its header comment)
```

**Left deliberately:** nothing in the header. `wasm_table_get` returns funcrefs only (an externref
table slot has no `wasm_ref_t` to hand back yet — it would need boxing at the host boundary); it
reports null rather than inventing a handle. Semantics, not a link break.

---

### Original report (kept for the "surfaces when" reasoning)

**Found how (reproducible — re-run this after any C ABI change):**
```sh
zig build                                   # produces zig-out/{lib,include}
printf '#include "wasm.h"\n' > pp.c
zig cc -target x86_64-windows-gnu -E pp.c -I zig-out/include -o pp.i   # expand the macros
grep -oE "\bwasm_[a-z0-9_]+[ ]*\(" pp.i | tr -d ' (' | sort -u > declared.txt
{ echo '#include "wasm.h"'; echo 'void *refs[] = {';
  while read n; do echo "  (void*)&$n,"; done < declared.txt;
  echo '}; int main(void){ return refs[0]==0; }'; } > audit.c
zig cc -target x86_64-windows-gnu audit.c -I zig-out/include -L zig-out/lib -lwazmrt -o audit.exe 2>&1 \
  | grep -oE "undefined symbol: [a-z_]+" | sort -u
```
Macro-generated declarations (`WASM_DECLARE_OWN`/`_VEC`/`_TYPE`) are why the header must be
**preprocessed** — grepping the raw header misses most of them, which is how this stayed invisible.

**Was 180; now 167** — Phase 4.1 defined the 13-symbol frame/trap-trace family (#19). The rest fall in
systematic families, mostly mechanical:
- `wasm_*_copy` / `wasm_*_same` / `wasm_*_get_host_info` / `wasm_*_set_host_info[_with_finalizer]` —
  the boilerplate every object type declares (~110 of the 167).
- `wasm_ref_as_*` / `wasm_*_as_ref` casts + `wasm_ref_delete`/`copy`/`same` — needs a real `wasm_ref_t`
  (already noted as deferred: it's what blocks `wasm_table_get`/`set`/`grow`, also on this list).
- `wasm_foreign_*`, `wasm_tagtype_*`, `wasm_module_serialize`/`deserialize`/`share`/`obtain`,
  `wasm_*type_new` constructors, `wasm_*_vec_copy`.

**Severity:** latent but real, and it fails at *link/load* time — the embedder can't work around it.
The reason it hasn't bitten: our own C client (`tests/c_smoke.c`) and `examples/deno_ffi.mjs` only use
what we implement, so nothing ever asked for the rest.

**Surfaces when:** any embedder written against the standard header rather than against our subset —
`universalWasmLoader-*`, wasmtk-via-FFI, or anyone porting wasmtime/wasmer code (`vision.md` makes all
three explicit goals). Four options were on the table: implement the mechanical families; `wasm_ref_t`
first; trim the header; or document the subset. **Resolution (owner's call, 2026-07-15): implement all
of it** — "a big hole we don't need to fall into" — done above, ahead of 4.2.

**The durable fix for the *class*:** make the audit a build step so a declared-but-undefined symbol
fails CI instead of an embedder's link. **Done** — `tests/c_abi_symbols.c`. That was the real lesson:
the gap existed since the C ABI landed and no test could see it, because every test only called what
we'd implemented.

**Anchor:** `src/wasm_c_api.zig` (all `export fn`s); `third_party/wasm-c-api/include/wasm.h`;
`tests/c_abi_symbols.c` (the gate).

## #19 — Traps carry no location: `trap: Unreachable` and nothing else — **DONE 2026-07-15 (Phase 4.1)**

**Was:** every trap surfaced as a bare `trap: <ErrorName>` — no function, no name, no pc. That gap is
what turned the Phase 3 `bitcast_invalid` diagnosis into hours.

**Now:** traps report a named backtrace, innermost frame first. The exact binary from that hunt:

```
trap: Unreachable
  at fn[31] <.Lfd_write|wasi_snapshot_preview1_bitcast_invalid> +0
  by fn[30] <min.main> +22
  by fn[33] <start.startWasi> +2151
```

**How:** `Frame` carries `func_index`; `Frame.run` has `errdefer self.inst.recordTrap(func_index, pc)`
— **`errdefer` emits code on the error path only**, so the dispatch loop is untouched and the trace
builds itself innermost-first as the error unwinds, with no plumbing through call sites. Frames land in
a **fixed `[16]TrapFrame` on `Instance`**: recording a trap must not allocate (we may be unwinding an
OOM) and must not fail. `trap_depth` keeps the true depth, so a truncated backtrace says so. Reset per
`invokeIndex`, so it always describes the latest failed call. Read via `trapFrames()`/`trapTruncated()`.
Names come from `Module.funcName` — decode keeps only the name section's function-name subsection
(§7.4.2), copied, and scans it **lazily**: a module that never traps pays one `dupe`. A malformed name
section degrades to "no names", never an error — it must not fail the report that is already reporting
a failure.

**Also through the C ABI (added 2026-07-15, same phase).** `wasm.h` *declares* `wasm_trap_origin`,
`wasm_trap_trace` and the whole `wasm_frame_*` family — we defined none of them, so an embedder
following the header got a **link error**. That was mis-recorded here first as "the trace isn't
surfaced yet," i.e. a missing nicety; it was a broken promise in a header we ship. Now implemented
(13 symbols) and covered by `tests/c_smoke.c`, which deliberately traps and walks the backtrace. Byte
offsets are real: the C test asserts `trapmod[module_offset]` is the actual `unreachable` byte, so a
plausible-looking-but-wrong offset fails the build. The broader header gap is **#20**.

**Verified:** 6 unit tests (111 total) — innermost-first ordering with exact pc; deep recursion
truncating at 16 with `trap_depth = 41`; reset between invokes; name lookup incl. gaps/past-the-end and
a truncated section; and byte offsets on a body where pc and offset *diverge* (a multi-byte LEB pushes
`unreachable` to pc 2 / byte 4), so an IR index couldn't pass by coincidence. Plus the real guest and
the C client.

**Performance — the interesting part.** The first cut regressed steady-state **14%** (262 → 224
Mops/s, reproducible). The cause was not what it looked like: nothing on the hot path changed. The
`errdefer` in `Frame.run` expands at every `try` in a ~200-arm switch, so a slightly bigger
`recordTrap` inlined into hundreds of landing pads and pushed the loop out of i-cache. `noinline` on
`recordTrap` fixed it *and* beat the baseline — **288 Mops/s, +10% over HEAD** — because 4.1 had been
inlining it too. Cold-start likewise ended up *better* (0.86 vs 0.90 us/run) once offsets went lazy.
Both are now invariants in `design-decisions.md`. **Lesson: a hot-path regression can come from an
error path.** Bisect against a same-session baseline; do not trust a recorded number from another day.

**Anchor:** `Frame.run`'s `errdefer` + `Instance.recordTrap`/`trapFrames`/`frameOffset`
(`src/interp.zig`); `Module.funcName`/`findFuncNameSubsection` + `Code.body_offset` (`src/Module.zig`);
`opcode.decodeBodyTracked`; `printTrap` (`src/main.zig`); `makeTrapFrom` + the `wasm_frame_*` exports
(`src/wasm_c_api.zig`).

## #18 — Zig 0.16 std bug: `openFile(.follow_symlinks=false)` on Windows crashes the host — WORKED AROUND, but now **security-relevant** (2026-07-15, updated 2026-07-16)

**What (std's bug, not ours):** `Io.Dir.openFile` opens the handle **ASYNCHRONOUS** when
`follow_symlinks = false` but still returns `.flags = .{ .nonblocking = false }`
(`Threaded.zig:5033` — the only conditional `.IO =` in the file). The first `readPositional` then takes
the synchronous branch and hits `.PENDING => unreachable` **inside std**, killing the *host* process,
not the guest. `createFile` is unconditionally `SYNCHRONOUS_NONALERT`, which is why only the
open-an-existing-file path crashed and `path_open` with `O_CREAT` looked healthy.

**Our workaround:** `wPathOpen` never calls `openFile(.follow_symlinks=false)`. The resolver `walkFull`
resolves the final component to a real (non-symlink) name — an unfollowed symlink final yields
`final_is_symlink`, which `wPathOpen` turns into ELOOP — and then it opens *with* follow, safe because
a non-symlink can't be followed anywhere. Same observable semantics, no async handle.

**⚠️ This is why #17 has a residual, so #18 must be fixed to fully close #17.** Because we can't open
no-follow, there is a **resolve-then-open TOCTOU window on `path_open`'s final component**: an attacker
with write access *inside* the preopen could swap the just-resolved name for a symlink before the follow
open, and we'd follow it out. Narrow (needs in-sandbox write + a race) and it does **not** affect the
per-component walk (which opens each component no-follow through a held handle — no such window) — but
it is the one path where a real `openFile(.follow_symlinks=false)` would let us open no-follow
atomically. **The correct close is upstream: fix this std bug (or a real `openat2(RESOLVE_BENEATH)` in
`Io`), then `wPathOpen` opens no-follow directly.** Until then the residual stands, documented in the
`src/wasi.zig` module doc and #17.

**Contained (crash-wise):** the other two `.IO = .ASYNCHRONOUS` sites are `dirReadLinkWindows` (an
internal reparse-point handle we never read from; `path_readlink` is `NOTSUP` here) and `openSocketAfd`
(sockets, which correctly set `nonblocking = true`). No other file path can reach the mismatch.

**Surfaces when:** **upgrading Zig** (recheck: does the workaround still hold?) *and* whenever the #17
final-component TOCTOU matters (untrusted guest with in-sandbox write). If std fixes it: in `wPathOpen`,
open the resolved final with a direct `openFile(.follow_symlinks=false)` instead of follow, which closes
#17's residual for free. Re-run `examples/wasi_files.zig` ("fd_read round-trips the contents" is the
crash check) and `examples/wasi_symlink_traversal.zig` (the containment check).

**Anchor:** the `openFile` call in `wPathOpen` (the `else`/non-create branch), `src/wasi.zig`.

## #17 — WASI sandbox symlink containment — **DONE 2026-07-16, then UPGRADED to full traversal same day**

**UPDATE 2026-07-16 (4.3, owner chose full traversal):** the no-traversal fix below was replaced by
**secure full symlink traversal** — the handle-stack resolver `walkFull` (RESOLVE_BENEATH in userspace).
In-sandbox symlinks are now **followed** (wasmtime parity, for compiled C/Rust guests) while escapes are
still impossible — **secure by construction, not by refusing to follow**:
- a stack of open dir handles, bottom = preopen; `..` pops but never below it (no handle above the
  preopen exists → up-escape impossible);
- a symlink's target is expanded through the same loop; an **absolute** target resets to the preopen
  root (not host root);
- every open is one component, no-follow, through a held handle (TOCTOU-safe); `symlink_max` → `ELOOP`.

`path_symlink`/`path_readlink` implemented (create validates: absolute targets refused at creation as
defence-in-depth). **Verified**: `examples/wasi_symlink_traversal.zig` (5/5 on Windows with real
symlinks — in-sandbox followed, escape refused, absolute-can't-reach-host, cycle→ELOOP, readlink) + two
POSIX-CI unit tests incl. an **adversarial fuzz** (random symlink topologies, canary-outside oracle,
2000 iters — assert the canary is never read). Design + full argument in `cmem/security-model.md`.
`path_symlink` is POSIX-only on the creation side (Windows needs privilege, #17/#23); *following*
host-placed symlinks works on Windows. The residual below (final-component TOCTOU, #18) is unchanged.

**Original no-traversal fix (2026-07-16 morning, SUPERSEDED the same afternoon by full traversal above —
kept only as the record of the first design; `walkTo`/`finalIsSymlink` no longer exist):**

**Was:** `wasi.resolve()` is lexical — it stops a guest *naming* a path outside its preopen, but not a
**symlink stored inside the preopen whose target is outside it**. `follow_symlinks = false` only guards
the final `openat` component, so an intermediate symlink (`dirlink/secret.txt` where `dirlink ->` an
outside dir) was followed straight out. **Proven** with a real NTFS symlink: the pre-fix build printed
`ESCAPED via intermediate dir symlink`, reading a file outside the preopen.

**Now: filesystem-level containment via a handle-based component walk** (`walkTo` + `finalIsSymlink` in
`src/wasi.zig`). Two layers:
1. lexical `resolve` (unchanged) — absolute / escaping-`..` / NT-device / NUL rejected up front;
2. **descend one component at a time**, opening each relative to the previous *handle* (TOCTOU-safe —
   the handle pins the inode; we never re-walk a path string) with `follow_symlinks = false`, and a
   post-open `stat` rejects anything that isn't a real directory. On POSIX, `openat(O_NOFOLLOW)` on a
   symlink fails outright (ELOOP); on Windows it can open the reparse point, which the post-open stat
   then catches (`kind == .sym_link`). A **final-component** symlink is refused by any op that would
   follow it (`path_open`, `path_filestat_get` with `SYMLINK_FOLLOW`).

**Policy: no symlink is ever traversed.** A guest can't create one (`path_symlink` unimplemented), so
every symlink in a preopen is host-placed — the attack — and refusing it is the safe default.
In-sandbox symlink traversal is unsupported; relax to target-revalidation only if a real guest needs it
(that's why `path_symlink`/`path_readlink` sit behind this at 4.3 — they'd change this policy).

**Residual (documented, narrow):** a TOCTOU window on the *final* component of `path_open` only — we
stat it no-follow then open with follow, because `openFile(.follow_symlinks = false)` crashes the host
on Windows (std bug #18). A swap in that window needs write access *inside* the sandbox and a race; the
intermediate walk (the actual reported hole) has no such window. Closing it fully needs #18 fixed
upstream, or a real `openat2(RESOLVE_BENEATH)` in `Io`.

**Verified:** before/after with a real symlink via `examples/wasi_symlink_traversal.zig` (pre-fix ESCAPED,
post-fix all-refused, in-sandbox file still readable); a unit test in `src/wasi.zig` that plants a real
symlink and drives the path ops (runs on POSIX CI, **skips on unprivileged Windows** — Zig std's Windows
symlink uses raw `FSCTL_SET_REPARSE_POINT`, which needs `SeCreateSymbolicLinkPrivilege`); Phase 3 file
gate still 16/16 (no over-restriction).

**Anchor:** `walkFull`/`resolveArg` + the module doc in `src/wasi.zig`;
`examples/wasi_symlink_traversal.zig`.

## RESOLVED 2026-07-09 (second pass — commit `e6e8d57`)

Adding `assert_invalid`/`assert_malformed`/`assert_exhaustion` to the WAST runner made the
soundness gaps observable, so they were fixed together:
- **#5 DONE** — `assert_trap` now accepts only a genuine runtime trap (`isRuntimeTrap`).
- **#7 DONE** — const-expr `global.get` restricted to a prior *immutable* global.
- **#2a/#2b/#2c/#2d DONE** — untyped `select` rejects ref operands; `select_t` needs a 1-type
  annotation; load/store require a memory + alignment ≤ natural; `if`-without-`else` needs
  params == results. Also added: global-init const-expr validation, element-segment validation,
  and `call_indirect` table-exists + funcref-typed checks.
- **#6 PARTIAL** — reserved global-mutability / limits-flag bytes now rejected (`MalformedFlag`);
  the invalid *valtype* byte (non-exhaustive `ValType` `@enumFromInt`) is still accepted.
- **#1 PARTIAL** — top-level `(import … (global …))` is now assembled; func/table/memory imports
  error honestly instead of being dropped (still need real host imports).
- **#8 DONE** — `align=` over-natural is now a validation error (the assembler still doesn't reject a
  non-power-of-two `align=` literal, but no test exercises that path).

Third pass (commit `0d8ca0a`):
- **#2e DONE** — `ref.is_null` rejects a non-reference operand.
- **#6 DONE** — the decoder validates value-type bytes (`readValType` / `ValType.isValid`) in func
  types, table element types, global content, and locals (reserved mutability/limits bytes were
  already rejected). The `select_types` / `ref.null` heaptype immediates in `opcode.zig` are still
  unvalidated, but those are instruction-level, not module structure.
- **#2f NOT A BUG** — investigated and closed: the `pop_vals`/`push_vals` chain already cross-checks
  `br_table` label *value types* (not just arity) even in polymorphic code. Verified empirically —
  different-typed labels are rejected, same-typed accepted. No change needed.

**The 2026-07-09 audit ledger is FULLY cleared (2026-07-13): every item #1–#16 is resolved.** No open
correctness/soundness/dead-code/spec-strictness items remain. The real frontiers are now new *features*,
not ledger debt: growing the wasm-c-api past introspection (instance/func/call), and **WASI preview 1**
(in scope; preview 2/3 deferred until browser-standard, mirroring wasmtk). Since cleared: WAST-runner
invoke-by-module-name (`70f2dd7`, `linking.wast` 29 → 100) and the **function-references proposal**
(P1/P2/P2.5 — typed-ref value types, `call_ref`/`ref.as_non_null`/`br_on_null`, non-null refs +
local-init; ~+130 ref-file passes, `func` 171/0). Remaining frontier proposals (the main sources of the
rest of the `.wast` failures): **full GC (WasmGC — the NEXT major increment per the owner, ahead of the
C-ABI/benchmark work)** — i31/struct/array heap objects, `ref.test`/`ref.cast`; then **multi-memory**
(`start0`) and exception-handling **tags** (`imports`), pulled in as the corpus demands. A residual limitation: concrete typed refs (`(ref null $t)`)
collapse to `funcref` in the untyped-slot model, so a general funcref passed where a specific `(ref $t)`
is expected isn't caught (`local_tee` 96/1).

## Grouped by the integration that trips them

- **`register` / multi-module linking + imported functions** (host imports → WASI): #1 **DONE — all
  three stages** (2026-07-13). Stage 1 imported funcs + register; stage 2 imported tables/memories via
  shared `Memory`/`Table` objects; stage 3 link-time import type-checking + `assert_unlinkable`. #4
  (non-spectest imported global → 0) **also resolved** by stage 3. Only #10 (global index order, LOW)
  remains in this group. `imports.wast` 26 → **132**.
- **`assert_invalid` / `assert_malformed` support in the WAST runner**: #2, #6, #7, #8 — **all DONE**.
  These were *soundness / spec-strictness* gaps; the runner now executes the negative tests.
- **Start-function support**: #3 **DONE** (`5bfe4e2`).
- **Host externref values** (embedding API passes real externrefs): #9 **DONE** (`3bdd9d7`) — externrefs
  are boxed to non-sentinel handles.
- **Arbitrary / hand-written WAT** (beyond the testsuite's shape): #10 **DONE** (`62379e9`, import-after-
  def rejected); #12 (const-expr section ordering) **DONE** (`acf2d62`); #8 (`align=` non-power-of-two)
  **DONE** (`bfdf552`); #11 (defined-table inline `(export …)`) **DONE** (`8664d28`).
- **Test fidelity, always-on**: #5 (`assert_trap`) **DONE**.
- **Dead code / duplication**: #13 **DONE** (`c18f07b`).

---

## The list

### #1 — Host imports / `register` — **DONE, all three stages (2026-07-13)**
- **Stage 1 (`dc9db52`)** — imported **functions** + **`register`**: `Instance.HostFunc`
  (`wasm{instance,func_index}` | `native fn`) dispatched from `callFunction`; the WAST runner keeps a
  module registry; the assembler emits the import section for top-level/inline func imports.
  `func_ptrs` 29/2 → 32/0.
- **Stage 2 (`c62bc67`)** — imported **tables & memories** as shared objects. Linear memory and tables
  became `*Memory{bytes,max}` / `*Table{entries,max}`: a defined one is owned/freed by its instance, an
  imported one (low indices) borrows a host-supplied object and is left alone at deinit. `memory.grow` /
  `table.grow` mutate the shared object in place so importers observe the new size. The runner backs
  `spectest.memory` (1 page, max 2) and `spectest.table` (10 funcref, max 20); the assembler emits
  `(import … (table|memory …))` (kinds 0x01/0x02) with imports taking the low indices. `data` 31 → 34/0,
  `elem` 47 → 52.
- **Stage 3 (`ce3f3a4`)** — link-time **import type-checking** + `assert_unlinkable`: funcs by exact
  signature, globals by content+mutability, tables/memories by element type + limits subtyping
  (`limitsFit`). Unknown name → `UnresolvedImport`; type mismatch → `IncompatibleImportType`;
  `assert_unlinkable` passes iff building fails with such a link error. `imports.wast` 44 → **132/32/7**.
**Remaining imports/linking failures are separate feature gaps** — invoke-by-module-name (the runner's
`invoke` only targets the current module), inline `(table (export …) …)` (#11), tag imports, memory64 —
and `(start …)` (#3, still dropped). `linking.wast`/`memory.wast` complete only under ReleaseFast (debug
is too slow on their large grow tests), 19/84 and 66/13.

### #2 — Validator over-acceptance (soundness) — **RESOLVED (2a–2e `e6e8d57` 2026-07-09; 2f `3e3fa92` 2026-07-19)**
`src/validate.zig` — several rules accepted invalid modules (never a wrong-output risk — execution traps
safely). **All closed** (verified in code 2026-07-19): 2a untyped `select` rejects ref operands
(`:537`); 2b `select_t` checks its annotation; 2c load/store require a memory section (`:606/612/840`,
`MissingMemory`); 2d `if` params/results; 2e `ref.is_null` rejects non-refs; **2f `br_table` now compares
label value types (not just arity)** — `subtypeOf` both ways, safe in stack-polymorphic code. Original
sub-item detail kept below for history.
- **2a** untyped `select` (0x1b) accepts reference-typed operands (spec: numeric/vector only). `step`
  `.select, .select_t` (~264).
- **2b** `select_t` (0x1c) ignores its `select_types` immediate — never checks operands against the
  annotation, and for polymorphic (`unknown`) operands pushes `t1`/`t2` instead of the annotated type.
- **2c** load/store validated without requiring a memory section (and alignment never checked). A
  module with `i32.load` but no memory **passes validation**, then traps at runtime with `NoMemory`.
  When fixing, account for *imported* memory (`module.memories.len` includes imports).
- **2d** `if` with params but no `else` doesn't enforce `params == results`.
- **2e** `ref.is_null` pops any operand, not just a reference type.
- **2f** `br_table` cross-label check is arity-only; in stack-polymorphic (post-`unreachable`) code,
  labels with equal arity but different value types aren't rejected.
**Surfaces when:** the WAST runner implements `assert_invalid` (today those commands are `skipped`, so
the gaps are invisible). **Fix:** tighten each rule; verify against the `*.wast` `assert_invalid`
blocks once the runner supports them (and re-baseline — stricter validation could reject a module that
currently builds if the check is wrong).

### #3 — Start function — **DONE (`5bfe4e2`, 2026-07-13)**
Implemented end to end: `Module.decode` reads the start section (id 8) into `start: ?u32`; `validate`
checks the start func exists and has type `[] → []` (`UndefinedFunc` / `InvalidStartFunction`);
`interp.Instance.runStart()` runs it (no args) right after instantiation — called by the WAST runner and
CLI, so a trap during start fails instantiation; the assembler emits `(start $f|N)` as section 8. Also
added the `(memory (data "…"))` abbreviation and inline `(memory (import …))` / `(table (import …))`
imports (the memory export-skip loop had silently mis-parsed an inline import as a *defined* memory).
`start.wast` 0 → **11/0/0**, `imports` 132 → 137, `memory` 66 → 69. **Out of scope:** `start0.wast`'s
3 fails are the **multi-memory** proposal (memory-indexed loads `i32.load8_u $n` on a >1 memory space).

### #4 — Non-`spectest` imported global silently defaults to 0 — **RESOLVED (`ce3f3a4`, #1 stage 3)**
`resolveGlobalImport` now resolves a global import to a registered module's exported global (its live
value from the exporting instance) or a known `spectest` global, and errors (`UnresolvedImport` /
`IncompatibleImportType`) instead of defaulting to 0. The type is checked (content + mutability) too.

### #5 — `assert_trap` fidelity — **RESOLVED (`e6e8d57`, extended `857cb9c`)**
`src/wast.zig` `assertTrap` now accepts only a genuine runtime trap (`isRuntimeTrap` — an
assemble/decode/`UnsupportedInstr` error no longer green-washes as a trap). The `857cb9c` pass added the
`assert_trap (module …)` form: it builds the inner module in isolation and requires an
instantiation-time runtime trap (e.g. an out-of-bounds active data/element segment). Matching the
expected trap *text* is still not done (LOW — no test depends on it).

### #6 — Invalid value-type bytes decode silently — **RESOLVED (module `4d6708d`; instruction immediates `3e3fa92` 2026-07-19)**
Module-structure valtypes validated (`Module.readValType`); the last piece — the `select_t` immediate,
which read each type via a raw `@enumFromInt` — now rejects an unknown byte (`opcode.zig`). `ref.null`
already used the validating `readHeapType`. Original detail below.
### #6 (original) — Invalid value-type bytes decode silently — MED/LOW
`src/Module.zig` (`readValTypes`, `readTableType`, `readGlobalType`, `decodeLocals`) and `src/opcode.zig`
(`select_types`, `ref_type`) use `@enumFromInt(byte)` into the **non-exhaustive** `types.ValType`, so a
garbage byte becomes an out-of-range enum with no `error.BadValType` (contrast `ExternKind`/`SectionId`,
which *do* guard). **Surfaces when:** `assert_malformed` support, or any untrusted/fuzzed binary input.
**Fix:** validate the byte against the known valtypes on decode.

### #7 — const-expr `global.get` more permissive than spec — **RESOLVED (`e6e8d57`, 2026-07-09)**
Restricted to a prior *immutable* global. Original detail below.
### #7 (original) — const-expr `global.get` more permissive than spec — LOW
`src/interp.zig` — `evalConstExpr` allows `global.get` of any *prior* global; §3.3.7 restricts
const-expr `global.get` to *imported* globals. Bounds-checked, so no crash/wrong-value — a strictness
gap only. **Surfaces when:** `assert_invalid` support.

### #8 — `align=` non-power-of-two silently `@ctz`'d — **RESOLVED (`bfdf552`, 2026-07-13)**
`emitMemArg` now rejects a zero or non-power-of-two `align=` with `error.BadImmediate` before the
`@ctz` (§6.5.8), instead of encoding a bogus log2 (`align=3` → 0, `align=0` → 32). No conformance delta
(the testsuite's `align=0`/`align=7` cases arrive via `(module quote …)`, still `BadCommand`); verified
directly + new `expectInvalid` unit cases. Over-natural alignment was already a validation error.

### #9 — externref/`null_ref` sentinel collision — **RESOLVED (`3bdd9d7`, 2026-07-13)**
The value stack is untyped `u64` with `null_ref = maxInt(u64)`; a host externref payload could equal it
and be misread as null. The WAST runner is the sole minter of externref values (`(ref.extern N)` is a
runner literal, not an instruction), so the fix is contained there: it interns each payload into a
per-run pool and represents an externref as its pool *index* (a small integer, never the sentinel).
Equal payloads intern to the same value, so an externref round-trips and compares equal. `parseConst`/
`matches` became Runner methods; funcref values still use their index directly. New wast.zig unit test
proves `(ref.extern 0xFFFFFFFFFFFFFFFF)` is non-null and round-trips.

### #10 — import-after-definition mis-indexing — **RESOLVED (`62379e9`, 2026-07-13)**
The assembler built func/table/global name→index maps in textual order, but the binary places imports
first; a def-before-import module (malformed per §6.6.13, and the testsuite has `assert_malformed`
"import after function/global/table" for it) was silently mis-indexed. `assembleModule` now tracks
whether any func/table/memory/global definition has been seen and rejects a later import (top-level or
inline) with `error.ImportAfterDefinition` (small `fieldIsImport`/`isDefKind` classifiers). **Enforce,
not reorder** — reordering would wrongly accept the malformed cases. No conformance delta (the
testsuite's cases arrive via `(module quote …)`, still `BadCommand`); new wat.zig unit test + verified
valid imports-first resolves correctly.

### #11 — inline `(table (export …) …)` on a *defined* table — **RESOLVED (`8664d28`, 2026-07-13)**
`parseTable` now skips and registers leading inline `(export "x")*` forms (kind 1, current table index)
after the optional `$id`, mirroring `parseGlobal`; the imported-table case was already done (`5bfe4e2`).
No-op for tables without an inline export, so every core file is byte-identical; modules using the form
previously failed to assemble (no passing assertion to lose) and now build: `imports` 137/31 → **137/17**
(14 fewer build failures), `linking` 19/84 → **29/108** (+10 passes), `elem` 52/15 → **52/26** (passes
stable; the new failures are newly-run assertions hitting *other* gaps — typed refs / value-literal
parsing). New wat.zig unit test.

### #12 — const-expr sections encoded after the type section — **RESOLVED (`acf2d62`, 2026-07-13)**
The type section (1) was emitted before the global (6), element (9), and data (11) sections, which
encode const-exprs against the same live `sigs` list — safe only because const-exprs can't intern a
signature. Extracted `encodeGlobalSection`/`encodeElementSection`/`encodeDataSection` and call them right
after the function bodies are pre-encoded (before the type section), so any interned signature lands in
section 1 by construction. Pure reordering — output byte-identical, full regression sweep unchanged.

### #13 — Dead code / duplication — **RESOLVED (`c18f07b`, 2026-07-13)**
- `validate.zig`'s `funcTypeOf` was a byte-for-byte duplicate of `Module.funcType` — deleted, the four
  callers now use `module.funcType`. Also changed `Module.funcType` to a `*const Module` receiver so it
  no longer copies the whole Module struct by value per call.
- `main.zig`'s `runFunction` re-resolved the export `invoke` resolves again — added
  `Instance.invokeIndex(func_index, args)` (invoke delegates to it) and main calls it with the index it
  already has.
- **Stale/kept:** `Imm.select_types`' payload IS read now (the validator checks the annotation, #2), so
  it is not dead; `Imm.mem_reserved`'s byte is retained deliberately (documents the reserved wire byte,
  leaves room to validate it must be 0).

## Discovered 2026-07-09 (while adding assert_invalid support)

### #14 — `func.wast` returns a wrong result (`got 0x2a` = 42) — **RESOLVED 2026-07-09 (`61e7070`)**
Root cause: a function declaring its signature via `(type $t)` (not inline `(param …)`) never added the
type's params to the assembler's local name/index space, so a declared `(local $x)` resolved to the
param's index. `(func (type $sig) (local $var i32) (local.get $var))` returned the param (42) instead
of the uninitialized local (0). Fixed in `assembleModule`: prepend anonymous local names for the
type's params (bounds-checked against `sigs`). `func.wast` 169/2 → **171/0**.

### #15 — Element init expressions + bulk table ops + data offsets — **DONE 2026-07-13**
Landed in four passes:
- **Element init expressions (`9d094a7`, `ee07b3a`)** — the const-expr element form
  (`(elem … funcref (ref.func $f) (ref.null func) …)`, incl. `(item …)`), all 8 segment flag variants,
  and const-expr offsets, across assemble/decode/validate/instantiate. `elem.wast` 3/54 → 38/28.
- **Bulk table ops (`76f4fec`)** — `table.init`/`table.copy`/`elem.drop` (`0xFC` 0x0c/0x0e/0x0d) end to
  end, plus runtime passive-element storage (each segment evaluated to `[]Value` with an `elem_dropped`
  flag; active/declarative dropped after init, passive kept). `table_init` 67 → **729/0/0**, `table_copy`
  120 → **1649/0/0**. Assembler tracks element-segment names (`elem_names`) and a shared
  `emitBulkTableImm` handles the text→binary operand-order swap (`table.init tableidx? elemidx` encoded
  elem-then-table).
- **Table initializer expressions (`1f4e445`)** — inline const-expr table elems
  (`(table reftype (elem (ref.func $f) …))`) and `(table N reftype initexpr)`, the latter lowered to an
  active elem of N copies at offset 0 (observably identical; the 0x40 binary form isn't needed for
  execution assertions). `table.wast` 15 → 17, `global.wast` 108 → 109.
- **Const-expr data offsets (`857cb9c`)** — `(data $id? (memory idx)? offset? "bytes"…)`; the offset is
  any leading list (`(offset …)` / folded `(i32.const N)` / `(global.get $g)`), absent → passive.
  Offsets emit through the shared const-expr path; added active-data-offset validation (memory presence
  + i32 offset). `assert_trap (module …)` now requires a genuine instantiation-time trap. `data.wast`
  12 → **31**, `elem.wast` → **47**.
Two bugs fixed en route: (1) the generalized data assembler mis-parsed non-`i32.const` offsets as
*passive* (offset silently dropped) — any leading list is now the offset so the validator can reject
bad ones; (2) const-expr `global.get` scope — active-segment **offsets** (data + element) may reference
any immutable global, but ref-producing element exprs / table initializers stay imported-globals-only
(matches data.wast:89 valid *and* global.wast:674 `"unknown global"`). **Remaining `data`/`elem`
failures are all imported memories/tables → #1 stage 2, not #15.**

### #16 — Decoder is lenient on malformed binaries — **LEB PART DONE (`d30e86d`); rest LOW**
**Done:** the LEB128 readers (`readVarU32`/`readVarI32`/`readVarI64`) are now spec-correct — accept
valid encodings up to the max width, reject over-long AND "integer too large" (final-byte overflow/sign
bits). This also fixed a real bug rejecting *valid* 10-byte `i64.const` modules (`skipConstExpr` skipped
i64 operands with a 5-byte cap). `binary-leb128.wast` 36/25 → **56/3**. New `skipLeb(max_bytes)` for
width-aware operand skipping.
**Part 2 done (`4d6708d`):** custom-section names are now validated (an empty/nameless or over-long-name
custom section is rejected, §5.5.3), and the **data-count section** (id 12) is decoded and checked
against the data-segment count (`DataCountMismatch`, §5.5.16). `custom.wast` 5/3 → **8/0**;
`binary-leb128.wast` → **58/1**. **Malformed-binary over-acceptance is now ~zero** across the
negative-conformance files.
**Malformed-binary leniency: DONE.** #6's instruction-immediate valtype check (`select_t`) was the last
piece — closed `3e3fa92` (2026-07-19). **Only residual is feature gaps, NOT leniency:** `binary-leb128`
(1) and `names.wast` (1) fail with `UnsupportedInstr`/`UnsupportedOpcode` — *valid* modules using an
op/instruction the assembler/decoder doesn't support yet (the opposite of over-acceptance).
