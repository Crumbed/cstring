const std = @import("std");
const assert = std.debug.assert;
const Allocator = std.mem.Allocator;

const tt = std.testing;
const talloc = tt.allocator;

test "foo" {
    const print = std.debug.print;
    var str = try String.from("Hello!", talloc);
    defer str.deinit(talloc);

    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    try str.set("Hello, ", talloc);
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    try str.push("my name is John!", talloc);
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    try str.push(" I am 62 years old and have 8 kids!", talloc);
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    const greet_sub = str.sub_str(0, 5);
    print("Greeting: {s}\n\n", .{greet_sub});

    print("has 62? {any}\n", .{str.contains("62")});
    print("index of 62 {d}\n\n", .{str.index_of("62").?});

    str.remove(0, 7);
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    str.remove(str.index_of("!").? + 1, str.len());
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    str.to_upper();
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    str.to_lower();
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    str.remove(11, 15);
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    try str.insert("Kai", 11, talloc);
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});

    str.clear();
    print("str: {f}\n", .{str});
    print("len: {d}\n", .{str.len()});
    print("cap: {d}\n\n", .{str.cap()});
}

pub const inline_size = @sizeOf(BigStr) - 1;
pub const max_cap = ~@as(usize, 255);

pub const String = extern union {
    low8: u8,
    small: SmallStr,
    big: BigStr,

    pub fn is_big(self: *const String) bool {
        return self.low8 == 255;
    }

    pub fn init() String {
        return .{ .small = .{} };
    }

    pub fn init_cap(_init_cap: usize, alloc: Allocator) !String {
        if (_init_cap <= inline_size) {
            return .init();
        }

        return .{ .big = try .init_cap(_init_cap, alloc) };
    }

    pub fn deinit(self: *String, alloc: Allocator) void {
        if (!self.is_big()) return;
        self.big.deinit(alloc);
    }

    pub fn from(_str: []const u8, alloc: Allocator) !String {
        if (_str.len <= inline_size - 1) {
            return .{ .small = .from(_str) };
        }
        return .{ .big = try .from(_str, alloc) };
    }

    pub fn push(self: *String, _str: []const u8, alloc: Allocator) !void {
        const new_len = self.len() + _str.len;
        try self.ensure_cap(new_len, alloc);
        self.push_assume_cap(_str);
    }

    pub fn ensure_cap(self: *String, ensure: usize, alloc: Allocator) !void {
        if (ensure < self.cap()) return;
        const new_cap = ensure + (ensure >> 1) + 1;
        if (!self.is_big()) {
            var big = try BigStr.init_cap(new_cap, alloc);
            big.len = self.small.len;
            @memcpy(big.buf, self.str());
            self.big = big;
            return;
        }

        try self.big.resize(new_cap, alloc);
    }

    pub fn push_assume_cap(self: *String, _str: []const u8) void {
        const buffer = if (self.is_big())
            self.big.extend_assume_cap(_str.len)
        else
            self.small.extend_assume_cap(@intCast(_str.len));
        @memcpy(buffer, _str);
    }

    pub fn insert(self: *String, _str: []const u8, at: usize, alloc: Allocator) !void {
        const slen = self.len();
        assert(at <= slen);
        const new_len = slen + _str.len;
        try self.ensure_cap(new_len, alloc);
        self.insert_assume_cap(_str, at);
    }

    pub fn insert_assume_cap(self: *String, _str: []const u8, at: usize) void {
        const slen = self.len();
        assert(at <= slen);
        if (at == slen) {
            return self.push_assume_cap(_str);
        }
        const buf = self.raw_buffer();
        @memmove(buf[at + _str.len .. slen + _str.len], buf[at..slen]);
        @memcpy(buf[at .. at + _str.len], _str);

        if (self.is_big()) {
            self.big.len = slen + _str.len;
        } else {
            self.small.len = @intCast(slen + _str.len);
        }
    }

    pub fn set(self: *String, _str: []const u8, alloc: Allocator) !void {
        const slen = _str.len;
        try self.ensure_cap(slen, alloc);
        const buf = self.raw_buffer();
        @memcpy(buf.ptr, _str);

        if (self.is_big()) {
            self.big.len = slen;
        } else {
            self.small.len = @intCast(slen);
        }

        @memset(buf[slen..], 0);
    }

    pub fn remove(self: *String, start: usize, end: usize) void {
        const slen = self.len();
        assert(end <= slen);
        const remlen = end - start;
        if (end == slen) {
            self.pop(remlen);
            return;
        }
        const s = self.slice();
        const end_slice = s[end..slen];
        const rem = s[start .. start + end_slice.len];
        @memmove(rem, end_slice);

        self.pop(remlen);
    }

    pub fn pop(self: *String, n: usize) void {
        const slen = self.len();
        assert(n <= slen);
        const sub = self.sub_slice(slen - n, slen);
        @memset(sub, 0);

        if (self.is_big()) {
            self.big.len -= n;
        } else {
            self.small.len -= @intCast(n);
        }
    }

    pub fn clear(self: *String) void {
        @memset(self.slice(), 0);
        if (self.is_big()) {
            self.big.len = 0;
            return;
        }

        self.small.len = 0;
    }

    pub fn to_upper(self: *String) void {
        const s = self.slice();
        for (s, 0..) |c, i| {
            if (c >= 'a' and c <= 'z') {
                s[i] -= 32; //(c - 'a') + 'A';
            }
        }
    }

    pub fn to_lower(self: *String) void {
        const s = self.slice();
        for (s, 0..) |c, i| {
            if (c >= 'A' and c <= 'Z') {
                s[i] += 32;
            }
        }
    }

    pub fn contains(self: *const String, needle: []const u8) bool {
        return self.index_of(needle) != null;
    }

    pub fn index_of(self: *const String, needle: []const u8) ?usize {
        return std.mem.indexOf(u8, self.str(), needle);
    }

    pub fn eql(self: *const String, other: []const u8) bool {
        const s = self.str();
        return std.mem.eql(u8, s, other);
    }

    pub fn len(self: *const String) usize {
        if (self.is_big()) {
            return self.big.len;
        }

        return self.small.len;
    }

    pub fn cap(self: *const String) usize {
        if (self.is_big()) {
            return self.big.cap >> 8;
        }

        return inline_size;
    }

    pub fn sub_slice(self: *String, start: usize, end: usize) []u8 {
        assert(end <= self.len());
        const s = self.slice();
        return s[start..end];
    }
    pub fn sub_str(self: *const String, start: usize, end: usize) []const u8 {
        assert(end <= self.len());
        const s = self.str();
        return s[start..end];
    }

    pub fn raw_buffer(self: *String) []u8 {
        if (self.is_big()) {
            return self.big.buf[0 .. self.big.cap >> 8];
        }

        return self.small.buf[0..inline_size];
    }

    pub fn slice(self: *String) []u8 {
        if (self.is_big()) {
            return self.big.buf[0..self.big.len];
        }

        return self.small.buf[0..self.small.len];
    }
    pub fn slicez(self: *String) [:0]u8 {
        if (self.is_big()) {
            return self.big.buf[0..self.big.len :0];
        }

        return self.small.buf[0..self.small.len :0];
    }
    pub fn str(self: *const String) []const u8 {
        if (self.is_big()) {
            return self.big.buf[0..self.big.len];
        }

        return self.small.buf[0..self.small.len];
    }
    pub fn strz(self: *const String) [:0]const u8 {
        if (self.is_big()) {
            return self.big.buf[0..self.big.len :0];
        }

        return self.small.buf[0..self.small.len :0];
    }

    pub fn format(self: *const String, writer: anytype) !void {
        try writer.print("{s}", .{self.str()});
    }
};

