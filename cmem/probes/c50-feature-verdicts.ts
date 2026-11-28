// C50 item 1 (wasmrt 3.0.0, 2026-11-24): write the three changed --features verdict cases and their
// controls as .wasm files into <out-dir>. Run each with `wazmrt --features all,-multi-memory` (a, b) or
// `all,-reference-types` (c) and with `wasm-tools validate --features ...`; results in cmem/open-work.md.
//   bun cmem/probes/c50-feature-verdicts.ts <out-dir>
import { writeFileSync } from "node:fs";
import { join } from "node:path";

const dir = process.argv[2];
if (!dir) { console.error("usage: bun cmem/probes/c50-feature-verdicts.ts <out-dir>"); process.exit(2); }
const leb = (n: number) => { const o: number[] = []; do { let b = n & 0x7f; n >>>= 7; if (n) b |= 0x80; o.push(b); } while (n); return o; };
const sec = (id: number, body: number[]) => [id, ...leb(body.length), ...body];
const vec = (items: number[][]) => [...leb(items.length), ...items.flat()];
const head = [0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00];

function mod(opts: { results: number[]; code: number[]; memory?: boolean; table?: boolean }) {
  const type = sec(1, vec([[0x60, 0x00, ...vec(opts.results.map((r) => [r]))]]));
  const func = sec(3, vec([[0x00]]));
  const table = opts.table ? sec(4, vec([[0x70, 0x00, 0x01]])) : [];
  const mem = opts.memory ? sec(5, vec([[0x00, 0x01]])) : [];
  const body = [0x00, ...opts.code, 0x0b];
  const code = sec(10, vec([[...leb(body.length), ...body]]));
  return new Uint8Array([...head, ...type, ...func, ...table, ...mem, ...code]);
}

const cases: Record<string, Uint8Array> = {
  // memory.size with the overlong index 80 00 (C50: refused when multi-memory is off)
  "a-memsize-overlong": mod({ results: [0x7f], memory: true, code: [0x3f, 0x80, 0x00] }),
  // control: memory.size with the single byte 00
  "a0-memsize-plain": mod({ results: [0x7f], memory: true, code: [0x3f, 0x00] }),
  // i32.load whose memarg sets the memory-index flag 0x40, memidx 0 (C50: refused when multi-memory is off)
  "b-load-memflag": mod({ results: [], memory: true, code: [0x41, 0x00, 0x28, 0x42, 0x00, 0x00, 0x1a] }),
  // control: i32.load with a plain memarg
  "b0-load-plain": mod({ results: [], memory: true, code: [0x41, 0x00, 0x28, 0x02, 0x00, 0x1a] }),
  // return_call_indirect with the overlong table index 80 00 (C50: ACCEPTED when reference-types is off)
  "c-rci-overlong": mod({ results: [], table: true, code: [0x41, 0x00, 0x13, 0x00, 0x80, 0x00] }),
  // control: call_indirect with the overlong table index (refused when reference-types is off, both runtimes)
  "c0-ci-overlong": mod({ results: [], table: true, code: [0x41, 0x00, 0x11, 0x00, 0x80, 0x00] }),
};
for (const [name, bytes] of Object.entries(cases)) writeFileSync(join(dir, `${name}.wasm`), bytes);
console.log(Object.keys(cases).join(" "));
