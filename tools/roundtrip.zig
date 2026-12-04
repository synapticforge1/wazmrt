//! roundtrip.zig — the assembler's ROUND-TRIP check over a corpus of `.wast` scripts (roadmap B-a).
//!
//! For every TEXT module in every script, `wat.roundTrip` assembles it while recording what the parser saw,
//! decodes the bytes with wazmrt's own decoder, and compares the two: a fact the parser recorded and the
//! decoded module lacks is one the emitter dropped. That failure is not a crash — a valid module, just not
//! the module the text described — which is why the conformance count, which only says modules BEHAVE,
//! does not see it. (wasmrt's emitter dropped four such facts, each found by accident.)
//!
//! Compared: top-level `(module …)` forms (and `module definition`), and the module inside
//! `assert_trap` / `assert_unlinkable`. Skipped: `binary` and `quote` modules (no text to compare), and the
//! modules of `assert_invalid` / `assert_malformed`, which are wrong on purpose. A module the assembler or
//! decoder REFUSES is counted, not compared: there are no bytes to compare.
//!
//! Usage: `roundtrip <dir of .wast>` (`zig build roundtrip -Dtestsuite=<dir>`). Exit 1 on any mismatch.
const std = @import("std");
const Io = std.Io;
const wazmrt = @import("wazmrt");
const Sexpr = wazmrt.sexpr.Sexpr;

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    var out_buf: [4096]u8 = undefined;
    var ow: Io.File.Writer = .initStreaming(.stdout(), io, &out_buf);
    const out = &ow.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    // No directory: guidance, and success — as `conformance` does, since `zig build conformance` (which runs
    // this too) is legal without one. A directory that yields NOTHING to compare is a failure (below).
    if (args.len < 2 or args[1].len == 0) {
        try out.print("roundtrip: no testsuite directory given (zig build roundtrip -Dtestsuite=<dir of .wast scripts>)\n", .{});
        return;
    }
    var dir = try Io.Dir.cwd().openDir(io, args[1], .{ .iterate = true });
    defer dir.close(io);
    var walker = try dir.walk(arena);
    defer walker.deinit();

    var files: usize = 0;
    var compared: usize = 0;
    var refused: usize = 0;
    var mismatched: usize = 0;
    var unreadable: usize = 0;
    while (try walker.next(io)) |ent| {
        if (ent.kind != .file or !std.mem.endsWith(u8, ent.basename, ".wast")) continue;
        files += 1;
        var fa = std.heap.ArenaAllocator.init(init.gpa);
        defer fa.deinit();
        const a = fa.allocator();
        // A script that cannot be read or parsed is NAMED and fails the run (review round 9, hardening): it
        // aborted the whole run unlocated, or was skipped without a word.
        const text = dir.readFileAlloc(io, ent.path, a, .limited(64 << 20)) catch |e| {
            unreadable += 1;
            try out.print("UNREADABLE {s}: {s}\n", .{ ent.path, @errorName(e) });
            continue;
        };
        const forms = wazmrt.sexpr.parseAll(a, text) catch |e| {
            unreadable += 1;
            try out.print("UNPARSABLE {s}: {s}\n", .{ ent.path, @errorName(e) });
            continue;
        };
        for (forms) |form| {
            const module = textModule(a, form) orelse continue;
            var ma = std.heap.ArenaAllocator.init(init.gpa);
            defer ma.deinit();
            const verdict = wazmrt.wat.roundTrip(ma.allocator(), module) catch {
                refused += 1;
                continue;
            };
            compared += 1;
            if (verdict) |why| {
                mismatched += 1;
                try out.print("MISMATCH {s}: {s}\n", .{ ent.path, why });
            }
        }
    }
    try out.print("roundtrip: {d} files ({d} unreadable), {d} text modules compared, {d} refused (not compared), {d} mismatched\n", .{ files, unreadable, compared, refused, mismatched });
    if (files == 0 or compared == 0) {
        try out.print("roundtrip: nothing was compared — a check that compared nothing has not passed\n", .{});
        return error.NothingCompared;
    }
    if (mismatched > 0) return error.RoundTripMismatch;
    if (unreadable > 0) return error.UnreadableScript;
}

/// The `(module …)` form to compare, for a script command that holds a VALID text module; null otherwise.
fn textModule(a: std.mem.Allocator, form: Sexpr) ?[]const Sexpr {
    const list = form.asList() orelse return null;
    if (list.len == 0) return null;
    const kw = list[0].asAtom() orelse return null;
    if (std.mem.eql(u8, kw, "assert_trap") or std.mem.eql(u8, kw, "assert_unlinkable")) {
        if (list.len < 2) return null;
        return textModule(a, list[1]);
    }
    if (!std.mem.eql(u8, kw, "module")) return null;
    var i: usize = 1;
    if (i < list.len) if (list[i].asAtom()) |k2| {
        if (std.mem.eql(u8, k2, "binary") or std.mem.eql(u8, k2, "quote") or std.mem.eql(u8, k2, "instance")) return null;
        if (std.mem.eql(u8, k2, "definition")) {
            // `(module definition $M …)` → `(module $M …)`: the same module, not instantiated.
            const rest = a.alloc(Sexpr, list.len - 1) catch return null;
            rest[0] = list[0];
            @memcpy(rest[1..], list[2..]);
            return textModule(a, .{ .list = rest });
        }
    };
    // `(module $id binary …)` / `(module $id quote …)`
    if (i < list.len and list[i].asAtom() != null and list[i].asAtom().?[0] == '$') i += 1;
    if (i < list.len) if (list[i].asAtom()) |k3| {
        if (std.mem.eql(u8, k3, "binary") or std.mem.eql(u8, k3, "quote")) return null;
    };
    return list;
}