pub const SmallStr = extern struct {
    len: u8 = 0,
    buf: [inline_size]u8 = [_]u8{0} ** inline_size,

    pub fn from(str: []const u8) SmallStr {
        assert(str.len < inline_size);
        var self = SmallStr{ .len = @intCast(str.len) };
        @memcpy(@as([*]u8, @ptrCast(&self.buf)), str);
        return self;
    }

    pub fn extend_assume_cap(self: *SmallStr, size: u8) []u8 {
        const prev_len = self.len;
        self.len += size;
        return self.buf[prev_len..self.len];
    }
};

pub const BigStr = extern struct {
    cap: usize = (inline_size + (inline_size >> 1)) << 8,
    len: usize = 0,
    buf: [*]u8 = &.{},

    pub fn deinit(self: *BigStr, alloc: Allocator) void {
        alloc.free(self.buf[0 .. self.cap >> 8]);
    }

    fn alloc_buffer(alloc: Allocator, size: usize) ![*]u8 {
        const buf = try alloc.alloc(u8, size);
        @memset(buf, 0);
        return buf.ptr;
    }

    fn resize_buffer(alloc: Allocator, buf: []u8, new_size: usize) ![*]u8 {
        if (alloc.resize(buf, new_size)) {
            return buf.ptr;
        }
        return (try alloc.realloc(buf, new_size)).ptr;
    }

    pub fn init_cap(cap: usize, alloc: Allocator) !BigStr {
        assert(cap <= max_cap);
        return BigStr{
            .cap = (cap << 8) | 255,
            .buf = try alloc_buffer(alloc, cap),
        };
    }

    pub fn from(str: []const u8, alloc: Allocator) !BigStr {
        assert(str.len < max_cap - 1); // leave room for null
        const cap = (str.len + (str.len >> 1)) + 1;
        const self = BigStr{
            .len = str.len,
            .cap = ((cap) << 8) | 255,
            .buf = try alloc_buffer(alloc, cap),
        };
        @memcpy(self.buf, str);

        return self;
    }

    pub fn extend_assume_cap(self: *BigStr, size: usize) []u8 {
        const prev_len = self.len;
        self.len += size;
        return self.buf[prev_len..self.len];
    }

    pub fn resize(self: *BigStr, new_size: usize, alloc: Allocator) !void {
        assert(new_size <= max_cap);
        self.buf = try resize_buffer(alloc, self.buf[0 .. self.cap >> 8], new_size);
        self.cap = (new_size << 8) | 255;
        @memset(self.buf[self.len..new_size], 0);
    }
};
