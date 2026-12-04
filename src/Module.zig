//! A decoded WebAssembly module.
//!
//! Pipeline stage 1 (decode): validate the header, index the top-level
//! sections, and decode the type / import / function / table / memory / global
//! / export sections. Every import and export is resolved to its full
//! `Extern` type, so the wasm-c-api layer can hand back complete
//! `wasm_importtype_t` / `wasm_exporttype_t` objects. Validation,
//! instantiation, and execution are later stages that build on this type.
//!
//! **Ownership:** everything a `Module` exposes is owned by an internal arena,
//! so a decoded module remains valid after the input `bytes` are freed (names
//! are copied in). Release with `deinit`.

const std = @import("std");
const types = @import("types.zig");
const Reader = @import("Reader.zig");
const opcode = @import("opcode.zig");
const validate = @import("validate.zig");

const Module = @This();

/// A top-level section, indexed by id and payload location (metadata only —
/// `offset`/`size` must not be used to index the input after decode).
pub const Section = struct {
    id: types.SectionId,
    offset: usize,
    size: usize,
};

/// A function signature from the type section (§5.3.3).
pub const FuncType = struct {
    params: []const types.ValType,
    results: []const types.ValType,
};

/// A struct/array field's storage type (GC, §5.3.6). Packed `i8`/`i16` store
/// narrow and widen on read (`*.get_s` sign-extends, `*.get_u` zero-extends);
/// an unpacked field holds an ordinary value type.
pub const StorageType = union(enum) {
    val: types.ValType,
    i8, // packed
    i16, // packed

    /// The value type this field projects onto the operand stack (packed → i32).
    pub fn unpacked(self: StorageType) types.ValType {
        return switch (self) {
            .val => |v| v,
            .i8, .i16 => .i32,
        };
    }
    pub fn isPacked(self: StorageType) bool {
        return self != .val;
    }
};

/// A struct field / array element type (GC): storage type + mutability.
pub const FieldType = struct { storage: StorageType, mutable: bool };

/// The composite-type kind of a type-section entry (GC). Determined by the
/// leading composite-type byte, so it can be pre-scanned before fields (which
/// may forward-reference later types in a rec group) are decoded.
pub const CompKind = enum { func, @"struct", array };

/// A composite type from the type section (§5.3): a function signature, a struct
/// (a vector of fields), or an array (a single element field). Rec/sub wrappers
/// are decoded structurally; the declared supertype (if any) is kept for later
/// cast/subtyping support.
pub const CompType = union(enum) {
    func: FuncType,
    @"struct": []const FieldType,
    array: FieldType,

    pub fn kind(self: CompType) CompKind {
        return switch (self) {
            .func => .func,
            .@"struct" => .@"struct",
            .array => .array,
        };
    }
};

/// Resizable-range limits shared by tables and memories (§5.3.7). `shared`
/// (threads proposal) applies only to memories and backs atomic `wait`/`notify`.
/// `is64` (memory64 proposal) makes a memory's addresses (and `memory.size`/`grow`)
/// i64, and a TABLE's indices i64 (table64, part of the same proposal).
/// ⚠️ Corrected 2026-10-23: this comment said both were "always false for tables",
/// and `features.zig` trusted it, so a 64-bit table was never gated on memory64.
///
/// `min`/`max` are PAGE counts. A 64-bit memory may declare up to 2^48 pages, so
/// the counts are kept as u64 (a 32-bit memory still fits ≤ 2^16).
pub const Limits = struct {
    min: u64,
    max: ?u64,
    shared: bool = false,
    is64: bool = false,
    /// log2 of the memory's PAGE SIZE (custom-page-sizes proposal). Only 0 (1-byte pages) and
    /// 16 (the standard 64 KiB) are valid; `validate` rejects everything else.
    ///
    /// ⚠️ **Defaulted to 16 deliberately, and this is the one place a default is right:** every
    /// existing construction site — tables, imports, the assembler, the spectest stubs, dozens of
    /// tests — means "the standard page size", and making them all say so would be noise that
    /// obscures the handful of sites that genuinely vary. Contrast the FEATURE-SET rule, where a
    /// defaulted policy is a policy nobody reviewed: this is a fact about wasm, not a policy.
    ///
    /// 🔑 **It is always 16 for TABLES** — a table has no page size — and `readTableType` rejects
    /// the flag bit outright rather than ignoring it.
    page_size_log2: u8 = 16,

    /// Bytes per page. Kept as a method so no caller re-derives `1 << log2` and gets the shift
    /// width wrong; returns u64 because `pageSize() * min` must be computed in 64 bits.
    pub fn pageSize(self: Limits) u64 {
        return @as(u64, 1) << @intCast(self.page_size_log2);
    }
};

/// `init_expr` is the table's explicit initializer (§5.5.6's `0x40 0x00 tt e`
/// form, function-references): every slot starts as that value instead of null.
/// Null for the plain form and for every imported table. A table whose element
/// type is NON-NULLABLE has no null to start from, so this is the only way to
/// declare one.
pub const TableType = struct {
    element: types.ValType,
    limits: Limits,
    init_expr: ?[]const u8 = null,

    /// What makes this table type's LIMITS invalid, in wasm-tools' order: min above max, then a
    /// 32-bit table past 0xffffffff entries. ONE definition, used by validation and at decode (review
    /// 2026-12-02: the sibling of `MemoryType.fault`, found by the round-6 basic re-reviewer).
    pub const Fault = enum { min_over_max, too_large };

    pub fn fault(tt: TableType) ?Fault {
        const l = tt.limits;
        if (l.max) |mx| if (l.min > mx) return .min_over_max;
        if (!l.is64 and (l.min > 0xffff_ffff or (if (l.max) |mx| mx > 0xffff_ffff else false))) return .too_large;
        return null;
    }
};
pub const MemoryType = struct {
    limits: Limits,

    /// What makes this memory type invalid, if anything, in the order wasm-tools judges it
    /// (measured, wasm-tools 1.263 `-f all`): min above max, then a page size that is neither 1 nor
    /// 65536, then a size past the index space, then `shared` without a maximum. ONE definition,
    /// used by validation (all memories) and at decode for the 101st imported memory, where the
    /// type's fault comes before the count's (contract v46; review below-floor items, 2026-12-02).
    pub const Fault = enum { min_over_max, page_size, too_large, shared_without_max };

    pub fn fault(mt: MemoryType) ?Fault {
        const l = mt.limits;
        if (l.max) |mx| if (l.min > mx) return .min_over_max;
        // custom-page-sizes: log2 of the page size is 0 or 16 — NOT any power of two (the encoding
        // is already a log2, so every value would pass that test).
        if (l.page_size_log2 != 0 and l.page_size_log2 != 16) return .page_size;
        if (l.min > mt.maxPages() or (if (l.max) |mx| mx > mt.maxPages() else false)) return .too_large;
        if (l.shared and l.max == null) return .shared_without_max;
        return null;
    }

    /// The most pages the memory's index space can address: 2^addr_bits / page size, and never
    /// above 2^addr_bits − 1 — wasm-tools' numbers (0x10000 65536-byte pages for a 32-bit memory,
    /// 0xffffffff 1-byte pages, 0x1000000000000 for memory64), saturating where 2^64 does not fit.
    pub fn maxPages(mt: MemoryType) u64 {
        const addr_bits: u16 = if (mt.limits.is64) 64 else 32;
        const shift: u16 = addr_bits - mt.limits.page_size_log2;
        const by_pages: u64 = if (shift >= 64) std.math.maxInt(u64) else @as(u64, 1) << @intCast(shift);
        const by_addr: u64 = if (addr_bits >= 64) std.math.maxInt(u64) else (@as(u64, 1) << @intCast(addr_bits)) - 1;
        return @min(by_pages, by_addr);
    }
};
pub const GlobalType = struct { content: types.ValType, mutable: bool };

/// The resolved type of an import or export.
pub const Extern = union(enum) {
    func: FuncType,
    table: TableType,
    memory: MemoryType,
    global: GlobalType,
    /// An imported exception tag (EH proposal): its type is a function type
    /// whose params are the exception's value types.
    tag: FuncType,

    pub fn kind(self: Extern) types.ExternKind {
        return switch (self) {
            .func => .func,
            .table => .table,
            .memory => .memory,
            .global => .global,
            .tag => .tag,
        };
    }
};

pub const Import = struct {
    module: []const u8,
    name: []const u8,
    type: Extern,
    /// The TYPE INDEX this import declared, for a `func` or `tag` import; null
    /// for table/memory/global (which spell their type inline, not by index).
    ///
    /// `Extern.func` keeps only the expanded signature, and a signature is not an
    /// identity: `(ref $t)` inside it carries a MODULE-LOCAL index, so comparing
    /// two modules' signatures compares numbers that mean different things in
    /// each. Link-time matching needs the index to reach the rec group, the
    /// supertype chain and the finality flag — everything that makes two types
    /// the same type (§4.5.3). See `typematch.zig`.
    type_index: ?u32 = null,
    /// custom-descriptors: this FUNC import demanded an EXACT type (descriptor
    /// kind `0x20`), so a subtype of `type_index` does not satisfy it — the link
    /// needs type equality. False for every other import kind.
    exact: bool = false,
};

pub const Export = struct {
    name: []const u8,
    /// Index into the module's combined space for its kind (§5.5.10).
    index: u32,
    type: Extern,
};

/// A data segment (§5.5.14). Active segments initialize linear memory at an
/// offset given by a constant expression; passive segments are copied
/// explicitly by `memory.init` (bulk-memory, not run yet). `offset_expr` and
/// `bytes` are arena-owned copies.
pub const DataSegment = struct {
    active: bool,
    mem_index: u32,
    /// Raw constant-expression bytes (including the terminating `end`); empty
    /// for passive segments.
    offset_expr: []const u8,
    bytes: []const u8,
};

/// An element segment (§5.5.12). Two element forms are supported: a plain
/// function-index list (`funcs`) or a vector of const-expressions (`exprs`,
/// each producing a reference); exactly one is non-empty. `offset_expr` is
/// arena-owned and only meaningful for active segments.
pub const Element = struct {
    pub const Mode = enum { active, passive, declarative };
    mode: Mode,
    table_index: u32,
    offset_expr: []const u8,
    funcs: []const u32,
    exprs: []const []const u8,
    /// The reference type of the elements (funcref for the func-index form).
    elem_type: types.ValType,
};

/// A run of consecutive locals of the same type, as encoded in a code entry
/// (§5.4.5). The binary groups locals by type with a repeat count.
pub const Local = struct { count: u32, type: types.ValType };

/// A defined function's body from the code section (§5.5.13): its declared
/// locals and the raw instruction bytes (including the terminating `end`).
/// Instructions are not decoded here — that happens with validation/execution,
/// which choose the internal representation. `body` is arena-owned.
pub const Code = struct {
    locals: []const Local,
    body: []const u8,
    /// Absolute byte offset of `body` within the original module binary. The
    /// bytes themselves are copied out (the input may be freed), so this is the
    /// only way back to a position in the file — it's what lets a trap report
    /// `wasm_frame_module_offset` truthfully.
    body_offset: u32 = 0,

    /// Total number of declared locals (excludes parameters).
    pub fn localCount(self: Code) u64 {
        var n: u64 = 0;
        for (self.locals) |l| n += l.count;
        return n;
    }
};

/// Owns all decoded data. `arena.allocator()` is used only during `decode`, so
/// moving the arena into the returned `Module` is safe.
arena: std.heap.ArenaAllocator,
version: u32,
sections: []const Section,
/// The type index space (§5.3): func / struct / array composite types, in
/// declaration order (rec groups flattened into consecutive indices).
comp_types: []const CompType,
/// Declared supertype of each type index (GC sub types), or null.
///
/// **LIVE — do not remove.** Read by `isSubtype`'s supertype-chain walk, which
/// `ref.cast`/`br_on_cast`/operand matching all depend on. (This said "kept for
/// future `ref.cast`; unused by the current slice" until 2026-07-21, long after
/// GC P3 shipped — dead-code bait that could have cost a live field.)
supertypes: []const ?u32,
/// Whether each type index is FINAL — closed to extension. True for a bare
/// composite type (shorthand for `sub final`) and for an explicit `0x4f`; false
/// only for `0x50`. Parallel to `comp_types`.
type_finals: []const bool,
/// custom-descriptors: the type index named by each type's `(descriptor $d)`
/// clause (`0x4d`), or null. `$d` is the struct that DESCRIBES this one, and it
/// sits LATER in the same rec group. Parallel to `comp_types`.
///
/// 🔒 A descriptor link is part of the TYPE, not an annotation on it: two
/// structurally identical structs with different descriptors are different
/// types, so `canonicalizeTypes`, `interp.groupKey` and `typematch.eqMember`
/// all fold both of these arrays into their keys.
descriptors: []const ?u32,
/// custom-descriptors: the type index named by each type's `(describes $s)`
/// clause (`0x4c`), or null — the inverse of `descriptors`, pointing at an
/// EARLIER member of the same rec group. Both directions are recorded because
/// canonicalisation runs before validation has established that they agree.
describes: []const ?u32,
/// Canonical identity per type index: equal ids mean the same type. See
/// `canonOf` / `isSubtype`. **Module-local** — two modules' ids are not
/// comparable; crossing that boundary is `typematch.zig`'s job.
canon: []const u32,
/// First type index of the rec group each type index belongs to, and the group's
/// length. A standalone `(type …)` is recorded as a group of one.
///
/// Rec groups are the UNIT OF TYPE IDENTITY under iso-recursive typing (§3.3.10):
/// two types are the same only if they sit at the same position in equivalent
/// groups. Flattening groups into consecutive indices loses that, so it is kept
/// here — `canonicalizeTypes` needs it, and so does cross-module matching.
rec_start: []const u32,
rec_len: []const u32,
/// Type index of each function in the function index space (imports first, then
/// defined), and likewise for tags. Parallel to the spaces `funcType`/`tagType`
/// walk.
func_type_indices: []const u32,
tag_type_indices: []const u32,
/// Type index of each *defined* function (function section), in order.
functions: []const u32,
/// Type index of each exception tag (tag section §5.5.14, EH proposal). Each
/// names a function type whose params are the exception's value types (results
/// must be empty). Imported tags are not yet in this space (defined tags only).
tags: []const u32,
imports: []const Import,
exports: []const Export,
/// Body of each defined function (code section), positionally matching
/// `functions`. May be empty if the module has no code section.
code: []const Code,
/// Segment count from the data-count section (§5.5.16), or null if the module
/// has no such section.
///
/// The VALUE is redundant — `decode` already checks it equals `data.len` — but
/// the PRESENCE is not: §5.5.16 makes the section mandatory for any module whose
/// code uses `memory.init`/`data.drop`, so that a streaming decoder knows the
/// segment count before it reaches the code section. `validate` needs to tell
/// "absent" from "present and 0", which `data.len` alone cannot.
data_count: ?u32,
/// The global index space (imported globals first, then defined), for
/// resolving `global.get`/`global.set` during validation.
globals: []const GlobalType,
/// Init const-expr bytes for each *defined* global (positionally the tail of
/// `globals`, after imported globals), for evaluating initial values.
global_inits: []const []const u8,
/// The memory index space (imported memories first, then defined). MVP allows
/// at most one; kept as a slice for uniformity.
memories: []const MemoryType,
/// The table index space (imported tables first, then defined).
tables: []const TableType,
/// Data segments (data section), for initializing linear memory.
data: []const DataSegment,
/// Element segments (element section), for initializing tables.
elements: []const Element,
/// The start function's index (start section §5.5.11), run at instantiation.
start: ?u32,
/// Raw `vec(nameassoc)` payload of the name section's function-name subsection
/// (§7.4.2), arena-owned, or null when the module carries no names (a stripped
/// or release build). Read it through `funcName` — it is only consulted when
/// reporting a trap.
func_names: ?[]const u8 = null,

pub const Error = types.DecodeError || std.mem.Allocator.Error;

/// 🔒 **Implementation limits, checked at DECODE before the storage they bound is allocated**
/// (letter C50 item 2; contract v44). wasmrt 3.0.0's numbers, which are wasmtime's; a count EQUAL
/// to its limit is accepted. Each was measured in wazmrt first (`cmem/probes/c50-limits.ts`):
/// without them, memory grew 5–83 times the module's size. Functions, tables, globals and tags
/// count their WHOLE index space, imports included. Contract v46 (letter C62) adds 100 memories and
/// subtype depth 63. Not enforced, as on wasmrt: names, supertype count, typed-select and `br_table` counts.
/// Add one import's or export's share to the running effective type size, refused at the ENTRY that
/// takes it to `decode_limits.effective_type_size` or more — where wasmtime names it (review BASIC-2;
/// measured: the 1,000th of 1,000 imports, the 500th export after 500 imports).
fn addTypeSize(d: *Decoder, entry_at: usize, t: Extern) Error!void {
    d.type_size += externTypeSize(t);
    if (d.type_size >= decode_limits.effective_type_size) return failAt(d, entry_at, error.EffectiveTypeSizeTooLarge);
}

/// One import's or export's share of the effective type size (`decode_limits.effective_type_size`).
fn externTypeSize(t: Extern) usize {
    return switch (t) {
        .func, .tag => |ft| 2 + ft.params.len + ft.results.len,
        else => 1,
    };
}

pub const decode_limits = struct {
    pub const types: usize = 1_000_000;
    pub const functions: usize = 1_000_000;
    pub const imports: usize = 1_000_000;
    pub const exports: usize = 1_000_000;
    pub const globals: usize = 1_000_000;
    pub const tags: usize = 1_000_000;
    pub const tables: usize = 100_000;
    /// Contract v46 (letter C62, agreed by wasmrt 2026-12-01): memories, imports included, and the
    /// depth of a subtype chain (a type with no supertype has depth 0).
    pub const memories: usize = 100;
    pub const subtype_depth: usize = 63;
    /// wasm-tools parses at most this many supertypes per sub type (measured: 5 parse, 6 do not).
    pub const supertypes: usize = 5;
    pub const element_segments: usize = 100_000;
    pub const data_segments: usize = 100_000;
    pub const params: usize = 1_000;
    pub const results: usize = 1_000;
    pub const struct_fields: usize = 10_000;
    pub const catches: usize = opcode.max_try_table_catches;
    pub const function_body_bytes: usize = 7_654_321;
    pub const element_items: usize = 10_000_000;
    pub const effective_type_size: usize = 1_000_000;
};

/// Working state threaded through the section decoders, accumulating the
/// per-kind index spaces (imported entries first, then defined) needed to
/// resolve export indices.
const Decoder = struct {
    /// Where the innermost reader that refused stood (`Diagnostic`); set by an `errdefer` at each level.
    err_at: *?usize,
    /// What the refusal's message names (C50 stage B): the section, and a number where needed.
    note: *Diagnostic,
    /// The function section's count, and whether a code section was read (C50 stage C).
    defined_funcs: u32 = 0,
    seen_code: bool = false,
    /// The running effective type size of the imports and exports (the module counts 1; review BASIC-2).
    type_size: usize = 1,
    a: std.mem.Allocator,
    comp_types: []const CompType = &.{},
    supertypes: []const ?u32 = &.{},
    type_finals: []const bool = &.{},
    descriptors: []const ?u32 = &.{},
    describes: []const ?u32 = &.{},
    canon: []const u32 = &.{},
    rec_start: []const u32 = &.{},
    rec_len: []const u32 = &.{},
    /// Composite kind of each type index, pre-scanned before bodies are decoded
    /// so a `(ref $t)` value type can collapse to the right family (func /
    /// struct / array) even when `$t` is a forward reference in a rec group.
    type_kinds: []const CompKind = &.{},
    func_space: std.ArrayList(FuncType) = .empty,
    /// Type INDEX of each function in `func_space`, positionally parallel to it —
    /// the identity `func_space`'s expanded signatures throw away.
    func_type_space: std.ArrayList(u32) = .empty,
    /// Type index of each tag in `tag_space`, positionally parallel to it.
    tag_type_space: std.ArrayList(u32) = .empty,
    table_space: std.ArrayList(TableType) = .empty,
    mem_space: std.ArrayList(MemoryType) = .empty,
    global_space: std.ArrayList(GlobalType) = .empty,
    /// Exception-tag index space (imported tags first, then defined), each as its
    /// signature — so an exported tag resolves its type (EH proposal).
    tag_space: std.ArrayList(FuncType) = .empty,
    global_init_space: std.ArrayList([]const u8) = .empty,
};

/// Where a decode refusal happened (letter C50 item 3, stage A): the ABSOLUTE byte offset in the
/// module of the reader that refused, the innermost one when readers nest (a code entry inside the
/// code section). A refusal after the last section (the data count, the effective type size) is at
/// the module's end. The error itself is unchanged; this travels beside it.
pub const Diagnostic = struct {
    offset: usize = 0,
    /// The section the refusal is in (null: the header, or after the last section).
    section: ?types.SectionId = null,
    /// What the message names, when the bytes at `offset` cannot say (C50 stage B), and its number.
    what: What = .none,
    value: u64 = 0,

    /// wasmtime's words for refusal `err` of module `bytes`, written into `buf` (C50 item 3, stage B).
    /// Each wording was read from `wasm-tools validate` 1.263 on the same bytes; a refusal with no
    /// wording of its own falls back to its error name.
    pub fn words(self: Diagnostic, err: anyerror, bytes: []const u8, buf: []u8) []const u8 {
        return refusalWords(self, err, bytes, buf) catch @errorName(err);
    }
};

/// What a refusal's message names when the bytes at its offset cannot say (`Diagnostic.what`).
pub const What = enum { none, section_id, type_index, not_func_type, export_func, export_table, export_memory, export_global, export_tag, subtype_depth, memory_fault, table_fault, subtype_fault, import_kind, data_flags, const_expr };

/// A table's element type (the table section, or a table import: kind 0x01 just before) or an
/// element segment's type: where ONLY a reference type may stand.
fn refOnlyContext(dg: Diagnostic, bytes: []const u8) bool {
    return dg.section == .table or dg.section == .element or
        (dg.section == .import and dg.what == .import_kind and dg.value == 0x01) or
        (dg.section == .import and dg.offset >= 1 and dg.offset - 1 < bytes.len and bytes[dg.offset - 1] == 0x01);
}

