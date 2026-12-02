// What decoding constant expressions while PARSING costs (review round 7, 2026-12-02): one element
// segment of N expression items `ref.null func` (flags 5, passive), the worst case for count — and
// N globals of `i32.const 0`. Times wazmrt's summary mode (decode + validate) on each, K runs, and prints
// the median wall time and the largest peak RSS Bun reports.
//
//   bun cmem/probes/const-expr-cost.ts <out-dir> <wazmrt> [N=10000000] [K=5]
//
// Compare two builds by running it once with each (`zig build -Doptimize=ReleaseSmall -p <dir>`).
import { mkdirSync, writeFileSync } from "node:fs";
const [out, exe, nArg, kArg] = process.argv.slice(2);
if (!out || !exe) { console.error("usage: bun const-expr-cost.ts <out-dir> <wazmrt> [N] [K]"); process.exit(2); }
const N = Number(nArg ?? 10_000_000), K = Number(kArg ?? 5);
mkdirSync(out, { recursive: true });
const leb = (n: number) => { const o: number[] = []; do { let b = n & 0x7f; n = Math.floor(n / 128); if (n) b |= 0x80; o.push(b); } while (n); return o; };
const sec = (id: number, payload: Uint8Array) => { const h = [id, ...leb(payload.length)]; const s = new Uint8Array(h.length + payload.length); s.set(h); s.set(payload, h.length); return s; };
const cat = (...parts: Uint8Array[]) => { const len = parts.reduce((s, p) => s + p.length, 0); const o = new Uint8Array(len); let at = 0; for (const p of parts) { o.set(p, at); at += p.length; } return o; };
const H = Uint8Array.from([0, 0x61, 0x73, 0x6d, 1, 0, 0, 0]);
// Element section: 1 segment, flags 5, reftype funcref, N items of `d0 70 0b`.
const items = new Uint8Array(N * 3); for (let i = 0; i < N; i++) items.set([0xd0, 0x70, 0x0b], i * 3);
const elem = sec(9, cat(Uint8Array.from([1, 5, 0x70, ...leb(N)]), items));
writeFileSync(`${out}/elem-${N}.wasm`, cat(H, elem));
// Global section: min(N, 1,000,000) immutable i32 globals of `41 00 0b` (the globals limit is 1,000,000).
const G = Math.min(N, 1_000_000);
const gl = new Uint8Array(G * 5); for (let i = 0; i < G; i++) gl.set([0x7f, 0x00, 0x41, 0x00, 0x0b], i * 5);
writeFileSync(`${out}/globals-${G}.wasm`, cat(H, sec(6, cat(Uint8Array.from(leb(G)), gl))));
for (const name of [`elem-${N}`, `globals-${G}`]) {
  const ms: number[] = []; let rss = 0; let ok = true;
  for (let k = 0; k < K; k++) {
    const t0 = performance.now();
    const r = Bun.spawnSync([exe, `${out}/${name}.wasm`], { stdout: "pipe", stderr: "pipe" });
    ms.push(performance.now() - t0);
    rss = Math.max(rss, r.resourceUsage?.maxRSS ?? 0);
    if (r.exitCode !== 0 || !/validation: OK/.test(r.stdout.toString())) ok = false;
  }
  ms.sort((x, y) => x - y);
  console.log(`${name}: median ${ms[Math.floor(K / 2)].toFixed(0)} ms (min ${ms[0].toFixed(0)}, max ${ms[K - 1].toFixed(0)}), peak RSS ${(rss / 1048576).toFixed(0)} MiB, validated ${ok}`);
}
