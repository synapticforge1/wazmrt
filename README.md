# wazmrt

A Zig-based WebAssembly runtime aimed at being **blazingly fast** and the
**smallest possible binary** — and itself compilable to wasm, so it can be
embedded into any language via the `universalWasmLoader-*` loaders
(jvm, c, go, dotnet, dart, rs, py, v, zig, js).

Built by studying the best and fastest parts of the leading wasm runtimes and
adopting — with full attribution — only what earns its place. See
[`third_party/LICENSES.md`](third_party/LICENSES.md) for the evaluation and
compliance process, and for the ledger of any reused code.

> **Status:** `1.0.3`, complete on its own terms — every proposal wazmrt targets is
> implemented, and the official spec testsuite runs with zero failures and zero skips.
> wazmrt decodes, validates, and **executes**
> WebAssembly — integer/float arithmetic, control flow, `call`/`call_indirect`
> (multi-table), linear memory, globals, reference types, the reference-type
> table ops, **bulk table ops** (`table.init`/`table.copy`/`elem.drop`), element
> segments (active/passive/declarative), **imported functions, tables, memories,
> and globals** with cross-module `register` linking and full import type-checking,
> the **function-references proposal** (typed function refs, `call_ref`,
> `ref.as_non_null`, `br_on_null`, non-null refs with local-initialization
> checking), and **WasmGC** — `i31` references (`ref.i31`, `i31.get_s`/`_u`),
> **struct and array** heap objects (`struct.new`/`get`/`set`, `array.new`/
> `new_default`/`new_fixed`/`get`/`set`/`len`, the array bulk ops
> `array.fill`/`copy`/`new_data`/`new_elem`/`init_data`/`init_elem`, `ref.eq`,
> packed `i8`/`i16` fields), casts
> (`ref.test`/`ref.cast`, `br_on_cast`/`br_on_cast_fail`), **concrete
> `(ref $t)` references** (self-referential structs, exact-type params), and
> declared subtyping (`(sub $super …)`) over the `any`/`eq`/`i31`/`struct`/
> `array` reference hierarchy, with types compared **structurally across module
> boundaries** when linking (so two modules that separately declare the same
> recursive type link, and two that merely reuse a type index do not)
> — and runs a corpus of real modules to their expected values
> (`fib(20)=6765`, `sieve(30)=10`, …). It ships a native **WAT text assembler**
> (`.wat` → wasm) and a **WAST script runner** (`wazmrt file.wast`) that runs the
> official WebAssembly spec testsuite (positive assertions plus
> `assert_invalid`/`assert_malformed`/`assert_trap`/`assert_unlinkable`, and the
> `(module definition …)`/`(module instance …)` script forms) — **288 files,
> 64,092 assertions passing, ZERO failing, ZERO skipped and ZERO unrun files** as of 2026-09-21, covering every
> proposal wazmrt targets up to and including WasmGC's **custom-descriptors**
> (`(exact $t)`, descriptors, and the descriptor casts). Failures are reported with the **source line** of the assertion
> that produced them. It runs a module's **start function** at instantiation, embeds
> through a
> small **native C ABI** (instantiate/call, host functions with a caller handle,
> `.wat` straight from text, WASI, resource ceilings — loadable over FFI, see
> below), and runs **WASI
> preview 1** command modules — including real LLVM-compiled `wasm32-wasi`
> programs: stdout/stderr, args/environ, clocks, `poll_oneoff` (sleep), stdin,
> random, `proc_exit`, and a **sandboxed filesystem** rooted at the directories
> you preopen with `--dir`/`--ro-dir`, environment passed with `--env`
> (sockets deferred). It runs stock Zig-, C-, and Rust-compiled `wasm32-wasi`
> binaries, checked by a build-graph conformance gate (`zig build wasi-gate`),
> and can gate execution on a root-owned **pin database** of approved SHA-256
> hashes, or verify an **Ed25519 signature** against an embedded root key (both
> opt-in; see *Verifying modules* below). It also implements **exception
> handling** (both the `exnref` proposal and the legacy `try`/`catch` encoding),
> **multiple memories**, **memory64** (i64 memory addresses), **custom page sizes** (`(memory 1 (pagesize 1))` for byte-granular memories), **wide arithmetic** (`i64.add128`/`sub128`/`mul_wide_s`/`mul_wide_u` — 128-bit add/sub and 64x64→128 multiply), **custom annotations** — `(@custom "name" (before|after <section>)? "bytes")` emits a custom section at the position you name, `(@name "…")` overrides the `$id` written into the name section for `module`, `func` and `tag`, and `(@metadata.code.branch_hint "\00"|"\01")` before an `if` or `br_if` emits a `metadata.code.branch_hint` section; any other annotation id is lexed and ignored per the proposal — **threads/atomics**
> (the whole `0xFE` family plus `shared` memories), and the **complete SIMD
> (v128)** instruction set — every fixed-width op plus the relaxed-SIMD
> extensions. Requires Zig 0.17.1 (0.16 through `5.0.0`).

## ⚠️ Breaking Changes

