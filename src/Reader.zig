//! A zero-copy cursor over a WebAssembly binary. Bounds-checked reads and
//! LEB128 decoding, with no allocation — the fast, small core the rest of the
//! decoder builds on.

const std = @import("std");
const types = @import("types.zig");

const Reader = @This();

bytes: []const u8,
pos: usize = 0,
/// The absolute offset of `bytes[0]` in the module being decoded, so a refusal can name the byte
/// it happened at (letter C50 item 3, stage A). 0 for a reader over the whole module.
base: usize = 0,
/// Where the most recent read BEGAN: set by every public read, so a decoder that reads an item and
/// then refuses it is at the item's first byte (`errOffset`). 0 until the first read.
mark: usize = 0,

pub fn init(bytes: []const u8) Reader {
    return .{ .bytes = bytes };
}

/// A reader over a slice of the module that starts at absolute offset `base`.
pub fn initAt(bytes: []const u8, base: usize) Reader {
    return .{ .bytes = bytes, .base = base };
}

/// The absolute offset of the next byte this reader would read.
pub fn offset(self: Reader) usize {
    return self.base + self.pos;
}

/// The absolute offset a refusal names: where the reader's most recent read began — the
/// offending item's first byte, as wasm-tools reports (letter C50 item 3, stage A).
pub fn errOffset(self: Reader) usize {
    return self.base + self.mark;
}

pub fn remaining(self: Reader) usize {
    return self.bytes.len - self.pos;
}

pub fn atEnd(self: Reader) bool {
    return self.pos >= self.bytes.len;
}

pub fn readByte(self: *Reader) types.DecodeError!u8 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    return self.nextByte();
}

/// `readByte` without moving `mark`: the LEB128 readers' inner loop, so a refusal names the
/// encoding's FIRST byte, not its last.
fn nextByte(self: *Reader) types.DecodeError!u8 {
    // A LEB cut off by the end of its data names the byte it was MISSING, where wasm-tools names
    // it (review below-floor items, 2026-12-02: a memory count `0x80` at a section's end was named
    // at the count, one byte early). Other refusals keep naming the encoding's first byte.
    if (self.pos >= self.bytes.len) {
        self.mark = self.pos;
        return error.UnexpectedEof;
    }
    defer self.pos += 1;
    return self.bytes[self.pos];
}

/// Read the next byte without advancing (one-byte lookahead).
pub fn peekByte(self: *Reader) types.DecodeError!u8 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    if (self.pos >= self.bytes.len) return error.UnexpectedEof;
    return self.bytes[self.pos];
}

/// Borrow `n` bytes from the current position without copying.
pub fn readBytes(self: *Reader, n: usize) types.DecodeError![]const u8 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    if (self.remaining() < n) return error.UnexpectedEof;
    const slice = self.bytes[self.pos .. self.pos + n];
    self.pos += n;
    return slice;
}

/// How many entries of a `vec(…)` of `count` to ALLOCATE: never more than the bytes that remain,
/// since every entry takes at least one — so an untrusted count cannot force a large allocation —
/// while the entries are still READ one by one until one finds the data's end, where wasm-tools
/// names it (review 2026-12-02: `readVecLen` refused such a count at the count itself). A caller
/// that reaches index `vecCap(count)` has used every byte: `eofHere` is that entry's refusal.
pub fn vecCap(self: *const Reader, count: u64) usize {
    return @intCast(@min(count, self.remaining()));
}

/// The end-of-data refusal, named at the current position (where the next entry would begin).
pub fn eofHere(self: *Reader) types.DecodeError {
    self.mark = self.pos;
    return error.UnexpectedEof;
}

/// Read a `vec(…)` length and reject one larger than the bytes that remain:
/// every element needs ≥1 byte, so a larger count is malformed. Use this (not
/// `readVarU32`) whenever the count feeds an `alloc`, so a tiny module can't
/// force a huge allocation from an untrusted count (OOM amplification).
pub fn readVecLen(self: *Reader) types.DecodeError!u32 {
    const n = try self.readVarU32();
    if (n > self.remaining()) return error.UnexpectedEof;
    return n;
}

/// Read a fixed 32-bit little-endian integer (used for the format version).
pub fn readU32Le(self: *Reader) types.DecodeError!u32 {
    const b = try self.readBytes(4);
    return std.mem.readInt(u32, b[0..4], .little);
}

