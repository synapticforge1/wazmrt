// C50 item 2 (2026-12-01): modules past wasmrt 3.0.0's decode count limits, to measure what each costs wazmrt.
//   bun cmem/probes/c50-limits.ts <out-dir>     then run `wazmrt <module>` on each and read its peak memory
// Results (wazmrt before the limits; 6 MB baseline): cmem/open-work.md § 2026-12-01, C50 item 2.
// Part 1: functions, imports, locals (wasmrt's three measurements).
import { writeFileSync } from "node:fs";
import { join } from "node:path";

const out = process.argv[2];
if (!out) throw new Error("usage: bun gen.ts <dir>");
const leb = (n: number) => { const o: number[] = []; do { let b = n & 0x7f; n = Math.floor(n / 128); if (n) b |= 0x80; o.push(b); } while (n); return o; };
const head = [0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00];
const sec = (id: number, body: Uint8Array | number[]) => {
  const b = body instanceof Uint8Array ? body : Uint8Array.from(body);
  return Uint8Array.from([id, ...leb(b.length), ...b]);
};
const cat = (...parts: Uint8Array[]) => {
  const n = parts.reduce((s, p) => s + p.length, 0);
  const o = new Uint8Array(n); let i = 0;
  for (const p of parts) { o.set(p, i); i += p.length; }
  return o;
};

// A: 5,000,000 functions of type () -> (), each body `00 0b`.
{
  const N = 5_000_000;
  const type = sec(1, [0x01, 0x60, 0x00, 0x00]);
  const fl = leb(N); const func = new Uint8Array(fl.length + N); func.set(fl); // N zero bytes = type 0
  const cl = leb(N); const code = new Uint8Array(cl.length + 3 * N); code.set(cl);
  for (let i = 0; i < N; i++) code.set([0x02, 0x00, 0x0b], cl.length + 3 * i);
  writeFileSync(join(out, "a-funcs.wasm"), cat(Uint8Array.from(head), type, sec(3, func), sec(10, code)));
}
// B: 100,000 imports of one type with 999 i32 params.
{
  const P = 999, N = 100_000;
  const t = [0x01, 0x60, ...leb(P), ...new Array(P).fill(0x7f), 0x00];
  const one = [0x01, 0x6d, 0x01, 0x66, 0x00, 0x00]; // "m" "f" func type 0
  const il = leb(N); const imp = new Uint8Array(il.length + one.length * N); imp.set(il);
  for (let i = 0; i < N; i++) imp.set(one, il.length + one.length * i);
  writeFileSync(join(out, "b-imports.wasm"), cat(Uint8Array.from(head), sec(1, t), sec(2, imp)));
}
// C: one function declaring 100,000,000 i32 locals in one run.
{
  const body = [0x01, ...leb(100_000_000), 0x7f, 0x0b];
  const code = [0x01, ...leb(body.length), ...body];
  writeFileSync(join(out, "c-locals.wasm"), cat(Uint8Array.from(head), sec(1, [0x01, 0x60, 0x00, 0x00]), sec(3, [0x01, 0x00]), sec(10, code)));
}

// Part 2: the other counts.

const vec = (n: number, item: number[]) => { const l = leb(n); const o = new Uint8Array(l.length + item.length * n); o.set(l); for (let i = 0; i < n; i++) o.set(item, l.length + item.length * i); return o; };
const raw = (a: number[]) => Uint8Array.from(a);
const w = (name: string, ...p: Uint8Array[]) => writeFileSync(join(out, name), cat(Uint8Array.from(head), ...p));

// types: 5,000,000 `() -> ()` (limit 1,000,000)
w("d-types.wasm", sec(1, vec(5_000_000, [0x60, 0x00, 0x00])));
// globals: 5,000,000 `i32 const 0` (limit 1,000,000)
w("e-globals.wasm", sec(6, vec(5_000_000, [0x7f, 0x00, 0x41, 0x00, 0x0b])));
// data segments: 1,000,000 passive, empty (limit 100,000); the data count section matches
w("f-data.wasm", sec(12, raw(leb(1_000_000))), sec(11, vec(1_000_000, [0x01, 0x00])));
// element segments: 1,000,000 passive funcref, empty (limit 100,000)
w("g-elems.wasm", sec(9, vec(1_000_000, [0x01, 0x00, 0x00])));
// one struct with 1,000,000 i32 fields (limit 10,000)
{
  const n = 1_000_000; const l = leb(n);
  const t = new Uint8Array(2 + l.length + 2 * n); t[0] = 0x01; t[1] = 0x5f; t.set(l, 2);
  for (let i = 0; i < n; i++) t.set([0x7f, 0x00], 2 + l.length + 2 * i);
  w("h-struct.wasm", sec(1, t));
}
// one func type with 1,000,000 i32 params (limit 1,000)
{
  const n = 1_000_000; const l = leb(n);
  const t = new Uint8Array(2 + l.length + n + 1); t[0] = 0x01; t[1] = 0x60; t.set(l, 2); t.fill(0x7f, 2 + l.length); t[t.length - 1] = 0x00;
  w("i-params.wasm", sec(1, t));
}
// one element segment with 10,000,001 funcref items (limit 10,000,000): passive, func indices 0
w("j-elemitems.wasm", sec(1, raw([0x01, 0x60, 0x00, 0x00])), sec(3, raw([0x01, 0x00])),
  sec(9, cat(raw([0x01, 0x01, 0x00]), vec(10_000_001, [0x00]))), sec(10, raw([0x01, 0x02, 0x00, 0x0b])));
console.log("ok");
