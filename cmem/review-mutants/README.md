# review-mutants — the mutant lists behind every "caught" in the 2026-11-13 review

Each `*.json` is a list of `[name, from, to]` for `bun tools/mutants.ts <file> <tests> <list>`
(run from the repo root; `cmem/testing.md`). They are kept so every "N mutants, all caught" in
`cmem/known-issues.md` § REVIEW 2026-11-13 can be checked from a clone — the owner's portability
rule (`cmem/working-rules.md`): written in a session scratchpad, moved here 2026-11-13.

**A list applies to the code AS IT WAS when it was written** (its `from` texts must occur exactly
once). **`manifest.json` says, for each list, the file it mutates, the tests to run, and the
commit where it applies** — found by matching every list against every commit since `80fc179`.
Two lists (`mutants-gate.json`, `mutants-k11.json`) match no committed code: they targeted
intermediate states that were never committed, and cannot be re-run. Note: from round 6 on
(`29412ea`), a mutant of the WORKFLOW file is caught by the pin test (`RELEASE_YML_SHA256`)
whatever it changes — at those commits a workflow list proves the pin, not each rule.

Which round each file belongs to (the file names drifted from the round numbers):

| files | review round (`known-issues.md`) |
| --- | --- |
| `mutants-github.json`, `-gate.json`, `-push.json`, `-bump.json`, `-wf.json`, `-wf-helper.json`, `-gate-g2.json`, `-push-b2.json` | rounds 1–3 (first written in round 1, extended after) |
| `mutants-r2a/b/c.json`, `-gate2.json` | round 2 |
| `mutants-r3.json`, `-r3c.json`, `-k11.json`, `-gate3.json` | round 3 |
| `mutants-r4a.json`, `-r4a2.json`, `-wf4.json`, `-gate4.json` | round 4 |
| `mutants-r5-*.json` | round 5 |
| `mutants-r6-*.json` | round 6 |
| `mutants-r7-*.json` | round 6's three left items |
| `mutants-r8-*.json` | round 7 |
| `mutants-r9-*.json` | round 7's last two items |
| `mutants-r10-*.json` | round 8 |
| `mutants-r11-*.json` | round 9 |
| `mutants-r12-*.json` | round 10 |
| `mutants-r13-*.json` | round 11 |
| `mutants-r14-c.json`, `mutants-r14-c-*.json` | round 12, class C (the runner's own verdicts; the tests class C added) |
| `mutants-r15-round6-items.json` | the 2026-12-01 review's round-6 hardening items (`review-issues.md` § PAUSED): ZIG code, run by `cmem/probes/zig-mutants.ts`, not `tools/mutants.ts`; a mutant may make several edits (twin guards removed together) |
| `mutants-r16-round7.json` | re-review round 7's fixes: RR7-H1 (`memory.grow`'s cap), F4 (three bottom block types), and the two test gaps basic found (`maxPages`' `- 1`, a 32-bit table's max ceiling); Zig, the same runner |
| `mutants-r18-const-expr.json` | constant expressions decoded while parsing (owner: decode while parsing, keep the bytes), unknown sub-opcodes at their prefix, var_i32 / var_i64, the data section's flags vs an opcode; Zig, the same runner |
| `mutants-r17-round7-below-floor.json` | round 7's below-floor fixes (F1 the 2^20 type-index limit, F2, F3 entry-level unknown types, F5, F6, F7), the block-type reader, `select`'s one-byte types, the feature gate on instruction types, and the Git Bash stdio fix; Zig, the same runner |
| `mutants-r27-round15.json` | re-review round 15: the device rule measured against wasmtime — an extension is a file, a trailing separator is not the device, a trailing `:` is, `CONIN$`/`CONOUT$` and superscript ports refused, `pin --db NUL` says nothing; Zig, the same runner |
| `mutants-r26-round14.json` | re-review round 14: `pin --db` refuses a single-dash flag; an output path naming a Windows device (`NUL` discarded, `CON`/`PRN`/`AUX`/`COMn`/`LPTn` refused); re-pointed in round 15; Zig, the same runner |
| `mutants-r25-round13.json` | re-review round 13: `pin` refuses a second `--db` and an empty path; Zig, the same runner |
| `mutants-r24-round12.json` | re-review round 12: `pin`'s argument rules — an unknown flag, a second path, an empty `--db` path, the `--db=` form, and `--` ending the flags; Zig, the same runner |
| `mutants-r23-round11.json` | re-review round 11: the `(exit N)` note naming the masked status, the status mask itself, and `pin --db` refusing a flag as its path; Zig, the same runner |
| `mutants-r22-round10.json` | re-review round 10: the CLI's WASI path running the start function, `proc_exit`'s `n & 0xff`, a stderr write surviving a dead stdout, `pin --db` without a path, `pin <dir>` failing when it skipped a file, and the round-trip check's supertype / import / tag / `ref.func` item comparisons; Zig, the same runner |
| `mutants-r21-round9.json` | re-review round 9: streaming stdio in the C ABI, the other stream flushed first in `fd_write`, `proc_exit` in a start function, the type registry's double free under allocation failure, `--features` and usage diagnostics on stderr, `pin`'s failure status, the round-trip check comparing the start index and function types (and the emitter writing a wrong start), and the u32 index after `exact` in both decoders; Zig, the same runner |
| `mutants-r20-roundtrip.json` | the assembler's round-trip check (roadmap B-a, 2026-12-04): eight emitter faults that each drop one fact (finality, a rec group, global mutability, a data segment's memory, `shared`, a declarative segment, an element segment's table, a table initializer) and one comparison fault; each was also run against ONLY the round-trip tests, and each failed them; Zig, the same runner |
| `mutants-r19-round8.json` | re-review round 8: R8-B1 (a type-index block type needs multi-value), R8-B2 (non-null `(ref noexn)` is exceptions'), R8-B3 (the constant-expression stack sized from the expression), R8-H1 (the C ABI flushes a WASI guest's output), R8-H2 (the C ABI's inherited stdin), the wording items (faults inside an expression, var_s33, after `exact`), and the CLI's output rules (unwritable output fails the run; diagnostics on stderr — contract v47); Zig, the same runner |

⚠️ **Until round 12, the runner counted ANY failing exit as "caught"** — a mutant that only broke a
module's syntax would have read as caught. Every result line also printed bun's failing-test
count; in the run outputs seen from round 5 on, each "caught" line shows failing tests, except
round 5's `R5K2` (checked by hand: a stale Ctrl-C handler ended the run with exit 130). The
outputs of rounds 1–4 were not kept, so their "caught" rests on that older rule. From round 12 the
runner reads bun's summary: a load error is `ERROR`, never `CAUGHT`.