fn refusalWords(dg: Diagnostic, err: anyerror, bytes: []const u8, buf: []u8) ![]const u8 {
    const at: ?u8 = if (dg.offset < bytes.len) bytes[dg.offset] else null;
    const p = std.fmt.bufPrint;
    // 🔒 A fault INSIDE a constant expression is an instruction's, worded as bodies word it — not by the
    // section the expression sits in (review round 8: a bad block type in an element offset read "malformed
    // reference type", `ref.test`'s bad heap type in a global "invalid value type", and `atomic.fence`'s
    // reserved byte "malformed global flags" / "invalid flags byte in element segment" / `MalformedFlag`).
    // `0x62` where a value type stands keeps wasm-tools' own words for it.
    if (dg.what == .const_expr and !(err == error.BadValType and at == 0x62))
        if (validate.FailureSite.bodyDecodeWords(err, at, buf)) |w| return w;
    return switch (err) {
        error.UnexpectedEof => "unexpected end-of-file",
        error.InvalidUtf8 => "malformed UTF-8 encoding",
        error.SectionOrder => "section out of order",
        error.BadMagic => "magic header not detected: bad magic number",
        error.UnsupportedVersion => blk: {
            if (dg.offset + 4 > bytes.len) break :blk "unknown binary version";
            const v = std.mem.readInt(u32, bytes[dg.offset..][0..4], .little);
            var hex: [12]u8 = undefined;
            break :blk try p(buf, "unknown binary version: {s:>10}", .{try p(&hex, "0x{x}", .{v})});
        },
        error.InvalidSectionId => if (dg.what == .section_id)
            try p(buf, "malformed section id: {d}", .{dg.value})
        else
            "malformed section id",
        error.SectionSizeMismatch => if (dg.section) |s| switch (s) {
            .start => "unexpected content in the start section",
            .data_count => "unexpected content in the data count section",
            // The code section's own words for it (measured).
            .code => "trailing bytes at end of section",
            else => "section size mismatch: unexpected data at the end of the section",
        } else "section size mismatch: unexpected data at the end of the section",
        error.LebOverflow => if (at != null and at.? & 0x80 != 0)
            "invalid var_u32: integer representation too long"
        else
            "invalid var_u32: integer too large",
        error.LebOverflow64 => if (at != null and at.? & 0x80 != 0)
            "invalid var_u64: integer representation too long"
        else
            "invalid var_u64: integer too large",
        // "malformed reference type" where ONLY a reference type may stand — a table's element type
        // (the table section, or a table import: kind 0x01 just before) and an element segment's type.
        error.BadValType => blk: {
            // `0x62` (exact) standing where a value type is expected: wasm-tools' own words for it.
            if (at == 0x62) break :blk "unexpected exact type";
            break :blk if (at == 0x63 or at == 0x64 or refOnlyContext(dg, bytes)) "malformed reference type" else "invalid value type";
        },
        // A heap-type code that names no heap type (after `0x63` / `0x64`): "invalid heap type" where
        // only a reference type may stand, as wasm-tools words it, else "invalid value type" (measured).
        // ...and right after `ref.null` (0xd0) in a constant expression, where only a heap type stands.
        // (0xd0 cannot be the last byte of a count or index before a value type: its high bit is set.)
        error.BadHeapType => if (refOnlyContext(dg, bytes) or (dg.offset >= 1 and dg.offset - 1 < bytes.len and bytes[dg.offset - 1] == 0xd0)) "invalid heap type" else "invalid value type",
        error.BadType => if (dg.what == .not_func_type)
            try p(buf, "type index {d} is not a function type", .{dg.value})
        else
            try p(buf, "invalid leading byte (0x{x}) for type", .{at orelse 0}),
        // An element segment's elemkind: a byte that names another external kind gets wasm-tools'
        // own words for it (0x01–0x04 and 0x20, its exact-function kind; review HARD-2).
        error.UnknownExternKind => if (dg.section == .element and at != null and
            ((at.? >= 0x01 and at.? <= 0x04) or at.? == 0x20))
            "only the function external type is supported in elem segment"
        else
            try p(buf, "invalid leading byte (0x{x}) for external kind", .{at orelse 0}),
        error.IndexOutOfRange => switch (dg.what) {
            .type_index => try p(buf, "unknown type {d}: type index out of bounds", .{dg.value}),
            .export_func => try p(buf, "unknown function {d}: exported function index out of bounds", .{dg.value}),
            .export_table => try p(buf, "unknown table {d}: exported table index out of bounds", .{dg.value}),
            .export_memory => try p(buf, "unknown memory {d}: exported memory index out of bounds", .{dg.value}),
            .export_global => try p(buf, "unknown global {d}: exported global index out of bounds", .{dg.value}),
            .export_tag => try p(buf, "unknown tag {d}: exported tag index out of bounds", .{dg.value}),
            else => "index out of bounds",
        },
        error.MalformedFlag => malformedFlagWords(dg, bytes),
        // A data segment's flags are noted as such; any other `UnsupportedOpcode` here is an instruction in a
        // constant expression, decoded while parsing (review round 7): worded as bodies word it.
        error.UnsupportedOpcode => if (dg.what == .data_flags) "invalid flags byte in data segment" else validate.FailureSite.bodyDecodeWords(err, at, buf) orelse @errorName(err),
        error.IllegalOpcode, error.UnknownSubopcode, error.LebOverflowI32, error.LebOverflowI64, error.LebOverflowS33 => validate.FailureSite.bodyDecodeWords(err, at, buf) orelse @errorName(err),
        error.TooManyTypes => "types count exceeds limit of 1000000",
        error.TooManyFunctions => "functions count exceeds limit of 1000000",
        error.TooManyImports => "imports count exceeds limit of 1000000",
        error.TooManyExports => "exports count exceeds limit of 1000000",
        error.TooManyGlobals => "globals count exceeds limit of 1000000",
        error.TooManyTags => "tags count exceeds limit of 1000000",
        error.TooManyTables => "tables count exceeds limit of 100000",
        error.TooManyMemories => "memories count exceeds limit of 100",
        error.SubtypeTooDeep => try p(buf, "sub type hierarchy too deep: found depth {d}, cannot exceed depth {d}", .{ dg.value, decode_limits.subtype_depth }),
        error.MultipleSupertypes => "multiple supertypes",
        error.InvalidPageSize => "invalid custom page size",
        error.TooManySupertypes => "supertype idxs size is out of bounds",
        error.RecGroupTooLarge => "rec group types size is out of bounds",
        error.TypeIndexTooLarge => "type index greater than implementation limits",
        error.ControlFramesRemain => "control frames remain at end of expression",
        error.SubtypeMismatch => if (dg.what != .subtype_fault) "sub type must match super type" else switch (@as(validate.SubtypeFault, @enumFromInt(dg.value))) {
            .final, .structure => "sub type must match super type",
            .descriptor_missing => "supertype of type without descriptor cannot have descriptor",
            .descriptor_not_sub => "supertype of described type must be described by supertype of descriptor",
            .describes_extra => "supertype of descriptor must be a descriptor",
            .describes_missing => "supertype of non-descriptor type cannot be a descriptor",
            .describes_not_sub => "supertype of descriptor does not match",
        },
        error.InvalidTableType => switch (@as(TableType.Fault, @enumFromInt(dg.value))) {
            .min_over_max => "size minimum must not be greater than maximum",
            .too_large => "table size must be at most 0xffffffff entries",
        },
        // The note packs the fault (low byte), log2 of the page size (next byte) and memory64 (bit 16).
        error.InvalidMemoryType => blk: {
            const v = dg.value;
            const mt: MemoryType = .{ .limits = .{ .min = 0, .max = null, .page_size_log2 = @intCast((v >> 8) & 0xff), .is64 = (v >> 16) & 1 == 1 } };
            break :blk switch (@as(MemoryType.Fault, @enumFromInt(v & 0xff))) {
                .min_over_max => "size minimum must not be greater than maximum",
                .page_size => "invalid custom page size",
                .too_large => try p(buf, "memory size must be at most 0x{x} {d}-byte pages", .{ mt.maxPages(), @as(u64, 1) << @intCast(mt.limits.page_size_log2) }),
                .shared_without_max => "shared memory must have maximum size",
            };
        },
        error.SupertypeNotBefore => "supertypes must be defined before subtypes",
        error.FinalSupertype => "sub type cannot have a final super type",
        error.TooManyElementSegments => "element segments count exceeds limit of 100000",
        error.TooManyDataSegments => if (dg.section == .data_count)
            "data count section specifies too many data segments"
        else
            "data segments count exceeds limit of 100000",
        error.TooManyParams => "function params size is out of bounds",
        error.TooManyResults => "function returns size is out of bounds",
        error.TooManyStructFields => "struct fields size is out of bounds",
        error.TooManyCatches => "catches size is out of bounds",
        error.FunctionBodyTooLarge => "function body size count exceeds limit of 7654321",
        error.TooManyElementItems => "number of elements is out of bounds",
        error.EffectiveTypeSizeTooLarge => "effective type size exceeds the limit of 1000000",
        error.FunctionCodeMismatch => "function and code section have inconsistent lengths",
        error.MissingCodeSection => "function section has non-zero count but code section is absent",
        error.DataCountMismatch => "data count and data section have inconsistent lengths",
        else => @errorName(err),
    };
}

/// `MalformedFlag` names the flag by where it is: the section, and in the import section the kind
/// byte that precedes it (a memory's limits follow its kind; a table's and a global's follow one
/// more byte).
fn malformedFlagWords(dg: Diagnostic, bytes: []const u8) []const u8 {
    const before = struct {
        fn f(b: []const u8, off: usize, n: usize) ?u8 {
            return if (off >= n and off - n < b.len) b[off - n] else null;
        }
    }.f;
    const s = dg.section orelse return "MalformedFlag";
    return switch (s) {
        .memory => "invalid memory limits flags",
        .table => "invalid table resizable limits flags",
        .global => "malformed global flags",
        .type => "malformed mutability byte for field type",
        .tag => "invalid tag attributes",
        .element => "invalid flags byte in element segment",
        // The import's KIND, noted when its flag was refused (review round 7, F3: counting bytes back
        // from the flag broke when the element / value type took more than one byte).
        .import => if (dg.what == .import_kind) switch (dg.value) {
            0x01 => "invalid table resizable limits flags",
            0x02 => "invalid memory limits flags",
            0x03 => "malformed global flags",
            0x04 => "invalid tag attributes",
            else => "MalformedFlag",
        } else if (before(bytes, dg.offset, 1) == 0x02)
            "invalid memory limits flags"
        else if (before(bytes, dg.offset, 2) == 0x01)
            "invalid table resizable limits flags"
        else if (before(bytes, dg.offset, 2) == 0x03)
            "malformed global flags"
        else if (before(bytes, dg.offset, 1) == 0x04)
            "invalid tag attributes"
        else
            "MalformedFlag",
        else => "MalformedFlag",
    };
}

/// Decode a WebAssembly binary. Caller owns the result; release with `deinit`.
/// `bytes` may be freed afterward — the module copies out everything it keeps.
pub fn decode(gpa: std.mem.Allocator, bytes: []const u8) Error!Module {
    return decodeDiag(gpa, bytes, null);
}

/// `decode`, filling `diag` with the refusal's offset when it fails.
pub fn decodeDiag(gpa: std.mem.Allocator, bytes: []const u8, diag: ?*Diagnostic) Error!Module {
    var r = Reader.init(bytes);
    var err_at: ?usize = null;
    var note: Diagnostic = .{};
    heap_unknown = null;
    entry_defer = false;
    entry_unknown = null;
    return decodeInner(gpa, &r, &err_at, &note) catch |e| {
        if (diag) |dg| {
            dg.* = note;
            // A heap type's unknown index carries its number into the words (see `readValType`).
            if (e == error.IndexOutOfRange and note.what == .none) if (heap_unknown) |n| {
                dg.what = .type_index;
                dg.value = n;
            };
            dg.offset = err_at orelse r.errOffset();
        }
        return e;
    };
}

fn decodeInner(gpa: std.mem.Allocator, r: *Reader, err_at: *?usize, note: *Diagnostic) Error!Module {
    var arena = std.heap.ArenaAllocator.init(gpa);
    errdefer arena.deinit();
    const a = arena.allocator();

    if (!std.mem.eql(u8, try r.readBytes(4), &types.magic)) return error.BadMagic;
    const version = try r.readU32Le();
    if (version != types.supported_version) return error.UnsupportedVersion;

    var d: Decoder = .{ .a = a, .err_at = err_at, .note = note };
    var sections: std.ArrayList(Section) = .empty;
    var functions: []const u32 = &.{};
    var tags: []const u32 = &.{};
    var imports: []const Import = &.{};
    var exports: []const Export = &.{};
    var code: []const Code = &.{};
    var data: []const DataSegment = &.{};
    var elements: []const Element = &.{};
    var start: ?u32 = null;

    var data_count: ?u32 = null;
    var func_names: ?[]const u8 = null;

    // Rank of the last non-custom section seen, for the §5.5.2 order check below.
    var last_rank: u8 = 0;

    while (!r.atEnd()) {
        note.section = null; // C50 stage B: a refusal in a section header belongs to no section
        const raw_id = try r.readByte();
        // C50 stage B, wasm-tools' two forms: an id byte with its high bit set is refused AT the id
        // ("malformed section id"); any other unknown id only after its size is read, at the
        // payload's offset ("malformed section id: N").
        if (raw_id >= 0x80) return error.InvalidSectionId;
        const size_ahead = try r.readVarU32();
        if (raw_id > types.SectionId.max) {
            err_at.* = r.offset();
            note.what = .section_id;
            note.value = raw_id;
            return error.InvalidSectionId;
        }
        const id: types.SectionId = @enumFromInt(raw_id);
        note.section = id;
        const size = size_ahead;
        const offset = r.pos;
        // wasm-tools STREAMS the code section: when its declared size runs past the module's end, it
        // still reads the entries that are there, and only an entry that runs off the end is an
        // end-of-file; entries that all fit leave "trailing bytes" (measured; review 2026-12-02).
        // Every other section's overrun is refused here, as there.
        const code_overrun = id == .code and size > r.remaining();
        const payload = try r.readBytes(if (code_overrun) r.remaining() else size);
        try sections.append(a, .{ .id = id, .offset = offset, .size = size });

        // §5.5.2 fixes the section order and allows each non-custom section AT
        // MOST ONCE. We used to decode whatever sequence arrived, so a duplicate
        // section silently overwrote the first (`imports = try decode…` and its
        // siblings just reassign) and a reversed pair decoded fine — 16 of the
        // 25 `binary.wast` accept-invalid failures. STRICTLY increasing rank is
        // both checks in one: equal rank is the duplicate, lower is disorder.
        if (id != .custom) {
            const rank = sectionRank(id);
            if (rank <= last_rank) return error.SectionOrder;
            last_rank = rank;
        }

        var sub = Reader.initAt(payload, offset);
        // C50 item 3, stage A: a refusal inside this section is at `sub`'s position, unless an inner
        // reader (a code entry) already recorded its own.
        errdefer if (err_at.* == null) {
            err_at.* = sub.errOffset();
        };
        switch (id) {
            // A custom section's payload begins with a name (§5.5.3); an empty
            // section (no name) or an over-long name length is malformed.
            .custom => {
                const nlen = try sub.readVarU32();
                const cname = try sub.readBytes(nlen);
                // A custom section's id is a *name* (§5.2.4), so it is UTF-8 too.
                // It does not go through `readName` (nothing is copied out), so
                // the check has to be repeated here.
                if (!std.unicode.utf8ValidateSlice(cname)) return badUtf8(&sub);
                // Keep the "name" section's function-name subsection (§7.4.2) so
                // traps can report a symbol instead of a bare index. We copy the
                // bytes and scan them lazily — a module that never traps pays
                // only the copy, and one built with `-fstrip` has none at all.
                if (std.mem.eql(u8, cname, "name")) func_names = findFuncNameSubsection(a, &sub) catch null;
            },
            .type => try decodeTypeSection(&d, &sub),
            .import => imports = try decodeImportSection(&d, &sub),
            .function => functions = try decodeFunctionSection(&d, &sub),
            .tag => tags = try decodeTagSection(&d, &sub),
            .table => try decodeTableSection(&d, &sub),
            .memory => try decodeMemorySection(&d, &sub),
            .global => try decodeGlobalSection(&d, &sub),
            .@"export" => exports = try decodeExportSection(&d, &sub),
            .element => elements = try decodeElementSection(&d, &sub),
            .code => code = try decodeCodeSection(&d, &sub, offset, r.remaining(), code_overrun),
            .data => data = try decodeDataSection(&d, &sub),
            .data_count => {
                data_count = try sub.readVarU32();
                // C50 item 2: the data count section declares the segments; refused at the same limit.
                if (data_count.? > decode_limits.data_segments) return error.TooManyDataSegments;
            },
            .start => start = try sub.readVarU32(),
            else => {},
        }

        // §5.5.1 makes a section's declared size part of the encoding: the
        // contents must consume it EXACTLY. We read the payload as a bounded
        // slice, so overrun already fails as `UnexpectedEof` — but leftover
        // bytes were silently dropped, which accepted every "inconsistent count"
        // module in `binary.wast` (a vec declaring 1 entry followed by 2, a data
        // segment declaring 5 bytes followed by 6). A custom section is exempt:
        // everything after its name is opaque by definition.
        if (id != .custom and (!sub.atEnd() or code_overrun)) {
            err_at.* = sub.offset(); // C50 stage B: the first unexpected byte, as wasm-tools names it
            return error.SectionSizeMismatch;
        }
    }

    note.section = null; // the checks below belong to no one section
    // C50 stage C: functions declared and no code section — refused at the module's end, as wasmtime.
    if (d.defined_funcs != 0 and !d.seen_code) return failAt(&d, r.offset(), error.MissingCodeSection);
    // 🔒 C50 item 2 (contract v44): the EFFECTIVE TYPE SIZE of the imports and exports — a function
    // or tag counts 2 + params + results, anything else 1, the module itself 1 — is refused at
    // `decode_limits.effective_type_size` or more. Checked as each entry is read (`addTypeSize`),
    // so the refusal names the entry that crosses it, as wasmtime does (review BASIC-2).

    // If present, the data-count section must equal the data-segment count (§5.5.16).
    // Refused at the module's END, as wasmtime names it (review BASIC-1).
    if (data_count) |dc| if (dc != data.len) return failAt(&d, r.offset(), error.DataCountMismatch);

    return .{
        .arena = arena,
        .version = version,
        .sections = try sections.toOwnedSlice(a),
        .comp_types = d.comp_types,
        .supertypes = d.supertypes,
        .type_finals = d.type_finals,
        .descriptors = d.descriptors,
        .describes = d.describes,
        .canon = d.canon,
        .rec_start = d.rec_start,
        .rec_len = d.rec_len,
        .func_type_indices = try d.func_type_space.toOwnedSlice(a),
        .tag_type_indices = try d.tag_type_space.toOwnedSlice(a),
        .functions = functions,
        .tags = tags,
        .imports = imports,
        .exports = exports,
        .code = code,
        .data_count = data_count,
        .data = data,
        .elements = elements,
        .start = start,
        .globals = try d.global_space.toOwnedSlice(a),
        .global_inits = try d.global_init_space.toOwnedSlice(a),
        .memories = try d.mem_space.toOwnedSlice(a),
        .tables = try d.table_space.toOwnedSlice(a),
        .func_names = func_names,
    };
}

/// Position of a section in the fixed order of §5.5.2, as a dense rank.
///
/// ⚠️ **This is NOT the section id.** Two sections sit somewhere other than where
/// their id would put them, and both are proposals that bolted an id onto the
/// end of the range while inserting the section into the middle of the grammar:
///
///   - **tag** (id 13, EH) goes between *memory* (5) and *global* (6).
///   - **data_count** (id 12) goes between *element* (9) and *code* (10) — it has
///     to precede the code it counts for, or a single-pass validator could not
///     use it.
///
/// Sorting by raw id would therefore reject every valid module that has one.
/// `custom` never reaches here (it is exempt from ordering) and gets rank 0.
pub fn sectionRank(id: types.SectionId) u8 {
    return switch (id) {
        .custom => 0,
        .type => 1,
        .import => 2,
        .function => 3,
        .table => 4,
        .memory => 5,
        .tag => 6,
        .global => 7,
        .@"export" => 8,
        .start => 9,
        .element => 10,
        .data_count => 11,
        .code => 12,
        .data => 13,
        _ => 0, // unreachable: `raw_id > max` is rejected before the call
    };
}

/// Find the function-name subsection (id 1) inside a `name` custom section and
/// return an arena-owned copy of its `vec(nameassoc)` payload (§7.4.2).
///
/// The name section is a *convention*, not part of validation: a malformed one
/// must never fail the module. Every error here degrades to "no names".
fn findFuncNameSubsection(a: std.mem.Allocator, sub: *Reader) !?[]const u8 {
    while (!sub.atEnd()) {
        const kind = try sub.readByte();
        const size = try sub.readVarU32();
        const payload = try sub.readBytes(size);
        if (kind == 1) return try a.dupe(u8, payload); // 1 = function names
        if (kind > 1) break; // subsections are ordered; 2+ means we passed it
    }
    return null;
}

/// The name recorded for function `index` in the name section, if any.
///
/// Scans linearly rather than building a map: this is only ever called while
/// reporting a trap, so a module that runs clean pays nothing. A malformed
/// entry just ends the scan — a bad name section must not turn into an error
/// on the path that is already reporting an error.
pub fn funcName(self: *const Module, index: u32) ?[]const u8 {
    const bytes = self.func_names orelse return null;
    var r = Reader.init(bytes);
    const count = r.readVarU32() catch return null;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const idx = r.readVarU32() catch return null;
        const len = r.readVarU32() catch return null;
        const name = r.readBytes(len) catch return null;
        if (idx == index) return name;
        if (idx > index) return null; // the vec is sorted by index
    }
    return null;
}

pub fn deinit(self: *Module) void {
    self.arena.deinit();
    self.* = undefined;
}

/// Return the first section with `id`, or null if absent.
pub fn section(self: Module, id: types.SectionId) ?Section {
    for (self.sections) |s| {
        if (s.id == id) return s;
    }
    return null;
}

/// Number of imported functions (they occupy the low function indices).
pub fn importedFuncCount(self: Module) u32 {
    var n: u32 = 0;
    for (self.imports) |imp| {
        if (imp.type == .func) n += 1;
    }
    return n;
}

/// Size of the function index space: imported functions then defined ones.
pub fn funcCount(self: *const Module) u32 {
    return self.importedFuncCount() + @as(u32, @intCast(self.functions.len));
}

/// Number of imported tables (they occupy the low table indices).
pub fn importedTableCount(self: Module) u32 {
    var n: u32 = 0;
    for (self.imports) |imp| {
        if (imp.type == .table) n += 1;
    }
    return n;
}

/// Number of imported tags (they occupy the low tag indices).
pub fn importedTagCount(self: Module) u32 {
    var n: u32 = 0;
    for (self.imports) |imp| {
        if (imp.type == .tag) n += 1;
    }
    return n;
}

/// Number of imported memories (they occupy the low memory indices).
pub fn importedMemoryCount(self: Module) u32 {
    var n: u32 = 0;
    for (self.imports) |imp| {
        if (imp.type == .memory) n += 1;
    }
    return n;
}

/// Resolve a function index (imports first, then defined) to its signature,
/// or null if out of range.
pub fn funcType(self: *const Module, index: u32) ?FuncType {
    var i: u32 = 0;
    for (self.imports) |imp| {
        if (imp.type == .func) {
            if (i == index) return imp.type.func;
            i += 1;
        }
    }
    const defined = index - i;
    if (defined >= self.functions.len) return null;
    return self.funcSig(self.functions[defined]);
}

/// The type index of a function (imports first, then defined), or null if out of
/// range.
///
/// Imported functions used to answer null — "our import table keeps the
/// signature, not the type index" — which cost two things. `ref.func` on an
/// imported function pushed the abstract `funcref` head instead of its concrete
/// `(ref $t)`, losing type information a valid module may depend on; and link-time
/// matching had no index to work from at all, so it compared expanded signatures
/// whose `(ref $t)` indices mean different things in each module. Both are the
/// same omission, so both are fixed by recording the index at decode.
pub fn funcTypeIndex(self: *const Module, func_index: u32) ?u32 {
    if (func_index >= self.func_type_indices.len) return null;
    return self.func_type_indices[func_index];
}

/// The type index of a tag (imports first, then defined), or null if out of range.
pub fn tagTypeIndex(self: *const Module, tag_index: u32) ?u32 {
    if (tag_index >= self.tag_type_indices.len) return null;
    return self.tag_type_indices[tag_index];
}

/// The function signature at type index `ti`, or null if `ti` is out of range
/// or names a non-function (struct/array) composite type.
pub fn funcSig(self: *const Module, ti: u32) ?FuncType {
    if (ti >= self.comp_types.len) return null;
    return switch (self.comp_types[ti]) {
        .func => |f| f,
        else => null,
    };
}

/// The function type an exception `tag` names (its params are the exception's
/// value types). Imported tags lead the tag index space (like imported funcs),
/// then defined tags. Null if the index or its type index is out of range.
pub fn tagType(self: *const Module, tag_index: u32) ?FuncType {
    var i: u32 = 0;
    for (self.imports) |imp| {
        if (imp.type == .tag) {
            if (i == tag_index) return imp.type.tag;
            i += 1;
        }
    }
    const defined = tag_index - i;
    if (defined >= self.tags.len) return null;
    return self.funcSig(self.tags[defined]);
}

/// The struct field vector at type index `ti`, or null if `ti` is not a struct.
pub fn structFields(self: *const Module, ti: u32) ?[]const FieldType {
    if (ti >= self.comp_types.len) return null;
    return switch (self.comp_types[ti]) {
        .@"struct" => |fs| fs,
        else => null,
    };
}

/// The array element field at type index `ti`, or null if `ti` is not an array.
pub fn arrayField(self: *const Module, ti: u32) ?FieldType {
    if (ti >= self.comp_types.len) return null;
    return switch (self.comp_types[ti]) {
        .array => |f| f,
        else => null,
    };
}

/// Resolve a GC heap type to a reference-hierarchy head, mapping a concrete type
/// index to its composite family (func / struct / array). Errors if a concrete
/// index is out of range.
pub fn refHead(self: *const Module, ht: opcode.HeapType) Error!types.ValType.RefHeap {
    return switch (ht) {
        .func => .func,
        .extern_ => .extern_,
        // Each bottom is its OWN head, not its hierarchy's top — folding them
        // here made `ref.test (ref nofunc)` answer for any funcref, which
        // `headMatches` then had to special-case back out.
        .nofunc => .nofunc,
        .noextern => .noextern,
        .noexn => .noexn,
        .any => .any,
        .eq => .eq,
        .i31 => .i31,
        .@"struct" => .@"struct",
        .array => .array,
        .none => .none,
        .exn => .exn,
        .concrete => |ti| blk: {
            if (ti >= self.comp_types.len) {
                refhead_unknown = ti; // for the failure's words (validate's `FailureSite`)
                return error.IndexOutOfRange;
            }
            break :blk switch (self.comp_types[ti].kind()) {
                .func => .func,
                .@"struct" => .@"struct",
                .array => .array,
            };
        },
    };
}

/// The type index `refHead` last refused as unknown, read on a validation failure's cold path to word
/// it as wasm-tools does ("unknown type N: type index out of bounds"; review 2026-12-02). Per thread.
pub threadlocal var refhead_unknown: ?u32 = null;

/// Is type index `i` FINAL (closed to extension)? Out of range reads as final —
/// the conservative answer, since an unknown type must not become extensible.
pub fn isFinal(self: *const Module, i: u32) bool {
    return if (i < self.type_finals.len) self.type_finals[i] else true;
}

/// The `(descriptor $d)` of type index `i` (custom-descriptors), or null.
pub fn descriptorOf(self: *const Module, i: u32) ?u32 {
    return if (i < self.descriptors.len) self.descriptors[i] else null;
}

/// The `(describes $s)` of type index `i` (custom-descriptors), or null.
pub fn describesOf(self: *const Module, i: u32) ?u32 {
    return if (i < self.describes.len) self.describes[i] else null;
}

/// The canonical identity of type index `i`. Two indices name the SAME type iff
/// their canonical ids are equal. Out of range answers with the index itself.
pub fn canonOf(self: *const Module, i: u32) u32 {
    return if (i < self.canon.len) self.canon[i] else i;
}

/// The rec group type index `i` belongs to, as `[start, start+len)`. A type
/// outside the declared space reads as a group of one containing itself, so
/// callers need no separate bounds check.
pub fn recGroup(self: *const Module, i: u32) struct { start: u32, len: u32 } {
    if (i >= self.rec_start.len) return .{ .start = i, .len = 1 };
    return .{ .start = self.rec_start[i], .len = self.rec_len[i] };
}

/// Are two value types the SAME type within this module? Beyond an identical bit
/// pattern, two concrete references match when their nullability and family bits
/// agree and their type indices are canonically equal.
///
/// Raw `==` is wrong for exactly the case GC exists to support: `(ref $t1)` and
/// `(ref $t2)` naming two isomorphic rec groups are one type but two indices, so
/// `==` compares the index numbers and says no. Use this wherever the spec asks
/// for type IDENTITY within a module — an INVARIANT position, such as a mutable
/// struct field, where subtyping would be unsound in both directions.
pub fn valTypeEq(self: *const Module, x: types.ValType, y: types.ValType) bool {
    if (x == y) return true;
    if (!x.isConcrete() or !y.isConcrete()) return false;
    if (types.ValType.flagBits(x) != types.ValType.flagBits(y)) return false;
    return self.canonOf(x.concreteIndex()) == self.canonOf(y.concreteIndex());
}

