// Letter C62 (2026-12-01): the two shapes behind review findings HARD-3 and HARD-4, for wasmrt to measure too.
//   bun cmem/probes/c62-depth-memories.ts <out-dir> [N] [M] [MEMORIES]
// (1) `sub-N-M.wat`: a chain of N struct subtypes ($t1 <: $t0, $t2 <: $t1, …) and a function whose body calls
//     `$g (param (ref $t0))` M times with a `(ref $tN)` — so each call's argument check walks the chain.
// (2) `mems-K.wasm`: K empty memories (`00 00` each) and one export, 2·K bytes of memory section.
// Then: `wazmrt <file>` (or `wasmrt`), timed, and its peak memory; `wasm-tools validate` refuses both.
import { writeFileSync } from "node:fs";
import { join } from "node:path";

const out = process.argv[2];
if (!out) {
  console.error("usage: bun c62-depth-memories.ts <out-dir> [N=20000] [M=20000] [MEMORIES=3000000]");
  process.exit(2);
}
const N = Number(process.argv[3] ?? 20000);
const M = Number(process.argv[4] ?? 20000);
const K = Number(process.argv[5] ?? 3000000);

const types: string[] = ["(type $t0 (sub (struct)))"];
for (let i = 1; i <= N; i++) types.push(`(type $t${i} (sub $t${i - 1} (struct)))`);
const calls = "(call $g (local.get 0))\n".repeat(M);
writeFileSync(
  join(out, `sub-${N}-${M}.wat`),
  `(module\n${types.join("\n")}\n(func $g (param (ref $t0)))\n(func (export "f") (param (ref $t${N}))\n${calls}))\n`,
);

const leb = (n: number) => { const o: number[] = []; do { let b = n & 0x7f; n = Math.floor(n / 128); if (n) b |= 0x80; o.push(b); } while (n); return o; };
const count = leb(K);
const memBody = new Uint8Array(count.length + 2 * K); // each memory: flags 0x00, min 0x00
memBody.set(count);
const exp = [0x01, 0x01, 0x6d, 0x02, 0x00]; // export "m" = memory 0
const sec = (id: number, b: Uint8Array | number[]) => [id, ...leb(b.length)];
const parts = [Uint8Array.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]), Uint8Array.from(sec(5, memBody)), memBody, Uint8Array.from([...sec(7, exp), ...exp])];
const total = parts.reduce((s, p) => s + p.length, 0);
const bytes = new Uint8Array(total);
let i = 0;
for (const p of parts) { bytes.set(p, i); i += p.length; }
writeFileSync(join(out, `mems-${K}.wasm`), bytes);
console.log(`sub-${N}-${M}.wat, mems-${K}.wasm`);
