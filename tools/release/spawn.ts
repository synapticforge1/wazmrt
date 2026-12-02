// tools/release/spawn.ts — run a child so that its exit status survives Bun on Windows.
//
// 🔒 Review round 5, A1 (measured, Bun 1.4.4 on Windows 11): Bun reads only the LOW BYTE of a
// child's exit code — `spawnSync`, `spawn` and `Bun.spawn` alike report 256, 512 and 0xC0000100 as
// 0, a pass, and STATUS_CONTROL_C_EXIT (0xC000013A) as 58. PowerShell sees the true 256. So on
// Windows every child of these tools runs through `cmd.exe`, which reads the whole code and maps it
// to one Bun reads exactly:
//
//   0 → 0 · STATUS_CONTROL_C_EXIT → 130 · any other → 1
//
// and when `cmd.exe` ITSELF is ended by the Ctrl-C (before its mapping runs) Bun reads 58, which the
// mapping never produces — so 58 also means "interrupted". Elsewhere the child runs directly.
//
// "Missing" is never read from an exit code (round 7: a real exit of 9009 — cmd's "not recognized"
// — or 127 read as missing). On Windows the command is RESOLVED first, by `whichWin`, which searches
// PATH as cmd.exe does (entries split outside quotes, each folder with each PATHEXT extension in
// order; round 9 — `Bun.which` could not take an entry holding `;`), and cmd is handed that
// absolute path — so a same-named file in the current directory, which cmd would search first, is
// never the one run; unresolved, it is missing and nothing runs. Elsewhere, missing is ENOENT.
//
// An argument that would not reach the child EXACTLY is REFUSED, never quoted around (round 6,
// measured with a stub that prints its argv): `"` ends the quoting; `%` and `!` are expanded by
// cmd (`/v:on`); CR / LF end the line; a TRAILING backslash escapes the closing quote, so
// `C:\dir\` arrives as `C:\dir" next` (two arguments merged). Inside the quotes `( ) & | < > ^` arrive
// unchanged and are allowed (round 6: `Program Files (x86)` was refused for nothing). A line past
// cmd's limit is refused by name.

import { spawnSync } from "node:child_process";
import { lstatSync, statSync } from "node:fs";
import { win32 } from "node:path";