/// Is type index `a` a (reflexive/transitive) subtype of `b`, walking the
/// declared GC supertype chain?
///
/// Compares CANONICAL ids, not raw indices: two separately-declared but
/// structurally isomorphic rec groups define one type, so `$f1` and `$f2` below
/// are the same type and each is its own subtype.
///
///     (rec (type $f1 (sub (func))) (type (struct (field (ref $f1)))))
///     (rec (type $f2 (sub (func))) (type (struct (field (ref $f2)))))
///
/// Comparing raw indices said no, which rejected valid modules outright and —
/// once declared supertypes started being checked — made legitimate `(sub …)`
/// declarations across equivalent groups look ill-formed.
pub fn isSubtype(self: *const Module, a: u32, b: u32) bool {
    const target = self.canonOf(b);
    var cur: ?u32 = a;
    while (cur) |c| {
        if (self.canonOf(c) == target) return true;
        cur = if (c < self.supertypes.len) self.supertypes[c] else null;
    }
    return false;
}

// --- Low-level readers -----------------------------------------------------

/// Read one value type. Numeric types are themselves; abstract reference
/// shorthands map to their family head, and `(ref null? ht)` = 0x63/0x64 +
/// heaptype resolves a concrete `$t` to its family (func / struct / array) via
/// the pre-scanned `kinds`. Non-null synthetic tags (0x58–0x68) round-trip our
/// own assembler output.
fn readValType(r: *Reader, kinds: []const CompKind) Error!types.ValType {
    const start = r.pos;
    const b = try r.readByte();
    return switch (b) {
        0x7f, 0x7e, 0x7d, 0x7c, 0x7b => @enumFromInt(b), // i32 i64 f32 f64 v128
        0x70 => .funcref,
        0x6f => .externref,
        // ⚠️ `nullfuncref`/`nullexternref` used to fold onto the family HEAD
        // (`0x70, 0x73 => .funcref`). A bottom is not its top: folded, it stops
        // being below the hierarchy's CONCRETE types, so
        // `(global $nullfunc nullfuncref …)` could not flow into a
        // `(ref null $t)`. Each bottom is its own value type now.
        0x73 => .nullfuncref,
        0x72 => .nullexternref,
        // The WasmGC `any` internal hierarchy (full GC, P3): each abstract head is
        // its own value type, encoded by its real valtype byte.
        0x6e => .anyref,
        0x6d => .eqref,
        0x6c => .i31ref,
        0x6b => .structref,
        0x6a => .arrayref,
        0x71 => .nullref, // none
        // EH is implemented, so `exnref` is its own type — mapping it to
        // `externref` (a stale "out of scope" note) meant `opcode.readHeapType`
        // and this reader DISAGREED: a valid `try_table` whose block type had an
        // `exnref` result was rejected `TypeMismatch`, and an `exnref` in a
        // param/local/global/table slot was silently type-confused with
        // `externref` — which the C ABI would then hand out as a host pointer
        // although it is an `exn_store` index.
        0x69 => .exnref,
        // `nullexnref` — the bottom of the EXN hierarchy, its own type.
        //
        // ⚠️ It was `nullref` (the ANY-hierarchy bottom) as a "closest modelled
        // type" approximation, and R10 made that inconsistency load-bearing: once
        // `(ref.null noexn)` decoded to the exn head, the two spellings of the
        // SAME type disagreed and `(global $nullexn nullexnref (ref.null noexn))`
        // was a TypeMismatch against itself. R10 corrected the FAMILY by folding
        // it onto `exnref`; this corrects the remaining half — a bottom is not
        // its top. **Two encodings of one type must land on one value type, and
        // that value type has to be the right one, not merely a consistent one.**
        0x74 => .nullexnref,
        // 🚨 **REMOVED 2026-09-20 (Track B, stale-workaround sweep): the nine SYNTHETIC
        // non-null tags — 0x68 0x67 0x66 0x65 0x62 0x61 0x59 0x58 0x57.**
        //
        // They existed to "round-trip our own assembler output", and the assembler stopped
        // producing them in two steps: `emitValType` gained its `isNonNullRef` arm on
        // 2026-08-17, and Track B-a deleted the second emitter (`emitBlockTypeSig`, which was
        // re-deriving the encoding and writing the raw tag). **Nothing in the tree emits them
        // any more, and they are not value types in core wasm, GC, EH or custom-descriptors** —
        // so accepting them made wazmrt take binaries every other runtime refuses. Measured
        // against the sibling on the same bytes: `0x66` in a param position validated OK here
        // and was *"byte is not a defined value type"* there.
        //
        // ⚠️⚠️ **0x62 is worse than unassigned — it is the custom-descriptors `exact` former**,
        // and this very file says so 40 lines below (*"a synthetic internal tag squatting on what
        // has since become real spec syntax… The emitter is fixed"*). The emitter was fixed; the
        // READER was not, so `readHeapTypeRefEx` read 0x62 as `exact` while `readValType` read
        // it as `i31ref_nn` — two readers in one file disagreeing about one byte.
        //
        // 🎓 *Our assembler is not an oracle for our decoder* — the sixth instance. Fixing one
        // half of a producer/consumer pair leaves the other half accepting what nothing writes.
        //
        // 🔒 The `ValType.*_nn` VALUES stay: they are what `readHeapTypeRef(r, false, …)` returns
        // for the legitimate `0x64 <heaptype>` form on the next line. Only the raw-byte arms go.
        // 📌 **The note this arm carried, kept because it aged into the lesson.** `exnref_nn` was
        // defined in `types.zig` and taught to `readBlockType` while THIS reader was missed, so
        // `(ref exn)` round-tripped as a block type and was `BadValType` everywhere else;
        // `try_table.wast`'s last module uses it in a block RESULT LIST, which is interned and
        // read back through here, and one valid module was rejected. The fix was to add the tag
        // here too — *"a tag added to one of two readers is a tag that works in half the
        // positions."*
        //
        // ⚠️ **It was the right fix to the wrong layer, and that is why the whole set is gone
        // now.** The real encoding of `(ref exn)` is `0x64 0x69`, which the `0x64` arm below
        // already reads. Symmetry between two readers was achieved by teaching both of them a
        // byte the format does not define. *Two readers agreeing is not evidence either is
        // right — it is the same trap one level up.*
        // An unknown type index is named at the REFERENCE TYPE's first byte, with its number
        // (wasm-tools; review 2026-12-02 — it was "index out of bounds" at the index byte).
        0x63, 0x64 => readHeapTypeRef(r, b == 0x63, kinds) catch |e| {
            if (e == error.IndexOutOfRange) r.mark = start;
            return e;
        },
        else => error.BadValType,
    };
}

/// Map a `heaptype` (following a `0x63`/`0x64` ref prefix) to a reference value
/// type. A non-negative `s33` is a concrete type index: it collapses to its
/// composite family's head (func → `funcref`, struct → `structref`, array →
/// `arrayref`) using the pre-scanned `kinds`. Negative encodings are the
/// abstract heap types. `nullable` picks the nullable vs non-null variant.
fn readHeapTypeRef(r: *Reader, nullable: bool, kinds: []const CompKind) Error!types.ValType {
    return readHeapTypeRefEx(r, nullable, kinds, false);
}

/// `exact_seen` guards against `0x62 0x62 …`: `exact` is a heap-type FORMER, not a modifier that
/// stacks, so a repeated prefix is malformed rather than idempotent. (Same shape as the
/// descriptor clause, whose own spec test asserts "cannot have multiple descriptor clauses".)
fn readHeapTypeRefEx(r: *Reader, nullable: bool, kinds: []const CompKind, exact_seen: bool) Error!types.ValType {
    const ht = try r.readVarS33(); // s33 (≤5 bytes, [-2^32, 2^32-1])
    // 0x62 reads as the s33 −0x1e: the custom-descriptors `exact` prefix, followed by the heap
    // type it applies to.
    //
    // ⚠️ **This byte was, until 2026-08-17, what OUR OWN assembler wrote for `(ref i31)`** — a
    // synthetic internal tag squatting on what has since become real spec syntax. wasmtime named
    // the collision exactly ("unexpected exact type") when it rejected our output. The emitter is
    // fixed; the note stays because it is the reason this arm could not have been added earlier.
    if (ht == -0x1e) {
        if (exact_seen) return error.BadValType;
        // wasm-tools reads the index after `exact` as a U32 (review round 9, basic F4): a fifth byte that is a
        // valid s33 but not a valid u32 (`ff ff ff ff 7f`) is var_u32's fault, at its byte. Probed on a copy.
        var probe = r.*;
        _ = probe.readVarU32() catch |e| {
            r.mark = probe.mark;
            return e;
        };
        // After `exact` wasm-tools reads the index as a u32: an encoding fault there is var_u32's, at
        // the same 5th byte (`refusalWords` picks "too long" / "too large" from it). Review round 8.
        const inner = readHeapTypeRefEx(r, nullable, kinds, true) catch |e|
            return if (e == error.LebOverflowS33) error.LebOverflow else e;
        // `exact` applies only to CONCRETE types. `(ref (exact any))` and friends are malformed —
        // an abstract head has no single type to be exact about.
        if (!inner.isConcrete()) return error.BadValType;
        return types.ValType.concreteRefEx(nullable, inner.refHeap(), inner.concreteIndex(), true);
    }
    if (ht >= 0) {
        if (ht >= type_index_limit) return refuseAfter(r, error.TypeIndexTooLarge); // review round 7, F1
        // A non-negative s33 is always ≤ 2^32-1, so the cast is safe; the guard is
        // a belt-and-suspenders backstop kept in case `readVarS33` ever changes.
        if (ht > std.math.maxInt(u32)) return error.IndexOutOfRange;
        const ti: u32 = @intCast(ht);
        if (ti >= kinds.len) {
            if (!lenient_type_refs) {
                // Inside an import / table / global / element ENTRY: noted, and the entry parsed on with a
                // placeholder; `closeEntry` refuses it at the entry's start (review round 7, F3).
                if (entry_defer) {
                    if (entry_unknown == null) entry_unknown = ti;
                    return if (nullable) .anyref else .anyref_nn;
                }
                heap_unknown = ti; // its number, for the refusal's words (`decodeDiag`)
                return error.IndexOutOfRange;
            }
            // In the type section: parsed, then judged with its group ("unknown type N"). An index too
            // large to encode is remembered instead; either way the group is refused.
            if (ti > types.ValType.max_concrete_index) {
                if (huge_unknown_type == null) huge_unknown_type = .{ .member = decoding_type, .index = ti };
                return if (nullable) .anyref else .anyref_nn;
            }
            return types.ValType.concreteRef(nullable, .@"struct", ti);
        }
        // ⚠️ `concreteRef` MASKS with `index_mask`, so an index above it silently truncates — and
        // a large index can truncate to a small VALID one, which is type confusion rather than a
        // wrong number. The bound is enforced here rather than left to `kinds.len` because
        // `index_mask` narrowed from 28 to 27 bits when `exact` took bit 27: the two limits are
        // now independent, and the type-count one is no longer the tighter of the pair by
        // construction.
        if (ti > types.ValType.max_concrete_index) return error.IndexOutOfRange;
        const head: types.ValType.RefHeap = switch (kinds[ti]) {
            .func => .func,
            .@"struct" => .@"struct",
            .array => .array,
        };
        return types.ValType.concreteRef(nullable, head, ti);
    }
    const both: [2]types.ValType = switch (ht) {
        -0x10 => .{ .funcref, .funcref_nn }, // func
        -0x11 => .{ .externref, .externref_nn }, // extern
        -0x12 => .{ .anyref, .anyref_nn }, // any
        -0x13 => .{ .eqref, .eqref_nn }, // eq
        -0x14 => .{ .i31ref, .i31ref_nn }, // i31
        -0x15 => .{ .structref, .structref_nn }, // struct
        -0x16 => .{ .arrayref, .arrayref_nn }, // array
        -0x17 => .{ .exnref, .exnref_nn }, // exn (EH)
        // The four bottoms, each its own type rather than folded onto its top —
        // see `readValType` above. This reader and `readValType` must stay in
        // step: they are the two spellings of the same heap type, and R10's
        // `nullexnref` incident is what happens when they disagree.
        -0x0f => .{ .nullref, .nullref_nn }, // none
        -0x0d => .{ .nullfuncref, .nullfuncref_nn }, // nofunc
        -0x0e => .{ .nullexternref, .nullexternref_nn }, // noextern
        -0x0c => .{ .nullexnref, .nullexnref_nn }, // noexn
        // An undefined heap-type code used to decode as `externref` ("other →
        // opaque"), so a malformed type was thereafter indistinguishable from a
        // real externref in validation, the C-ABI type objects, and the `.wast`
        // linker's import check. `readValType` and `opcode.readHeapType` both
        // reject — this was the one reader that fell through. Its own error since review 2026-12-02,
        // so the words can say "invalid heap type" where wasm-tools does (a table's element type).
        else => return error.BadHeapType,
    };
    return if (nullable) both[0] else both[1];
}

fn readValTypes(a: std.mem.Allocator, r: *Reader, kinds: []const CompKind) Error![]const types.ValType {
    const n = try r.readVarU32();
    const vts = try a.alloc(types.ValType, r.vecCap(n));
    for (0..n) |vi| {
        if (vi == vts.len) return r.eofHere();
        vts[vi] = try readValType(r, kinds);
    }
    return vts;
}

/// Copy a length-prefixed name (§5.2.4) into arena-owned memory.
///
/// A name is not an arbitrary byte string: §5.2.4 defines it as a vector of
/// bytes that **must be valid UTF-8**, and a module whose names are not is
/// malformed. We accepted any bytes, so every `utf8-*.wast` assertion in the
/// spec suite (import module, import field, export, custom-section id — 528 of
/// them) was an accept-invalid. Names reach `std.mem.eql` for import/export
/// resolution and get handed to embedders as `char*` through the C ABI, so the
/// encoding is part of the contract, not decoration.
///
/// Every name in the format flows through here, so this is the one place the
/// check belongs.
/// Refuse with `err`, naming the position just AFTER the item `r` read — where wasm-tools names a
/// bad struct-field mutability byte and a bad element-segment flags value (C50 stage B, measured).
fn refuseAfter(r: *Reader, err: Error) Error {
    r.mark = r.pos;
    return err;
}

/// A name that is not UTF-8, just read by `r`: refused at its LAST byte, as wasm-tools names it
/// (C50 stage B; measured on names of 3 to 15 bytes). An empty name is valid UTF-8, never here.
fn badUtf8(r: *Reader) Error {
    r.mark = r.pos - 1;
    return error.InvalidUtf8;
}

fn readName(a: std.mem.Allocator, r: *Reader) Error![]const u8 {
    const n = try r.readVarU32();
    const src = try r.readBytes(n);
    if (!std.unicode.utf8ValidateSlice(src)) return badUtf8(r);
    const dst = try a.alloc(u8, n);
    @memcpy(dst, src);
    return dst;
}

/// `allow_page_size` says whether the custom-page-sizes flag bit is legal in this position:
/// true for memories, false for tables, which are counted in elements and have no page size.
///
/// ⚠️ **It is a PARAMETER rather than a check on the decoded value, because those are not the same
/// question.** `page_size_log2` defaults to 16, so an explicitly-encoded `pagesize 65536` on a
/// table is indistinguishable after the fact from no flag at all — a caller inspecting the result
/// would accept a module no other runtime does. The bit's PRESENCE is only knowable here.
fn readLimits(r: *Reader, comptime allow_page_size: bool) Error!Limits {
    const flag_at = r.pos;
    const flag = try r.readByte();
    // bit 0 = has max, bit 1 = shared (threads), bit 2 = i64 index (memory64),
    // bit 3 = custom page size (custom-page-sizes), which appends a log2 field AFTER min/max.
    if (flag > 0x0f) return error.MalformedFlag;
    // A TABLE has no page size: its 0x08 bit is refused here, at the flag byte, before min and max are
    // read (review round 7, F5: it was refused after them, one byte or more late, as wasm-tools 1.263
    // measures — and an import's then fell outside "invalid table resizable limits flags").
    if (!allow_page_size and flag & 0x08 != 0) return error.MalformedFlag;
    const is64 = flag & 0x04 != 0;
    // min/max are u64 whatever the index type (Wasm 3.0 `limits ::= 0x00 n:u64`), the range judged
    // by `MemoryType.fault` / `TableType.fault` (review below-floor items, 2026-12-02: read as u32, a
    // 32-bit memory's or table's `0` written in 6 bytes was refused — modules wasm-tools accepts —
    // and a count past 2^32 was an LEB error where wasm-tools names the ceiling).
    const min: u64 = try r.readVarU64();
    const max: ?u64 = if (flag & 0x01 != 0) try r.readVarU64() else null;
    // ⚠️ ORDER MATTERS: the page-size field trails min/max, so it must be read last. Reading it
    // with the flag byte would silently mis-frame every following field.
    // The VALUE is not checked here — `validate` owns "is this a legal page size", so a bad one
    // is an invalid module with a named error rather than a decode failure.
    const ps_log2: u8 = if (flag & 0x08 != 0) blk: {
        const v = try r.readVarU32(); // memories only: a table's 0x08 was refused at the flag byte
        // Bound only what the u8 must hold; §3 legality (0 or 16) is the validator's call.
        // A log2 of 64 or more cannot be a page size at all: wasm-tools refuses it while PARSING, at
        // the limits' flag byte, before min > max (measured; review below-floor items, 2026-12-02).
        // Below 64, `MemoryType.fault` judges it, after min > max.
        if (v >= 64) {
            r.mark = flag_at;
            return error.InvalidPageSize;
        }
        break :blk @intCast(v);
    } else 16;
    return .{ .min = min, .max = max, .shared = flag & 0x02 != 0, .is64 = is64, .page_size_log2 = ps_log2 };
}

fn readTableType(r: *Reader, kinds: []const CompKind) Error!TableType {
    const element = try readValType(r, kinds);
    // 🔒 A table's element type is a REFERENCE type (§5.3.10). A numeric or vector type was accepted
    // and the module validated (review BASIC-3, present since before 5.0.1); wasmtime refuses it as
    // "malformed reference type", at the type's byte (the read's mark).
    if (!element.isRef()) return error.BadValType;
    const limits = try readLimits(r, false);
    // A table may be 64-bit (memory64 proposal, "table64" half — the index type
    // sits in the same limits-flag bit as a memory's). It may never be SHARED:
    // the threads proposal defines shared memories only.
    if (limits.shared) return error.MalformedFlag;
    return .{ .element = element, .limits = limits };
}

fn readGlobalType(r: *Reader, kinds: []const CompKind) Error!GlobalType {
    const content = try readValType(r, kinds);
    const mut = try r.readByte();
    if (mut > 0x01) return error.MalformedFlag; // only 0x00 (const) / 0x01 (var)
    return .{ .content = content, .mutable = mut != 0 };
}

/// Read a field type (GC §5.3.6): a storage type + a mutability byte.
fn readFieldType(r: *Reader, kinds: []const CompKind) Error!FieldType {
    const st = try readStorageType(r, kinds);
    const mut = try r.readByte();
    if (mut > 0x01) return refuseAfter(r, error.MalformedFlag);
    return .{ .storage = st, .mutable = mut != 0 };
}

/// Read a storage type: a packed `i8` (0x78) / `i16` (0x77), else a value type.
fn readStorageType(r: *Reader, kinds: []const CompKind) Error!StorageType {
    const b = try r.peekByte();
    return switch (b) {
        0x78 => {
            _ = try r.readByte();
            return .i8;
        },
        0x77 => {
            _ = try r.readByte();
            return .i16;
        },
        else => .{ .val = try readValType(r, kinds) },
    };
}


// --- Section decoders ------------------------------------------------------

/// Decode the type section (§5.5.4, GC §5.3): a vector of *rec types*, each a
/// bare composite type or a `0x4e` rec group of sub types. Rec groups flatten
/// into consecutive type indices. Runs a cheap kind pre-scan first so a
/// `(ref $t)` inside a field can collapse to the right family even when `$t`
/// forward-references a later type in the same group.
fn decodeTypeSection(d: *Decoder, r: *Reader) Error!void {
    // The pre-scan reads with a COPY of the reader, so it records its own position on a refusal
    // (C50 stage B): an error found here is at the pre-scan's item, not the section's start.
    //
    // 🔒 A pre-scan refusal waits for its rec group (review below-floor items, 2026-12-02). wasm-tools
    // reads the section group by group, judging each group as it ends, so a too-deep type (or a bad
    // supertype) in an EARLIER group is named before a malformed entry in a later one. The pre-scan
    // runs ahead over the whole section; on a refusal it keeps the kinds of the groups it finished
    // and the start of the group it failed in, and the main pass below decodes and judges every
    // group before that one first, then gives the pre-scan's refusal at the pre-scan's offset.
    var kinds: std.ArrayList(CompKind) = .empty;
    var scan = r.*; // Reader is a value cursor — copy for the pre-scan pass.
    var failed_group: ?usize = null;
    var pre_err: ?Error = null;
    var pre_at: usize = 0;
    prescanTypeKinds(d.a, &scan, &kinds, &failed_group) catch |e| {
        pre_err = e;
        pre_at = scan.errOffset();
        if (failed_group == null) return failAt(d, pre_at, e); // at the count, before any group
    };
    d.type_kinds = kinds.items;
    // While the section's own types are decoded, a reference to a type that does not exist (yet) is
    // PARSED and judged with its group (`checkGroup`, "unknown type N"), as wasm-tools does.
    lenient_type_refs = true;
    huge_unknown_type = null;
    defer lenient_type_refs = false;

    var t: TypeLists = .{};
    var canon: CanonState = .{};
    // Rec-group extent per type index. Flattening the groups away lost the one
    // piece of information canonicalisation needs — which references are
    // INTERNAL to a group — so a standalone type is recorded as a group of one.
    var rec_start: std.ArrayList(u32) = .empty;
    var rec_len: std.ArrayList(u32) = .empty;
    var nrec = try r.readVarU32();
    while (nrec > 0) : (nrec -= 1) {
        const start: u32 = @intCast(t.comp.items.len);
        var members: u32 = 1;
        const group_at = r.offset(); // where a group's refusals are named: the rec group, or the lone type
        if (pre_err) |e| if (failed_group.? == group_at) return failAt(d, pre_at, e);
        if (try r.peekByte() == 0x4e) {
            _ = try r.readByte(); // rec group
            members = try r.readVarU32();
            if (members > decode_limits.types) return error.RecGroupTooLarge; // at the count, as wasm-tools
            var k = members;
            while (k > 0) : (k -= 1) try decodeSubType(d, r, &t);
        } else {
            try decodeSubType(d, r, &t);
        }
        var k: u32 = 0;
        while (k < members) : (k += 1) {
            try rec_start.append(d.a, start);
            try rec_len.append(d.a, members);
        }
        try checkGroup(d, &t, start, members, group_at, rec_start.items, rec_len.items, &canon);
    }
    if (pre_err) |e| return failAt(d, pre_at, e); // the main pass ended first (cannot, but never silent)
    d.comp_types = try t.comp.toOwnedSlice(d.a);
    d.supertypes = try t.supers.toOwnedSlice(d.a);
    d.type_finals = try t.finals.toOwnedSlice(d.a);
    d.descriptors = try t.descriptors.toOwnedSlice(d.a);
    d.describes = try t.describes.toOwnedSlice(d.a);
    d.rec_start = try rec_start.toOwnedSlice(d.a);
    d.rec_len = try rec_len.toOwnedSlice(d.a);
    try checkTypeRefScope(d.comp_types, d.rec_start, d.rec_len); // `checkGroup` has; kept as a backstop
    d.canon = try canon.ids.toOwnedSlice(d.a);
}

/// While the type section decodes: refs to types past the known ones are parsed (judged by
/// `checkGroup`). Per-thread, set and cleared by `decodeTypeSection` only.
threadlocal var lenient_type_refs: bool = false;
/// The type index a heap type named but the module lacks (outside the type section), for the words.
threadlocal var heap_unknown: ?u32 = null;

/// wasm-tools' implementation limit on a type index in a heap type or a supertype (`PackedIndex`, 2^20;
/// measured: 1,048,575 reads "unknown type", 1,048,576 and up "type index greater than implementation
/// limits"). Type counts are capped far below it (1,000,000), so no valid module reaches it.
pub const type_index_limit: i64 = 1 << 20;

/// 🔒 An unknown type index inside an import, table, global or element-segment ENTRY is judged after the
/// whole entry parses, and named at the entry's START (review round 7, F3; measured, wasm-tools 1.263:
/// a later fault in the same entry — the entry cut off, a bad limits flag, an illegal opcode in its
/// initializer — is named first, and the unknown type comes before the entry's table-limits fault).
/// Set by `openEntry`, cleared by `closeEntry` / the caller's `defer`; reset per decode.
threadlocal var entry_defer: bool = false;
threadlocal var entry_unknown: ?u32 = null;

fn openEntry() void {
    entry_defer = true;
    entry_unknown = null;
}

/// A global's flags byte 2 or 3 (shared-everything-threads' `shared` bit) PARSES in wasm-tools, which then
/// judges the entry's type first; wazmrt refuses the flag while parsing (letter C50: those encodings stay
/// refused). So an unknown type noted earlier in the same entry is refused first, as there (measured).
fn sharedFlagAfterUnknown(d: *Decoder, r: *const Reader, entry_at: usize, e: Error) Error {
    if (e == error.MalformedFlag and entry_unknown != null and r.pos >= 1 and r.bytes[r.pos - 1] <= 0x03) {
        try closeEntry(d, entry_at);
    }
    return e;
}

/// A refused flag in an import entry notes the entry's KIND, so `malformedFlagWords` names the right flag
/// (review round 7, F3). Any other error, or one already noted, passes through unchanged.
fn importFlag(d: *Decoder, kind: types.ExternKind, e: Error) Error {
    // Also a bad element / value type: a table import's is worded as only a reference type may stand there
    // (`refOnlyContext`), whatever bytes its type took (review round 7, F1's `0x63` + heap type case).
    if (e == error.MalformedFlag or e == error.BadHeapType or e == error.BadValType) return noteWith(d, .import_kind, @intFromEnum(kind), e);
    return e;
}