/// Read an unsigned LEB128 integer into a u32 (§5.2.2). Rejects over-long
/// encodings and values that don't fit in 32 bits (`LebOverflow`).
pub fn readVarU32(self: *Reader) types.DecodeError!u32 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    var result: u32 = 0;
    var shift: u5 = 0;
    while (true) {
        const byte = try self.nextByte();
        if (shift == 28) {
            // 5th byte: only 4 value bits fit, and there must be no 6th byte.
            if (byte >> 4 != 0) {
                self.mark = self.pos - 1; // C50 stage B: wasm-tools names the 5th byte, the one at fault
                return error.LebOverflow;
            }
            return result | (@as(u32, byte) << 28);
        }
        result |= @as(u32, byte & 0x7f) << shift;
        if (byte & 0x80 == 0) return result;
        shift += 7;
    }
}

/// Read an unsigned LEB128 integer into a u64 (§5.2.2) — for memory64 page
/// counts and 64-bit indices. Rejects over-long encodings / >64-bit values.
pub fn readVarU64(self: *Reader) types.DecodeError!u64 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    var result: u64 = 0;
    var shift: u7 = 0;
    while (true) {
        const byte = try self.nextByte();
        if (shift == 63) {
            // 10th byte: only 1 value bit fits, and there must be no 11th byte. Refused AT the 10th
            // byte, in u64's own words (review 2026-12-02: wasm-tools names "var_u64" there; it was
            // `LebOverflow`, worded var_u32, at the encoding's first byte).
            if (byte >> 1 != 0) {
                self.mark = self.pos - 1;
                return error.LebOverflow64;
            }
            return result | (@as(u64, byte & 0x01) << 63);
        }
        result |= @as(u64, byte & 0x7f) << @intCast(shift);
        if (byte & 0x80 == 0) return result;
        shift += 7;
    }
}

/// Read a signed LEB128 integer into an i32 (§5.2.2). Rejects over-long
/// encodings and values that don't sign-fit in 32 bits.
pub fn readVarI32(self: *Reader) types.DecodeError!i32 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    var result: u32 = 0;
    var shift: u5 = 0;
    while (true) {
        const byte = try self.nextByte();
        if (shift == 28) {
            // 5th byte: bits 4..6 must sign-extend bit 3 (value bit 31), no 6th byte. Refused AT this
            // byte, in var_i32's words (review round 7, measured on wasm-tools 1.263).
            const hi = byte & 0x78;
            if (byte & 0x80 != 0 or (hi != 0 and hi != 0x78)) {
                self.mark = self.pos - 1;
                return error.LebOverflowI32;
            }
            return @bitCast(result | (@as(u32, byte & 0x7f) << 28));
        }
        result |= @as(u32, byte & 0x7f) << shift;
        if (byte & 0x80 == 0) {
            if ((byte & 0x40) != 0) result |= ~@as(u32, 0) << (shift + 7); // sign-extend
            return @bitCast(result);
        }
        shift += 7;
    }
}

/// Read a signed LEB128 integer into an i64 (§5.2.2). Rejects over-long
/// encodings and values that don't sign-fit in 64 bits.
pub fn readVarI64(self: *Reader) types.DecodeError!i64 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    var result: u64 = 0;
    var shift: u6 = 0;
    while (true) {
        const byte = try self.nextByte();
        if (shift == 63) {
            // 10th byte: only bit 63 fits; bits 1..6 must sign-extend it, no 11th byte. Refused AT this
            // byte, in var_i64's words (review round 7).
            const v = byte & 0x7f;
            if (byte & 0x80 != 0 or (v != 0x00 and v != 0x7f)) {
                self.mark = self.pos - 1;
                return error.LebOverflowI64;
            }
            return @bitCast(result | (@as(u64, byte & 0x01) << 63));
        }
        result |= @as(u64, byte & 0x7f) << shift;
        if (byte & 0x80 == 0) {
            if ((byte & 0x40) != 0) result |= ~@as(u64, 0) << (shift + 7); // sign-extend
            return @bitCast(result);
        }
        shift += 7;
    }
}

/// Read a signed LEB128 constrained to `s33` — the encoding of block types
/// (§5.3.6) and heap types (GC). At most 5 bytes; value in [-2^32, 2^32-1].
/// Unlike `readVarI64`, this rejects both over-long (>5-byte) encodings AND
/// values outside the s33 range (`LebOverflow`) — bit 32 is the sign, so e.g.
/// `0x80 0x80 0x80 0x80 0x10` (2^32) is out of range, not a positive index.
pub fn readVarS33(self: *Reader) types.DecodeError!i64 {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    var result: u64 = 0;
    var shift: u6 = 0;
    while (true) {
        const byte = try self.nextByte();
        if (shift == 28) {
            // 5th byte: payload bit 4 (0x10) is value bit 32 = the sign; the higher
            // payload bits (0x60) must sign-extend it, and there is no 6th byte.
            // Refused AT this byte, in var_s33's words (review round 8, measured on wasm-tools 1.263).
            const sign = byte & 0x10;
            const hi = byte & 0x60;
            if (byte & 0x80 != 0 or (sign == 0 and hi != 0) or (sign != 0 and hi != 0x60)) {
                self.mark = self.pos - 1;
                return error.LebOverflowS33;
            }
            var r = result | (@as(u64, byte & 0x1f) << 28);
            if (sign != 0) r |= ~@as(u64, 0) << 33; // sign-extend bit 32
            return @bitCast(r);
        }
        result |= @as(u64, byte & 0x7f) << shift;
        if (byte & 0x80 == 0) {
            if ((byte & 0x40) != 0) result |= ~@as(u64, 0) << (shift + 7); // sign-extend
            return @bitCast(result);
        }
        shift += 7;
    }
}

