// C50 item 3, stage B (2026-12-01): a differential of decode REFUSALS, wazmrt against wasm-tools.
// Every seed is corrupted one byte at a time; each corrupted module runs through both tools, and the
// report groups wazmrt's error names with the wasm-tools messages (and offsets) seen for them.
//
//   bun cmem/probes/c50-words.ts <wazmrt.exe> <out-dir> <seed.wasm|.wat>...   (needs wasm-tools on PATH)
//
// The out-dir gets the corrupted modules (deleted at the end) and `report.tsv`: wazmrt's phase
// (decode / validate / ok), its error and offset, then wasm-tools' innermost message and offset.
// A `.wat` seed is assembled by wazmrt first. Positions: every byte of a seed up to 4 KiB, then 256
// spread over the rest; values: 0x00, 0xff, 0x80, 0x7f and the byte with its low bit flipped.
import { spawn, spawnSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { basename, join } from "node:path";

const [wazmrt, out, ...seeds] = process.argv.slice(2);
if (!wazmrt || !out || seeds.length === 0) {
  console.error("usage: bun c50-words.ts <wazmrt.exe> <out-dir> <seed>...");
  process.exit(2);
}
const tmp = join(out, "cases");
mkdirSync(tmp, { recursive: true });

function seedBytes(path: string): Uint8Array {
  if (!path.endsWith(".wat")) return readFileSync(path);
  const o = join(tmp, basename(path) + ".seed.wasm");
  const r = spawnSync(wazmrt, ["wat", path, "-o", o]);
  if (r.status !== 0) throw new Error(`cannot assemble ${path}: ${r.stdout}${r.stderr}`);
  return readFileSync(o);
}

type Case = { file: string; seed: string; pos: number; value: number };
const cases: Case[] = [];
for (const s of seeds) {
  const b = seedBytes(s);
  const positions: number[] = [];
  for (let i = 8; i < Math.min(b.length, 4096); i++) positions.push(i); // the header is checked by its own cases
  if (b.length > 4096) for (let k = 0; k < 256; k++) positions.push(4096 + Math.floor(((b.length - 4096) * k) / 256));
  for (const pos of positions) {
    for (const value of new Set([0x00, 0xff, 0x80, 0x7f, b[pos] ^ 1])) {
      if (value === b[pos]) continue;
      const c = Uint8Array.from(b);
      c[pos] = value;
      const file = join(tmp, `${cases.length}.wasm`);
      writeFileSync(file, c);
      cases.push({ file, seed: basename(s), pos, value });
    }
  }
}

function run(cmd: string, args: string[]): Promise<string> {
  return new Promise((resolve) => {
    const p = spawn(cmd, args);
    let s = "";
    p.stdout.on("data", (d) => (s += d));
    p.stderr.on("data", (d) => (s += d));
    p.on("close", () => resolve(s));
  });
}

function wazmrtResult(o: string): [string, string, string] {
  let m = o.match(/decode failed at offset (\d+): ([^\r\n]+)/);
  if (m) return ["decode", m[2], m[1]];
  // A validation failure may carry no offset (a constant expression: "validation: FAILED: <err>").
  m = o.match(/validation: FAILED(?: at offset (\d+))?(?: \(function \d+\))?: ([^\r\n]+)/);
  if (m) return ["validate", m[2], m[1] ?? ""];
  if (/validation: OK/.test(o)) return ["ok", "", ""];
  return ["other", o.trim().split(/\r?\n/).pop()!.slice(0, 80), ""];
}

function wasmToolsResult(o: string): [string, string] {
  // The innermost cause carries the decode message: "error: <msg> (at offset 0x..)" or "Caused by: ... 0: <msg> (at offset ...)".
  const lines = o.split(/\r?\n/).filter((l) => /\(at offset 0x[0-9a-f]+\)/.test(l));
  if (lines.length === 0) return [o.includes("error") ? o.split(/\r?\n/).find((l) => l.includes("error"))!.trim() : "ok", ""];
  const l = lines[lines.length - 1];
  const m = l.match(/^\s*(?:error:\s*|\d+:\s*)?(.*?)\s*\(at offset 0x([0-9a-f]+)\)/)!;
  return [m[1], String(parseInt(m[2], 16))];
}

const rows: string[] = ["seed\tpos\tvalue\twazmrt_phase\twazmrt_error\twazmrt_offset\twasm_tools_message\twasm_tools_offset"];
let next = 0;
async function worker() {
  while (next < cases.length) {
    const c = cases[next++];
    const [z, t] = await Promise.all([run(wazmrt, [c.file]), run("wasm-tools", ["validate", "--features", "all", c.file])]);
    const [phase, err, zoff] = wazmrtResult(z);
    const [msg, toff] = wasmToolsResult(t);
    rows.push([c.seed, c.pos, `0x${c.value.toString(16)}`, phase, err, zoff, msg, toff].join("\t"));
  }
}
await Promise.all(Array.from({ length: 8 }, worker));
writeFileSync(join(out, "report.tsv"), rows.join("\n") + "\n");
rmSync(tmp, { recursive: true, force: true });
console.log(`${cases.length} cases -> ${join(out, "report.tsv")}`);