fn closeEntry(d: *Decoder, entry_at: usize) Error!void {
    entry_defer = false;
    const n = entry_unknown orelse return;
    entry_unknown = null;
    return failAt(d, entry_at, noteWith(d, .type_index, n, error.IndexOutOfRange));
}
/// The first such ref too large to encode (past `ValType.max_concrete_index`), judged first.
threadlocal var huge_unknown_type: ?struct { member: usize, index: u32 } = null;
/// The type index `decodeSubType` is decoding, for `huge_unknown_type`.
threadlocal var decoding_type: usize = 0;

/// Canonical ids assigned group by group as the section decodes (see `canonicalizeTypes`).
const CanonState = struct {
    ids: std.ArrayList(u32) = .empty,
    interned: std.StringHashMapUnmanaged(u32) = .{},
    key: std.ArrayList(u8) = .empty,
};

/// The parallel per-type-index arrays the type section accumulates. Grouped
/// into one struct so `decodeSubType` keeps a two-argument shape as the
/// custom-descriptors clauses add arrays to it.
const TypeLists = struct {
    comp: std.ArrayList(CompType) = .empty,
    supers: std.ArrayList(?u32) = .empty,
    finals: std.ArrayList(bool) = .empty,
    descriptors: std.ArrayList(?u32) = .empty,
    describes: std.ArrayList(?u32) = .empty,
    /// Each type's subtype depth (0 with no supertype), for the v46 limit; filled by `checkGroup`.
    depths: std.ArrayList(u32) = .empty,
    /// How many supertypes each type DECLARED (more than one is refused by `checkGroup`).
    nsupers: std.ArrayList(u32) = .empty,
};

/// Judge one rec group (or lone type) once it has parsed, in wasm-tools' order, every refusal named
/// at the group's start — its `0x4e`, or the lone type's first byte (measured, wasm-tools 1.263):
/// more than one supertype ("multiple supertypes"), a supertype that is not a PRIOR type, a FINAL
/// supertype, and (contract v46, letter C62) a chain deeper than 63. Before this the first two were
/// `BadType` at the byte that showed them and finality was a VALIDATION refusal, so a module with
/// two faults was named by a different one than wasm-tools names (review below-floor items).
/// Whether the sub type MATCHES its supertype stays at validation (`InvalidSubtype`).
fn checkGroup(d: *Decoder, t: *TypeLists, start: u32, members: u32, group_at: usize, rec_start: []const u32, rec_len: []const u32, canon: *CanonState) Error!void {
    const end: u32 = start + members;
    // Pass 1 (wasm-tools: while PARSING the group): more than one supertype, in any member.
    for (start..end) |i| if (t.nsupers.items[i] > 1) return failAt(d, group_at, error.MultipleSupertypes);
    // Pass 2, member by member (measured): a supertype that is not a PRIOR type, then a reference to a
    // type that does not exist or lies past this group ("unknown type N").
    for (start..end) |i| {
        if (t.supers.items[i]) |s| if (s >= i) return failAt(d, group_at, error.SupertypeNotBefore);
        if (huge_unknown_type) |h| if (h.member == i) return failAt(d, group_at, noteWith(d, .type_index, h.index, error.IndexOutOfRange));
        if (firstRefAtOrPast(t.comp.items[i], end)) |n| return failAt(d, group_at, noteWith(d, .type_index, n, error.IndexOutOfRange));
    }
    // Pass 3, member by member: a FINAL supertype, a sub type that does not MATCH it, then depth.
    try canonGroup(d.a, t, start, members, canon);
    var view: Module = undefined; // only the type fields are read by the subtype check
    view.comp_types = t.comp.items;
    view.supertypes = t.supers.items;
    view.type_finals = t.finals.items;
    view.descriptors = t.descriptors.items;
    view.describes = t.describes.items;
    view.canon = canon.ids.items;
    view.rec_start = rec_start;
    view.rec_len = rec_len;
    for (start..end) |i| {
        var depth: u32 = 0;
        if (t.supers.items[i]) |s| {
            if (validate.subtypeFault(&view, @intCast(i), s)) |why| return failAt(d, group_at, if (why == .final)
                error.FinalSupertype
            else
                noteWith(d, .subtype_fault, @intFromEnum(why), error.SubtypeMismatch));
            depth = t.depths.items[s] + 1;
            if (depth > decode_limits.subtype_depth) return failAt(d, group_at, noteWith(d, .subtype_depth, depth, error.SubtypeTooDeep));
        }
        try t.depths.append(d.a, depth);
    }
}

/// The first concrete type index a composite type names that is `limit` or more.
fn firstRefAtOrPast(c: CompType, limit: u32) ?u32 {
    const at = struct {
        fn f(v: types.ValType, l: u32) ?u32 {
            return if (v.isConcrete() and v.concreteIndex() >= l) v.concreteIndex() else null;
        }
    }.f;
    switch (c) {
        .func => |fnc| {
            for (fnc.params) |v| if (at(v, limit)) |n| return n;
            for (fnc.results) |v| if (at(v, limit)) |n| return n;
        },
        .@"struct" => |fs| for (fs) |fld| if (at(fld.storage.unpacked(), limit)) |n| return n,
        .array => |fld| if (at(fld.storage.unpacked(), limit)) |n| return n,
    }
    return null;
}

/// Canonicalise ONE rec group, appending its members' ids (the loop body of `canonicalizeTypes`,
/// run as each group decodes, so the subtype check can compare types across groups).
fn canonGroup(a: std.mem.Allocator, t: *const TypeLists, start: u32, len: u32, cs: *CanonState) Error!void {
    cs.key.clearRetainingCapacity();
    const canon = cs.ids.items; // ids of every earlier group
    var k: u32 = 0;
    while (k < len) : (k += 1) {
        const i = start + k;
        try cs.key.append(a, if (t.finals.items[i]) 1 else 0);
        if (t.supers.items[i]) |s| {
            try cs.key.append(a, 1);
            try writeTypeRef(a, &cs.key, s, start, len, canon);
        } else try cs.key.append(a, 0);
        for ([_]?u32{ t.descriptors.items[i], t.describes.items[i] }) |maybe_link| {
            if (maybe_link) |l| {
                try cs.key.append(a, 1);
                try writeTypeRef(a, &cs.key, l, start, len, canon);
            } else try cs.key.append(a, 0);
        }
        try writeCompType(a, &cs.key, t.comp.items[i], start, len, canon);
    }
    const gop = try cs.interned.getOrPut(a, cs.key.items);
    if (!gop.found_existing) {
        gop.key_ptr.* = try a.dupe(u8, cs.key.items);
        gop.value_ptr.* = start;
    }
    const base = gop.value_ptr.*;
    k = 0;
    while (k < len) : (k += 1) try cs.ids.append(a, base + k);
}

/// Reject a `(ref $t)` that points FORWARD, past the end of its own rec group
/// (§3.1.1: a type may only refer to types declared before it or inside its own
/// group — "unknown type").
///
/// `readValType` bounds a concrete index by the TOTAL declared type count, which
/// accepts `(type $t1 (func (param (ref $t2)))) (type $t2 …)` — two separate
/// groups referring forwards. That is not merely a missed rejection: it lets a
/// module build reference cycles that span rec groups, and every algorithm that
/// walks type references — canonicalisation, cross-module matching — assumes
/// external references point strictly BACKWARDS to stay well-founded. Without
/// this check a hand-built module can send them into unbounded recursion.
///
/// The supertype is already checked at its own site (`decodeSubType`), which is
/// stricter still: a supertype must precede the type itself, not merely its group.
fn checkTypeRefScope(comp_types: []const CompType, rec_start: []const u32, rec_len: []const u32) Error!void {
    for (comp_types, 0..) |c, i| {
        const limit = rec_start[i] + rec_len[i]; // one past this group's last member
        switch (c) {
            .func => |f| {
                for (f.params) |v| try checkValTypeScope(v, limit);
                for (f.results) |v| try checkValTypeScope(v, limit);
            },
            .@"struct" => |fs| for (fs) |fld| try checkValTypeScope(fld.storage.unpacked(), limit),
            .array => |fld| try checkValTypeScope(fld.storage.unpacked(), limit),
        }
    }
}

fn checkValTypeScope(v: types.ValType, limit: u32) Error!void {
    if (v.isConcrete() and v.concreteIndex() >= limit) return error.IndexOutOfRange;
}

/// Assign each type index a CANONICAL identity, so that two structurally
/// isomorphic `rec` groups define one type rather than two (§3.3.10).
///
/// The whole difficulty is that a rec group's members refer to *each other* by
/// absolute type index, so two copies of the same group are byte-different while
/// being the same type. The fix is to serialise a group with its INTERNAL
/// references rewritten as positions within the group, and its external ones as
/// the canonical id of the target. That form is identical for isomorphic groups,
/// so interning it in a hash map assigns them the same id.
///
/// Groups are processed in index order, so an external reference always points
/// at a group whose canonical id is already known (a type index may only refer
/// backwards, or inside its own group).
fn canonicalizeTypes(a: std.mem.Allocator, d: *const Decoder) Error![]const u32 {
    const comp_types = d.comp_types;
    const supertypes = d.supertypes;
    const finals = d.type_finals;
    const rec_start = d.rec_start;
    const rec_len = d.rec_len;
    const canon = try a.alloc(u32, comp_types.len);
    var interned: std.StringHashMapUnmanaged(u32) = .{};
    defer interned.deinit(a);

    var key: std.ArrayList(u8) = .empty;
    defer key.deinit(a);

    var i: u32 = 0;
    while (i < comp_types.len) {
        const start = rec_start[i];
        const len = rec_len[i];
        key.clearRetainingCapacity();

        var k: u32 = 0;
        while (k < len) : (k += 1) {
            const t = start + k;
            try key.append(a, if (finals[t]) 1 else 0);
            if (supertypes[t]) |s| {
                try key.append(a, 1);
                try writeTypeRef(a, &key, s, start, len, canon);
            } else try key.append(a, 0);
            // 🔒 The descriptor links belong in the KEY. Leaving them out lets two
            // structurally identical groups that describe different things intern
            // together, so a `ref.cast` to one succeeds on a value of the other —
            // a wrong answer no failing assertion would show, because both
            // modules are individually valid.
            for ([_]?u32{ d.descriptors[t], d.describes[t] }) |maybe_link| {
                if (maybe_link) |l| {
                    try key.append(a, 1);
                    try writeTypeRef(a, &key, l, start, len, canon);
                } else try key.append(a, 0);
            }
            try writeCompType(a, &key, comp_types[t], start, len, canon);
        }

        // The first group with a given shape names the shape; later copies of it
        // reuse that group's base, which is what makes their members equal.
        const gop = try interned.getOrPut(a, key.items);
        if (!gop.found_existing) {
            gop.key_ptr.* = try a.dupe(u8, key.items);
            gop.value_ptr.* = start;
        }
        const base = gop.value_ptr.*;
        k = 0;
        while (k < len) : (k += 1) canon[start + k] = base + k;
        i = start + len;
    }
    return canon;
}

/// Serialise a type reference: relative when it points inside the group being
/// canonicalised, else by the target's already-assigned canonical id.
fn writeTypeRef(a: std.mem.Allocator, out: *std.ArrayList(u8), t: u32, start: u32, len: u32, canon: []const u32) Error!void {
    if (t >= start and t < start + len) {
        try out.append(a, 0); // in-group: position, so isomorphic groups agree
        try out.appendSlice(a, std.mem.asBytes(&(t - start)));
    } else {
        try out.append(a, 1);
        const id = if (t < canon.len and t < start) canon[t] else t; // forward refs can't occur in a valid module
        try out.appendSlice(a, std.mem.asBytes(&id));
    }
}

fn writeValType(a: std.mem.Allocator, out: *std.ArrayList(u8), v: types.ValType, start: u32, len: u32, canon: []const u32) Error!void {
    if (!v.isConcrete()) {
        try out.append(a, 0);
        try out.appendSlice(a, std.mem.asBytes(&@intFromEnum(v)));
        return;
    }
    // Keep the concrete/nullable/family bits verbatim and canonicalise only the
    // index — `(ref $t)` and `(ref null $t)` stay distinct types.
    try out.append(a, 1);
    const flags: u32 = v.flagBits();
    try out.appendSlice(a, std.mem.asBytes(&flags));
    try writeTypeRef(a, out, v.concreteIndex(), start, len, canon);
}

fn writeFieldType(a: std.mem.Allocator, out: *std.ArrayList(u8), f: FieldType, start: u32, len: u32, canon: []const u32) Error!void {
    try out.append(a, if (f.mutable) 1 else 0);
    switch (f.storage) {
        .val => |v| {
            try out.append(a, 0);
            try writeValType(a, out, v, start, len, canon);
        },
        .i8 => try out.append(a, 1),
        .i16 => try out.append(a, 2),
    }
}

fn writeCompType(a: std.mem.Allocator, out: *std.ArrayList(u8), c: CompType, start: u32, len: u32, canon: []const u32) Error!void {
    switch (c) {
        .func => |f| {
            try out.append(a, 0);
            try out.appendSlice(a, std.mem.asBytes(&@as(u32, @intCast(f.params.len))));
            for (f.params) |p| try writeValType(a, out, p, start, len, canon);
            try out.appendSlice(a, std.mem.asBytes(&@as(u32, @intCast(f.results.len))));
            for (f.results) |r| try writeValType(a, out, r, start, len, canon);
        },
        .@"struct" => |fs| {
            try out.append(a, 1);
            try out.appendSlice(a, std.mem.asBytes(&@as(u32, @intCast(fs.len))));
            for (fs) |f| try writeFieldType(a, out, f, start, len, canon);
        },
        .array => |f| {
            try out.append(a, 2);
            try writeFieldType(a, out, f, start, len, canon);
        },
    }
}

/// Decode one sub type: an optional `0x50`/`0x4f` (non-final / final) wrapper
/// carrying a supertype list (GC MVP: at most one), then a composite type.
fn decodeSubType(d: *Decoder, r: *Reader, t: *TypeLists) Error!void {
    const comp = &t.comp;
    decoding_type = comp.items.len;
    var super: ?u32 = null;
    var nsupers: u32 = 0;
    // FINAL unless an explicit `0x50` says otherwise: a bare composite type is
    // shorthand for `sub final`, and `0x4f` is the spelled-out form. Only `0x50`
    // opens a type for extension.
    //
    // Both wrapper bytes used to decode identically, so finality was thrown away
    // and `(type $t (func))` `(type $s (sub $t (func)))` — extending a final type
    // — was accepted. Two of `type-subtyping.wast`'s accept-invalid failures.
    var final = true;
    const tag = try r.peekByte();
    if (tag == 0x50 or tag == 0x4f) {
        final = tag == 0x4f;
        _ = try r.readByte();
        // Every declared supertype is READ here and JUDGED by `checkGroup` once the rec group has
        // parsed, as wasm-tools does: more than one (GC allows one), not a prior type, final. The
        // prior-type rule keeps the supertype chain strictly decreasing, so `isSubtype`'s walk can't
        // loop on a self- or forward-referential supertype; `checkGroup` refuses before any walk.
        nsupers = try r.readVarU32();
        if (nsupers > decode_limits.supertypes) return error.TooManySupertypes; // (the pre-scan's own check)
        var k = nsupers;
        while (k > 0) : (k -= 1) {
            super = try r.readVarU32();
            if (super.? >= type_index_limit) return refuseAfter(r, error.TypeIndexTooLarge); // F1
        }
    }
    // custom-descriptors: `0x4c <typeidx>` (describes) then `0x4d <typeidx>`
    // (descriptor), at most one each and in THAT order — both sit between the
    // sub-type wrapper and the composite type.
    //
    // ⚠️ Order and multiplicity are enforced by CONSTRUCTION, not by a counter:
    // whatever byte survives here has to be a composite-type tag, so a repeated
    // clause or a `0x4d` written before a `0x4c` falls through to
    // `decodeCompType` and is refused there. That is exactly the shape
    // `binary-descriptors.wast` asserts ("malformed definition type"), and it
    // cannot drift out of step with the accepting path the way a second,
    // hand-written rejection table could.
    var describes: ?u32 = null;
    var descriptor: ?u32 = null;
    if (try r.peekByte() == 0x4c) {
        _ = try r.readByte();
        describes = try r.readVarU32();
    }
    if (try r.peekByte() == 0x4d) {
        _ = try r.readByte();
        descriptor = try r.readVarU32();
    }

    const ct = try decodeCompType(d, r);
    try t.nsupers.append(d.a, nsupers);
    try comp.append(d.a, ct);
    try t.supers.append(d.a, super);
    try t.finals.append(d.a, final);
    try t.describes.append(d.a, describes);
    try t.descriptors.append(d.a, descriptor);
}

/// Decode a composite type: `0x60` func / `0x5f` struct / `0x5e` array.
fn decodeCompType(d: *Decoder, r: *Reader) Error!CompType {
    return switch (try r.readByte()) {
        0x60 => .{ .func = .{
            .params = try readValTypes(d.a, r, d.type_kinds),
            .results = try readValTypes(d.a, r, d.type_kinds),
        } },
        0x5f => blk: {
            var n = try r.readVarU32();
            const fs = try d.a.alloc(FieldType, r.vecCap(n));
            var i: usize = 0;
            while (n > 0) : (n -= 1) {
                if (i == fs.len) return r.eofHere();
                fs[i] = try readFieldType(r, d.type_kinds);
                i += 1;
            }
            break :blk .{ .@"struct" = fs };
        },
        0x5e => .{ .array = try readFieldType(r, d.type_kinds) },
        else => error.BadType,
    };
}

// --- Type-kind pre-scan (pass A) -------------------------------------------
// Walk the type section structurally, recording each type's composite kind
// without resolving inner reference types (whose family may forward-reference a
// later type). Deliberately mirrors the pass-B structure above.

/// `kinds` receives each type's kind as it is scanned; `group_at` is set to the start of each rec
/// group (or lone type) before it is scanned, so on a refusal it names the group that failed — null
/// when the refusal comes before any group (the count).
fn prescanTypeKinds(a: std.mem.Allocator, r: *Reader, kinds: *std.ArrayList(CompKind), group_at: *?usize) Error!void {
    var nrec = try r.readVarU32();
    // The COUNT is refused where it stands, as wasmtime names it (review BASIC-2); a count within the
    // limit whose rec groups hold more types is still refused per type, by `scanSubType`.
    if (nrec > decode_limits.types) return error.TooManyTypes;
    while (nrec > 0) : (nrec -= 1) {
        group_at.* = r.offset();
        if (try r.peekByte() == 0x4e) {
            _ = try r.readByte();
            var k = try r.readVarU32();
            if (k > decode_limits.types) return error.RecGroupTooLarge; // at the count (wasm-tools)
            while (k > 0) : (k -= 1) try scanSubType(a, r, kinds);
        } else {
            try scanSubType(a, r, kinds);
        }
    }
}

fn scanSubType(a: std.mem.Allocator, r: *Reader, kinds: *std.ArrayList(CompKind)) Error!void {
    // 🔒 C50 item 2: the type count, before anything per type is stored (this pass runs first).
    if (kinds.items.len >= decode_limits.types) return error.TooManyTypes;
    const tag = try r.peekByte();
    if (tag == 0x50 or tag == 0x4f) {
        _ = try r.readByte();
        var ns = try r.readVarU32();
        // wasm-tools PARSES at most 5 supertypes; more is refused at the count (2-5 parse, then
        // "multiple supertypes" when the group is judged).
        if (ns > decode_limits.supertypes) return error.TooManySupertypes;
        while (ns > 0) : (ns -= 1) {
            // Supertype indices; one past the type-index limit is refused here too, as the main pass does.
            if (try r.readVarU32() >= type_index_limit) return refuseAfter(r, error.TypeIndexTooLarge);
        }
    }
    // The custom-descriptors clauses, skipped in the same order `decodeSubType`
    // reads them — this pass only needs to land on the composite-type tag, and
    // the real decode is what rejects a malformed clause sequence.
    if (try r.peekByte() == 0x4c) {
        _ = try r.readByte();
        _ = try r.readVarU32();
    }
    if (try r.peekByte() == 0x4d) {
        _ = try r.readByte();
        _ = try r.readVarU32();
    }
    switch (try r.readByte()) {
        0x60 => {
            try skipValTypeVec(r, decode_limits.params, error.TooManyParams);
            try skipValTypeVec(r, decode_limits.results, error.TooManyResults);
            try kinds.append(a, .func);
        },
        0x5f => {
            var n = try r.readVarU32();
            if (n > decode_limits.struct_fields) return error.TooManyStructFields; // C50 item 2
            while (n > 0) : (n -= 1) try skipFieldType(r);
            try kinds.append(a, .@"struct");
        },
        0x5e => {
            try skipFieldType(r);
            try kinds.append(a, .array);
        },
        else => return error.BadType,
    }
}

fn skipValTypeVec(r: *Reader, max: usize, too_many: Error) Error!void {
    var n = try r.readVarU32();
    if (n > max) return too_many; // C50 item 2: params / results per type
    while (n > 0) : (n -= 1) try skipValType(r);
}

/// Advance past one value type without resolving it (bytes only).
///
/// 🐛 **This skipped the `exact` FORMER's operand and desynced the whole pre-scan**
/// (fixed 2026-08-17, found by Track D3's corpus). `(ref (exact $t))` is
/// `0x64 0x62 <typeidx>`, and `0x62` reads as a complete one-byte s33 (−0x1e) — so
/// this consumed the former and left `<typeidx>` in the stream, where the next
/// read took it for a type tag. **A single exact value type in a module hid it**,
/// because the desync landed at the end of the section; two of them turned a
/// VALID module into `BadType`. `readHeapTypeRefEx` had the arm from the start;
/// this shadow of it did not, which is the producer/consumer pair again — a
/// skipper and a reader that must agree byte for byte and share no code.
/// A one-byte value type `readValType` accepts: i32 … v128, and the reference shorthands. The test
/// "isShorthandValType agrees with readValType" holds the two together over all 256 bytes.
fn isShorthandValType(b: u8) bool {
    return switch (b) {
        0x69...0x74, 0x7b...0x7f => true,
        else => false,
    };
}

fn skipValType(r: *Reader) Error!void {
    const b = try r.readByte();
    if (b != 0x63 and b != 0x64) {
        // C50 stage B: the pre-scan JUDGES the byte, so a bad value type is refused where it is (as
        // wasm-tools does), not after the pre-scan has read on to the section's end.
        if (!isShorthandValType(b)) return error.BadValType;
        return;
    }
    // `exact` binds one heap type and does not stack, so at most one prefix.
    var ht = try r.readVarS33();
    if (ht == -0x1e) ht = try r.readVarS33();
    if (ht >= type_index_limit) return refuseAfter(r, error.TypeIndexTooLarge); // as the main pass (F1)
    // The heap type's CODE is judged too (review round 7, F2): skipped unread, a bad one let the pre-scan
    // read on and refuse a LATER fault in the same group first; wasm-tools names this one, at its byte.
    // Indexes are not judged here (the main pass does, with the group).
    if (ht < 0 and !isAbstractHeapCode(ht)) return error.BadHeapType;
}

/// A negative s33 that `readHeapTypeRefEx` reads as an abstract heap type. The test "isAbstractHeapCode
/// agrees with readHeapTypeRefEx" holds the two together over every one-byte code.
fn isAbstractHeapCode(ht: i64) bool {
    return switch (ht) {
        -0x17...-0x10, -0x0f...-0x0c => true,
        else => false,
    };
}

fn skipFieldType(r: *Reader) Error!void {
    const b = try r.peekByte();
    if (b == 0x77 or b == 0x78) {
        _ = try r.readByte(); // packed i16 / i8
    } else {
        try skipValType(r);
    }
    // The mutability byte is JUDGED here too, as `readFieldType` does: a bad one must stop the pre-scan
    // where it is, not let it read on out of step (review 2026-12-02, wasm-tools' "malformed mutability").
    if (try r.readByte() > 0x01) return refuseAfter(r, error.MalformedFlag);
}

fn funcTypeAt(d: *Decoder, type_index: u32) Error!FuncType {
    if (type_index >= d.comp_types.len) return noteWith(d, .type_index, type_index, error.IndexOutOfRange);
    return switch (d.comp_types[type_index]) {
        .func => |f| f,
        else => noteWith(d, .not_func_type, type_index, error.BadType), // a struct/array type used where a func type is required
    };
}

