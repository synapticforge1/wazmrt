// The ZIG mutation runner (`tools/mutants.ts` is bun-test only): bun cmem/probes/zig-mutants.ts <repo> <list.json>
// list.json: [[name, file (repo-relative), from, to, (from2, to2, …)], ...]; each `from` must occur EXACTLY
// once — checked for every mutant before the baseline runs, which also proves no earlier mutant is left in
// the tree. Each mutant runs `zig build test` (local cache: C:\zig-cache\wazmrt) and the file is put back.
// ⚠️ Stopping it mid-run skips the put-back: copy the mutated files first and compare after.
// CAUGHT = no compile error and the test summary shows fewer passed than run (or a test step failed);
// SURVIVED = all tests passed; ERROR = a compile error (proves nothing).
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
const [repo, list] = process.argv.slice(2);
const mutants: string[][] = JSON.parse(readFileSync(list, "utf8"));
const env = { ...process.env, ZIG_LOCAL_CACHE_DIR: "C:\\zig-cache\\wazmrt" };
const count = (file: string, s: string) => readFileSync(join(repo, file), "utf8").split(s).length - 1;
// Up front: every mutant applies (and so no earlier mutant is left in the tree).
// A mutant may carry further [from, to] pairs after the first (applied together, same file).
const pairs = (m: string[]) => { const p: [string, string][] = []; for (let i = 2; i < m.length; i += 2) p.push([m[i], m[i + 1]]); return p; };
const missing = mutants.filter((m) => pairs(m).some(([from]) => count(m[1], from) !== 1));
if (missing.length) { for (const m of missing) console.log(`NOMATCH ${m[0]}`); process.exit(2); }
const run = () => {
  const p = Bun.spawnSync(["zig", "build", "test", "--summary", "all"], { cwd: repo, env, stdout: "pipe", stderr: "pipe" });
  return { out: p.stdout.toString() + p.stderr.toString(), code: p.exitCode };
};
const green = (r: { out: string; code: number | null }) => {
  // When every test step is CACHED, zig prints no "tests passed" count — the steps alone then decide.
  const m = r.out.match(/Build Summary: (\d+)\/(\d+) steps succeeded(?:; (\d+)\/(\d+) tests passed)?\s*$/m);
  return r.code === 0 && !!m && m[1] === m[2] && m[3] === m[4];
};
const base = run();
if (!green(base)) { console.log("BASELINE RED\n" + base.out.slice(-2000)); process.exit(2); }
let bad = 0;
for (const [name, file, from, to, ...extra] of mutants) {
  const path = join(repo, file);
  const orig = readFileSync(path, "utf8");
  let mutated = orig;
  for (const [f, t] of pairs([name, file, from, to, ...extra])) mutated = mutated.replace(f, () => t);
  writeFileSync(path, mutated);
  let r = { out: "", code: 0 as number | null };
  try { r = run(); } finally { writeFileSync(path, orig); }
  const compileErr = /\.zig:\d+:\d+: error:/.test(r.out);
  const v = compileErr ? "ERROR" : green(r) ? "SURVIVED" : "CAUGHT";
  if (v !== "CAUGHT") bad++;
  const why = (r.out.match(/^.*(expected|case at|panic).*$/m) ?? [""])[0].trim().slice(0, 140);
  console.log(`${v.padEnd(8)} ${name}  ${why}`);
  if (v === "ERROR") console.log("   " + r.out.split("\n").filter((l) => / error: /.test(l))[0]);
}
console.log(`not caught: ${bad} of ${mutants.length}`);
process.exit(bad ? 1 : 0);
