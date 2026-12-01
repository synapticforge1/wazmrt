# owner-commands.md — what the owner's trigger words require of every agent

Last verified: 2026-11-19. The triggers "update the project memory", "evaluate a reference project",
`coordinate` and "look for code issues", and the memory policy they rest on. Moved verbatim from
`INDEX.md` on 2026-11-19 (letter H38, step 2: the index became a router); the index as it stood is
`git show 7db635e:cmem/INDEX.md`. "commit", "push", "merge to main", "release" and the review words are in
[`working-rules.md`](working-rules.md) § Owner commands.

## Policy (durable — set by the project owner 2026-07-02)

- **`cmem/` is the single home for ALL project memory.** When the owner (or anyone) says "**update the
  project memory**," that means: fold the latest decisions, found bugs, design changes, and current
  state into the matching `cmem/` topic file(s) — then add/refresh its one-line pointer in the Files
  table below. Convert relative dates to absolute; update existing entries rather than duplicating.
- **`README.md` is NOT project memory.** It is the public, user-facing document — a concise guide to
  *using* wazmrt (what it is, install, CLI/C-ABI usage, examples). Keep internal decision logs and bug
  post-mortems out of it; those live here.
- **`third_party/LICENSES.md` is the compliance source of truth**, not memory. `cmem/licensing.md`
  records the *why* and the strategy; the ledger of actually-reused code lives in
  `third_party/LICENSES.md`. Keep them consistent.

### The "update the project memory" trigger (binding on every agent)

When the owner says **"update the project memory"** (or a clear synonym — "update memory", "record
this", "remember this for the project"), the required action is BOTH of:

1. **Revise all relevant `cmem/` files** — fold in the latest decisions/bugs/design changes/state;
   refresh the one-line pointer in the Files table; convert relative dates to absolute; update existing
   entries instead of duplicating.
2. **Sync `README.md` where, and only where, the change is user-relevant** — install/usage, CLI/C-ABI
   surface, examples, status — so the README matches the new reality without absorbing internal detail.
3. **If the work produced a transferable METHOD lesson — one that would apply to a completely
   different subsystem — add it to [`best-practices.md`](best-practices.md) as well**, one bold rule
   plus a citation back to the incident. The detail stays in its home file; only the rule is copied.
   Lessons buried inside dated post-mortems do not get read by the next pass, which is how the same
   producer/consumer blind spot recurred four times in two days.

### The "evaluate a reference project" trigger (binding on every agent)

Before incorporating or adapting code from any of the reference runtimes (see `reference-projects.md`),
complete the **Adoption Checklist** in `third_party/LICENSES.md` (benefit-vs-drawback + license
compliance), add a Component Ledger entry there, and update `reference-projects.md` status. "Looking at"
a project is free; "copying/porting from" it always requires the ledger entry.


### 🔑 The **`coordinate`** trigger (binding on every agent — owner, 2026-08-19)

**One word. When the owner writes `coordinate` — alone, or anywhere in a request — it is a BINDING
ORDER to run the cross-project protocol against `wasmrt`.** It is not "bear the other project in
mind", and reading the contract does not discharge it.

🔒 **The protocol is defined in [`interop.md`](interop.md) §1 and that file is authoritative** — it is
the **only** document either project may treat as binding on the other. Do not restate the steps here;
*a list written out a second time is a list that will drift*, and this file has paid for that lesson
more than once. In one line: **compare both copies of the contract → read the sibling's UNCOMMITTED
in-flight work → diff what we ship against every in-scope row → ⚠️ verify by RUNNING both binaries on
the SAME BYTES, never by reading either → record the change in OUR OWN copy with a CONTRACT VERSION
bump → report divergences, with reopen conditions, to the owner.**

⚠️ **In scope: CLI options and security checks** (flags, run modes, exit codes; the pin/verification
mechanism, the WASI rights model, the resource ceilings). **Out of scope and deliberately so: the C
ABI, internal design, and performance/size** — the last because that is what the two are *competing*
on, so a contract row must never be justified by "the other one is faster".


### The "look for code issues" trigger (binding on every agent)

When the owner says **"look for code issues"** (or a synonym — "code audit", "audit the code", "hunt
for bugs"), perform a **COMPREHENSIVE audit across BOTH tested AND untested code paths**. The goal is to
catch issues that **won't surface in today's tests but will bite a future change**. Look for all four
categories:

1. **Workarounds / temporary hacks** — is each still needed, or now stale? (e.g. cache-clean races,
   leniency comments, `TODO`/`FIXME`, "for now" shortcuts.) Flag stale ones for removal.
2. **Dead code** — unused methods/fields/helpers, duplicates, orphaned exports. **Verify each with
   grep** before calling it dead (a symbol may be reached via `root.zig` re-export, the C ABI, or a
   test-only path).
3. **Bugs** — silently-wrong codegen, inverted logic, type-inference gaps, scanner/LEB off-by-ones,
   union-field access on the wrong active tag, stack-order mistakes, missing bounds checks.
4. **Fall-throughs (the worst failure mode)** — unhandled input that emits a stub/placeholder (a
   comment + a bare `0` / empty slice / `.none`) **instead of erroring**. Prefer converting
   silent-wrong to a **hard abort** (`error.Unsupported*` / a `diagnostics`-style failure), and guard
   genuinely-speculative probes so they fail loud, not silent. In this codebase the canonical example is
   an assembler/decoder path that should return `error.UnknownInstr` / `error.UnsupportedOpcode` rather
   than emit wrong bytes.

**Method:** ⭐ **read [`best-practices.md`](best-practices.md) first** — it collects the investigation
and verification rules this trigger depends on, each cited to the pass that paid for it. Then: for
large files, **fan out parallel read-only investigators per category** (use the Agent
tool / `Explore`), then consolidate. Report each finding as `file:line` + a one-line description +
severity. **Fix the safe ones** and **keep the full suite green — diff the OUTPUT, not just exit codes**
(`zig build test` *and* re-run the affected `.wast` conformance files via `wazmrt <file.wast>`, comparing
`N passed / N failed` against the pre-change baseline; a build that still exits 0 while silently dropping
passes is a regression). Surface anything risky or ambiguous rather than fixing blind.