fn decodeImportSection(d: *Decoder, r: *Reader) Error![]const Import {
    const count = try r.readVarU32(); // the entries run until one finds the data's end (`Reader.vecCap`)
    // C50 item 2 (contract v44): refused before the list is allocated.
    if (count > decode_limits.imports) return error.TooManyImports;
    const list = try d.a.alloc(Import, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == list.len) return r.eofHere();
        const imp = &list[vi];
        // C50 stage B: an index refusal names the import ENTRY's start, as wasm-tools does.
        const entry_at = r.offset();
        imp.module = try readName(d.a, r);
        imp.name = try readName(d.a, r);
        const kind: types.ExternKind = @enumFromInt(try r.readByte());
        imp.type_index = null;
        imp.exact = false;
        imp.type = switch (kind) {
            // custom-descriptors adds `0x20` — an EXACT function import. Same
            // payload as `0x00`, and it occupies the same index space; the only
            // difference is what the LINK is allowed to accept for it.
            .func, .exact_func => blk: {
                const ti = try r.readVarU32();
                const ft = funcTypeAt(d, ti) catch |err| return failAt(d, entry_at, err);
                try d.func_space.append(d.a, ft);
                try d.func_type_space.append(d.a, ti);
                imp.type_index = ti;
                imp.exact = kind == .exact_func;
                break :blk .{ .func = ft };
            },
            .table => blk: {
                openEntry();
                defer entry_defer = false;
                const tt = readTableType(r, d.type_kinds) catch |e| return importFlag(d, kind, e);
                try closeEntry(d, entry_at); // an unknown element type, then
                try refuseTableFault(d, entry_at, tt); // its limits, at the entry (wasm-tools)
                try d.table_space.append(d.a, tt);
                break :blk .{ .table = tt };
            },
            .memory => blk: {
                // Contract v46: the 101st memory, imported, is refused at ITS import entry, where
                // wasm-tools names it (measured: 101 imported memories → the last entry's offset) —
                // AFTER the entry parses, as there, so a malformed entry keeps its own refusal.
                const mt: MemoryType = .{ .limits = readLimits(r, true) catch |e| return importFlag(d, kind, e) };
                // The entry's TYPE is judged first, then the count — wasm-tools' order.
                try refuseMemoryFault(d, entry_at, mt);
                if (d.mem_space.items.len >= decode_limits.memories) return failAt(d, entry_at, error.TooManyMemories);
                try d.mem_space.append(d.a, mt);
                break :blk .{ .memory = mt };
            },
            .global => blk: {
                openEntry();
                defer entry_defer = false;
                const gt = readGlobalType(r, d.type_kinds) catch |e| return importFlag(d, kind, sharedFlagAfterUnknown(d, r, entry_at, e));
                try closeEntry(d, entry_at);
                try d.global_space.append(d.a, gt);
                break :blk .{ .global = gt };
            },
            .tag => blk: {
                // Tag import: an attribute byte (0 = exception) + a type index.
                if ((try r.readByte()) != 0x00) return importFlag(d, kind, error.MalformedFlag);
                const ti = try r.readVarU32();
                const ft = funcTypeAt(d, ti) catch |err| return failAt(d, entry_at, err);
                try d.tag_space.append(d.a, ft);
                try d.tag_type_space.append(d.a, ti);
                imp.type_index = ti;
                break :blk .{ .tag = ft };
            },
            else => return error.UnknownExternKind,
        };
        try addTypeSize(d, entry_at, imp.type);
    }
    return list;
}

fn decodeFunctionSection(d: *Decoder, r: *Reader) Error![]const u32 {
    const count = try r.readVarU32(); // the entries run until one finds the data's end (`Reader.vecCap`)
    // C50 item 2 (contract v44): refused before the list is allocated. (Imported functions count too.)
    if (d.func_space.items.len + count > decode_limits.functions) return error.TooManyFunctions;
    d.defined_funcs = count;
    const list = try d.a.alloc(u32, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == list.len) return r.eofHere();
        const i = &list[vi];
        i.* = try r.readVarU32();
        try d.func_space.append(d.a, try funcTypeAt(d, i.*));
        try d.func_type_space.append(d.a, i.*);
    }
    return list;
}

/// Tag section (§5.5.14, EH proposal): a vector of tags, each an attribute byte
/// (0x00 = exception) followed by a type index. Returns the type indices.
fn decodeTagSection(d: *Decoder, r: *Reader) Error![]const u32 {
    const count = try r.readVarU32(); // the entries run until one finds the data's end (`Reader.vecCap`)
    // C50 item 2 (contract v44): refused before the list is allocated. (Imported tags count too.)
    if (d.tag_space.items.len + count > decode_limits.tags) return error.TooManyTags;
    const list = try d.a.alloc(u32, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == list.len) return r.eofHere();
        const i = &list[vi];
        const entry_at = r.offset();
        const attr = try r.readByte();
        if (attr != 0x00) return error.MalformedFlag; // only the exception attribute (0) exists
        i.* = try r.readVarU32();
        // A bad type index is named at the tag ENTRY, as wasm-tools does (review 2026-12-02).
        const ft = funcTypeAt(d, i.*) catch |e| return failAt(d, entry_at, e);
        try d.tag_space.append(d.a, ft); // defined tags follow imported ones
        try d.tag_type_space.append(d.a, i.*);
    }
    return list;
}

fn decodeTableSection(d: *Decoder, r: *Reader) Error!void {
    var count = try r.readVarU32();
    // C50 item 2 (contract v44): refused before the list is allocated. (Imported tables count too.)
    if (d.table_space.items.len + count > decode_limits.tables) return error.TooManyTables;
    while (count > 0) : (count -= 1) {
        const entry_at = r.offset(); // a table type's fault is named here, as wasm-tools does
        // §5.5.6: `table ::= tt:tabletype | 0x40 0x00 tt:tabletype e:expr`. The
        // second form (function-references) carries an explicit initializer.
        // `0x40` is not a valtype byte, so the whole form used to decode as
        // `BadValType` — seven `elem.wast` modules, every one of them a table
        // with a non-nullable `(ref func)` element type, which cannot be
        // expressed WITHOUT this form.
        openEntry();
        defer entry_defer = false;
        if ((try r.peekByte()) != 0x40) {
            const tt = try readTableType(r, d.type_kinds);
            try closeEntry(d, entry_at);
            try refuseTableFault(d, entry_at, tt);
            try d.table_space.append(d.a, tt);
            continue;
        }
        _ = try r.readByte(); // 0x40
        if ((try r.readByte()) != 0x00) return error.MalformedFlag; // reserved
        var tt = try readTableType(r, d.type_kinds);
        tt.init_expr = try readConstExprBytes(d, r);
        try closeEntry(d, entry_at); // after the WHOLE entry, initializer included
        try refuseTableFault(d, entry_at, tt);
        try d.table_space.append(d.a, tt);
    }
}

fn decodeMemorySection(d: *Decoder, r: *Reader) Error!void {
    var count = try r.readVarU32();
    // Contract v46 (letter C62): imported and defined memories together, refused at the count, as
    // wasm-tools does; measured without it: 3,000,000 empty memories in 6 MB took 189 MB to validate.
    if (d.mem_space.items.len + count > decode_limits.memories) return error.TooManyMemories;
    while (count > 0) : (count -= 1) {
        const entry_at = r.offset();
        const mt: MemoryType = .{ .limits = try readLimits(r, true) };
        try refuseMemoryFault(d, entry_at, mt);
        try d.mem_space.append(d.a, mt);
    }
}

/// Refuse a memory type that `MemoryType.fault` finds invalid, AT DECODE and at its entry, in
/// wasm-tools' words (review below-floor items, 2026-12-02: these were validation refusals named
/// `InvalidLimits` / `InvalidPageSize`, with no offset). The note packs the fault (low byte), log2
/// of the page size (next byte) and memory64 (bit 16) for `refusalWords`.
fn refuseTableFault(d: *Decoder, entry_at: usize, tt: TableType) Error!void {
    const f = tt.fault() orelse return;
    return failAt(d, entry_at, noteWith(d, .table_fault, @intFromEnum(f), error.InvalidTableType));
}

fn refuseMemoryFault(d: *Decoder, entry_at: usize, mt: MemoryType) Error!void {
    const f = mt.fault() orelse return;
    const v = @intFromEnum(f) | @as(u64, mt.limits.page_size_log2) << 8 | @as(u64, @intFromBool(mt.limits.is64)) << 16;
    return failAt(d, entry_at, noteWith(d, .memory_fault, v, error.InvalidMemoryType));
}

fn decodeGlobalSection(d: *Decoder, r: *Reader) Error!void {
    var count = try r.readVarU32();
    // C50 item 2 (contract v44): refused before the list is allocated. (Imported globals count too.)
    if (d.global_space.items.len + count > decode_limits.globals) return error.TooManyGlobals;
    while (count > 0) : (count -= 1) {
        const entry_at = r.offset();
        openEntry();
        defer entry_defer = false;
        const gt = readGlobalType(r, d.type_kinds) catch |e| return sharedFlagAfterUnknown(d, r, entry_at, e);
        const init = try readConstExprBytes(d, r); // init expression
        try closeEntry(d, entry_at);
        try d.global_space.append(d.a, gt);
        try d.global_init_space.append(d.a, init);
    }
}

fn decodeExportSection(d: *Decoder, r: *Reader) Error![]const Export {
    const count = try r.readVarU32(); // the entries run until one finds the data's end (`Reader.vecCap`)
    // C50 item 2 (contract v44): refused before the list is allocated.
    if (count > decode_limits.exports) return error.TooManyExports;
    const list = try d.a.alloc(Export, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == list.len) return r.eofHere();
        const e = &list[vi];
        const entry_at = r.offset(); // C50 stage B: an index refusal names the ENTRY, as wasm-tools does
        e.name = try readName(d.a, r);
        const kind: types.ExternKind = @enumFromInt(try r.readByte());
        // The kind is judged BEFORE the index is read, so its refusal names the kind byte.
        switch (kind) {
            .func, .table, .memory, .global, .tag => {},
            else => return error.UnknownExternKind,
        }
        e.index = try r.readVarU32();
        e.type = exportedType(d, kind, e.index) catch |err| return failAt(d, entry_at, err);
        try addTypeSize(d, entry_at, e.type);
    }
    return list;
}

/// Refuse with `err`, naming offset `at` unless an inner level already named one (C50 stage B).
fn failAt(d: *Decoder, at: usize, err: Error) Error {
    if (d.err_at.* == null) d.err_at.* = at;
    return err;
}

/// The type an export of `kind` and `index` names (the kind already judged by the caller).
fn exportedType(d: *Decoder, kind: types.ExternKind, index: u32) Error!Extern {
    return switch (kind) {
        .func => .{ .func = spaceAt(FuncType, d.func_space, index) catch |e| return noteWith(d, .export_func, index, e) },
        .table => .{ .table = spaceAt(TableType, d.table_space, index) catch |e| return noteWith(d, .export_table, index, e) },
        .memory => .{ .memory = spaceAt(MemoryType, d.mem_space, index) catch |e| return noteWith(d, .export_memory, index, e) },
        .global => .{ .global = spaceAt(GlobalType, d.global_space, index) catch |e| return noteWith(d, .export_global, index, e) },
        .tag => .{ .tag = spaceAt(FuncType, d.tag_space, index) catch |e| return noteWith(d, .export_tag, index, e) },
        else => error.UnknownExternKind,
    };
}

/// Refuse with `err`, noting what its message names (C50 stage B) unless a note is already set.
fn noteWith(d: *Decoder, what: What, value: u64, err: Error) Error {
    if (d.note.what == .none) {
        d.note.what = what;
        d.note.value = value;
    }
    return err;
}

fn spaceAt(comptime T: type, space: std.ArrayList(T), index: u32) Error!T {
    if (index >= space.items.len) return error.IndexOutOfRange;
    return space.items[index];
}

fn decodeLocals(a: std.mem.Allocator, r: *Reader, kinds: []const CompKind) Error![]const Local {
    // 🔒 C50 stage C, wasmtime's ORDER: the groups are read one by one, so a bad local TYPE is refused
    // where it stands rather than the group count being weighed against the bytes left first. Still
    // bounded: the list GROWS as groups are read (each costs ≥ 2 input bytes), never pre-allocated
    // from the count, so a huge count with few bytes stops at the end of the entry.
    const n = try r.readVarU32();
    var locals: std.ArrayList(Local) = .empty;
    var i: u32 = 0;
    while (i < n) : (i += 1) {
        const group_at = r.pos;
        const count = try r.readVarU32();
        const ty = readValType(r, kinds) catch |e| {
            // An UNKNOWN type index is named at the group's first byte (its count), as wasm-tools 1.263
            // does (measured: one group, the second group, a 2-byte count, `ref` and `ref null`); a
            // malformed type keeps its own byte.
            if (e == error.IndexOutOfRange and heap_unknown != null) r.mark = group_at;
            return e;
        };
        try locals.append(a, .{ .count = count, .type = ty });
    }
    return locals.toOwnedSlice(a);
}

/// Copy a length-prefixed byte vector into arena-owned memory.
fn readByteVec(a: std.mem.Allocator, r: *Reader) Error![]const u8 {
    const n = try r.readVarU32();
    const src = try r.readBytes(n);
    const dst = try a.alloc(u8, n);
    @memcpy(dst, src);
    return dst;
}

/// Capture the raw bytes of a constant expression (through its `end`) so it can
/// be evaluated later (e.g. a data-segment offset).
/// A constant expression's bytes, up to and including its first `end`, copied out. 🔒 Each instruction is
/// DECODED here, by the same decoder bodies use (`opcode.decodeInstr`), and the result discarded (review
/// round 7; owner: decode while parsing, keep the bytes): a malformed expression — an illegal opcode, a
/// bad immediate — is refused while PARSING, at its byte, in its entry's order, as wasm-tools does. It
/// was a hand-kept skimmer that knew only the constant instructions' immediates, treated every other
/// byte as an instruction without one, and left the fault to validation.
fn readConstExprBytes(d: *Decoder, r: *Reader) Error![]const u8 {
    const a = d.a;
    const start = r.pos;
    // The expression ends at its FIRST `end`, as wasm-tools reads it; a control frame opened before it
    // is still open there, and refused just past it.
    var opened = false;
    while (true) {
        // Noted, so the refusal is worded as the instruction's, not the section's (review round 8).
        const op = (opcode.decodeInstr(a, r) catch |e| return noteWith(d, .const_expr, 0, e)).op;
        if (op == .end) break;
        if (op == .block or op == .loop or op == .@"if" or op == .try_table or op == .try_) opened = true;
    }
    if (opened) return refuseAfter(r, error.ControlFramesRemain);
    const src = r.bytes[start..r.pos];
    const dst = try a.alloc(u8, src.len);
    @memcpy(dst, src);
    return dst;
}

fn readFuncVec(a: std.mem.Allocator, r: *Reader) Error![]const u32 {
    const n = try r.readVarU32();
    if (n > decode_limits.element_items) return error.TooManyElementItems; // C50 item 2, before the alloc
    const funcs = try a.alloc(u32, r.vecCap(n));
    for (0..n) |vi| {
        if (vi == funcs.len) return r.eofHere();
        funcs[vi] = try r.readVarU32();
    }
    return funcs;
}

/// Read a vector of element const-expressions (each terminated by `end`).
fn readExprVec(d: *Decoder, r: *Reader) Error![]const []const u8 {
    const n = try r.readVarU32();
    if (n > decode_limits.element_items) return error.TooManyElementItems; // C50 item 2, before the alloc
    const exprs = try d.a.alloc([]const u8, r.vecCap(n));
    for (0..n) |vi| {
        if (vi == exprs.len) return r.eofHere();
        exprs[vi] = try readConstExprBytes(d, r);
    }
    return exprs;
}

const no_funcs: []const u32 = &.{};
const no_exprs: []const []const u8 = &.{};

/// Decode the element section (§5.5.12): all 8 flag variants — active /
/// passive / declarative, in either the func-index or const-expr form.
fn decodeElementSection(d: *Decoder, r: *Reader) Error![]const Element {
    const count = try r.readVarU32(); // the entries run until one finds the data's end (`Reader.vecCap`)
    // C50 item 2 (contract v44): refused before the list is allocated.
    if (count > decode_limits.element_segments) return error.TooManyElementSegments;
    const list = try d.a.alloc(Element, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == list.len) return r.eofHere();
        const e = &list[vi];
        const seg_at = r.offset(); // an over-long item list names its SEGMENT, as wasmtime (review BASIC-2)
        openEntry();
        defer entry_defer = false;
        const flags = try r.readVarU32();
        // 🚨 **Flags 0–7 only** (§5.5.12; 2026-10-24). The bits below were read and nothing above
        // them was refused, so a segment was decoded as `flags & 7`: flags `8` with a valid flags-0
        // tail VALIDATED where wasm-tools, wasmrt and binaryang refuse it. Found by wasmrt's
        // differential fuzz (`0x41`, `0x4b`, `0x0d`, which only failed later, on their layouts).
        if (flags > 7) return refuseAfter(r, error.MalformedFlag);
        e.table_index = 0;
        e.offset_expr = &.{};
        e.funcs = no_funcs;
        e.exprs = no_exprs;
        e.elem_type = .funcref;
        // bit0: 0 = active; bit1 (when bit0=1): 0 = passive, 1 = declarative.
        e.mode = if (flags & 0b001 == 0) .active else if (flags & 0b010 == 0) .passive else .declarative;
        // bit1 (of active) selects an explicit table index; bit2 selects the expr form.
        if (e.mode == .active and (flags & 0b010) != 0) e.table_index = try r.readVarU32();
        if (e.mode == .active) e.offset_expr = try readConstExprBytes(d, r);
        if (flags & 0b100 == 0) {
            // Func-index form. Non-flag-0 variants carry a leading elemkind byte.
            // elemkind: 0x00 (funcref) is the only one; any other byte is refused there, as
            // wasm-tools does ("invalid leading byte … for external kind"; review HARD-2).
            if (flags != 0 and try r.readByte() != 0x00) return error.UnknownExternKind;
            e.funcs = readFuncVec(d.a, r) catch |err| return if (err == error.TooManyElementItems) failAt(d, seg_at, err) else err;
            // §5.5.12 gives forms 0–3 the type `(ref func)` — NON-nullable — not
            // `funcref`: each entry expands to `ref.func y`, which can never be
            // null. Only form 4 defaults to nullable `funcref`. Recording them
            // all as `funcref` was invisible while the segment/table type check
            // normalized nullability away; once that check became real subtyping
            // (§3.5.11), it rejected every funcidx segment aimed at a
            // `(ref func)` table — four valid `elem.wast` modules.
            e.elem_type = .funcref_nn;
        } else {
            // Const-expr form. Non-flag-4 variants carry a leading reftype byte.
            if (flags != 4) e.elem_type = try readValType(r, d.type_kinds);
            e.exprs = readExprVec(d, r) catch |err| return if (err == error.TooManyElementItems) failAt(d, seg_at, err) else err;
        }
        try closeEntry(d, seg_at);
    }
    return list;
}

fn decodeDataSection(d: *Decoder, r: *Reader) Error![]const DataSegment {
    const count = try r.readVarU32(); // the entries run until one finds the data's end (`Reader.vecCap`)
    // C50 item 2 (contract v44): refused before the list is allocated.
    if (count > decode_limits.data_segments) return error.TooManyDataSegments;
    const list = try d.a.alloc(DataSegment, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == list.len) return r.eofHere();
        const seg = &list[vi];
        switch (try r.readVarU32()) { // segment flags (§5.5.14)
            0 => seg.* = .{ .active = true, .mem_index = 0, .offset_expr = try readConstExprBytes(d, r), .bytes = try readByteVec(d.a, r) },
            1 => seg.* = .{ .active = false, .mem_index = 0, .offset_expr = &.{}, .bytes = try readByteVec(d.a, r) },
            2 => seg.* = .{ .active = true, .mem_index = try r.readVarU32(), .offset_expr = try readConstExprBytes(d, r), .bytes = try readByteVec(d.a, r) },
            else => return noteWith(d, .data_flags, 0, error.UnsupportedOpcode),
        }
    }
    return list;
}

/// `payload_base` is the code section payload's absolute offset in the module,
/// so each body can record where its bytes live in the original binary.
/// `file_after`: the module's bytes after this section; `overrun`: the declared size ran past them.
fn decodeCodeSection(d: *Decoder, r: *Reader, payload_base: usize, file_after: usize, overrun: bool) Error![]const Code {
    // 🔒 C50 stage C, wasmtime's ORDER: the code count is compared with the function count as soon as
    // it is read.
    //
    // A count cut off by the section's end is named at the count's FIRST byte when more of the module
    // follows the section, and at the missing byte when the module ends there — wasm-tools' offsets,
    // measured on every section kind: only the code section names the count itself (review 2026-12-02,
    // the round-6 hardening re-review; `Reader.nextByte` names the missing byte everywhere else).
    const count_at = r.pos;
    const count = r.readVarU32() catch |e| {
        if (e == error.UnexpectedEof and file_after > 0) r.mark = count_at;
        return e;
    };
    if (count != d.defined_funcs) return error.FunctionCodeMismatch;
    d.seen_code = true;

    // 🔒 TWO passes, as wasm-tools reads the section (measured; review below-floor items, 2026-12-02):
    // first EVERY entry is FRAMED (its size, its bytes) and the section's own end judged — "trailing
    // bytes" before any body is parsed — then each body is parsed. An entry whose bytes run past the
    // section is an end-of-file named at its SIZE when the module holds those bytes after the section,
    // and at its body's start when it does not.
    const Frame = struct { bytes: []const u8, at: usize };
    const frames = try d.a.alloc(Frame, r.vecCap(count));
    for (0..count) |vi| {
        if (vi == frames.len) return r.eofHere();
        const size_at = r.pos;
        const entry_size = try r.readVarU32();
        if (entry_size > r.remaining()) {
            r.mark = if (entry_size - r.remaining() <= file_after) size_at else r.pos;
            return error.UnexpectedEof;
        }
        // C50 item 2 (contract v44): a function body's size, before its bytes are read — judged only once
        // the entry's bytes are known to be there (review round 7, F6: a size past the limit that ALSO ran
        // off the end read "function body size count exceeds …"; wasm-tools 1.263 says end-of-file).
        if (entry_size > decode_limits.function_body_bytes) return refuseAfter(r, error.FunctionBodyTooLarge);
        frames[vi] = .{ .bytes = try r.readBytes(entry_size), .at = r.pos - entry_size };
    }
    if (!r.atEnd() or overrun) {
        r.mark = r.pos; // the first byte past the last entry: "trailing bytes at end of section"
        return error.SectionSizeMismatch;
    }

    const list = try d.a.alloc(Code, frames.len);
    for (list, frames) |*c, fr| {
        // Each entry is a byte-counted (locals ++ body) blob; decode within it
        // so a malformed local vector can't run past the entry.
        var er = Reader.initAt(fr.bytes, r.base + fr.at);
        // C50 item 3, stage A: the innermost reader records where it refused (see `Diagnostic`).
        errdefer if (d.err_at.* == null) {
            d.err_at.* = er.errOffset();
        };
        c.locals = try decodeLocals(d.a, &er, d.type_kinds);
        const rest = fr.bytes[er.pos..]; // instruction bytes, incl. terminating end
        const owned = try d.a.alloc(u8, rest.len);
        @memcpy(owned, rest);
        c.body = owned;
        // Saturate rather than `@intCast`: `body_offset` is a `u32` and this sum
        // is a `usize`, so a >4 GiB module (impossible via the CLI's 64 MB read
        // cap, but the C ABI takes arbitrary embedder bytes) made the cast
        // out-of-range — illegal behaviour in the shipped ReleaseFast build.
        // The offset is only ever used to label a trap backtrace, so a clamped
        // value is a cosmetically wrong line number instead of UB.
        c.body_offset = std.math.cast(u32, payload_base + fr.at + er.pos) orelse std.math.maxInt(u32);
    }
    return list;
}

// --- Tests -----------------------------------------------------------------

test "decodes an empty module (header only)" {
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 };
    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();
    try std.testing.expectEqual(@as(u32, 1), m.version);
    try std.testing.expectEqual(@as(usize, 0), m.sections.len);
    try std.testing.expectEqual(@as(usize, 0), m.comp_types.len);
}

test "indexes a single custom section" {
    // custom section: id 0, size 1, payload = name-length 0 (empty name, no content).
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x00, 0x01, 0x00 };
    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();
    try std.testing.expectEqual(@as(usize, 1), m.sections.len);
    const s = m.section(.custom).?;
    try std.testing.expectEqual(@as(usize, 1), s.size);
    try std.testing.expectEqual(@as(usize, 10), s.offset);
}

test "names must be valid UTF-8 (§5.2.4)" {
    const gpa = std.testing.allocator;

    // A custom-section id of a lone continuation byte (0x80) — never valid UTF-8.
    {
        const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
            [_]u8{ 0x00, 0x02, 0x01, 0x80 };
        try std.testing.expectError(error.InvalidUtf8, Module.decode(gpa, &bytes));
    }
    // The same bytes with a valid 1-byte name still decode, so the test is
    // discriminating on the ENCODING, not on the length or framing.
    {
        const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
            [_]u8{ 0x00, 0x02, 0x01, 'x' };
        var m = try Module.decode(gpa, &bytes);
        defer m.deinit();
        try std.testing.expectEqual(@as(usize, 1), m.sections.len);
    }
    // An EXPORT name goes through `readName` instead. Module: one empty func,
    // exported under a truncated 2-byte sequence (0xC3 with no continuation).
    {
        const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
            [_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00 } ++ // type: [] -> []
            [_]u8{ 0x03, 0x02, 0x01, 0x00 } ++ // function: one func of type 0
            [_]u8{ 0x07, 0x05, 0x01, 0x01, 0xC3, 0x00, 0x00 } ++ // export "\xC3" func 0
            [_]u8{ 0x0a, 0x04, 0x01, 0x02, 0x00, 0x0b }; // code: one empty body
        try std.testing.expectError(error.InvalidUtf8, Module.decode(gpa, &bytes));
    }
}

test "rejects a bad magic" {
    const bytes = [_]u8{ 'n', 'o', 'p', 'e', 0x01, 0x00, 0x00, 0x00 };
    try std.testing.expectError(error.BadMagic, Module.decode(std.testing.allocator, &bytes));
}

test "element-segment flags above 7 are malformed, whatever follows them" {
    // 🚨 The decoder read bits 0–2 and refused nothing above, so flags `8` with a valid flags-0
    // tail decoded as flags 0 (wasmrt's differential fuzz; re-measured on 4.0.0). Each case below
    // carries flags-0's layout — an offset and one function index — so a refusal can come only
    // from the flags. Flags 0 is the control.
    const S = struct {
        fn module(flags: u8) [39]u8 {
            return types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++ [_]u8{
                0x01, 0x04, 0x01, 0x60, 0x00, 0x00, // type: [] -> []
                0x03, 0x02, 0x01, 0x00, // one function
                0x04, 0x04, 0x01, 0x70, 0x00, 0x01, // one funcref table, min 1
                0x09, 0x07, 0x01, flags, 0x41, 0x00, 0x0b, 0x01, 0x00, // elem: flags, (i32.const 0), [0]
                0x0a, 0x04, 0x01, 0x02, 0x00, 0x0b, // the body
            };
        }
    };
    {
        const ok = S.module(0);
        var m = try Module.decode(std.testing.allocator, &ok);
        m.deinit();
    }
    for ([_]u8{ 8, 0x0d, 0x41, 0x4b, 0x7f }) |f| {
        const bad = S.module(f);
        try std.testing.expectError(error.MalformedFlag, Module.decode(std.testing.allocator, &bad));
    }
}