export const EXIT_INTERRUPTED = 130;
const CMD_UNSAFE = /["%!\r\n]|\\$/;
const CMD_MAX_LINE = 8000; // cmd.exe's limit is 8191 characters, the mapping included

/** An environment variable the child will inherit, found case-insensitively (Windows spells it `Path`). */
function envOf(env: Record<string, string | undefined>, name: string): string {
  // The first NON-EMPTY spelling (round 7: `{PATH: "", Path: "B"}` gave "").
  const key = Object.keys(env).find((k) => k.toUpperCase() === name && env[k]);
  return (key && env[key]) || "";
}

/** The PATH the child will inherit — read at run time (round 7: `Bun.which`'s default did not see a changed PATH). */
export function pathOf(env: Record<string, string | undefined>): string {
  return envOf(env, "PATH");
}

/**
 * 🔒 Round 11 (measured against cmd.exe): cmd does NOT read every PATH the same way on every
 * machine — the first entry's leading spaces and an empty first entry depend on the variable
 * `NoDefaultCurrentDirectoryInExePath` (set on some machines, unset on GitHub's runners), a quoted
 * empty entry `""` ENDS cmd's search, a folder written `D.` is found by cmd (Win32 drops the dot)
 * but not by Node, spaces in PATHEXT make cmd find nothing. No imitation of cmd can be right in
 * both modes, so the tools do not imitate it on those shapes: a PATH holding one is REFUSED by
 * name (`checkPath`). On every shape accepted, cmd reads PATH the same way in both modes — held by
 * a differential test that runs the real cmd.exe, with the variable set and unset.
 */
const PATH_ODD: [RegExp, string][] = [
  [/^[ \t]|[ \t]$/, "an entry with leading or trailing spaces or tabs"],
  // Any FOLDER of the entry, not only its last (review round 12, A1: `D.\bin` — cmd drops the dot
  // and runs D's program, the lookup did not; Win32 drops a trailing space the same way). Only the
  // folders `.` and `..` mean the same to both and are not refused.
  [/(^|[\\/])(?!\.{1,2}(?=[\\/]|$))[^\\/]*[. ](?=[\\/]|$)/, "a folder ending in `.` or a space (cmd drops it, Node does not)"],
];

/** Refuse a PATH (or PATHEXT) shape cmd.exe reads differently by machine or from Node; see `PATH_ODD`. */
export function checkPath(path: string, pathext: string): void {
  if ((path.match(/"/g)?.length ?? 0) % 2) throw new Error("PATH holds an unclosed double quote; cmd.exe reads the rest of PATH as one entry");
  const raw = rawEntries(path);
  if (raw.length > 1 && raw[0].trim() === "") throw new Error('PATH starts with an empty entry (";…"); cmd.exe reads that differently by machine — remove the leading ";"');
  for (const r of raw) {
    if (r !== "" && r.replaceAll('"', "") === "") throw new Error('PATH holds a quoted empty entry (""), which ENDS cmd.exe\'s search — remove it');
    for (const e of [r, r.replaceAll('"', "")])
      for (const [re, why] of PATH_ODD) if (e !== "" && re.test(e)) throw new Error(`PATH holds ${why}: ${JSON.stringify(r)} — cmd.exe reads it differently by machine; fix PATH`);
  }
  for (const e of extensions(pathext))
    if (!/^\.[^\s.;]+$/.test(e)) throw new Error(`PATHEXT holds ${JSON.stringify(e)}, not a plain ".EXT" — cmd.exe reads it differently; fix PATHEXT`);
}

/** PATH split on `;` outside double quotes, each entry as written (quotes kept). */
function rawEntries(path: string): string[] {
  const raw: string[] = [];
  let cur = "";
  let quoted = false;
  for (const ch of path) {
    if (ch === '"') quoted = !quoted;
    if (ch === ";" && !quoted) {
      raw.push(cur);
      cur = "";
      continue;
    }
    cur += ch;
  }
  raw.push(cur);
  return raw;
}

/**
 * A PATH's folders, split as cmd.exe splits an ACCEPTED path (see `checkPath`): on `;` outside
 * double quotes (`"C:\a;b"` is ONE folder), quotes dropped, empty entries skipped.
 */
export function splitPath(path: string): string[] {
  return rawEntries(path)
    .map((e) => e.replaceAll('"', ""))
    .filter((e) => e !== "");
}

/**
 * PATHEXT's extensions, in order. ONE trailing `;` is dropped: cmd.exe runs `.EXE;` as `.EXE`
 * (review round 12, B1 — it was refused as an empty extension). Any other empty entry is still
 * refused by `checkPath`.
 */
export function extensions(pathext: string): string[] {
  return (pathext.endsWith(";") ? pathext.slice(0, -1) : pathext).split(";");
}

/** Win32's MAX_PATH: cmd.exe's limit on a program's path, the terminating NUL included. */
const MAX_PATH = 260;

/** The PATHEXT cmd.exe uses when the variable is unset or empty. */
export const DEFAULT_PATHEXT = ".COM;.EXE;.BAT;.CMD";

/**
 * The file cmd.exe would run for `cmd`: a name with a folder is looked up where it says; a bare name
 * in each PATH folder in order, each with each PATHEXT extension in order (and as written first, if
 * it already has an extension). Null when there is none.
 */
export function whichWin(cmd: string, path: string, pathext = DEFAULT_PATHEXT): string | null {
  const bare = !/[\\/]/.test(cmd);
  checkPath(bare ? path : "", pathext); // a path given in full is not searched; its PATHEXT still counts
  const exts = extensions(pathext);
  const named = /\.[^.\\/]+$/.test(cmd);
  const candidates = (base: string) => (named ? [base, ...exts.map((e) => base + e)] : exts.map((e) => base + e));
  const isFile = (p: string) => {
    try {
      return statSync(p).isFile();
    } catch (err) {
      // An App Execution Alias (`…\WindowsApps\winget.exe`) is a reparse point `stat` may not
      // OPEN (access denied), yet cmd runs it (round 10, measured): a non-folder that `lstat` sees
      // counts — but not a DANGLING link (`stat`: not found), which cmd skips (round 11, measured).
      const code = (err as NodeJS.ErrnoException).code;
      if (code === "ENOENT" || code === "ENOTDIR") return false;
      try {
        return !lstatSync(p).isDirectory();
      } catch {
        return false;
      }
    }
  };
  const bases = bare ? splitPath(path).map((dir) => win32.join(dir, cmd)) : [cmd];
  for (const base of bases)
    for (const c of candidates(base))
      if (isFile(c)) {
        // cmd.exe neither finds nor runs a program whose path is MAX_PATH (260) characters or more
        // (review round 12, B3; measured: 259 runs, by path and by name; 260 does not, either way),
        // so a program found there would not be the one cmd runs — refused by name, never guessed.
        if (c.length >= MAX_PATH)
          throw new Error(`${cmd} is found at ${c}, a path of ${c.length} characters; cmd.exe cannot search for or run a program past ${MAX_PATH - 1} — move it to a shorter path`);
        return c;
      }
  return null;
}

/** What runs: `missing` when the command does not resolve (Windows) — then nothing may run. `exe`: on Windows, the program cmd.exe starts. */
export type Plan = { file: string; args: string[]; windowsVerbatimArguments: boolean; missing?: boolean; exe?: string };

export function plan(
  cmd: string,
  args: string[],
  platform: string = process.platform,
  comspec = process.env.ComSpec,
  resolve: (cmd: string) => string | null = (c) => whichWin(c, pathOf(process.env), envOf(process.env, "PATHEXT") || undefined),
): Plan {
  if (platform !== "win32") return { file: cmd, args, windowsVerbatimArguments: false };
  const exe = resolve(cmd);
  if (exe === null) return { file: cmd, args, windowsVerbatimArguments: true, missing: true };
  // 🔒 Round 7 (both RUN by the reviewer): a RELATIVE result (a `.` or relative PATH entry) is
  // resolved against THIS process's directory but would run in the child's — another file; and a
  // batch file (`.cmd` / `.bat`) runs INSIDE our cmd line, where its own `exit N` ends cmd before
  // the mapping, so a 256 reads as a pass again. Both refused; zig, git and bun are `.exe`.
  // `\dir\x.exe` counts as absolute to `isAbsolute` but is DRIVE-relative (round 8): refused too;
  // a UNC path (`\\server\…`) and a drive path pass.
  // Three leading separators is no UNC path either (round 9).
  if (!win32.isAbsolute(exe) || /^[\\/](?![\\/])/.test(exe) || /^[\\/]{3}/.test(exe))
    throw new Error(`${cmd} resolves to ${exe}, a relative path (a relative PATH entry); refusing to guess which file runs`);
  if (/\.(cmd|bat)$/i.test(exe)) throw new Error(`${cmd} resolves to the batch file ${exe}; its own \`exit\` would bypass the exit-code mapping — put the real .exe first on PATH`);
  // A name with an extension OUTSIDE PATHEXT (`z.ps1`, `x.txt`) is opened by its file association,
  // whose exit code is not the program's (round 10): only a PATHEXT program runs.
  const exts = extensions(envOf(process.env, "PATHEXT") || DEFAULT_PATHEXT).map((e) => e.trim().toUpperCase());
  if (!exts.includes(win32.extname(exe).toUpperCase()))
    throw new Error(`${cmd} resolves to ${exe}, which is not a program (its extension is not in PATHEXT)`);
  if (CMD_UNSAFE.test(exe)) throw new Error(`${cmd} resolves to ${exe}, whose path holds " % or !, which cmd.exe would change; install it on a path without them`);
  for (const a of args)
    if (CMD_UNSAFE.test(a))
      throw new Error(`cannot pass ${JSON.stringify(a)} to ${cmd} through cmd.exe unchanged: it holds " % ! a line break, or ends in a backslash`);
  const line = [exe, ...args].map((a) => `"${a}"`).join(" ");
  const map = "if !errorlevel!==-1073741510 (exit 130) else if not !errorlevel!==0 (exit 1)";
  const full = `"${line} & ${map}"`;
  if (full.length > CMD_MAX_LINE) throw new Error(`the command line for ${cmd} is ${full.length} characters; cmd.exe takes at most ${CMD_MAX_LINE} here`);
  return { file: comspec || "cmd.exe", args: ["/d", "/v:on", "/s", "/c", full], windowsVerbatimArguments: true, exe };
}

/** The child's status, as these tools read it: did it pass, was it interrupted? (Never "missing": see the header.) */
export function status(code: number | null, signal: string | null, platform: string = process.platform) {
  const interrupted = signal === "SIGINT" || code === EXIT_INTERRUPTED || (platform === "win32" && code === 58);
  return { ok: code === 0, interrupted };
}

// `out` is trimmed for convenience; `raw` is the stdout exactly as written, for comparing file
// CONTENTS (review round 3, B1: a trimmed comparison could not see whitespace at either end).
export type Result = { ok: boolean; out: string; err: string; missing?: boolean; interrupted?: boolean; raw?: string };
export type Run = (cmd: string, args: string[], inherit?: boolean) => Result;

/**
 * 🔒 How long a child may run (review 2026-12-01, HARD-1): a stalled network or a credential prompt
 * no one can see used to hang `bump.ts` / `push.ts` for ever. A git command gets 10 minutes, the
 * gate (`zig build test`) and anything else 60 — the time CI gives its whole `checks` job. A child
 * past its limit is ended and its step FAILS, so `bump.ts` restores its edits as for any failure.
 * (Measured through cmd.exe on Windows: the limit ends the run on time, piped or inherited.)
 */
export const TIME_LIMIT_MS: Record<string, number> = { git: 10 * 60_000, default: 60 * 60_000 };

/**
 * Windows: end (with their own children) the processes named `name` whose parent was `parentPid`.
 * False when that could not be done or confirmed — then the caller says so (re-review of HARD-1:
 * the message said "ended" even when PowerShell failed).
 */
function endChildren(parentPid: number, name: string): boolean {
  if (!/^[\w.+-]+$/.test(name)) return false; // only a plain file name goes into the query
  const ps = `try { $failed = 0; Get-CimInstance Win32_Process -ErrorAction Stop -Filter "ParentProcessId=${parentPid} AND Name='${name}'" | ForEach-Object { taskkill.exe /T /F /PID $_.ProcessId | Out-Null; if ($LASTEXITCODE -ne 0) { $failed = 1 } }; exit $failed } catch { exit 1 }`;
  const k = spawnSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", ps], { stdio: "ignore", timeout: 30_000 });
  return !k.error && k.status === 0;
}

/** The runner `bump.ts` and `push.ts` use: synchronous, through `plan`, read through `status`. */
export function runner(cwd: string, limits: Record<string, number> = TIME_LIMIT_MS): Run {
  return (cmd, args, inherit = false) => {
    const p = plan(cmd, args);
    if (p.missing) return { ok: false, out: "", err: `${cmd}: not found on PATH`, missing: true, interrupted: false, raw: "" };
    const timeout = limits[cmd] ?? limits.default;
    // A git child whose output is piped cannot show a prompt anyone could answer: it fails at once
    // instead of waiting for its limit (HARD-1). An inherited one (the push) may still prompt.
    const env = inherit ? process.env : { ...process.env, GIT_TERMINAL_PROMPT: "0" };
    const r = spawnSync(p.file, p.args, { cwd, env, encoding: "utf8", stdio: inherit ? "inherit" : "pipe", windowsVerbatimArguments: p.windowsVerbatimArguments, timeout });
    const s = status(r.status, r.signal);
    const code = (r.error as NodeJS.ErrnoException | undefined)?.code;
    const enoent = code === "ENOENT";
    // On Windows the process started is cmd.exe: its absence is not "<cmd> is missing" (round 6).
    if (enoent && p.windowsVerbatimArguments) throw new Error(`cannot start cmd.exe (${p.file}); check ComSpec`);
    if (code === "ETIMEDOUT") {
      // On Windows the limit ends cmd.exe, not the program cmd started, which ran on (measured: a
      // `bun -e` sleeper outlived its cmd and kept its folder locked). End that program's tree too,
      // found by its parent (cmd's pid) AND its name, so a reused pid cannot name another process.
      const ended = !p.exe || (r.pid !== undefined && endChildren(r.pid, win32.basename(p.exe)));
      const within = timeout >= 60_000 ? `${timeout / 60_000} minutes` : `${timeout} ms`;
      const stopped = ended ? "ended" : "cmd.exe was ended, but the program it started may still be running — check for it";
      const err = `${cmd} ${args.join(" ")}: did not finish within ${within}; ${stopped}`;
      return { ok: false, out: (r.stdout ?? "").trim(), err, missing: false, interrupted: false, raw: r.stdout ?? "" };
    }
    return { ok: s.ok && !r.error, out: (r.stdout ?? "").trim(), err: (r.stderr ?? "").trim(), missing: enoent, interrupted: s.interrupted, raw: r.stdout ?? "" };
  };
}