/// Skip a LEB128-encoded integer, consuming bytes until the continuation bit
/// clears. `max_bytes` bounds the encoding length (5 for a 32-bit LEB, 10 for a
/// 64-bit LEB) so an over-long encoding is rejected as malformed, not spun on.
pub fn skipLeb(self: *Reader, max_bytes: usize) types.DecodeError!void {
    self.mark = self.pos; // an error names where this read began (`errOffset`)
    var n: usize = 0;
    while (true) {
        const byte = try self.nextByte();
        n += 1;
        if (byte & 0x80 == 0) break;
        if (n >= max_bytes) return error.LebOverflow;
    }
}

/// Read a fixed 32-bit little-endian float bit pattern (for `f32.const`).
pub fn readF32Bits(self: *Reader) types.DecodeError!u32 {
    const b = try self.readBytes(4);
    return std.mem.readInt(u32, b[0..4], .little);
}

/// Read a fixed 64-bit little-endian float bit pattern (for `f64.const`).
pub fn readF64Bits(self: *Reader) types.DecodeError!u64 {
    const b = try self.readBytes(8);
    return std.mem.readInt(u64, b[0..8], .little);
}

test "readVarI32 decodes negative values" {
    var r = Reader.init(&[_]u8{0x7f}); // -1
    try std.testing.expectEqual(@as(i32, -1), try r.readVarI32());
    var r2 = Reader.init(&[_]u8{ 0x80, 0x7f }); // -128
    try std.testing.expectEqual(@as(i32, -128), try r2.readVarI32());
}

test "readVarU32 decodes multi-byte values" {
    var r = Reader.init(&[_]u8{ 0xE5, 0x8E, 0x26 }); // 624485
    try std.testing.expectEqual(@as(u32, 624485), try r.readVarU32());
    try std.testing.expect(r.atEnd());
}

test "readBytes past end reports UnexpectedEof" {
    var r = Reader.init(&[_]u8{ 0x00, 0x01 });
    try std.testing.expectError(error.UnexpectedEof, r.readBytes(4));
}

test "readVarU32 accepts valid 5-byte, rejects over-long / too-large" {
    var ok = Reader.init(&[_]u8{ 0xff, 0xff, 0xff, 0xff, 0x0f }); // 0xFFFFFFFF
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), try ok.readVarU32());
    var pad = Reader.init(&[_]u8{ 0x80, 0x80, 0x80, 0x80, 0x00 }); // 0, padded to 5 bytes
    try std.testing.expectEqual(@as(u32, 0), try pad.readVarU32());
    var toolong = Reader.init(&[_]u8{ 0x80, 0x80, 0x80, 0x80, 0x80, 0x00 }); // 6 bytes
    try std.testing.expectError(error.LebOverflow, toolong.readVarU32());
    var toobig = Reader.init(&[_]u8{ 0xff, 0xff, 0xff, 0xff, 0x1f }); // 5th byte > 0x0f
    try std.testing.expectError(error.LebOverflow, toobig.readVarU32());
}

test "readVarI64 accepts valid 10-byte, rejects over-long / too-large" {
    var zero = Reader.init(&[_]u8{ 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00 });
    try std.testing.expectEqual(@as(i64, 0), try zero.readVarI64()); // 10-byte 0
    var neg = Reader.init(&[_]u8{ 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x7f });
    try std.testing.expectEqual(@as(i64, -1), try neg.readVarI64()); // 10-byte -1
    var toolong = Reader.init(&[_]u8{ 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00 });
    try std.testing.expectError(error.LebOverflowI64, toolong.readVarI64()); // 11 bytes (var_i64's own error since review round 7)
    var toobig = Reader.init(&[_]u8{ 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x40 });
    try std.testing.expectError(error.LebOverflowI64, toobig.readVarI64()); // 10th byte not sign-consistent
}