test "rejects an unsupported version" {
    const bytes = types.magic ++ [_]u8{ 0x02, 0x00, 0x00, 0x00 };
    try std.testing.expectError(error.UnsupportedVersion, Module.decode(std.testing.allocator, &bytes));
}

test "rejects an undefined value-type byte" {
    // type section: one func type with a single param byte 0x50 (not a valtype;
    // 0x69–0x74 are now the GC/ref-type bytes, so pick one well outside that).
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x05, 0x01, 0x60, 0x01, 0x50, 0x00 };
    try std.testing.expectError(error.BadValType, Module.decode(std.testing.allocator, &bytes));
}

test "rejects a reserved global-mutability byte" {
    // global section: one global i32 with mutability byte 0x02 (only 0/1 valid).
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x06, 0x04, 0x01, 0x7f, 0x02, 0x0b };
    try std.testing.expectError(error.MalformedFlag, Module.decode(std.testing.allocator, &bytes));
}

test "rejects a duplicate or out-of-order section (§5.5.2)" {
    // 16 of `binary.wast`'s 25 accept-invalid failures were this one rule. A
    // duplicate was the worse half: the second decode just REASSIGNED the field,
    // so the module built from the last copy and the first silently vanished.
    const hdr = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 };
    const cases = [_][]const u8{
        &(hdr ++ [_]u8{ 0x07, 0x01, 0x00, 0x07, 0x01, 0x00 }), // export twice
        &(hdr ++ [_]u8{ 0x08, 0x01, 0x00, 0x08, 0x01, 0x00 }), // start twice
        &(hdr ++ [_]u8{ 0x02, 0x01, 0x00, 0x01, 0x01, 0x00 }), // import before type
        &(hdr ++ [_]u8{ 0x05, 0x01, 0x00, 0x04, 0x01, 0x00 }), // memory before table
    };
    for (cases) |bytes|
        try std.testing.expectError(error.SectionOrder, Module.decode(std.testing.allocator, bytes));

    // ...but the order is NOT ascending id, and getting that wrong would refuse
    // valid modules instead. `tag` (13) belongs between memory (5) and global
    // (6); `data_count` (12) between element (9) and code (10). Both must decode.
    const tag_then_global = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00 } ++ // type: () -> ()
        [_]u8{ 0x0d, 0x03, 0x01, 0x00, 0x00 } ++ // tag: one tag of type 0
        [_]u8{ 0x06, 0x04, 0x01, 0x7f, 0x00, 0x0b }; // global: i32 const 0
    var m = try Module.decode(std.testing.allocator, &tag_then_global);
    defer m.deinit();
    try std.testing.expectEqual(@as(usize, 1), m.tags.len);
}

test "rejects a section whose declared size leaves trailing bytes (§5.5.1)" {
    // A type section sized for TWO func types but declaring a count of one. The
    // vector parsed fine and the extra `\60\00\00` was simply dropped, so the
    // module built — `binary.wast` calls this "section size mismatch" and has
    // seven of them (type/import/global/export/elem/data/data-segment).
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x07, 0x01, 0x60, 0x00, 0x00, 0x60, 0x00, 0x00 };
    try std.testing.expectError(error.SectionSizeMismatch, Module.decode(std.testing.allocator, &bytes));
}

test "rejects a self-referential supertype (would otherwise hang isSubtype)" {
    // type section: one type = sub (0x50) with supertype [0] (itself), func [] -> [].
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x07, 0x01, 0x50, 0x01, 0x00, 0x60, 0x00, 0x00 };
    try std.testing.expectError(error.SupertypeNotBefore, Module.decode(std.testing.allocator, &bytes));
}

test "decodes and resolves type/import/function/export sections" {
    // (i32,i32)->i32 ; import env.add:func 0 ; one defined func of type 0 ;
    // export "run" = func 1 (imported func is index 0, defined func is index 1).
    const bytes =
        types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x07, 0x01, 0x60, 0x02, 0x7f, 0x7f, 0x01, 0x7f } ++
        [_]u8{ 0x02, 0x0b, 0x01, 0x03, 'e', 'n', 'v', 0x03, 'a', 'd', 'd', 0x00, 0x00 } ++
        [_]u8{ 0x03, 0x02, 0x01, 0x00 } ++
        [_]u8{ 0x07, 0x07, 0x01, 0x03, 'r', 'u', 'n', 0x00, 0x01 } ++
        // The defined function's body (no locals, `end`). Since C50 stage C a function section with
        // no code section is refused at decode, as wasmtime does, so the fixture carries one.
        [_]u8{ 0x0a, 0x04, 0x01, 0x02, 0x00, 0x0b };

    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();

    try std.testing.expectEqual(@as(usize, 5), m.sections.len);
    try std.testing.expectEqual(@as(usize, 1), m.comp_types.len);
    try std.testing.expectEqualSlices(types.ValType, &.{ .i32, .i32 }, m.comp_types[0].func.params);
    try std.testing.expectEqualSlices(types.ValType, &.{.i32}, m.comp_types[0].func.results);

    try std.testing.expectEqual(@as(usize, 1), m.imports.len);
    try std.testing.expectEqualStrings("env", m.imports[0].module);
    try std.testing.expectEqualStrings("add", m.imports[0].name);
    try std.testing.expectEqual(types.ExternKind.func, m.imports[0].type.kind());
    try std.testing.expectEqualSlices(types.ValType, &.{ .i32, .i32 }, m.imports[0].type.func.params);

    try std.testing.expectEqualSlices(u32, &.{0}, m.functions);

    try std.testing.expectEqual(@as(usize, 1), m.exports.len);
    try std.testing.expectEqualStrings("run", m.exports[0].name);
    try std.testing.expectEqual(types.ExternKind.func, m.exports[0].type.kind());
    try std.testing.expectEqual(@as(u32, 1), m.exports[0].index);
    // export "run" resolves to the (i32,i32)->i32 signature of defined func 1.
    try std.testing.expectEqualSlices(types.ValType, &.{ .i32, .i32 }, m.exports[0].type.func.params);
    try std.testing.expectEqualSlices(types.ValType, &.{.i32}, m.exports[0].type.func.results);
}

test "decodes GC struct and array composite types (packed fields)" {
    // type section, 2 types:
    //   0: (struct (field (mut i32)) (field i64))     -> 5f 02  7f 01  7e 00
    //   1: (array (field (mut i8)))                   -> 5e  78 01
    const payload = [_]u8{ 0x02, 0x5f, 0x02, 0x7f, 0x01, 0x7e, 0x00, 0x5e, 0x78, 0x01 };
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, payload.len } ++ payload;

    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();

    try std.testing.expectEqual(@as(usize, 2), m.comp_types.len);
    const st = m.structFields(0).?;
    try std.testing.expectEqual(@as(usize, 2), st.len);
    try std.testing.expectEqual(StorageType{ .val = .i32 }, st[0].storage);
    try std.testing.expect(st[0].mutable);
    try std.testing.expectEqual(StorageType{ .val = .i64 }, st[1].storage);
    try std.testing.expect(!st[1].mutable);
    const arr = m.arrayField(1).?;
    try std.testing.expectEqual(StorageType.i8, arr.storage); // packed
    try std.testing.expect(arr.mutable);
    try std.testing.expect(arr.storage.isPacked());
    try std.testing.expectEqual(types.ValType.i32, arr.storage.unpacked()); // projects to i32
}

test "GC rec group: a struct field forward-references a later type (concrete ref)" {
    // (rec (struct (field (ref 1))) (struct (field i32)))
    //   01                 ; 1 rectype
    //   4e 02              ; rec group of 2 sub types
    //   5f 01  64 01 00    ; struct{ (ref $1) }  -- forward ref to type 1
    //   5f 01  7f 00       ; struct{ i32 }
    const payload = [_]u8{ 0x01, 0x4e, 0x02, 0x5f, 0x01, 0x64, 0x01, 0x00, 0x5f, 0x01, 0x7f, 0x00 };
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, payload.len } ++ payload;

    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();

    try std.testing.expectEqual(@as(usize, 2), m.comp_types.len);
    // The forward `(ref 1)` decodes to a non-null concrete reference to type 1
    // (the kind pre-scan sees type 1 is a struct → the struct family head).
    const f0 = m.structFields(0).?[0].storage.val;
    try std.testing.expect(f0.isConcrete());
    try std.testing.expect(f0.isNonNullRef());
    try std.testing.expectEqual(@as(u32, 1), f0.concreteIndex());
    try std.testing.expectEqual(types.ValType.RefHeap.@"struct", f0.refHeap());
    try std.testing.expectEqual(StorageType{ .val = .i32 }, m.structFields(1).?[0].storage);
}

test "decodes a code section with locals and a body" {
    // (func (param i32 i32) (result i32) (local i32)
    //    local.get 0  local.get 1  i32.add)   ; export "add" (func 0)
    const bytes =
        types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x07, 0x01, 0x60, 0x02, 0x7f, 0x7f, 0x01, 0x7f } ++ // type
        [_]u8{ 0x03, 0x02, 0x01, 0x00 } ++ // function: 1 func of type 0
        [_]u8{ 0x07, 0x07, 0x01, 0x03, 'a', 'd', 'd', 0x00, 0x00 } ++ // export
        // code: 1 entry, size 9 = locals(01 01 7f) ++ body(20 00 20 01 6a 0b)
        [_]u8{ 0x0a, 0x0b, 0x01, 0x09, 0x01, 0x01, 0x7f, 0x20, 0x00, 0x20, 0x01, 0x6a, 0x0b };

    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();

    try std.testing.expectEqual(@as(usize, 1), m.code.len);
    try std.testing.expectEqual(@as(usize, 1), m.code[0].locals.len);
    try std.testing.expectEqual(@as(u32, 1), m.code[0].locals[0].count);
    try std.testing.expectEqual(types.ValType.i32, m.code[0].locals[0].type);
    try std.testing.expectEqual(@as(u64, 1), m.code[0].localCount());
    try std.testing.expectEqualSlices(u8, &.{ 0x20, 0x00, 0x20, 0x01, 0x6a, 0x0b }, m.code[0].body);

    // export "add" still resolves to the defined function's signature.
    try std.testing.expectEqual(types.ExternKind.func, m.exports[0].type.kind());
    try std.testing.expectEqualSlices(types.ValType, &.{.i32}, m.exports[0].type.func.results);
}

test "the SYNTHETIC non-null valtype tags are refused, not decoded" {
    // 🚨 These nine bytes were wazmrt's own INTERNAL `ValType` tags, accepted here so the decoder
    // could round-trip the assembler's output. The assembler stopped writing them (2026-08-17 for
    // `emitValType`; Track B-a for the second emitter), and the readers were never updated — so
    // wazmrt kept accepting binaries **every other runtime refuses**.
    //
    // Measured against the sibling on the same bytes, before the fix:
    //   a func type whose param byte is 0x66  ->  wazmrt: "validation: OK"
    //                                             wasmrt: "byte is not a defined value type"
    //
    // ⚠️⚠️ `0x62` is the custom-descriptors `exact` former, so this reader was squatting on real
    // spec syntax that `readHeapTypeRefEx` — in THIS FILE — already reads correctly. Two readers,
    // one file, one byte, two answers.
    //
    // 🎓 *Our assembler is not an oracle for our decoder.* Fixing the producer left the consumer
    // accepting what nothing produces, which is the same blind spot one level up.
    for ([_]u8{ 0x68, 0x67, 0x66, 0x65, 0x62, 0x61, 0x59, 0x58, 0x57 }) |synthetic| {
        // type section: 1 type = func, 1 param (the synthetic byte), 0 results.
        const bytes =
            types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
            [_]u8{ 0x01, 0x05, 0x01, 0x60, 0x01 } ++ [_]u8{synthetic} ++ [_]u8{0x00};
        try std.testing.expectError(error.BadValType, Module.decode(std.testing.allocator, &bytes));
    }

    // 🔒 The control, and the half that must NOT change: the real encodings still decode.
    // `0x6e` is `anyref`, and `0x64 0x6e` is the genuine `(ref any)` the `_nn` values exist for —
    // removing the synthetic arms must not have taken the legitimate form with them.
    for ([_][]const u8{ &.{0x6e}, &.{ 0x64, 0x6e }, &.{ 0x64, 0x69 } }) |enc| {
        var buf: [32]u8 = undefined;
        const head = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 };
        @memcpy(buf[0..head.len], &head);
        var n = head.len;
        buf[n] = 0x01; // type section
        buf[n + 1] = @intCast(3 + enc.len + 1); // payload size
        buf[n + 2] = 0x01; // one type
        buf[n + 3] = 0x60; // func
        buf[n + 4] = 0x01; // one param
        n += 5;
        @memcpy(buf[n..][0..enc.len], enc);
        n += enc.len;
        buf[n] = 0x00; // no results
        n += 1;
        var m = try Module.decode(std.testing.allocator, buf[0..n]);
        defer m.deinit();
        try std.testing.expectEqual(@as(usize, 1), m.comp_types.len);
    }
}

test "resolves a memory export with limits" {
    // memory section: one memory, limits {min=1,max=2}; export "mem" memory 0.
    const bytes =
        types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x05, 0x04, 0x01, 0x01, 0x01, 0x02 } ++ // memory: count 1, flag 1, min 1, max 2
        [_]u8{ 0x07, 0x07, 0x01, 0x03, 'm', 'e', 'm', 0x02, 0x00 };

    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();
    try std.testing.expectEqual(@as(usize, 1), m.exports.len);
    try std.testing.expectEqual(types.ExternKind.memory, m.exports[0].type.kind());
    try std.testing.expectEqual(@as(u32, 1), m.exports[0].type.memory.limits.min);
    try std.testing.expectEqual(@as(?u64, 2), m.exports[0].type.memory.limits.max);
}

test "reads function names from the name section" {
    // custom section "name": subsection 1 (function names) = [ (0,"hi"), (3,"bye") ].
    //   nameassoc vec: count=2, then (idx, len, bytes) each.
    const namemap = [_]u8{ 0x02, 0x00, 0x02, 'h', 'i', 0x03, 0x03, 'b', 'y', 'e' };
    const bytes =
        types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        // custom section payload = namelen(1) + "name"(4) + sub0(5) + sub1(12) = 22.
        [_]u8{ 0x00, 0x16, 0x04, 'n', 'a', 'm', 'e' } ++
        [_]u8{ 0x00, 0x03, 0x02, 'm', 'd' } ++ // subsection 0 (module name) — skipped
        [_]u8{ 0x01, 0x0a } ++ namemap; // subsection 1 (function names), size 10

    var m = try Module.decode(std.testing.allocator, &bytes);
    defer m.deinit();

    try std.testing.expectEqualStrings("hi", m.funcName(0).?);
    try std.testing.expectEqualStrings("bye", m.funcName(3).?);
    try std.testing.expectEqual(@as(?[]const u8, null), m.funcName(1)); // gap in the vec
    try std.testing.expectEqual(@as(?[]const u8, null), m.funcName(9)); // past the end
}

test "a module without a name section has no names, and a malformed one is not an error" {
    // No custom section at all.
    const plain = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 };
    var m1 = try Module.decode(std.testing.allocator, &plain);
    defer m1.deinit();
    try std.testing.expectEqual(@as(?[]const u8, null), m1.func_names);
    try std.testing.expectEqual(@as(?[]const u8, null), m1.funcName(0));

    // A name section whose function subsection is truncated mid-entry. The name
    // section is a convention, not validation: it must never fail the module,
    // and must not fail the trap report that is already reporting a failure.
    const truncated =
        types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x00, 0x0b, 0x04, 'n', 'a', 'm', 'e' } ++
        [_]u8{ 0x01, 0x04, 0x02, 0x00, 0x05, 'h' }; // claims 2 entries + a 5-byte name, has 1 byte
    var m2 = try Module.decode(std.testing.allocator, &truncated);
    defer m2.deinit();
    try std.testing.expectEqual(@as(?[]const u8, null), m2.funcName(0)); // degrades to "no name"
}

// 🔒 Letter C50 item 2 (contract v44): the implementation limits. Each "one past" module is refused at
// decode, and where it is cheap to build, the module AT the limit decodes.
const limit_test = struct {
    fn leb(list: *std.ArrayList(u8), a: std.mem.Allocator, v: usize) !void {
        var n = v;
        while (true) {
            var b: u8 = @intCast(n & 0x7f);
            n >>= 7;
            if (n != 0) b |= 0x80;
            try list.append(a, b);
            if (n == 0) break;
        }
    }
    /// A module of `(id, payload)` sections, after the header.
    fn module(a: std.mem.Allocator, sections: []const struct { u8, []const u8 }) ![]u8 {
        var out: std.ArrayList(u8) = .empty;
        try out.appendSlice(a, &.{ 0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00 });
        for (sections) |s| {
            try out.append(a, s[0]);
            try leb(&out, a, s[1].len);
            try out.appendSlice(a, s[1]);
        }
        return out.toOwnedSlice(a);
    }
    /// A vector of `n` copies of `item`, with its count.
    fn vec(a: std.mem.Allocator, n: usize, item: []const u8) ![]u8 {
        var out: std.ArrayList(u8) = .empty;
        try leb(&out, a, n);
        for (0..n) |_| try out.appendSlice(a, item);
        return out.toOwnedSlice(a);
    }
    /// A count alone: the limits read from `readVarU32` refuse before any entry is read.
    fn count(a: std.mem.Allocator, n: usize) ![]u8 {
        var out: std.ArrayList(u8) = .empty;
        try leb(&out, a, n);
        return out.toOwnedSlice(a);
    }
    fn refused(expected: Error, bytes: []const u8) !void {
        try std.testing.expectError(expected, Module.decode(std.testing.allocator, bytes));
    }
    fn accepted(bytes: []const u8) !void {
        var m = try Module.decode(std.testing.allocator, bytes);
        m.deinit();
    }
};

test "C50: the index-space counts are refused one past their limit" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const T = limit_test;
    const L = decode_limits;
    // Types: 1,000,001 `() -> ()` (the pre-scan refuses before anything per type is kept).
    try T.refused(error.TooManyTypes, try T.module(a, &.{.{ 1, try T.vec(a, L.types + 1, &.{ 0x60, 0x00, 0x00 }) }}));
    // Functions: one type, 1,000,001 functions declared (refused before the list is allocated).
    try T.refused(error.TooManyFunctions, try T.module(a, &.{
        .{ 1, &.{ 0x01, 0x60, 0x00, 0x00 } },
        .{ 3, try T.vec(a, L.functions + 1, &.{0x00}) },
    }));
    // Imports, exports, tags: vectors whose count needs at least as many bytes behind it.
    try T.refused(error.TooManyImports, try T.module(a, &.{.{ 2, try T.vec(a, L.imports + 1, &.{0x00}) }}));
    try T.refused(error.TooManyExports, try T.module(a, &.{.{ 7, try T.vec(a, L.exports + 1, &.{0x00}) }}));
    try T.refused(error.TooManyTags, try T.module(a, &.{
        .{ 1, &.{ 0x01, 0x60, 0x00, 0x00 } },
        .{ 13, try T.vec(a, L.tags + 1, &.{0x00}) },
    }));
    // Tables and globals read their count directly: the count alone is refused.
    try T.refused(error.TooManyTables, try T.module(a, &.{.{ 4, try T.count(a, L.tables + 1) }}));
    try T.refused(error.TooManyGlobals, try T.module(a, &.{.{ 6, try T.count(a, L.globals + 1) }}));
    // Element and data segments, and the data count section.
    try T.refused(error.TooManyElementSegments, try T.module(a, &.{.{ 9, try T.vec(a, L.element_segments + 1, &.{0x00}) }}));
    try T.refused(error.TooManyDataSegments, try T.module(a, &.{.{ 11, try T.vec(a, L.data_segments + 1, &.{0x00}) }}));
    try T.refused(error.TooManyDataSegments, try T.module(a, &.{.{ 12, try T.count(a, L.data_segments + 1) }}));
}

test "v46 (letter C62): 100 memories and subtype depth 63 — accepted at, refused one past, in wasm-tools' words and offsets" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const T = limit_test;
    const L = decode_limits;
    const at = struct {
        // The absolute offset of `pos` inside the LAST section's payload `p` of module `m`.
        fn f(m: []const u8, p: []const u8, pos: usize) usize {
            return m.len - p.len + pos;
        }
    }.f;
    const words = struct {
        fn f(m: []const u8, want_err: anyerror, want_at: usize, want: []const u8) !void {
            var diag: Diagnostic = .{};
            try std.testing.expectError(want_err, decodeDiag(std.testing.allocator, m, &diag));
            try std.testing.expectEqual(want_at, diag.offset);
            var buf: [160]u8 = undefined;
            try std.testing.expectEqualStrings(want, diag.words(want_err, m, &buf));
        }
    }.f;
    const mem_words = "memories count exceeds limit of 100";
    const mem = [_]u8{ 0x00, 0x00 }; // flags 0, min 0
    const imp = [_]u8{ 0x01, 'm', 0x00, 0x02, 0x00, 0x00 }; // (import "m" "" (memory 0))

    // Defined memories: 100 accepted; 101 refused at the memory section's count (offset 11).
    try T.accepted(try T.module(a, &.{.{ 5, try T.vec(a, L.memories, &mem) }}));
    const m101 = try T.vec(a, L.memories + 1, &mem);
    const d101 = try T.module(a, &.{.{ 5, m101 }});
    try words(d101, error.TooManyMemories, at(d101, m101, 0), mem_words);
    // Imports count: 100 imported accepted; the 101st IMPORTED memory is refused at its import entry.
    try T.accepted(try T.module(a, &.{.{ 2, try T.vec(a, L.memories, &imp) }}));
    const imps101 = try T.vec(a, L.memories + 1, &imp);
    const mi101 = try T.module(a, &.{.{ 2, imps101 }});
    try words(mi101, error.TooManyMemories, at(mi101, imps101, 1 + 100 * imp.len), mem_words);
    // 100 imported + 1 defined, and 1 imported + 100 defined: refused at the memory count.
    const one = try T.vec(a, 1, &mem);
    const mix1 = try T.module(a, &.{ .{ 2, try T.vec(a, L.memories, &imp) }, .{ 5, one } });
    try words(mix1, error.TooManyMemories, at(mix1, one, 0), mem_words);
    const hundred = try T.vec(a, L.memories, &mem);
    const mix2 = try T.module(a, &.{ .{ 2, try T.vec(a, 1, &imp) }, .{ 5, hundred } });
    try words(mix2, error.TooManyMemories, at(mix2, hundred, 0), mem_words);

    // Subtype depth: `(sub (struct))` then `(sub $t(i-1) (struct))` — depth = the type's index.
    const chain = struct {
        fn f(al: std.mem.Allocator, n: usize, rec: bool) ![]u8 {
            var p: std.ArrayList(u8) = .empty;
            if (rec) try p.appendSlice(al, &.{ 0x01, 0x4e }) else try p.append(al, @intCast(n));
            if (rec) try p.append(al, @intCast(n));
            try p.appendSlice(al, &.{ 0x50, 0x00, 0x5f, 0x00 });
            for (1..n) |i| try p.appendSlice(al, &.{ 0x50, 0x01, @intCast(i - 1), 0x5f, 0x00 });
            return p.toOwnedSlice(al);
        }
    }.f;
    // 64 types: depths 0..63 — accepted, alone and in one rec group.
    try T.accepted(try T.module(a, &.{.{ 1, try chain(a, L.subtype_depth + 1, false) }}));
    try T.accepted(try T.module(a, &.{.{ 1, try chain(a, L.subtype_depth + 1, true) }}));
    // 65 types: the last has depth 64 — refused at ITS entry when it stands alone...
    const p65 = try chain(a, L.subtype_depth + 2, false);
    const t65 = try T.module(a, &.{.{ 1, p65 }});
    const depth_words = "sub type hierarchy too deep: found depth 64, cannot exceed depth 63";
    try words(t65, error.SubtypeTooDeep, at(t65, p65, 1 + 4 + 63 * 5), depth_words);
    // ...and at the REC GROUP's `0x4e` when it is a member of one (wasm-tools validates per group).
    const r65 = try chain(a, L.subtype_depth + 2, true);
    const tr65 = try T.module(a, &.{.{ 1, r65 }});
    try words(tr65, error.SubtypeTooDeep, at(tr65, r65, 1), depth_words);
}

