//! The process's standard streams, as `Io.File`s whose `nonblocking` flag says what the handle IS.
//!
//! 🔒 **Every stdin / stdout / stderr `Io.File` in wazmrt comes from here, never from `Io.File.stdout()`
//! and friends directly** (review round 7, 2026-12-02). On Windows, std's `stdout()` always sets
//! `nonblocking = false`, but a parent may hand the process a handle opened for ASYNCHRONOUS I/O —
//! Git Bash (MSYS) does, for every pipe (measured: `FileModeInformation` 0x0 there; 0x20, synchronous,
//! from PowerShell, cmd, Bun and for files). On such a handle a write that cannot finish at once (the
//! 64 KiB pipe buffer full) returns STATUS_PENDING, and std's synchronous path treats that as
//! `unreachable`: `wazmrt big.wasm | wc -l` panicked after ~69 KB in Git Bash. With the flag set, std
//! takes its asynchronous path and waits for the write — measured, all 200,000 lines of a test arrive.
//! POSIX is unchanged: std's own flag (O_NONBLOCK unset) is kept there.

const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;

pub fn stdin() Io.File {
    return judged(Io.File.stdin());
}

pub fn stdout() Io.File {
    return judged(Io.File.stdout());
}

pub fn stderr() Io.File {
    return judged(Io.File.stderr());
}

fn judged(f: Io.File) Io.File {
    var out = f;
    if (builtin.os.tag == .windows) out.flags.nonblocking = isAsynchronous(f.handle);
    return out;
}

/// True when the handle's file object was opened for asynchronous I/O (neither SYNCHRONOUS_ALERT nor
/// SYNCHRONOUS_NONALERT). Any failure to ask — no handle, a closed one — answers false: std's default.
fn isAsynchronous(h: std.os.windows.HANDLE) bool {
    const w = std.os.windows;
    var iosb: w.IO_STATUS_BLOCK = undefined;
    var mode: w.FILE.MODE = .{ .IO = .SYNCHRONOUS_NONALERT };
    const st = w.ntdll.NtQueryInformationFile(h, &iosb, &mode, @sizeOf(w.FILE.MODE), .Mode);
    return st == .SUCCESS and mode.IO == .ASYNCHRONOUS;
}

test "stdio: a synchronous file is not marked nonblocking, an asynchronous one is" {
    if (builtin.os.tag != .windows) return error.SkipZigTest;
    const w = std.os.windows;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    // A file std opens is synchronous: the flag stays false.
    const io = std.testing.io;
    const f = try tmp.dir.createFile(io, "s.txt", .{});
    defer f.close(io);
    try std.testing.expect(!isAsynchronous(f.handle));
    // A named pipe opened for OVERLAPPED I/O (as MSYS opens its pipes) is asynchronous.
    const k = struct {
        extern "kernel32" fn CreateNamedPipeW(name: [*:0]const u16, open: u32, mode: u32, max: u32, out: u32, in: u32, timeout: u32, sa: ?*anyopaque) callconv(.winapi) w.HANDLE;
        extern "kernel32" fn CloseHandle(h: w.HANDLE) callconv(.winapi) c_int;
    };
    const name = std.unicode.utf8ToUtf16LeStringLiteral("\\\\.\\pipe\\wazmrt-stdio-test");
    const server = k.CreateNamedPipeW(name, 0x00000001 | 0x40000000, 0, 1, 4096, 4096, 0, null); // INBOUND | FILE_FLAG_OVERLAPPED
    try std.testing.expect(server != w.INVALID_HANDLE_VALUE);
    defer _ = k.CloseHandle(server);
    try std.testing.expect(isAsynchronous(server));
    try std.testing.expect(judged(.{ .handle = server, .flags = .{ .nonblocking = false } }).flags.nonblocking);
}