wazmrt follows [Semantic Versioning 2.0.0](https://semver.org/): a breaking change takes the next
major version, as `2.0.0` does. The `1.0.2` and `1.0.3` rows shipped as PATCH releases on purpose,
before any consumer depended on wazmrt; from `2.0.0` on, the version number itself signals a break,
except for a security fix that closes a fail-open, which the owner may ship as a patch (the
`2.0.1` rows). Each row says how to migrate.

| Version | What changed | How to migrate |
| --- | --- | --- |
| next (unreleased) | `--max-memory` / `--max-table-elems` are checked as a TOTAL at `memory.grow` / `table.grow` (they were checked per memory or table there), and `--max-memory` now counts table entries at 8 bytes each: a run can refuse a grow or a module that `5.0.1` allowed | raise `--max-memory` by 8 bytes per table entry the module uses |
| next (unreleased) | GC objects are limited to 256 MiB of notional bytes (`--max-gc-bytes`), beside the 16 Mi object limit | raise it with `--max-gc-bytes <size>` |
| next (unreleased) | with `multi-memory` off, a `memory.size` / `memory.grow` memory index in more than one byte, and a load or store whose memarg carries flag `0x40`, are refused (they are multi-memory's encodings; wasm-tools and wasmrt refuse them) | add `multi-memory`, or emit the single byte `0x00` and a memarg without the flag |
| next (unreleased) | a decode refusal is worded as wasmtime words it, at its byte offset: the C ABI's error string reads `decode failed at offset N: <words>` (it was `failed to decode module: <ErrorName>`), e.g. `decode failed at offset 13: invalid value type`; the CLI prints `error: cannot decode '<path>': decode failed at offset N: <words>`; a function body that does not decode reads the same in the C ABI and `validation: FAILED at offset N (function k): <words>` on the CLI. A refusal with no wasmtime counterpart keeps wazmrt's error name | do not parse the string for an error name; the offset and words are for people |
| next (unreleased) | a code section whose count differs from the function section's, and a function section with no code section, are refused when the module is DECODED (`decode failed at offset N: function and code section have inconsistent lengths` / `… code section is absent`), as wasmtime does; they were validation failures (`CountMismatch`). The verdict is unchanged | none: such a module was never valid |
| next (unreleased) | an `atomic.fence` whose reserved byte is not `0x00` is refused when decoded (it was read and ignored; wasmrt refuses it too) | emit `atomic.fence` with the byte `0x00` |
| next (unreleased) | a table whose element type is not a reference type (`malformed reference type`), and an element segment (flags 1–3) whose elemkind byte is not `0x00` (`invalid leading byte … for external kind`, or `only the function external type is supported in elem segment`), are refused when decoded; both were accepted, and the spec calls both malformed | emit a reference-typed table and the elemkind `0x00` |
| next (unreleased) | a `.wat` / `.wast` source that is not UTF-8 is refused (`InvalidUtf8`), and so is a non-ASCII character outside a string or comment (`IllegalCharacter`): `$é`, and a UTF-8 byte-order mark at the top of the file, which was skipped. wasm-tools refuses all of them | save the file as UTF-8 without a BOM; write a non-ASCII name as a quoted id, `$"é"` |
| next (unreleased) | on Windows, an output path whose last part is a bare device name (`wat -o`, `pin --db`, `keygen --out`, `sign`'s output): `NUL` (any case; also `NUL.`, `NUL ` and `NUL:`) discards the output, as wasmtime does; `CON`, `PRN`, `AUX`, `CONIN$`, `CONOUT$`, `COM1`–`COM9` and `LPT1`–`LPT9` (and `COM¹`–`³`, `LPT¹`–`³`) are refused. Each created a real file of that name, which most Windows tools cannot open or delete. A name with an extension (`nul.db`, `con.txt`) is an ordinary file, as on Windows 11 | name an ordinary file; `CON` no longer writes to the console |
| next (unreleased) | `wazmrt wat x.wat -o x.wat` (the output naming the input, by any spelling) is refused; it replaced the text with the binary | name a different output file |
| next (unreleased) | a module past an implementation limit is refused when it is decoded: 1,000,000 types, functions, imports, exports, globals or tags; 100,000 tables, element or data segments; 1,000 params or results per type; 10,000 struct fields or `try_table` catches; 7,654,321-byte function bodies; 10,000,000 items in one element segment; an import + export type size of 1,000,000 (the same limits as wasmrt and wasmtime) | none: such a module cannot be loaded; split it |
| next (unreleased) | a module with more than 100 memories (imported and defined together), or a GC subtype chain deeper than 63, is refused when it is decoded (`memories count exceeds limit of 100`; `sub type hierarchy too deep: found depth 64, cannot exceed depth 63`) — wasm-tools' and wasmtime's limits, contract v46, on wasmrt too. A GC sub type whose supertype is FINAL, not an earlier type, or one of several, or that does not MATCH its supertype, is likewise refused when decoded, in wasm-tools' words at its rec group (a final supertype and a mismatch were a validation error, `InvalidSubtype`). An invalid memory type (min above max, past its index space, `shared` without a maximum, a page size not 1 or 65536) is refused when decoded, at its entry, in wasm-tools' words (it was a validation error, `InvalidLimits` / `InvalidPageSize`), and so is an invalid table type (min above max, a 32-bit table past 0xffffffff entries; it was `InvalidLimits`); memory and table limits are read as u64, as Wasm 3.0 encodes them, so an over-long encoding of a small count is accepted (it was refused) | keep a module to 100 memories and its subtype chains to depth 63; extend only non-final (`sub`) types |
| next (unreleased) | a `block`, `loop`, `if` or `try_table` whose result type is `nullfuncref`, `nullexternref` or `nullexnref` is accepted (it was refused as `illegal opcode: 0x73` / `0x72` / `0x74`, though valid; `nullref` already worked) | none |
| next (unreleased) | `--features` now also judges the types an INSTRUCTION carries — a block type, a typed `select`'s results, `ref.null`'s heap type — as wasm-tools does: `block (result nullref)` or `ref.null none` is refused without `gc`, `ref.null exn` without `exceptions` (they were accepted); and a block typed by a function-type INDEX (`block (type 0)`) needs `multi-value`, so `mvp` / `wasm1` refuse it. A non-null `(ref noexn)`, anywhere, needs `exceptions`, not `gc` (it was judged as gc's) | add the proposal to the `--features` list (`wasm3` and `all` include them) |
| next (unreleased) | a MALFORMED constant expression — in a global's or table's initializer, an element or data segment's offset, an element item — is refused when the module is DECODED, at its byte, in wasm-tools' words (`decode failed at offset N: illegal opcode: 0xff`); it was a validation failure, or a misread of the rest of the section. A block opened inside one is refused where the expression ends ("control frames remain at end of expression"). In function bodies and expressions alike, an unknown `0xFB`–`0xFE` sub-opcode reads `unknown 0xfb subopcode: 0x7f` at its prefix, an over-long `i32.const` / `i64.const` reads `invalid var_i32` / `var_i64` at its last byte, and an over-long type index or heap type (an s33) reads `invalid var_s33` at its fifth byte (it was `invalid var_u32`, at its first). A fault inside a constant expression is worded as the same fault in a function body: a bad type reads `invalid value type` / `invalid heap type` whatever the section (it read `malformed reference type` in a table or element segment), and `atomic.fence`'s reserved byte reads `` nonzero byte after `atomic.fence` `` (it read as a bad flags byte of the section). The verdict is unchanged | none: such a module was never valid |
| next (unreleased) | the CLI prints its diagnostics — `error:`, `warning:`, `trap:`, a verification refusal and its prompt, the `--features` messages, a failed command's usage text, and a guest's `(exit N)` note — on STDERR (they were on stdout, so they were lost when stdout was the thing that failed, and mixed into a program's output); and output that could not be written (stdout closed, the reader gone as in `| head -1`, a full disk) fails the run, named on stderr, exit `1` — it exited `0` | read errors from stderr (`2>&1` to merge them); a pipeline that stops reading early sees exit `1` from wazmrt |
| next (unreleased) | `wazmrt pin`, `sign` and `keygen` exit `1` when they fail (a missing file, a bad key, no arguments, `--db` with no path or followed by another flag, `-x` included); `pin` refuses an unknown flag, a second path and a second `--db` (all were ignored, or the last `--db` won) and an empty path (it pinned the current directory), and takes `--db=<path>` as `--db <path>` (it was ignored, so no DB was written), and `pin <dir>` exits `1` when it skipped a file it could not read or assemble (the good files are still pinned); they exited `0` | check the exit status, not the text |
| next (unreleased) | running a WASI command, the CLI runs the module's START function before `_start`, as instantiation requires (it skipped it: a `(start …)` function's output never appeared and its `proc_exit` was lost); and a guest's `proc_exit(n)` is the exit status `n & 0xff` — `proc_exit(256)` exits `0` (it exited `1`), and its stderr note reads `(exit 256: status 0)` | a module that relied on its start function NOT running |
| next (unreleased) | output redirected to a FILE is written where the file's position is: `wazmrt … >> log` appends (it overwrote the log from its first byte), and `> f 2>&1` keeps every line, in the order written (stdout and stderr overwrote each other). The same through the C ABI: an inherited stdout or stderr on a file no longer overwrites the host's own earlier output, and two instances inheriting one stdin file read it in turn. A start function that calls `proc_exit` finishes instantiation (no trap; read the code with `wazmrt_wasi_exit_code`); it was reported as a trap | none |
| next (unreleased) | Zig embedders: decode refusals carry new error names — `TypeIndexTooLarge`, `BadBlockType`, `UnknownSubopcode`, `ControlFramesRemain`, `LebOverflowI32`, `LebOverflowI64`, `LebOverflowS33` (each was `LebOverflow`, `IndexOutOfRange`, `UnsupportedOpcode` or a validation error) — and a byte no proposal defines as an opcode (`0x16`, `0x17`, `0xC5`–`0xCF`, `0xD7`–`0xFA` except stack-switching's `0xE0`–`0xE6`) is `IllegalOpcode` (it was `UnsupportedOpcode`) | match the new names; treat `IllegalOpcode` as malformed input, not a wazmrt gap |
| next (unreleased) | a constant expression more than 16 values deep (17 `i32.const` then 16 `i32.add`, or an `array.new_fixed` of 17) instantiates; it validated and then failed instantiation with `UnsupportedInstruction` | none |
| next (unreleased) | C ABI: a WASI guest's inherited stdout and stderr are flushed whenever guest code returns (after the start function and every `wazmrt_func_call`); they were never flushed, so short output never appeared and long output lost its last 4 KiB. A flush that fails is now the call's error. `wazmrt_wasi_config_inherit_stdin` now gives the guest the process's stdin (it was accepted and ignored: fd 0 read end-of-file) | none, unless the embedder relied on a guest's stdin being empty: then do not call `wazmrt_wasi_config_inherit_stdin` |
| `5.0.0` | a table INITIALIZER (`(table 1 funcref (ref.null func))`, binary `0x40 0x00 …`) needs `function-references` (binaryang D2 2.2.0's encoding rule); it was accepted under every `--features` list, `-all` and `mvp` included. Its expression is now feature-gated like any other constant expression | add `function-references` to an explicit `--features` list (`wasm3` and `all` include it), or declare the table without an initializer and fill it with an element segment |
| `4.0.0` | value types follow binaryang D2 2.2.0's type rule (wasm-tools'): the GC types (`anyref`, `eqref`, `i31ref`, struct, array, the bottoms, and their `(ref …)` forms) and `exnref` need `reference-types` as well as `gc` / `exceptions`; and `(ref func)` / `(ref extern)` need `function-references` even with `gc` on (gc stands in only for a concrete `(ref $t)`) | add `reference-types` (or `function-references`) to an explicit `--features` list; presets `wasm2` and up already include `reference-types` |
| `3.0.0` | `--features` takes binaryang D2's MEANINGS. **`wasm3` no longer includes `threads`** (D2's `wasm3` is the specification's release 3.0, which has none) | write `--features wasm3,threads` |
| `3.0.0` | with `gc` on and `function-references` off, the instruction `call_ref` is refused (it was admitted because gc granted function-references). A typed reference `(ref $t)` is still admitted | add `function-references` to the list |
| `3.0.0` | `lime1` no longer accepts an overlong `call_indirect` table index: that encoding is reference-types' | add `reference-types`, or emit the one-byte `0x00` index |
| `3.0.0` (deprecation) | the wasm-tools-only names `floats`, `gc-types`, `bulk-memory-opt`, `legacy-exceptions`, `call-indirect-overlong` and `mutable-global` are deprecated: each still parses, with a warning, and switches the D2 feature it belongs to (`floats` switches nothing: floating point is 1.0 core). The C ABI's `WAZMRT_FEATURE_FLOATS` … `_LEGACY_EXCEPTIONS` (20–24) stay valid and gate nothing. A later major removes them | use D2's names: `mutable-globals`, `bulk-memory`, `exceptions`, `reference-types`, `gc` |
| `2.0.1` (patch, security fix) | a `--pins` DB that cannot be read is an error in every mode. A path that did not exist was read as "no DB", so the module ran unverified, without a warning, unless `--verify enforce` | fix the path, or drop `--pins` to use the default DB |
| `2.0.1` (patch, security fix) | `--env` takes `KEY=VALUE` with a non-empty KEY: `--env A` and `--env =x` are errors (they reached the guest as malformed entries). A repeated KEY now replaces the earlier one instead of giving the guest two | write `--env A=` for an empty value; pass each KEY once, or rely on the last one winning |
| `2.0.0` | a 64-bit TABLE (`(table i64 …)`) is refused unless `memory64` is enabled. It was accepted under every `--features` list, including `-all` and `mvp`; table64 is part of the memory64 proposal | add `memory64` to an explicit `--features` list (presets `wasm3` and `all` already include it) |
| `1.0.3` | `--features mvp` refuses a module that exports a mutable global (wasm-tools' meaning of `mvp`) | use `--features wasm1`, which is `mvp` + `mutable-global` |
| `1.0.3` | `externref` needs the `gc-types` feature when you pass an explicit `--features` list | add `gc-types` to the list (presets such as `wasm2` and `all` already include it) |
| `1.0.3` | the twenty unassigned `0xFD` sub-opcodes are refused | nothing: such modules were malformed and other runtimes refuse them too |
| `1.0.2` | `--dir` refuses a bare relative host path (`--dir data:/m`) | write it as `./data:/m` (or `./data::/m`) |
| `1.0.2` | the `.wat` assembler's output changed (local runs, export order, type order now match wasm-tools), so a `.wat` pin made by `1.0.1` no longer matches | re-pin every `.wat` with `wazmrt pin`; `.wasm` pins are unaffected |

## Command line

Two spellings of every run mode work, so a command line written for wazmrt or
for the sibling `wasmrt` runtime runs unchanged on either:

```
wazmrt <module> <export> [args…]      wazmrt run  <module> <export> [args…]
wazmrt <module> [flags] [-- argv]     wazmrt wasi [flags] <module> [-- argv]
wazmrt <script.wast>                  wazmrt wast <file|dir>… [-v]
wazmrt <module>                       # summarize + validate; executes nothing
wazmrt wat <file.wat> [-o out.wasm]   # assemble text to a binary
wazmrt pin | keygen | sign …          # see "Verifying modules" below
```

The bare forms pick the mode from the module: an argument that names an export
calls it, otherwise a module exporting `_start` runs as a WASI command, otherwise
you get a summary. **The named forms do not fall back** — `run` must name an
export that exists and `wasi` must find `_start`, or the run fails rather than
quietly doing something else.

`wat` writes a file only with `-o`; on its own it assembles and reports the size.
`wast` takes several files, or a directory to search recursively, and prints a
total when given more than one script.

`--features <list>` is the only flag that goes **before** the module path; every
other one goes after it. Under `wasi`, flags may go on either side.

**stdout carries results; stderr carries diagnostics.** A module's summary, `validation: OK` / `FAILED`,
an export's results and a guest's own output go to stdout; every `error:`, `warning:`, `trap:`,
verification refusal and usage message goes to stderr, in the order they happen relative to stdout. Exit status: `0` on success, `1` on any failure wazmrt reports
(a trap included), and a WASI guest's `proc_exit(n)` as `n`. **Output that could not be written is a
failure**: if stdout is closed, the reader of a pipe has gone (`| head -1`) or the disk is full, wazmrt
says so on stderr and exits `1`.

## Build

```
zig build                          # CLI + C-ABI static library (+ headers)
zig build run -- <file.wasm>       # summarize, or run _start (WASI command)
zig build run -- <file.wat>        # assemble .wat, then the same
zig build run -- <file.wasm> <export> [args…]   # run an exported function
zig build test                     # unit tests, plus the public-surface gate below
zig build surface                  # the compatibility gate: the C header, root.zig's pub decls, the
                                   #   --help syntax and which feature modules are ACCEPTED, against
                                   #   the last release; refuses a version bump smaller than the change
                                   #   -Dsurface=update|release   re-baseline / record a release
zig build definitions              # regenerate src/definitions.zig from binaryang and diff (needs bun
                                   #   + a binaryang checkout; -Ddefinitions=<dir> names another)
zig build test-safe                # the same suite under ReleaseSafe (optimized, safety checks kept)
zig build wasi-gate                # compile Zig+C wasm32-wasi programs, run them, assert output
                                   #   add -Drust-gate=true to also cross-check a rustc build
zig build roundtrip -Dtestsuite=<dir>   # assemble every text module, decode it, compare with what the
                                   #   parser recorded (also run by `conformance`)
zig build conformance -Dtestsuite=<dir> -Dbaseline=tools/conformance-baseline.txt
                                   # run the spec testsuite; gates on REGRESSIONS vs an
                                   # explained baseline — now ZERO FAILURES AND ZERO SKIPS,
                                   # and the baseline file is EMPTY: every line in it has
                                   # been closed, annotations.wast and custom/ included
                                   #   -Dbaseline=<file>        gate on regressions, not zero failures
                                   #   -Dwrite-baseline=true    generate that baseline from today's run
                                   #   -Dfailures=N             list up to N failures per file (default 1)
                                   #   also compares every file with the last RELEASE's results
                                   #   (tools/conformance-released.txt, pinned by content);
                                   #   -Drecord-released=true records a release, -Dreleased= skips it.
                                   #   Every assert_trap must trap with the expected CLASS.
zig build size -Doptimize=small    # check shipped artifact sizes against their ceilings
                                   #   …and a plain `zig build -Doptimize=small` runs this
                                   #   by itself: the config that ships is the config that is gated
zig build wasm                     # build the runtime itself as a wasm module
zig build dll                      # C-ABI shared library -> zig-out/dll/ (for FFI: Bun, ctypes, …)
zig build capi-smoke               # build + run the C example (needs no external deps)
zig build ffi-demo                 # build the DLL + run examples/bun_ffi_capi.mjs (needs bun)
zig build size -Doptimize=small    # fail if a shipped artifact grew past its ceiling
zig build features                 # compile the C ABI in all four -Dwat/-Dwasi combinations
zig build bench                    # interpreter microbenchmark (ReleaseFast)
zig build bakeoff -Dcorpus=<dir>   # benchmark vs wasmtime/wasmer/wazero end-to-end (needs bun)
zig build phases  -Dmodules=<a,b> # engine pipeline only, process spawn excluded (needs bun + wasmtime)
```

### Startup

`zig build bakeoff` times a full invocation — process spawn, decode, validate,
instantiate, call — against the runtimes wazmrt is meant to replace. Over
wasmtk's `wasm_mod` corpus (12 invocations × 9 reps, ReleaseFast, x86_64-windows):

| runtime | configuration | median | vs wazmrt |
| --- | --- | --- | --- |
| **wazmrt** | interpreter | **6.77 ms** | — |
| wasmtime | `-C compiler=winch` | 36.63 ms | 5.4× |
| wasmtime | `-O opt-level=0` | 36.27 ms | 5.4× |
| wasmtime | default (`opt-level=2`) | 35.92 ms | 5.3× |
| wasmer | default | 36.69 ms | 5.4× |

wasmtime is measured in its **fast-start** configurations as well as its default,
because beating a compiler in its slowest-starting mode would prove nothing. All
three land within 2% of each other, and that holds from 9 KB to a 1.97 MB module —
a 210× range over which none of the numbers move.

**What this is, precisely.** It is the cost of *one invocation*, which is what a
dev loop pays. It is **not** engine speed: `wazmrt --version`, which touches no
wasm at all, costs 30 ms of the 33 ms, so most of the advantage is that a ~1 MB
binary loads faster than a large one. The entire wasm pipeline on that 2 MB module
is under 3 ms. Both facts are real and the first is what you feel — but the honest
phrasing is *"an invocation costs less, mostly because the binary is small"*, not
*"the engine decodes faster"*.

**With spawn excluded** (`zig build phases`), the engine pipeline — bytes to
something runnable — is **20–55× faster** than wasmtime's: 0.72 ms vs 14.5–22.1 ms
on that 1.97 MB module. The end-to-end table understates the engine difference by
about 10×, because a ~30 ms process floor dwarfs a sub-millisecond quantity. The
two produce different things, though — wasmtime emits native code and wins a hot
loop; wazmrt produces an IR to interpret.

It is also not steady-state throughput; a JIT wins hot loops. Every result is
checked, and in `-Dmode=start` no runtime is treated as the oracle — they must
agree with each other, and a disagreement is reported rather than adjudicated.
Runtimes are sampled once per repetition, interleaved, so machine drift cancels
instead of being attributed to one of them.

### Slimming the embedded library

If you embed wazmrt over the C ABI and never assemble `.wat` or use WASI, compile
them out. Both default to on; the flags affect **only** the C-ABI library, the
DLL and the wasm build — the CLI always assembles text and always has WASI.

```
zig build dll -Doptimize=small -Dwat=false -Dwasi=false
```

Measured 2026-10-23 (ReleaseSmall, x86_64-windows):

| build | static lib | shared library |
| --- | --- | --- |
| default | 1,075,916 | 923,648 |
| `-Dwat=false` | 866,014 | 756,736 |
| `-Dwasi=false` | 555,390 | 460,288 |
| both off | 344,958 | **292,864** |

The static library's size moves by a few dozen bytes with the build environment, because it
embeds build paths; the shared library and the exe do not.

A compiled-out entry point does not fail quietly: `wazmrt_module_new_wat`,
`wazmrt_wat_to_wasm` and `wazmrt_linker_define_wasi` return an error naming the
flag to rebuild with. With both features on the artifacts are byte-identical to
a build without the flags, so there is no cost to leaving them alone.

Run `wazmrt --help` (`-h`) for the full list of run modes, WASI/verification
flags, and subcommands, or `wazmrt --version` (`-v`) for the version and whether
this build embeds a signature trust anchor.

The spec testsuite is not vendored — clone it and point the step at it
(`git clone https://github.com/WebAssembly/testsuite`); with no `-Dtestsuite` the
step just prints usage. Upstream has known failures against wazmrt today, so
generate a baseline once (`-Dbaseline=conf.txt -Dwrite-baseline=true`) and then
pass `-Dbaseline=conf.txt`: the step fails on **regressions**, and reports a file
that improved so you can re-generate. If `zig build` ever fails with a bare `error: Unexpected`
before doing any work, the local `.zig-cache` is corrupt — `rm -rf .zig-cache`.

The runtime loads over FFI from any host language: `zig build dll` produces a
libc-free `zig-out/dll/wazmrt.dll` (its own directory, so the import library
beside it does not collide with the static `zig-out/lib/wazmrt.lib`), and
[`examples/bun_ffi_capi.mjs`](examples/bun_ffi_capi.mjs) `dlopen`s it with `bun:ffi`,
assembles a `.wat`, and serves the guest's import from a JavaScript callback that
reads guest memory — no wasmtime, no JS engine executing the wasm.

## Running WASI programs

Compile a program to `wasm32-wasi` with any toolchain and run it:

```
zig build-exe examples/hello_compiled.zig -target wasm32-wasi -O ReleaseSmall -femit-bin=hello.wasm
wazmrt hello.wasm                       # prints via ordinary std stdout
```

A module exporting `_start` runs as a WASI command. Anything after the module
path is passed through as the guest's `argv`, except the preopen flags:

```
wazmrt files.wasm --dir ./data::/data --ro-dir ./assets::/assets --env LANG=C -- app args…
```

A guest argument that is spelled exactly like a wazmrt flag must come after `--`.
Written where only the guest would see it, an exact wazmrt flag name is an error,
because it looks like it applies and would not:

```sh
wazmrt prog.wasm install --yes      # error: '--yes' would be passed to the GUEST
wazmrt prog.wasm install -- --yes   # the guest receives --yes
wazmrt prog.wasm install --yess     # not a wazmrt flag: passed through untouched
```

`--dir <host>[:<guest>]` **preopens** a host directory and is the guest's *only*
route to the filesystem: with no `--dir`, a guest has no reachable files at all,
and with one it can reach that directory and nothing above it. The guest sees it
under `<guest>` (defaulting to the host path). wazmrt resolves guest paths itself
and refuses absolute paths, `..` escapes, and NT/device prefixes — an interior
`..` that stays inside is fine. See [`examples/wasi_files.zig`](examples/wasi_files.zig).

**How to write `<host>`.** A relative path **must** start with `./` or `../`, so
`--dir data` is an error: write `--dir ./data`. Accepted everywhere: `.`, `..`,
`./p`, `../p` and `/p`. On Windows only: `C:/p`, `C:\p` and `\\server\share`.
`C:` alone and `C:Users` are errors, because they mean "the current directory on
drive C". Requiring `./` is what makes `q:/m` unambiguous: on Windows it is drive
`Q:`, and a directory named `q` is `./q:/m`.

**Separating host from guest.** `::` always separates and is never ambiguous;
a single `:` also works. **Prefer `::` in Git Bash**, which rewrites `:` inside
arguments before wazmrt sees them (`./data:/m` arrives as `.\data;M:\`).
PowerShell, cmd and Linux shells pass `--dir` through unchanged.

On Linux and macOS, `\` and `:` are ordinary filename characters, both in
`--dir` and in the paths a guest opens: a guest can open a file named `a:b` or
`x\y`, and a directory with a colon in its name is mounted with `::`
(`--dir ./a:b::/m`).

`--ro-dir` preopens a directory **read-only**: it hands out every read right but
no mutating one (write, create, delete, rename, link, truncate, set-times). Because
`path_open` can only ever *narrow* an fd's rights against the directory it came
from, the read-only-ness propagates to the whole subtree — nothing opened under a
`--ro-dir` preopen can write either.

`--allow-symlink` lets the guest **create** symlinks inside a preopen. It is
**off by default**, because a symlink is the classic way out of a sandbox: the
guest writes a link pointing outside the preopen and then follows it. wazmrt
resolves guest paths itself and refuses escapes either way, so this flag controls
creation only — but leaving it off removes the attempt surface entirely, and
nothing needs it unless the guest genuinely builds links.

`--env KEY=VAL` (repeatable) sets one
environment variable visible to the guest; the guest's environment is otherwise
empty. All preopen/`--env` flags are consumed by wazmrt; everything after `--`
(or the first non-flag) is the guest's `argv`.

**wazmrt's own flags must directly follow the module path.** Anything after the
first non-flag argument belongs to the guest — including something that looks
like a wazmrt flag. That rule is what stops a guest's own `--no-verify` from
being mistaken for yours, but it cuts both ways: a flag you write too late is
handed to the guest and does **not** apply. wazmrt now prints a warning naming
the flag when that happens, rather than ignoring it silently. Use `--` when you
mean to pass one of these spellings to the guest on purpose.

A guest's linear memory is capped at **1 GiB** by default — a module declares its
own memory size, and a few bytes can ask for gigabytes. Raise or lower it with
`--max-memory <size>` (`512M`, `2G`, or a plain byte count); a module that asks
for more is refused with `MemoryLimitExceeded`. The cap is ONE budget for all of an
instance's memories AND tables, each table entry counting 8 bytes, and it is checked
at `memory.grow` and `table.grow` as well as at instantiation (since the release
after `5.0.1`; the same rule as wasmrt). Memory within the cap costs
address space rather than RAM — it is committed by the OS as the guest touches
it, so declaring a large memory is cheap until it is used.

Table storage is not lazy, so a table's entries are allocated up front. A defined
table is capped at **128 Mi entries** by default (raise or lower with
`--max-table-elems <count>`, e.g. `1M` or `100000`); a module declaring or growing
past the cap is refused with `TableLimitExceeded` rather than allocating tens of
gigabytes from a few bytes of source.

Guests using the GC proposal have a second ceiling: wazmrt allocates GC objects
without collecting them (they live until the instance is dropped), so an instance
may allocate **16 Mi GC objects** and **256 MiB of GC objects** over its whole
life, counted as an 8-byte header per object plus each field's declared width (an
`i8` array of 1,000 is 1,008 bytes; set it with `--max-gc-bytes <size>`). Both
count every object ever allocated, not the ones still reachable: an object the
guest has dropped is not given back, so a long-lived instance that allocates
steadily reaches the limit even when it holds little at any one time. Past
either, the allocation traps with `GcHeapExhausted` before the object is
allocated, rather than consuming the host's memory; the instance gets nothing
back afterwards, so only a new instance starts again from zero. Exceptions boxed by
`catch_ref` are bounded the same way, per call.

Guest recursion is limited to **512 nested calls**, after which the call traps
with `CallStackExhausted`. wazmrt interprets a guest `call` by recursing on the
host stack, so this bound is what keeps a runaway or deeply recursive module from
overflowing it; the limit is deliberately the same in every build so a program
cannot run in one and trap in another.

A guest that never returns is stopped too. Execution is capped at **1 Gi
iterations** per call, after which it traps with `IterationLimitExceeded` and
wazmrt prints the ceiling and how to change it. **One iteration is one loop
back-edge or one tail call** — between them they cover every way a guest can run
unboundedly, since recursion is already bounded by the call-depth limit above and
a `return_call` reuses its frame rather than growing depth. Raise it, lower it, or
switch it off with `--max-iterations <count>` (`0` = no limit).

The cap is a *count*, not a time limit, and deliberately so: a wall-clock deadline
would make the same module trap on a slow machine and finish on a fast one. Note
what it does and does not claim — it bounds non-termination rather than detecting
it, so a legitimately long-running module trips the same trap, and raising the
ceiling is the right answer when it does. The default is roughly a thousand times
the heaviest workload in the WebAssembly spec suite (a million-hop tail-call
chain), so ordinary programs never approach it.

> **Scope of the sandbox.** Containment is enforced two ways: **lexically** (a
> guest cannot name a path outside its preopens) and **through the filesystem**
> — path resolution walks one component at a time through directory handles
> (RESOLVE_BENEATH in userspace). **Symlinks are followed** like a real
> filesystem, but a symlink whose target leaves the preopen cannot escape: `..`
> can never rise above the preopen (there is no handle there), absolute targets
> re-base to the preopen root, and a symlink-expansion budget bounds cycles.
> Security is a property of the construction, not of checking target strings.
> One documented residual: a narrow TOCTOU on the final component of `path_open`,
> tied to a Zig std bug on Windows (`cmem/known-issues.md` #17/#18). Creating a
> symlink (`path_symlink`) needs OS privilege on Windows, so it is POSIX-only on
> the write side; *following* host-placed symlinks works everywhere. A guest also
> cannot **create** a link whose target obviously escapes (absolute, or climbing
> above its own directory) — `ENOTCAPABLE`. wazmrt would contain it anyway; the
> point is not to leave a trap for whatever reads that directory next.

### Restricting the accepted language (`--features`)

wazmrt accepts every proposal it implements by default. `--features` narrows
that, and a module needing an excluded proposal is **invalid** — refused before
anything runs, rather than trapping part-way through.

⚠️ **`--features` goes BEFORE the module path, and it is the only wazmrt flag that does.**
Every other flag follows the path. **Written after the path it is an error and nothing
runs** — it could not have applied there, and before 2026-09-19 it was ignored in
silence, which meant a run you believed was restricted was not:

```sh
wazmrt --features mvp prog.wasm   # correct — the restriction applies
wazmrt prog.wasm --features mvp   # error: '--features' must come BEFORE the module path
wazmrt prog.wasm -- --features mvp  # after `--` it is the guest's argv, untouched
```


```sh
wazmrt --features mvp prog.wasm              # WebAssembly 1.0 and nothing else
wazmrt --features wasm2,-simd prog.wasm      # WebAssembly 2.0 without SIMD
wazmrt --features simd,bulk-memory prog.wasm # MVP plus these two
wazmrt --features -threads,-memory64 prog.wasm  # everything except these
```

**The names and their meanings are wasm-tools'.** Every feature name
`wasm-tools` accepts works here, in either spelling (`bulk-memory` or
`bulk_memory`), and means the same thing: a `--features` line accepts and
refuses the same modules in both tools. The presets are `all` (the default),
`-all` (nothing, not even floats), `mvp`, `wasm1` (mvp plus mutable-global
imports/exports), `wasm2`, `wasm3` and `lime1`. `bulk-memory` also switches
`bulk-memory-opt` (`memory.copy`/`fill`), and `reference-types` also switches
`call-indirect-overlong`, as in wasm-tools. Legacy exception handling
(`try`/`catch`/`delegate`/`rethrow`) is its own feature, `legacy-exceptions`, on
by default here. Component-model names, and proposals wazmrt does not
implement, are accepted and switch nothing, because this flag can only narrow.

Bare names imply the `mvp` preset, `-name` items imply `all`; mixing the two
without an explicit preset is refused rather than resolved, and an unknown name
is an error rather than a silently-skipped item. No combination of features is
refused as such; a module that needs something you left out is.

> ⚠️ **Upgrading from 1.0.2:** `--features` now means what wasm-tools means.
> `mvp` refuses a module that imports or exports a mutable global — use `wasm1`
> for that; `externref` needs `gc-types` as well as `reference-types`; and a
> plain `funcref` table, which 1.0.2 wrongly refused under `mvp`, is accepted.

This is a smaller trusted computing base, not just conformance: `--features mvp`
means a guest cannot reach wazmrt's GC allocator, SIMD paths, atomics or
exception machinery at all. It applies to `.wasm`, `.wat` **and `.wast`** — a
restriction that stopped at `.wasm` could be stepped around by wrapping the
module in a script. The flag's position before the module path is what keeps it from
ever colliding with a guest's own argv. Embedders get the same control through
`wazmrt_config_set_feature` / `wazmrt_config_all_features` (see *Embedding*).

### Verifying modules (pin database + signatures)

wazmrt can gate execution on a **pin database** — a plaintext, content-addressed
list of approved SHA-256 hashes. Register a module's hash:

```
wazmrt pin app.wasm                     # prints:  <sha256>  app.wasm
wazmrt pin app.wasm --db /etc/wazmrt/pins   # …and appends it to the DB
wazmrt pin ./bundle --db /etc/wazmrt/pins   # pin every .wasm/.wat under a dir (recursive)
```

The **directory** form pins a whole application bundle in one step — it walks the
tree, hashes each `.wasm`/`.wat` (assembling `.wat` first so the hash matches the
binary that runs), and appends them all. A `.wat` is assembled before hashing;
non-module files are skipped.

A `.wat` digest is **portable in practice**: since 1.0.2, wazmrt's assembler
emits byte-for-byte what `wasm-tools parse` emits, including the `name` custom
section built from the identifiers in the text, so a pin recorded with one
matches the module the other assembles. Measured over the 528 `.wat` files of
the `wasmtk` test corpus that both assemble: all 528 are identical. (Warnings
about files that could not be assembled are printed alongside the pin lines —
filter on the `<64-hex>  <path>` shape when redirecting the output into a
database file.)

> ⚠️ **Upgrading from 1.0.1: re-pin your `.wat` modules.** 1.0.2 encodes some
> modules differently (local declarations grouped into runs, exports in source
> order, types numbered in first-use order), so a `.wat` pinned by 1.0.1 usually
> hashes differently now and is refused under `mode: enforce` until it is re-pinned.
> `.wasm` pins are unaffected.

The database is meant to be **root-owned and read-only to the user** (created at
install time, with privilege); wazmrt only ever reads it. Its first line may set
the enforcement policy — `# mode: off | warn | enforce`:

- **`off`** (default when there is no DB) — run everything, no check.
- **`warn`** — an unpinned module prompts `proceed? [y/N]` on an interactive
  terminal (default No); with no terminal it is refused unless `--no-verify` is
  passed.
- **`enforce`** — an unpinned module is **refused**, full stop.

Before running, wazmrt hashes the exact in-memory bytes it is about to execute
(so the verified bytes *are* the executed bytes — no swap-after-check race) and
looks them up. This covers **every** form that executes, including `.wast`
scripts — a `.wast` runs the modules it contains, so it is gated as a unit and
`wazmrt pin script.wast` is what authorizes it. `--pins <path>` overrides the DB location and `--verify <mode>`
can *raise* strictness — **but only when the root-owned default DB does not
`enforce`.** If it does, both flags are ignored and `--no-verify` is refused: a
runtime argument can never weaken a root-mandated `enforce`, so the policy holds
even against an unprivileged user on a shared machine.

**Deny-by-default when armed.** Once verification is *armed* — a root key is
embedded (see below) **or** a pin DB is present — the CLI **refuses** a module
that is neither signature-verified nor pinned. A plain build with no key and no
DB stays permissive (nothing to verify against), so development is unaffected.
You can override an armed default-deny with `--no-verify` on your own machine,
but a root-owned `# mode: enforce` is absolute. Verification is **CLI-only**:
running a module through an embedder (wasmtk / rsxtk / the C-ABI over FFI) has no
gate — the embedder decides — which is the expected behavior for those. (`wazmrt
pin` assembles a `.wat` first, so a pinned `.wat` matches the binary that runs.)

**Signature verification.** A build can embed a trusted **Ed25519 root public
key**; wazmrt then authenticates a module carrying a `"signature"` custom section
(the signature covers every other byte) before running it — a module signed by
the trusted key needs no pin, and one signed by that key whose bytes don't match
is refused outright. Generate a key and sign modules with:

```
wazmrt keygen --out mykey          # writes mykey.key (private, KEEP SECRET);
                                   #   prints the public key to embed
wazmrt sign app.wasm app.signed.wasm --key mykey.key   # appends the signature
```

`sign` accepts `.wat` too (it assembles first), and the signed module still runs
in any other runtime (they ignore the custom section). Embed the trust anchor at
build time — the public key `sign` printed — to turn verification on:

```
zig build -Droot-key=<64-hex-char public key>
```

The default build embeds **no** key, so verification is **inert** (wazmrt runs
any module) until you build with `-Droot-key`; an empty value keeps it inert and
a malformed one is a build error. `keygen` writes the `.key` file `0600` on
POSIX; Windows has no equivalent mode bit, so it inherits the directory's ACL —
keep it off shared paths there. A local `.key` file is fine for testing; a real
publisher keeps the private key in an HSM/YubiKey/KMS. Design + rationale:
[`cmem/security-model.md`](cmem/security-model.md).

Implemented: stdout/stderr/stdin, args/environ, clocks, `poll_oneoff` (clock
sleep), `random_get`, `proc_exit`, and the filesystem (`path_open`, `fd_read`/
`fd_write`/`fd_seek`/`fd_tell`/`fd_pread`/`fd_pwrite`/`fd_sync`, `fd_readdir`,
`*_filestat_get`/`*_filestat_set_times`, `fd_allocate`, create/unlink/rename,
`path_symlink`/`path_readlink`, `path_link`). `random_get` is a real CSPRNG
(ChaCha seeded from OS entropy), so a guest's `getrandom()` is safe for key
material; if the host offers no entropy source it returns `EIO` rather than weak
bytes. Not implemented: sockets — those
return `ENOTSUP` rather than trapping, so a module still instantiates and fails
gracefully. Note `path_link`/`path_symlink` need OS support/privilege that is
absent on unprivileged Windows (they return `ENOTSUP` there; both work on POSIX).

> **Writing a WASI guest in Zig:** call the imports via `std.os.wasi`, not your
> own `extern "wasi_snapshot_preview1"` declarations. If your signature differs
> from std's, wasm-ld silently redirects the call to a trapping stub and the
> program dies with no diagnostic — see the note in
> [`examples/wasi_files.zig`](examples/wasi_files.zig).

## Embedding (C ABI)

wazmrt exposes a small, wasmtime-*shaped* C ABI of its own — 77 functions in
[`include/wazmrt.h`](include/wazmrt.h). `zig build` installs the static library
plus that one header, and **nothing else**: wazmrt vendors no third-party code,
so there is no licence or NOTICE that has to travel with the artifact.

> **Two things this ABI does that the standard wasm-c-api cannot.**
>
> **It runs `.wat` directly.** `wazmrt_module_new_wat()` assembles, decodes and
> validates text in-process — no `wat2wasm`, no temp file, no build step. (Use
> `wazmrt_wat_to_wasm()` if you would rather cache the binary; parsing text costs
> more per module than decoding one, so the win is the edit-run loop.)
>
> The text front end holds `.wat` to the spec grammar, not just to what it can
> make sense of: type uses are ordered (`(type …)`, then every `(param …)`, then
> every `(result …)`), an inline signature written beside `(type $x)` must
> reproduce that type, identifiers must be unique within an index space, and
> tokens must be separated (`(data"a")` is rejected). If you have `.wat` that an
> older wazmrt accepted and this one refuses, it is text the reference
> implementation rejects too — there are no deliberate exceptions left. The last
> one was `anyfunc`, the pre-standard spelling of `funcref`; it is now refused,
> and the error names `funcref` so the fix is one word.
>
> **Host callbacks get a caller handle.** `wazmrt_caller_read`/`_write` read and
> write *guest* memory from inside the callback, which is what essentially every
> real host import needs.

> **Handles, and why there are no lifetime footguns.** Engines, stores, modules,
> linkers, traps and errors are owned pointers with exactly one `_delete`.
> Instances, functions, memories and globals are **value handles** — small
> copyable structs you never free. Each carries the identity of its store, so a
> handle from the wrong store, or one left over from a deleted store, is
> *rejected* rather than silently naming someone else's resource. You may delete
> a module while instances made from it are still running.
>
> Every function this header declares is defined, checked at link time on every
> build by `tests/wazmrt_abi_symbols.c` — a symbol we promise but do not define
> breaks *our* build rather than yours.

```c
#include "wazmrt.h"

wazmrt_engine_t *engine = wazmrt_engine_new();
wazmrt_store_t  *store  = wazmrt_store_new(engine);
wazmrt_linker_t *linker = wazmrt_linker_new(engine);

/* Text or binary — your choice. */
const char *wat = "(module (func (export \"add\") (param i32 i32) (result i32)"
                  "  local.get 0 local.get 1 i32.add))";
wazmrt_module_t *module = NULL;
wazmrt_error_t *err = wazmrt_module_new_wat(engine, wat, strlen(wat), &module);
if (err) { fprintf(stderr, "%s\n", wazmrt_error_message(err)); wazmrt_error_delete(err); }

wazmrt_instance_t inst;
wazmrt_trap_t *trap = NULL;
wazmrt_linker_instantiate(linker, store, module, &inst, &trap);

wazmrt_func_t add;
wazmrt_instance_get_func(store, inst, "add", &add);

wazmrt_val_t args[2] = { {.kind=WAZMRT_I32,.of={.i32=40}},
                         {.kind=WAZMRT_I32,.of={.i32=2}} };
wazmrt_val_t result;
wazmrt_func_call(store, add, args, 2, &result, 1, &trap);
/* result.of.i32 == 42 */
```

An error and a trap are different answers: a call can return no error and still
have trapped, so check both. Beyond the above the ABI covers WASI preview 1
(`wazmrt_linker_define_wasi` with preopens, args, env and the `proc_exit` code),
host functions, raw linear-memory access, exported globals, trap backtraces with
function names, and per-engine resource ceilings and proposal restrictions.

**Proposal restrictions gate for real.** `wazmrt_config_set_feature(cfg,
WAZMRT_FEATURE_*, false)` makes a module using that proposal *invalid*: it is
refused wholly by both `wazmrt_module_new` and `wazmrt_module_validate`, before
anything executes, with an error naming the proposal. Types are checked as well
as code, including function locals, so a `v128` parameter or local needs SIMD
even if no SIMD instruction runs. Use it to shrink the language you accept, and
with it the amount of wazmrt an untrusted module can reach. The switches and
their meanings match wasm-tools' feature flags (`WAZMRT_FEATURE_*` in
`wazmrt.h`). No combination of switches is refused; a module that needs one you
turned off is. `wazmrt_config_all_features(cfg, false)` means WebAssembly 1.0,
which keeps `WAZMRT_FEATURE_FLOATS` on.

**Concurrency comes from multiple engines.** An engine and everything reachable
from it is single-threaded; if your host uses async/await, tasks or threads, give
each concurrent context its own `wazmrt_engine_t`. They are cheap and fully
independent.

`zig build capi-smoke` builds and runs the C example; see
[`tests/capi_smoke.c`](tests/capi_smoke.c) for a complete one, and
[`examples/bun_ffi_capi.mjs`](examples/bun_ffi_capi.mjs) for the same thing
over FFI from a host language.

## Privacy

wazmrt collects nothing and sends nothing: it has no network code, no telemetry
and no update check. Neither the command line nor the C ABI reads any of the
host's environment variables. What it reads from disk is what you name (the
module, the `--dir` / `--ro-dir` directories, the `--pins` file) plus, when
verification is on, the fixed pin-database paths (`C:\ProgramData\wazmrt\pins`
or `/etc/wazmrt/pins`, and the wasmtk and wasmrt paths beside them). A guest
sees only the arguments after the module, the variables you give with `--env`,
and the directories you preopen.

## License

Licensed under either of, at your option:

- MIT license ([LICENSE-MIT](LICENSE-MIT))
- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))

```
SPDX-License-Identifier: MIT OR Apache-2.0
```

This dual license is the WebAssembly/Rust ecosystem standard. It lets consumers
in any language pick whichever license fits their project, and it is compatible
with incorporating code from every reference runtime (all permissive: MIT, ISC,
Apache-2.0, and Apache-2.0 WITH LLVM-exception). Third-party code we incorporate
stays under its own license and is tracked in
[`third_party/LICENSES.md`](third_party/LICENSES.md).

### Contributing

Unless you explicitly state otherwise, any contribution you intentionally submit
for inclusion in the work, as defined in the Apache-2.0 license, shall be
dual-licensed as above (`MIT OR Apache-2.0`), without any additional terms or
conditions.