test "review below-floor items: supertype faults, a deferred pre-scan refusal, the 101st memory's own fault, a cut-off LEB" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const T = limit_test;
    const Case = struct { []const u8, anyerror, usize, []const u8 };
    const check = struct {
        fn f(c: Case) !void {
            var diag: Diagnostic = .{};
            try std.testing.expectError(c[1], decodeDiag(std.testing.allocator, c[0], &diag));
            try std.testing.expectEqual(c[2], diag.offset);
            var buf: [160]u8 = undefined;
            try std.testing.expectEqualStrings(c[3], diag.words(c[1], c[0], &buf));
        }
    }.f;
    const sub0 = [_]u8{ 0x50, 0x00, 0x5f, 0x00 }; // (sub (struct)) — non-final
    const fin0 = [_]u8{ 0x4f, 0x00, 0x5f, 0x00 }; // (sub final (struct))
    const of0 = [_]u8{ 0x50, 0x01, 0x00, 0x5f, 0x00 }; // (sub $0 (struct))
    // Every offset below is wasm-tools 1.263's (measured). The type section's payload starts at 10.
    const cases = [_]Case{
        // Two supertypes: named at the ENTRY (11 + 8 = 19), after it parses.
        .{ try T.module(a, &.{.{ 1, &([_]u8{0x03} ++ sub0 ++ sub0 ++ [_]u8{ 0x50, 0x02, 0x00, 0x01, 0x5f, 0x00 }) }}), error.MultipleSupertypes, 19, "multiple supertypes" },
        // A forward / self supertype: at the entry (11), not at the index byte.
        .{ try T.module(a, &.{.{ 1, &([_]u8{0x02} ++ of0 ++ sub0) }}), error.SupertypeNotBefore, 11, "supertypes must be defined before subtypes" },
        // ...and inside a rec group: at the group's `0x4e` (11).
        .{ try T.module(a, &.{.{ 1, &([_]u8{ 0x01, 0x4e, 0x02 } ++ [_]u8{ 0x50, 0x01, 0x01, 0x5f, 0x00 } ++ sub0) }}), error.SupertypeNotBefore, 11, "supertypes must be defined before subtypes" },
        // A final supertype: refused at DECODE (it was a validation `InvalidSubtype`), at the sub's entry (15).
        .{ try T.module(a, &.{.{ 1, &([_]u8{0x02} ++ fin0 ++ of0) }}), error.FinalSupertype, 15, "sub type cannot have a final super type" },
        // A malformed LATER entry waits: the bad supertype of type 0 is named first (wasm-tools reads group by group).
        .{ try T.module(a, &.{.{ 1, &([_]u8{0x02} ++ of0 ++ [_]u8{ 0x50, 0x00, 0x99 }) }}), error.SupertypeNotBefore, 11, "supertypes must be defined before subtypes" },
        // A memory count whose LEB is cut off by the section's end: named at the MISSING byte (11).
        .{ &(types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00, 0x05, 0x01, 0x80 }), error.UnexpectedEof, 11, "unexpected end-of-file" },
    };
    for (cases) |c| try check(c);

    // The 101st imported memory with an invalid TYPE: its fault is named, at its entry, before the count.
    const imp = [_]u8{ 0x01, 'm', 0x00, 0x02, 0x00, 0x00 };
    const tails = [_]struct { []const u8, []const u8 }{
        .{ &.{ 0x01, 0x05, 0x01 }, "size minimum must not be greater than maximum" },
        .{ &.{ 0x00, 0x81, 0x80, 0x04 }, "memory size must be at most 0x10000 65536-byte pages" }, // min 65,537
        .{ &.{ 0x02, 0x00 }, "shared memory must have maximum size" },
        .{ &.{ 0x08, 0x00, 0x03 }, "invalid custom page size" },
    };
    for (tails) |tl| {
        var body: std.ArrayList(u8) = .empty;
        try body.append(a, 101);
        for (0..100) |_| try body.appendSlice(a, &imp);
        try body.appendSlice(a, &.{ 0x01, 'm', 0x00, 0x02 });
        try body.appendSlice(a, tl[0]);
        const m = try T.module(a, &.{.{ 2, body.items }});
        try check(.{ m, error.InvalidMemoryType, m.len - body.items.len + 1 + 100 * imp.len, tl[1] });
    }

    // A DEFINED memory's invalid type: refused at decode, at its entry (the second memory, at 13).
    try check(.{ try T.module(a, &.{.{ 5, &.{ 0x02, 0x00, 0x00, 0x01, 0x05, 0x01 } }}), error.InvalidMemoryType, 13, "size minimum must not be greater than maximum" });
    // Memory limits are u64 whatever the index type: a 32-bit memory's `0` in 6 bytes is accepted
    // (it was a u32 LEB refusal), and 2^32 pages is named at the page ceiling, at the entry (11).
    try T.accepted(try T.module(a, &.{.{ 5, &.{ 0x01, 0x00, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00 } }}));
    try check(.{ try T.module(a, &.{.{ 5, &.{ 0x01, 0x00, 0x80, 0x80, 0x80, 0x80, 0x10 } }}), error.InvalidMemoryType, 11, "memory size must be at most 0x10000 65536-byte pages" });

    // TABLES, the same (round-6 basic re-review): limits are u64, so a 32-bit table's `0` in 6 bytes
    // is accepted; 2^32 entries is named at the ceiling, and min > max at the entry (14 for the 2nd).
    try T.accepted(try T.module(a, &.{.{ 4, &.{ 0x01, 0x70, 0x00, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00 } }}));
    try check(.{ try T.module(a, &.{.{ 4, &.{ 0x01, 0x70, 0x00, 0x80, 0x80, 0x80, 0x80, 0x10 } }}), error.InvalidTableType, 11, "table size must be at most 0xffffffff entries" });
    try check(.{ try T.module(a, &.{.{ 4, &.{ 0x02, 0x70, 0x00, 0x00, 0x70, 0x01, 0x05, 0x01 } }}), error.InvalidTableType, 14, "size minimum must not be greater than maximum" });
}

test "review 2026-12-02 round-6 items: rec-group order, limits' flag byte, heap types, vectors, the code section, unknown types" {
    const Case = struct { []const u8, anyerror, usize, []const u8 };
    const check = struct {
        fn f(c: Case) !void {
            var diag: Diagnostic = .{};
            errdefer std.debug.print("case at {d}: {s}\n", .{ c[2], c[3] });
            try std.testing.expectError(c[1], decodeDiag(std.testing.allocator, c[0], &diag));
            try std.testing.expectEqual(c[2], diag.offset);
            var buf: [160]u8 = undefined;
            try std.testing.expectEqualStrings(c[3], diag.words(c[1], c[0], &buf));
        }
    }.f;
    const m = struct {
        fn f(comptime b: []const u8) []const u8 {
            return &(types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++ b[0..b.len].*);
        }
    }.f;
    // `() -> ()`, one function of it: the head of every code-section shape (the code section is at 18).
    const fn1 = [_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x03, 0x02, 0x01, 0x00 };
    const unk9 = "unknown type 9: type index out of bounds";
    // Every error's offset and words below are wasm-tools 1.263's (`validate -f all`), measured on these bytes.
    const cases = [_]Case{
        // Rec groups, judged in wasm-tools' order. Pass 1, group-wide: two supertypes in member 2 come
        // before member 1's not-prior supertype — named at the group's `0x4e` (11).
        .{ m(&[_]u8{ 0x01, 0x12, 0x01, 0x4e, 0x03, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x01, 0x09, 0x5f, 0x00, 0x50, 0x02, 0x00, 0x00, 0x5f, 0x00 }), error.MultipleSupertypes, 11, "multiple supertypes" },
        // Pass 2, per member: a not-prior supertype before the same member's unknown field type...
        .{ m(&[_]u8{ 0x01, 0x0b, 0x01, 0x4e, 0x01, 0x50, 0x01, 0x07, 0x5f, 0x01, 0x64, 0x09, 0x00 }), error.SupertypeNotBefore, 11, "supertypes must be defined before subtypes" },
        // ...but member 0's unknown type before member 1's not-prior supertype.
        .{ m(&[_]u8{ 0x01, 0x0f, 0x01, 0x4e, 0x02, 0x50, 0x00, 0x5f, 0x01, 0x64, 0x09, 0x00, 0x50, 0x01, 0x05, 0x5f, 0x00 }), error.IndexOutOfRange, 11, unk9 },
        // Pass 3, per member: a final supertype (member 1) before a structure mismatch (member 3)...
        .{ m(&[_]u8{ 0x01, 0x16, 0x01, 0x4e, 0x04, 0x4f, 0x00, 0x5f, 0x00, 0x50, 0x01, 0x00, 0x5f, 0x00, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x01, 0x02, 0x60, 0x00, 0x00 }), error.FinalSupertype, 11, "sub type cannot have a final super type" },
        // ...and a mismatch (member 1) before a final supertype (member 3): at DECODE, not validation.
        .{ m(&[_]u8{ 0x01, 0x16, 0x01, 0x4e, 0x04, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x01, 0x00, 0x60, 0x00, 0x00, 0x4f, 0x00, 0x5f, 0x00, 0x50, 0x01, 0x02, 0x5f, 0x00 }), error.SubtypeMismatch, 11, "sub type must match super type" },
        // A lone type's mismatch (an i64 field over an i32 one): at its entry (17).
        .{ m(&[_]u8{ 0x01, 0x0e, 0x02, 0x50, 0x00, 0x5f, 0x01, 0x7f, 0x00, 0x50, 0x01, 0x00, 0x5f, 0x01, 0x7e, 0x00 }), error.SubtypeMismatch, 17, "sub type must match super type" },
        // Six supertypes: refused at their COUNT (16); five parse, then "multiple supertypes" at the entry (15).
        .{ m(&[_]u8{ 0x01, 0x0f, 0x02, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5f, 0x00 }), error.TooManySupertypes, 16, "supertype idxs size is out of bounds" },
        .{ m(&[_]u8{ 0x01, 0x0e, 0x02, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5f, 0x00 }), error.MultipleSupertypes, 15, "multiple supertypes" },
        // A rec group of 1,000,001 types: refused at its count (12), before anything is read.
        .{ m(&[_]u8{ 0x01, 0x09, 0x01, 0x4e, 0xc1, 0x84, 0x3d, 0x50, 0x00, 0x5f, 0x00 }), error.RecGroupTooLarge, 12, "rec group types size is out of bounds" },
        // A field naming a LATER group's type (parsed leniently, judged with its group): at the entry (11).
        .{ m(&[_]u8{ 0x01, 0x0c, 0x02, 0x50, 0x00, 0x5f, 0x01, 0x64, 0x01, 0x00, 0x50, 0x00, 0x5f, 0x00 }), error.IndexOutOfRange, 11, "unknown type 1: type index out of bounds" },

        // A page size of 2^64: a parse error at the limits' FLAG byte (11; 15 for an import).
        .{ m(&[_]u8{ 0x05, 0x04, 0x01, 0x08, 0x00, 0x40 }), error.InvalidPageSize, 11, "invalid custom page size" },
        .{ m(&[_]u8{ 0x02, 0x08, 0x01, 0x01, 0x6d, 0x00, 0x02, 0x08, 0x00, 0x40 }), error.InvalidPageSize, 15, "invalid custom page size" },
        // A 64-bit memory's limit in 11 bytes: `var_u64`, named at the 10th byte (21).
        .{ m(&[_]u8{ 0x05, 0x0d, 0x01, 0x04, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00 }), error.LebOverflow64, 21, "invalid var_u64: integer representation too long" },
        // A heap-type byte that names nothing: "invalid value type" in a field (14), "invalid heap type"
        // as a table's element type (12), "invalid value type" in a function's locals (25).
        .{ m(&[_]u8{ 0x01, 0x06, 0x01, 0x5f, 0x01, 0x64, 0x7f, 0x00 }), error.BadHeapType, 14, "invalid value type" },
        .{ m(&[_]u8{ 0x04, 0x05, 0x01, 0x64, 0x7f, 0x00, 0x00 }), error.BadHeapType, 12, "invalid heap type" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x07, 0x01, 0x05, 0x01, 0x01, 0x64, 0x7f, 0x0b })), error.BadHeapType, 25, "invalid value type" },
        // A bare `0x62` (exact) where a value type stands (13).
        .{ m(&[_]u8{ 0x01, 0x05, 0x01, 0x5f, 0x01, 0x62, 0x00 }), error.BadValType, 13, "unexpected exact type" },
        // The type pre-scan judges a field's mutability byte (15; 18 in the second type).
        .{ m(&[_]u8{ 0x01, 0x05, 0x01, 0x5f, 0x01, 0x7f, 0x02 }), error.MalformedFlag, 15, "malformed mutability byte for field type" },
        .{ m(&[_]u8{ 0x01, 0x08, 0x02, 0x60, 0x00, 0x00, 0x5f, 0x01, 0x7f, 0x02 }), error.MalformedFlag, 18, "malformed mutability byte for field type" },
        // ...before a LATER pre-scan fault (six supertypes), in the same rec group (17) and in a later type (15).
        .{ m(&[_]u8{ 0x01, 0x13, 0x01, 0x4e, 0x03, 0x5f, 0x01, 0x7f, 0x02, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5f, 0x00 }), error.MalformedFlag, 17, "malformed mutability byte for field type" },
        .{ m(&[_]u8{ 0x01, 0x0d, 0x02, 0x5f, 0x01, 0x7f, 0x02, 0x50, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5f, 0x00 }), error.MalformedFlag, 15, "malformed mutability byte for field type" },

        // A vector whose count is past the bytes left is read until an entry finds the end, not refused
        // at its count: 100 exports with one present (25), 5 types with one (14), 4 local groups with one (26).
        .{ m(&(fn1 ++ [_]u8{ 0x07, 0x05, 0x64, 0x01, 0x61, 0x00, 0x00, 0x0a, 0x04, 0x01, 0x02, 0x00, 0x0b })), error.UnexpectedEof, 25, "unexpected end-of-file" },
        .{ m(&[_]u8{ 0x01, 0x04, 0x05, 0x60, 0x00, 0x00 }), error.UnexpectedEof, 14, "unexpected end-of-file" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x06, 0x01, 0x04, 0x7f, 0x01, 0x7f, 0x0b })), error.UnexpectedEof, 26, "unexpected end-of-file" },

        // The code section, framed before any body is parsed: a byte after the last entry (24) — also
        // when a body before it would not decode (25); an entry past the section's end named at its
        // size, whether more module follows (22) or not (22); a count cut off by the section's end (20).
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x05, 0x01, 0x02, 0x00, 0x0b, 0x00 })), error.SectionSizeMismatch, 24, "trailing bytes at end of section" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x06, 0x01, 0x03, 0x00, 0xff, 0x0b, 0x00 })), error.SectionSizeMismatch, 25, "trailing bytes at end of section" },
        // ...and when a body's LOCALS would be refused at decode (a bad heap type): the trailing byte first (27).
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x08, 0x01, 0x05, 0x01, 0x01, 0x64, 0x7f, 0x0b, 0x00 })), error.SectionSizeMismatch, 27, "trailing bytes at end of section" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x04, 0x01, 0x09, 0x00, 0x0b, 0x00, 0x02, 0x01, 0x61 })), error.UnexpectedEof, 22, "unexpected end-of-file" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x04, 0x01, 0x09, 0x00, 0x0b })), error.UnexpectedEof, 22, "unexpected end-of-file" },
        // The entry needs 7 bytes past the section: with exactly 7 after it, it is named at its SIZE (21);
        // with 6, at its body's start (22).
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x04, 0x01, 0x09, 0x00, 0x0b, 0x00, 0x05, 0x01, 0x61, 0x01, 0x02, 0x03 })), error.UnexpectedEof, 21, "unexpected end-of-file" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x04, 0x01, 0x09, 0x00, 0x0b, 0x00, 0x04, 0x01, 0x61, 0x01, 0x02 })), error.UnexpectedEof, 22, "unexpected end-of-file" },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x01, 0x80, 0x00, 0x02, 0x01, 0x61 })), error.UnexpectedEof, 20, "unexpected end-of-file" },

        // An unknown type outside the type section, with its number: at the ref type's first byte in a
        // table (11) and a global (11), at a tag's entry (11)...
        .{ m(&[_]u8{ 0x04, 0x05, 0x01, 0x63, 0x09, 0x00, 0x00 }), error.IndexOutOfRange, 11, unk9 },
        .{ m(&[_]u8{ 0x06, 0x07, 0x01, 0x63, 0x09, 0x00, 0xd0, 0x6f, 0x0b }), error.IndexOutOfRange, 11, unk9 },
        .{ m(&[_]u8{ 0x0d, 0x03, 0x01, 0x00, 0x09 }), error.IndexOutOfRange, 11, unk9 },
        // ...and at the local GROUP's first byte in a function's locals: the first group (23), the second
        // (25), a 2-byte count (23), a non-null ref (23), a 2-byte index (23).
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x07, 0x01, 0x05, 0x01, 0x01, 0x63, 0x09, 0x0b })), error.IndexOutOfRange, 23, unk9 },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x09, 0x01, 0x07, 0x02, 0x01, 0x7f, 0x01, 0x63, 0x09, 0x0b })), error.IndexOutOfRange, 25, unk9 },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x08, 0x01, 0x06, 0x01, 0xc8, 0x01, 0x63, 0x09, 0x0b })), error.IndexOutOfRange, 23, unk9 },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x07, 0x01, 0x05, 0x01, 0x01, 0x64, 0x09, 0x0b })), error.IndexOutOfRange, 23, unk9 },
        .{ m(&(fn1 ++ [_]u8{ 0x0a, 0x08, 0x01, 0x06, 0x01, 0x01, 0x63, 0x80, 0x01, 0x0b })), error.IndexOutOfRange, 23, "unknown type 128: type index out of bounds" },
    };
    for (cases) |c| try check(c);

    // Accepted: a field naming a LATER member of its own group, and a page size of 2^63 is refused only
    // as a memory TYPE (at decode, the same words), not as a parse error.
    var ok = try decode(std.testing.allocator, m(&[_]u8{ 0x01, 0x0e, 0x01, 0x4e, 0x02, 0x50, 0x00, 0x5f, 0x01, 0x64, 0x01, 0x00, 0x50, 0x00, 0x5f, 0x00 }));
    ok.deinit();
    try check(.{ m(&[_]u8{ 0x05, 0x04, 0x01, 0x08, 0x00, 0x3f }), error.InvalidMemoryType, 11, "invalid custom page size" });

    // Round 7 (basic, test gaps): a 32-bit memory of 1-byte pages holds at most 2^32 − 1 pages
    // (`maxPages`' `- 1`): min 2^32 refused at its entry (11), 2^32 − 1 accepted; and a 32-bit TABLE's
    // MAX past 0xffffffff is refused by `TableType.fault` (11). Measured on wasm-tools 1.263.
    try check(.{ m(&[_]u8{ 0x05, 0x08, 0x01, 0x08, 0x80, 0x80, 0x80, 0x80, 0x10, 0x00 }), error.InvalidMemoryType, 11, "memory size must be at most 0xffffffff 1-byte pages" });
    var ok2 = try decode(std.testing.allocator, m(&[_]u8{ 0x05, 0x08, 0x01, 0x08, 0xff, 0xff, 0xff, 0xff, 0x0f, 0x00 }));
    ok2.deinit();
    try check(.{ m(&[_]u8{ 0x04, 0x09, 0x01, 0x70, 0x01, 0x00, 0x80, 0x80, 0x80, 0x80, 0x10 }), error.InvalidTableType, 11, "table size must be at most 0xffffffff entries" });
}

test "review round 7 below-floor items: the 2^20 type-index limit, the pre-scan's heap codes, entry-level unknown types, a table's 0x08 flag, a body overrun" {
    const Case = struct { []const u8, anyerror, usize, []const u8 };
    const check = struct {
        fn f(c: Case) !void {
            var diag: Diagnostic = .{};
            errdefer std.debug.print("case at {d}: {s}\n", .{ c[2], c[3] });
            try std.testing.expectError(c[1], decodeDiag(std.testing.allocator, c[0], &diag));
            try std.testing.expectEqual(c[2], diag.offset);
            var buf: [160]u8 = undefined;
            try std.testing.expectEqualStrings(c[3], diag.words(c[1], c[0], &buf));
        }
    }.f;
    const m = struct {
        fn f(comptime b: []const u8) []const u8 {
            return &(types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++ b[0..b.len].*);
        }
    }.f;
    const limit = "type index greater than implementation limits";
    const unk5 = "unknown type 5: type index out of bounds";
    // Every offset and set of words: wasm-tools 1.263 (`validate -f all`) on these bytes.
    const cases = [_]Case{
        // F1: a heap-type or supertype index of 2^20 or more, refused just past the index — a param
        // (18), a supertype (20), a field at u32 max (19), a table import (20), an element reftype (17),
        // a local (29); 2^20 − 1 is still "unknown type" at the entry (11).
        .{ m(&[_]u8{ 0x01, 0x09, 0x01, 0x60, 0x01, 0x64, 0x80, 0x92, 0xf4, 0x01, 0x00 }), error.TypeIndexTooLarge, 18, limit },
        .{ m(&[_]u8{ 0x01, 0x08, 0x01, 0x60, 0x01, 0x64, 0xff, 0xff, 0x3f, 0x00 }), error.IndexOutOfRange, 11, "unknown type 1048575: type index out of bounds" },
        .{ m(&[_]u8{ 0x01, 0x0c, 0x02, 0x50, 0x00, 0x5f, 0x00, 0x50, 0x01, 0x80, 0x80, 0x40, 0x5f, 0x00 }), error.TypeIndexTooLarge, 20, limit },
        .{ m(&[_]u8{ 0x01, 0x0a, 0x01, 0x5f, 0x01, 0x63, 0xff, 0xff, 0xff, 0xff, 0x0f, 0x00 }), error.TypeIndexTooLarge, 19, limit },
        .{ m(&[_]u8{ 0x02, 0x0c, 0x01, 0x01, 0x6d, 0x00, 0x01, 0x63, 0x80, 0x92, 0xf4, 0x01, 0x00, 0x00 }), error.TypeIndexTooLarge, 20, limit },
        .{ m(&[_]u8{ 0x09, 0x08, 0x01, 0x05, 0x63, 0x80, 0x92, 0xf4, 0x01, 0x00 }), error.TypeIndexTooLarge, 17, limit },
        .{ m(&[_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x03, 0x02, 0x01, 0x00, 0x0a, 0x0a, 0x01, 0x08, 0x01, 0x01, 0x63, 0x80, 0x92, 0xf4, 0x01, 0x0b }), error.TypeIndexTooLarge, 29, limit },
        // ...the PRE-SCAN judges it too, so a later bad value type in the same type is not named first (18).
        .{ m(&[_]u8{ 0x01, 0x0a, 0x01, 0x60, 0x02, 0x64, 0x80, 0x92, 0xf4, 0x01, 0x04, 0x00 }), error.TypeIndexTooLarge, 18, limit },
        // ...and 2^20 written in 3 bytes reads as a negative code: a table import's "invalid heap type" (16).
        .{ m(&[_]u8{ 0x02, 0x0b, 0x01, 0x01, 0x6d, 0x00, 0x01, 0x63, 0x80, 0x80, 0x40, 0x00, 0x00 }), error.BadHeapType, 16, "invalid heap type" },
        // F2: the pre-scan judges a heap CODE, so a bad one is named before a later bad value type in the
        // same type (14) or rec group (16).
        .{ m(&[_]u8{ 0x01, 0x09, 0x01, 0x60, 0x03, 0x64, 0x7f, 0x63, 0x06, 0x04, 0x00 }), error.BadHeapType, 14, "invalid value type" },
        .{ m(&[_]u8{ 0x01, 0x0c, 0x01, 0x4e, 0x02, 0x5f, 0x01, 0x64, 0x7f, 0x00, 0x5f, 0x01, 0x04, 0x00 }), error.BadHeapType, 16, "invalid value type" },
        // F3: an unknown type in an element segment, import, table or global is judged after the ENTRY
        // parses, at its start: a segment (17; cut off → end-of-file, 20), a table import (11; a bad
        // limits flag after it → that flag, 17), a global import with the shared flag (11), a table's
        // initializer form (11), a global cut off (13), and before the table's limits fault (11).
        .{ m(&[_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x09, 0x08, 0x01, 0x05, 0x63, 0x01, 0x01, 0xd0, 0x70, 0x0b }), error.IndexOutOfRange, 17, "unknown type 1: type index out of bounds" },
        .{ m(&[_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x09, 0x04, 0x01, 0x05, 0x63, 0x01 }), error.UnexpectedEof, 20, "unexpected end-of-file" },
        .{ m(&[_]u8{ 0x02, 0x09, 0x01, 0x01, 0x6d, 0x00, 0x01, 0x63, 0x05, 0x00, 0x00 }), error.IndexOutOfRange, 11, unk5 },
        .{ m(&[_]u8{ 0x02, 0x09, 0x01, 0x01, 0x6d, 0x00, 0x01, 0x63, 0x05, 0x20, 0x00 }), error.MalformedFlag, 17, "invalid table resizable limits flags" },
        .{ m(&[_]u8{ 0x02, 0x08, 0x01, 0x01, 0x6d, 0x00, 0x03, 0x63, 0x05, 0x02 }), error.IndexOutOfRange, 11, unk5 },
        .{ m(&[_]u8{ 0x06, 0x07, 0x01, 0x63, 0x05, 0x02, 0xd0, 0x70, 0x0b }), error.IndexOutOfRange, 11, unk5 },
        .{ m(&[_]u8{ 0x04, 0x0a, 0x01, 0x40, 0x00, 0x63, 0x05, 0x00, 0x00, 0xd0, 0x70, 0x0b }), error.IndexOutOfRange, 11, unk5 },
        .{ m(&[_]u8{ 0x06, 0x03, 0x01, 0x63, 0x05 }), error.UnexpectedEof, 13, "unexpected end-of-file" },
        .{ m(&[_]u8{ 0x04, 0x06, 0x01, 0x63, 0x05, 0x01, 0x05, 0x01 }), error.IndexOutOfRange, 11, unk5 },
        // F5: a table's 0x08 limits flag, at the flag byte — defined (12) and imported (16).
        .{ m(&[_]u8{ 0x04, 0x04, 0x01, 0x70, 0x08, 0x01 }), error.MalformedFlag, 12, "invalid table resizable limits flags" },
        .{ m(&[_]u8{ 0x02, 0x08, 0x01, 0x01, 0x6d, 0x00, 0x01, 0x70, 0x08, 0x01 }), error.MalformedFlag, 16, "invalid table resizable limits flags" },
        // F6: a body size past the limit that also runs off the end: end-of-file (26), not the limit.
        .{ m(&[_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x03, 0x02, 0x01, 0x00, 0x0a, 0x06, 0x01, 0xff, 0xff, 0xff, 0xff, 0x0f }), error.UnexpectedEof, 26, "unexpected end-of-file" },
    };
    for (cases) |c| try check(c);
}

test "review round 7: a constant expression is DECODED while parsing — refused at its byte, in its entry's order" {
    const Case = struct { []const u8, anyerror, usize, []const u8 };
    const check = struct {
        fn f(c: Case) !void {
            var diag: Diagnostic = .{};
            errdefer std.debug.print("case at {d}: {s}\n", .{ c[2], c[3] });
            try std.testing.expectError(c[1], decodeDiag(std.testing.allocator, c[0], &diag));
            try std.testing.expectEqual(c[2], diag.offset);
            var buf: [160]u8 = undefined;
            try std.testing.expectEqualStrings(c[3], diag.words(c[1], c[0], &buf));
        }
    }.f;
    const m = struct {
        fn f(comptime b: []const u8) []const u8 {
            return &(types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++ b[0..b.len].*);
        }
    }.f;
    // Every offset and set of words: wasm-tools 1.263 (`validate -f all`) on these bytes. Each was a
    // VALIDATION failure (or a misframed section) while a skimmer only looked for the expression's end.
    const cases = [_]Case{
        // An illegal opcode in a global's initializer, first (13) or after a constant (15); in a data
        // segment's offset, a byte that is an internal tag (0xc5, 17) — not "invalid flags byte".
        .{ m(&[_]u8{ 0x06, 0x05, 0x01, 0x7f, 0x00, 0xff, 0x0b }), error.IllegalOpcode, 13, "illegal opcode: 0xff" },
        .{ m(&[_]u8{ 0x06, 0x07, 0x01, 0x7f, 0x00, 0x41, 0x00, 0xff, 0x0b }), error.IllegalOpcode, 15, "illegal opcode: 0xff" },
        .{ m(&[_]u8{ 0x05, 0x03, 0x01, 0x00, 0x01, 0x0b, 0x05, 0x01, 0x00, 0xc5, 0x0b, 0x00 }), error.IllegalOpcode, 17, "illegal opcode: 0xc5" },
        // ...while a data segment's own bad FLAGS (3) keep their words (16).
        .{ m(&[_]u8{ 0x05, 0x03, 0x01, 0x00, 0x01, 0x0b, 0x04, 0x01, 0x03, 0x00, 0x00 }), error.UnsupportedOpcode, 16, "invalid flags byte in data segment" },
        // An unknown prefixed sub-opcode: at the PREFIX — an element item (20), a table initializer (16).
        .{ m(&[_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x09, 0x07, 0x01, 0x05, 0x70, 0x01, 0xfb, 0x7f, 0x0b }), error.UnknownSubopcode, 20, "unknown 0xfb subopcode: 0x7f" },
        .{ m(&[_]u8{ 0x04, 0x09, 0x01, 0x40, 0x00, 0x70, 0x00, 0x01, 0xfc, 0x7f, 0x0b }), error.UnknownSubopcode, 16, "unknown 0xfc subopcode: 0x7f" },
        // `i32.const` in 6 bytes: var_i32's words, at the 5th byte (18).
        .{ m(&[_]u8{ 0x06, 0x0b, 0x01, 0x7f, 0x00, 0x41, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00, 0x0b }), error.LebOverflowI32, 18, "invalid var_i32: integer representation too long" },
        // `ref.null` of a code that names no heap type: "invalid heap type" (14).
        .{ m(&[_]u8{ 0x06, 0x06, 0x01, 0x7f, 0x00, 0xd0, 0x7f, 0x0b }), error.BadHeapType, 14, "invalid heap type" },
        // A block opened inside: the expression ends at its FIRST `end`, frame still open (16; data, 20).
        .{ m(&[_]u8{ 0x06, 0x09, 0x01, 0x7f, 0x00, 0x02, 0x40, 0x0b, 0x41, 0x00, 0x0b }), error.ControlFramesRemain, 16, "control frames remain at end of expression" },
        .{ m(&[_]u8{ 0x05, 0x03, 0x01, 0x00, 0x01, 0x0b, 0x09, 0x01, 0x00, 0x02, 0x40, 0x0b, 0x41, 0x00, 0x0b, 0x00 }), error.ControlFramesRemain, 20, "control frames remain at end of expression" },
        // No `end`: the section's end (15).
        .{ m(&[_]u8{ 0x06, 0x05, 0x01, 0x7f, 0x00, 0x41, 0x00 }), error.UnexpectedEof, 15, "unexpected end-of-file" },
        // In its ENTRY's order: an illegal opcode in the initializer is named before the global's unknown
        // type (14), and before an element segment's (21).
        .{ m(&[_]u8{ 0x06, 0x06, 0x01, 0x63, 0x05, 0x00, 0xff, 0x0b }), error.IllegalOpcode, 14, "illegal opcode: 0xff" },
        .{ m(&[_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x09, 0x07, 0x01, 0x05, 0x63, 0x01, 0x01, 0xff, 0x0b }), error.IllegalOpcode, 21, "illegal opcode: 0xff" },
    };
    for (cases) |c| try check(c);
}

// 🔒 Review round 8: a fault INSIDE a constant expression is worded as the instruction's, not by its section,
// and an s33 fault is var_s33's, at its 5th byte — after `exact`, var_u32's. Offsets and words: wasm-tools
// 1.263 (`validate -f all`) on these bytes, except the fence's words (wasm-tools: a validation error, at the
// same offset; the fence rule is the owner's, 2026-12-01).
test "review round 8: constant-expression faults in the instruction's words; s33 at its 5th byte" {
    const Case = struct { []const u8, anyerror, usize, []const u8 };
    const m = struct {
        fn f(comptime b: []const u8) []const u8 {
            return &(types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++ b[0..b.len].*);
        }
    }.f;
    const cases = [_]Case{
        // A block type 0x41 in an element OFFSET: "invalid value type", not "malformed reference type" (13).
        .{ m(&[_]u8{ 0x09, 0x07, 0x01, 0x00, 0x02, 0x41, 0x0b, 0x0b, 0x00 }), error.BadValType, 13, "invalid value type" },
        // `select (result <0x54>)` in a table initializer (18).
        .{ m(&[_]u8{ 0x04, 0x0a, 0x01, 0x40, 0x00, 0x70, 0x00, 0x01, 0x1c, 0x01, 0x54, 0x0b }), error.BadValType, 18, "invalid value type" },
        // `ref.test` of a code that names no heap type, in a global: "invalid heap type" (15).
        .{ m(&[_]u8{ 0x06, 0x07, 0x01, 0x7f, 0x00, 0xfb, 0x14, 0x41, 0x0b }), error.BadHeapType, 15, "invalid heap type" },
        // `atomic.fence`'s reserved byte in a global: the body's words, not "malformed global flags" (13).
        .{ m(&[_]u8{ 0x06, 0x07, 0x01, 0x7f, 0x00, 0xfe, 0x03, 0x01, 0x0b }), error.MalformedFlag, 13, "nonzero byte after `atomic.fence`" },
        // `ref.null` of a 6-byte s33: var_s33, at the 5th byte (18) — it was var_u32 at the first (14).
        .{ m(&[_]u8{ 0x06, 0x0b, 0x01, 0x7f, 0x00, 0xd0, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00, 0x0b }), error.LebOverflowS33, 18, "invalid var_s33: integer representation too long" },
        // After `exact` (0x62) the index is a u32 in wasm-tools: 2^32 is var_u32's "too large", at its 5th byte (17).
        .{ m(&[_]u8{ 0x06, 0x09, 0x01, 0x64, 0x62, 0x80, 0x80, 0x80, 0x80, 0x10, 0x00, 0x0b }), error.LebOverflow, 17, "invalid var_u32: integer too large" },
        // Round 9 (basic F4): `ref.null exact ff ff ff ff 7f` — a valid s33 (−1) but not a valid u32, which is how
        // wasm-tools reads the index after `exact`: var_u32's "too large" at the 5th byte (19). It read as the
        // s33 −1, "invalid heap type" at 15.
        .{ m(&[_]u8{ 0x06, 0x0b, 0x01, 0x70, 0x00, 0xd0, 0x62, 0xff, 0xff, 0xff, 0xff, 0x7f, 0x0b }), error.LebOverflow, 19, "invalid var_u32: integer too large" },
        // ...and in a VALUE type, read by `readHeapTypeRefEx` (not the instruction decoder): a global typed
        // `(ref null exact ff ff ff ff 7f)` — var_u32's "too large" at the 5th byte (17), as wasm-tools 1.263.
        .{ m(&[_]u8{ 0x06, 0x0c, 0x01, 0x64, 0x62, 0xff, 0xff, 0xff, 0xff, 0x7f, 0x00, 0xd0, 0x71, 0x0b }), error.LebOverflow, 17, "invalid var_u32: integer too large" },
    };
    for (cases) |c| {
        var diag: Diagnostic = .{};
        errdefer std.debug.print("case at {d}: {s}\n", .{ c[2], c[3] });
        try std.testing.expectError(c[1], decodeDiag(std.testing.allocator, c[0], &diag));
        try std.testing.expectEqual(c[2], diag.offset);
        var buf: [160]u8 = undefined;
        try std.testing.expectEqualStrings(c[3], diag.words(c[1], c[0], &buf));
    }
}

test "C50: the per-item limits are refused one past, and accepted at, their limit" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const T = limit_test;
    const L = decode_limits;
    // Params / results per function type: 1,001 refused, 1,000 accepted.
    const fty = struct {
        fn f(al: std.mem.Allocator, params: usize, results: usize) ![]u8 {
            var t: std.ArrayList(u8) = .empty;
            try t.appendSlice(al, &.{ 0x01, 0x60 });
            try T.leb(&t, al, params);
            for (0..params) |_| try t.append(al, 0x7f);
            try T.leb(&t, al, results);
            for (0..results) |_| try t.append(al, 0x7f);
            return T.module(al, &.{.{ 1, t.items }});
        }
    }.f;
    try T.refused(error.TooManyParams, try fty(a, L.params + 1, 0));
    try T.accepted(try fty(a, L.params, 0));
    try T.refused(error.TooManyResults, try fty(a, 0, L.results + 1));
    try T.accepted(try fty(a, 0, L.results));
    // Struct fields: 10,001 refused, 10,000 accepted (immutable i32 fields).
    const sty = struct {
        fn f(al: std.mem.Allocator, n: usize) ![]u8 {
            var t: std.ArrayList(u8) = .empty;
            try t.appendSlice(al, &.{ 0x01, 0x5f });
            try T.leb(&t, al, n);
            for (0..n) |_| try t.appendSlice(al, &.{ 0x7f, 0x00 });
            return T.module(al, &.{.{ 1, t.items }});
        }
    }.f;
    try T.refused(error.TooManyStructFields, try sty(a, L.struct_fields + 1));
    try T.accepted(try sty(a, L.struct_fields));
    // Tables at the limit: 100,000 `funcref 0` tables decode.
    try T.accepted(try T.module(a, &.{.{ 4, try T.vec(a, L.tables, &.{ 0x70, 0x00, 0x00 }) }}));
    // Data segments at the limit, with the data count: 100,000 empty passive segments decode.
    try T.accepted(try T.module(a, &.{
        .{ 12, try T.count(a, L.data_segments) },
        .{ 11, try T.vec(a, L.data_segments, &.{ 0x01, 0x00 }) },
    }));
    // A function body past 7,654,321 bytes: refused from its declared size, before it is parsed. Its bytes
    // are THERE (review round 7, F6): a size that also ran off the end is an end-of-file, as wasm-tools says.
    var code: std.ArrayList(u8) = .empty;
    try code.append(a, 0x01);
    try T.leb(&code, a, L.function_body_bytes + 1);
    try code.appendNTimes(a, 0x00, L.function_body_bytes + 1);
    try T.refused(error.FunctionBodyTooLarge, try T.module(a, &.{
        .{ 1, &.{ 0x01, 0x60, 0x00, 0x00 } },
        .{ 3, &.{ 0x01, 0x00 } },
        .{ 10, code.items },
    }));
    // One element segment of 10,000,001 function indices (passive, `elemkind 0x00`).
    var elem: std.ArrayList(u8) = .empty;
    try elem.appendSlice(a, &.{ 0x01, 0x01, 0x00 });
    try elem.appendSlice(a, try T.vec(a, L.element_items + 1, &.{0x00}));
    try T.refused(error.TooManyElementItems, try T.module(a, &.{
        .{ 1, &.{ 0x01, 0x60, 0x00, 0x00 } },
        .{ 3, &.{ 0x01, 0x00 } },
        .{ 9, elem.items },
    }));
}

test "C50: the effective type size of imports and exports" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const T = limit_test;
    // One type of 999 i32 params: each function import counts 2 + 999 = 1,001. With the module's 1,
    // 999 imports make 1,000,000 (refused: the limit is "1,000,000 or more"); 998 make 998,999.
    var ty: std.ArrayList(u8) = .empty;
    try ty.appendSlice(a, &.{ 0x01, 0x60 });
    try T.leb(&ty, a, 999);
    for (0..999) |_| try ty.append(a, 0x7f);
    try ty.append(a, 0x00);
    const imp = [_]u8{ 0x01, 'm', 0x01, 'f', 0x00, 0x00 };
    try T.refused(error.EffectiveTypeSizeTooLarge, try T.module(a, &.{ .{ 1, ty.items }, .{ 2, try T.vec(a, 999, &imp) } }));
    try T.accepted(try T.module(a, &.{ .{ 1, ty.items }, .{ 2, try T.vec(a, 998, &imp) } }));
}

// 🔒 Letter C50 item 3, stage A: a refusal names the ABSOLUTE offset of the item that failed — its
// first byte. Each expected offset is what `wasm-tools validate` 1.263 reported for the same bytes
// (2026-12-01), except the magic, which wasm-tools reads as text; wasmtime names offset 0 there.
test "C50 stage A: a decode refusal names the absolute offset of the failing item" {
    const h = [_]u8{ 0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00 };
    const cases = [_]struct { []const u8, Error, usize }{
        .{ &.{ 0x00, 0x61, 0x73, 0x6e, 0x01, 0x00, 0x00, 0x00 }, error.BadMagic, 0 },
        .{ &.{ 0x00, 0x61, 0x73, 0x6d, 0x02, 0x00, 0x00, 0x00 }, error.UnsupportedVersion, 4 },
        // type section: (func (param <0x99>)) — the bad value-type byte, inside a section reader
        .{ &(h ++ [_]u8{ 0x01, 0x05, 0x01, 0x60, 0x01, 0x99, 0x00 }), error.BadValType, 13 },
        // a code entry's local of type 0x99 — a reader nested inside the code section's
        .{ &(h ++ [_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00, 0x03, 0x02, 0x01, 0x00, 0x0a, 0x07, 0x01, 0x05, 0x01, 0x01, 0x99, 0x0b, 0x0b }), error.BadValType, 24 },
        // a section that declares 5 payload bytes and holds 2
        .{ &(h ++ [_]u8{ 0x01, 0x05, 0x01, 0x60 }), error.UnexpectedEof, 10 },
        // 2,000,000 globals: the refusal is at the count's FIRST byte, not past its LEB
        .{ &(h ++ [_]u8{ 0x06, 0x04, 0x80, 0x89, 0x7a, 0x00 }), error.TooManyGlobals, 10 },
    };
    for (cases) |c| {
        var diag: Diagnostic = .{};
        try std.testing.expectError(c[1], decodeDiag(std.testing.allocator, c[0], &diag));
        try std.testing.expectEqual(c[2], diag.offset);
    }
}

// The pre-scan's value-type check (`isShorthandValType`) must accept exactly the one-byte types the
// real decoder (`readValType`) does, or the two passes would judge one byte differently.
test "isShorthandValType agrees with readValType over all 256 bytes" {
    for (0..256) |i| {
        const b: u8 = @intCast(i);
        if (b == 0x63 or b == 0x64) continue; // the `(ref null? ht)` forms take more bytes
        var r = Reader.init(&.{b});
        const decoded = if (readValType(&r, &.{})) |_| true else |_| false;
        try std.testing.expectEqual(decoded, isShorthandValType(b));
    }
}

// The same pair for HEAP types (review round 7, F2): the pre-scan's `isAbstractHeapCode` must accept
// exactly the one-byte negative codes `readHeapTypeRefEx` reads as abstract heap types (0x62, `exact`,
// is a former, not a heap type, and is skipped).
test "isAbstractHeapCode agrees with readHeapTypeRefEx over every one-byte negative code" {
    for (0x40..0x80) |i| {
        const b: u8 = @intCast(i);
        if (b == 0x62) continue;
        var r = Reader.init(&.{b});
        const decoded = if (readHeapTypeRefEx(&r, true, &.{}, false)) |_| true else |_| false;
        try std.testing.expectEqual(decoded, isAbstractHeapCode(@as(i64, b) - 0x80));
    }
}

// 🔒 Letter C50 item 3, stage B: wasmtime's WORDS at wasmtime's offset. Each expected pair is what
// `wasm-tools validate` 1.263 reported for the same bytes (2026-12-01).
test "C50 stage B: a decode refusal is worded as wasmtime words it, at its offset" {
    const h = [_]u8{ 0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00 };
    const cases = [_]struct { []const u8, usize, []const u8 }{
        .{ &.{ 0x00, 0x61, 0x73, 0x6d, 0x02, 0x00, 0x00, 0x00 }, 4, "unknown binary version:        0x2" },
        .{ &(h ++ [_]u8{ 0x01, 0x05, 0x01, 0x60, 0x01, 0x99, 0x00 }), 13, "invalid value type" },
        // an unknown section id under 0x80: refused at the payload, naming the id
        .{ &(h ++ [_]u8{ 0x7f, 0x00 }), 10, "malformed section id: 127" },
        // an id byte with its high bit set: refused at the id itself
        .{ &(h ++ [_]u8{ 0xff, 0x00 }), 8, "malformed section id" },
        .{ &(h ++ [_]u8{ 0x06, 0x04, 0x80, 0x89, 0x7a, 0x00 }), 10, "globals count exceeds limit of 1000000" },
        // an import module name "e\xffv": refused at the name's LAST byte
        .{ &(h ++ [_]u8{ 0x02, 0x09, 0x01, 0x03, 'e', 0xff, 'v', 0x01, 'f', 0x00, 0x00 }), 14, "malformed UTF-8 encoding" },
        // `(export "f" (func 5))` with no functions: refused at the export ENTRY
        .{ &(h ++ [_]u8{ 0x07, 0x05, 0x01, 0x01, 'f', 0x00, 0x05 }), 11, "unknown function 5: exported function index out of bounds" },
        // a type count in six LEB bytes: refused at the fifth, which still continues
        .{ &(h ++ [_]u8{ 0x01, 0x07, 0x80, 0x80, 0x80, 0x80, 0x80, 0x00, 0x00 }), 14, "invalid var_u32: integer representation too long" },
    };
    for (cases) |c| {
        var diag: Diagnostic = .{};
        const err = if (decodeDiag(std.testing.allocator, c[0], &diag)) |m| {
            var mm = m;
            mm.deinit();
            return error.TestUnexpectedResult;
        } else |e| e;
        var buf: [160]u8 = undefined;
        try std.testing.expectEqualStrings(c[2], diag.words(err, c[0], &buf));
        try std.testing.expectEqual(c[1], diag.offset);
    }
}

// 🔒 C50 stage C: a body's local groups are read ONE BY ONE, as wasmtime reads them, so a bad local
// type behind a large group count is refused where it stands — not as "unexpected end-of-file" from
// weighing the count against the bytes left. wasm-tools 1.263: "invalid value type" at offset 25.
test "C50 stage C: a bad local type behind a large group count is refused where it stands" {
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00 } ++ [_]u8{ 0x03, 0x02, 0x01, 0x00 } ++
        // code: 255 local groups claimed; the first is 125 of type 0x01, which is no type
        [_]u8{ 0x0a, 0x07, 0x01, 0x05, 0xff, 0x01, 0x7d, 0x01, 0x0b };
    var diag: Diagnostic = .{};
    try std.testing.expectError(error.BadValType, decodeDiag(std.testing.allocator, &bytes, &diag));
    try std.testing.expectEqual(@as(usize, 25), diag.offset);
}

// 🔒 Review BASIC-1: a data count that differs from the data section's segments is refused at the
// module's END in wasmtime's words (`wasm-tools validate` 1.263: offset 22 on these bytes).
test "review BASIC-1: a data count mismatch, in wasmtime's words at the module's end" {
    // a memory; data count 2; one passive data segment of 1 byte
    const bytes = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++ [_]u8{ 0x05, 0x03, 0x01, 0x00, 0x01 } ++
        [_]u8{ 0x0c, 0x01, 0x02 } ++ [_]u8{ 0x0b, 0x04, 0x01, 0x01, 0x01, 0x00 };
    var diag: Diagnostic = .{};
    try std.testing.expectError(error.DataCountMismatch, decodeDiag(std.testing.allocator, &bytes, &diag));
    try std.testing.expectEqual(@as(usize, 22), diag.offset);
    var buf: [160]u8 = undefined;
    try std.testing.expectEqualStrings("data count and data section have inconsistent lengths", diag.words(error.DataCountMismatch, &bytes, &buf));
}

// 🔒 Review BASIC-2 (2026-12-01): limit refusals name the byte wasmtime names (each measured against
// `wasm-tools validate` 1.263): a type COUNT at the count; an element segment's item list at the
// SEGMENT's start; the effective type size at the import / export ENTRY that crosses it.
test "review BASIC-2: limit refusals name wasmtime's offset" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const T = limit_test;
    const L = decode_limits;
    const at = struct {
        fn f(bytes: []const u8, want: Error) !usize {
            var diag: Diagnostic = .{};
            try std.testing.expectError(want, decodeDiag(std.testing.allocator, bytes, &diag));
            return diag.offset;
        }
    }.f;
    // 1,000,001 types: at the count, which follows the section id and its 4-byte size (offset 13).
    try std.testing.expectEqual(@as(usize, 13), try at(try T.module(a, &.{.{ 1, try T.vec(a, L.types + 1, &.{ 0x60, 0x00, 0x00 }) }}), error.TooManyTypes));
    // 10,000,001 element items: at the segment (type 8–13, function 14–17, element id 18, size 19–22,
    // count 23, the segment from 24).
    var elem: std.ArrayList(u8) = .empty;
    try elem.appendSlice(a, &.{ 0x01, 0x01, 0x00 });
    try elem.appendSlice(a, try T.vec(a, L.element_items + 1, &.{0x00}));
    try std.testing.expectEqual(@as(usize, 24), try at(try T.module(a, &.{
        .{ 1, &.{ 0x01, 0x60, 0x00, 0x00 } }, .{ 3, &.{ 0x01, 0x00 } }, .{ 9, elem.items },
    }), error.TooManyElementItems));
    // 1,000 imports of a 998-param type (1,000 each): the 1,000th takes the size to 1,000,001 — refused at
    // THAT entry's start.
    var ty: std.ArrayList(u8) = .empty;
    try ty.appendSlice(a, &.{ 0x01, 0x60 });
    try T.leb(&ty, a, 998);
    for (0..998) |_| try ty.append(a, 0x7f);
    try ty.append(a, 0x00);
    const imp = [_]u8{ 0x01, 'm', 0x01, 'f', 0x00, 0x00 };
    const bytes = try T.module(a, &.{ .{ 1, ty.items }, .{ 2, try T.vec(a, 1000, &imp) } });
    const imports_at = 8 + 1 + 2 + ty.items.len + 1 + 2 + 2; // header, type section, import id + size + count
    try std.testing.expectEqual(imports_at + 999 * imp.len, try at(bytes, error.EffectiveTypeSizeTooLarge));
}

// 🔒 Review BASIC-3: a table's element type must be a reference type — in the table section and in a
// table import. An `i32` / `v128` table validated before; wasm-tools 1.263: "malformed reference type".
test "review BASIC-3: a table of a numeric or vector type is refused" {
    const h = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 };
    const cases = [_]struct { []const u8, usize }{
        .{ &(h ++ [_]u8{ 0x04, 0x04, 0x01, 0x7f, 0x00, 0x01 }), 11 }, // (table 1 i32)
        .{ &(h ++ [_]u8{ 0x02, 0x09, 0x01, 0x01, 'm', 0x01, 't', 0x01, 0x7b, 0x00, 0x01 }), 16 }, // an imported v128 table
    };
    for (cases) |c| {
        var diag: Diagnostic = .{};
        try std.testing.expectError(error.BadValType, decodeDiag(std.testing.allocator, c[0], &diag));
        try std.testing.expectEqual(c[1], diag.offset);
        var buf: [160]u8 = undefined;
        try std.testing.expectEqualStrings("malformed reference type", diag.words(error.BadValType, c[0], &buf));
    }
    // ...and a funcref table still decodes.
    var m = try Module.decode(std.testing.allocator, &(h ++ [_]u8{ 0x04, 0x04, 0x01, 0x70, 0x00, 0x01 }));
    m.deinit();
}

test "review HARD-2: an element segment's elemkind byte must be 0x00, refused at that byte in wasm-tools' words" {
    const h = types.magic ++ [_]u8{ 0x01, 0x00, 0x00, 0x00 } ++
        [_]u8{ 0x01, 0x04, 0x01, 0x60, 0x00, 0x00 } ++ [_]u8{ 0x03, 0x02, 0x01, 0x00 }; // type ()->(); func 0
    const code = [_]u8{ 0x0a, 0x04, 0x01, 0x02, 0x00, 0x0b };
    const other = "only the function external type is supported in elem segment";
    const cases = [_]struct { u8, []const u8 }{
        .{ 0x01, other },                                          .{ 0x04, other }, .{ 0x20, other },
        .{ 0x05, "invalid leading byte (0x5) for external kind" }, .{ 0xff, "invalid leading byte (0xff) for external kind" },
    };
    for (cases) |c| {
        // flags 1 (passive) and 3 (declarative): `flags kind 1 func0`; the kind byte is at offset 22.
        for ([_]u8{ 0x01, 0x03 }) |flags| {
            const bytes = h ++ [_]u8{ 0x09, 0x05, 0x01, flags, c[0], 0x01, 0x00 } ++ code;
            var diag: Diagnostic = .{};
            try std.testing.expectError(error.UnknownExternKind, decodeDiag(std.testing.allocator, &bytes, &diag));
            try std.testing.expectEqual(@as(usize, 22), diag.offset);
            var buf: [160]u8 = undefined;
            try std.testing.expectEqualStrings(c[1], diag.words(error.UnknownExternKind, &bytes, &buf));
        }
    }
    // 0x00 (funcref) still decodes.
    var m = try Module.decode(std.testing.allocator, &(h ++ [_]u8{ 0x09, 0x05, 0x01, 0x01, 0x00, 0x01, 0x00 } ++ code));
    m.deinit();
}
