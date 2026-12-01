const std = @import("std");

pub const ErrorInfo = struct { detail: []const u8, term: usize, unsupported: bool };

pub const StrRes = union(enum) { ok: []const u8, err: ErrorInfo };
pub fn utf8Append(out: *std.ArrayList(u8), alloc: std.mem.Allocator, cp: u32) !void {
    if (cp <= 0x7f) try out.append(alloc, @intCast(cp)) else if (cp <= 0x7ff) {
        try out.append(alloc, @intCast(0xc0 | (cp >> 6)));
        try out.append(alloc, @intCast(0x80 | (cp & 0x3f)));
    } else if (cp <= 0xffff) {
        try out.append(alloc, @intCast(0xe0 | (cp >> 12)));
        try out.append(alloc, @intCast(0x80 | ((cp >> 6) & 0x3f)));
        try out.append(alloc, @intCast(0x80 | (cp & 0x3f)));
    } else {
        try out.append(alloc, @intCast(0xf0 | (cp >> 18)));
        try out.append(alloc, @intCast(0x80 | ((cp >> 12) & 0x3f)));
        try out.append(alloc, @intCast(0x80 | ((cp >> 6) & 0x3f)));
        try out.append(alloc, @intCast(0x80 | (cp & 0x3f)));
    }
}
pub fn hex4(s: []const u8, at: usize) ?u16 {
    if (at + 4 > s.len) return null;
    var v: u16 = 0;
    for (s[at .. at + 4]) |c| {
        const d = std.fmt.charToDigit(c, 16) catch return null;
        v = v * 16 + d;
    }
    return v;
}
pub fn parseString(alloc: std.mem.Allocator, s: []const u8, i: *usize, reject_nul: bool) StrRes {
    if (i.* >= s.len or s[i.*] != '"') return .{ .err = .{ .detail = "expected JSON string", .term = i.*, .unsupported = false } };
    i.* += 1;
    var out = std.ArrayList(u8).empty;
    defer out.deinit(alloc);
    while (i.* < s.len) {
        const c = s[i.*];
        if (c == '"') {
            i.* += 1;
            return .{ .ok = out.toOwnedSlice(alloc) catch return .{ .err = .{ .detail = "out of memory", .term = i.*, .unsupported = false } } };
        }
        if (c != '\\') {
            out.append(alloc, c) catch return .{ .err = .{ .detail = "out of memory", .term = i.*, .unsupported = false } };
            i.* += 1;
            continue;
        }
        i.* += 1;
        if (i.* >= s.len) return .{ .err = .{ .detail = "unexpected end of JSON input", .term = s.len, .unsupported = false } };
        const e = s[i.*];
        if (e == 'u') {
            i.* += 1;
            const hex_at = i.*;
            var n: usize = 0;
            while (n < 4 and hex_at + n < s.len and std.ascii.isHex(s[hex_at + n])) n += 1;
            if (n < 4) {
                if (hex_at + n >= s.len or s[hex_at + n] == '"') return .{ .err = .{ .detail = "\"\\u\" must be followed by four hexadecimal digits.", .term = s.len, .unsupported = false } };
                return .{ .err = .{ .detail = "\"\\u\" must be followed by four hexadecimal digits.", .term = hex_at + n + 1, .unsupported = false } };
            }
            const code = hex4(s, hex_at).?;
            i.* = hex_at + 4;
            if (code >= 0xD800 and code <= 0xDBFF) {
                if (i.* + 1 >= s.len or s[i.*] != '\\' or s[i.* + 1] != 'u') {
                    const term = if (i.* < s.len and s[i.*] == '"') i.* else @min(i.* + 1, s.len);
                    return .{ .err = .{ .detail = "Unicode low surrogate must follow a high surrogate.", .term = term, .unsupported = false } };
                }
                const lo_at = i.* + 2;
                if (hex4(s, lo_at) == null) {
                    const term = if (lo_at >= s.len or s[lo_at] == '"') s.len else @min(lo_at + 1, s.len);
                    return .{ .err = .{ .detail = "\"\\u\" must be followed by four hexadecimal digits.", .term = term, .unsupported = false } };
                }
                const lo = hex4(s, lo_at).?;
                if (lo >= 0xD800 and lo <= 0xDBFF) return .{ .err = .{ .detail = "Unicode high surrogate must not follow a high surrogate.", .term = lo_at + 4, .unsupported = false } };
                if (lo < 0xDC00 or lo > 0xDFFF) return .{ .err = .{ .detail = "Unicode low surrogate must follow a high surrogate.", .term = lo_at + 4, .unsupported = false } };
                const cp: u32 = 0x10000 + (@as(u32, code - 0xD800) << 10) + (lo - 0xDC00);
                utf8Append(&out, alloc, cp) catch return .{ .err = .{ .detail = "out of memory", .term = i.*, .unsupported = false } };
                i.* = lo_at + 4;
                continue;
            }
            if (code >= 0xDC00 and code <= 0xDFFF) return .{ .err = .{ .detail = "Unicode low surrogate must follow a high surrogate.", .term = i.*, .unsupported = false } };
            if (code == 0 and reject_nul) return .{ .err = .{ .detail = "\\u0000 cannot be converted to text.", .term = i.*, .unsupported = true } };
            utf8Append(&out, alloc, code) catch return .{ .err = .{ .detail = "out of memory", .term = i.*, .unsupported = false } };
            continue;
        }
        i.* += 1;
        const ch: u8 = switch (e) {
            '"' => '"',
            '\\' => '\\',
            '/' => '/',
            'b' => 8,
            'f' => 12,
            'n' => '\n',
            'r' => '\r',
            't' => '\t',
            else => return .{ .err = .{ .detail = "invalid escape sequence", .term = i.*, .unsupported = false } },
        };
        out.append(alloc, ch) catch return .{ .err = .{ .detail = "out of memory", .term = i.*, .unsupported = false } };
    }
    return .{ .err = .{ .detail = "unexpected end of JSON input", .term = s.len, .unsupported = false } };
}
pub fn appendString(out: *std.ArrayList(u8), alloc: std.mem.Allocator, decoded: []const u8) !void {
    try out.append(alloc, '"');
    for (decoded) |c| {
        switch (c) {
            '"' => try out.appendSlice(alloc, "\\\""),
            '\\' => try out.appendSlice(alloc, "\\\\"),
            8 => try out.appendSlice(alloc, "\\b"),
            12 => try out.appendSlice(alloc, "\\f"),
            '\n' => try out.appendSlice(alloc, "\\n"),
            '\r' => try out.appendSlice(alloc, "\\r"),
            '\t' => try out.appendSlice(alloc, "\\t"),
            else => {
                if (c < 0x20) {
                    try out.appendSlice(alloc, try std.fmt.allocPrint(alloc, "\\u{x:0>4}", .{c}));
                } else try out.append(alloc, c);
            },
        }
    }
    try out.append(alloc, '"');
}
const JParse = struct { err: ?ErrorInfo = null };
pub fn skipWs(s: []const u8, i: *usize) void {
    while (i.* < s.len and std.ascii.isWhitespace(s[i.*])) i.* += 1;
}
pub fn parseValue(alloc: std.mem.Allocator, s: []const u8, i: *usize, canon: ?*std.ArrayList(u8), reject_nul: bool) ?ErrorInfo {
    skipWs(s, i);
    if (i.* >= s.len) return .{ .detail = "unexpected end of JSON input", .term = s.len, .unsupported = false };
    const c = s[i.*];
    if (c == '"') {
        switch (parseString(alloc, s, i, reject_nul)) {
            .err => |e| return e,
            .ok => |dec| {
                if (canon) |out| appendString(out, alloc, dec) catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
                return null;
            },
        }
    }
    if (c == '{') {
        i.* += 1;
        if (canon) |out| out.append(alloc, '{') catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
        skipWs(s, i);
        var first = true;
        if (i.* < s.len and s[i.*] == '}') {
            i.* += 1;
            if (canon) |out| out.append(alloc, '}') catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
            return null;
        }
        while (true) {
            skipWs(s, i);
            const key = switch (parseString(alloc, s, i, false)) {
                .err => |e| return e,
                .ok => |d| d,
            };
            skipWs(s, i);
            if (i.* >= s.len or s[i.*] != ':') return .{ .detail = "expected \":\"", .term = i.*, .unsupported = false };
            i.* += 1;
            if (!first and canon != null) canon.?.appendSlice(alloc, ", ") catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
            first = false;
            if (canon) |out| appendString(out, alloc, key) catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
            if (canon) |out| out.appendSlice(alloc, ": ") catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
            if (parseValue(alloc, s, i, canon, reject_nul)) |e| return e;
            skipWs(s, i);
            if (i.* < s.len and s[i.*] == ',') {
                i.* += 1;
                continue;
            }
            if (i.* < s.len and s[i.*] == '}') {
                i.* += 1;
                if (canon) |out| out.append(alloc, '}') catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
                return null;
            }
            return .{ .detail = "expected \",\" or \"}\"", .term = i.*, .unsupported = false };
        }
    }
    if (c == '[') {
        i.* += 1;
        if (canon) |out| out.append(alloc, '[') catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
        skipWs(s, i);
        if (i.* < s.len and s[i.*] == ']') {
            i.* += 1;
            if (canon) |out| out.append(alloc, ']') catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
            return null;
        }
        var first = true;
        while (true) {
            if (!first and canon != null) canon.?.appendSlice(alloc, ", ") catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
            first = false;
            if (parseValue(alloc, s, i, canon, reject_nul)) |e| return e;
            skipWs(s, i);
            if (i.* < s.len and s[i.*] == ',') {
                i.* += 1;
                continue;
            }
            if (i.* < s.len and s[i.*] == ']') {
                i.* += 1;
                if (canon) |out| out.append(alloc, ']') catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
                return null;
            }
            return .{ .detail = "expected \",\" or \"]\"", .term = i.*, .unsupported = false };
        }
    }
    const start = i.*;
    while (i.* < s.len and !(std.ascii.isWhitespace(s[i.*]) or s[i.*] == ',' or s[i.*] == '}' or s[i.*] == ']')) i.* += 1;
    if (i.* == start) return .{ .detail = "invalid input syntax for type json", .term = i.*, .unsupported = false };
    const tok = s[start..i.*];
    if (std.mem.eql(u8, tok, "true") or std.mem.eql(u8, tok, "false") or std.mem.eql(u8, tok, "null") or std.fmt.parseFloat(f64, tok) != error.InvalidCharacter) {
        if (canon) |out| out.appendSlice(alloc, tok) catch return .{ .detail = "out of memory", .term = i.*, .unsupported = false };
        return null;
    }
    return .{ .detail = "invalid token", .term = i.*, .unsupported = false };
}
pub fn arraySplit(alloc: std.mem.Allocator, s: []const u8, out: *std.ArrayList([]const u8)) !void {
    var i: usize = 0;
    while (i < s.len and std.ascii.isWhitespace(s[i])) i += 1;
    if (i >= s.len or s[i] != '[') return error.NotArray;
    i += 1;
    while (true) {
        while (i < s.len and std.ascii.isWhitespace(s[i])) i += 1;
        if (i < s.len and s[i] == ']') return;
        const start = i;
        var depth: usize = 0; var instr = false; var esc = false;
        while (i < s.len) : (i += 1) {
            const ch = s[i];
            if (instr) {
                if (esc) esc = false else if (ch == '\\') esc = true else if (ch == '"') instr = false;
            } else if (ch == '"') {
                instr = true;
            } else if (ch == '[' or ch == '{') {
                depth += 1;
            } else if (ch == ']' or ch == '}') {
                if (depth == 0) break;
                depth -= 1;
            } else if (ch == ',' and depth == 0) break;
        }
        try out.append(alloc, std.mem.trim(u8, s[start..i], " \t\r\n"));
        if (i < s.len and s[i] == ',') {
            i += 1;
            continue;
        }
        return;
    }
}
pub fn objectSplit(alloc: std.mem.Allocator, s: []const u8, keys: *std.ArrayList([]const u8), vals: *std.ArrayList([]const u8)) !void {
    var i: usize = 0;
    while (i < s.len and std.ascii.isWhitespace(s[i])) i += 1;
    if (i >= s.len or s[i] != '{') return error.NotObject;
    i += 1;
    while (true) {
        while (i < s.len and std.ascii.isWhitespace(s[i])) i += 1;
        if (i < s.len and s[i] == '}') return;
        if (i >= s.len or s[i] != '"') return error.NotObject;
        const ks = i;
        i += 1;
        var esc = false;
        while (i < s.len) : (i += 1) {
            if (esc) esc = false else if (s[i] == '\\') esc = true else if (s[i] == '"') break;
        }
        const key = if (i < s.len) s[ks + 1 .. i] else "";
        if (i < s.len) i += 1;
        while (i < s.len and std.ascii.isWhitespace(s[i])) i += 1;
        if (i >= s.len or s[i] != ':') return error.NotObject;
        i += 1;
        while (i < s.len and std.ascii.isWhitespace(s[i])) i += 1;
        const vs = i;
        var depth: usize = 0; var instr = false; esc = false;
        while (i < s.len) : (i += 1) {
            const ch = s[i];
            if (instr) {
                if (esc) esc = false else if (ch == '\\') esc = true else if (ch == '"') instr = false;
            } else if (ch == '"') {
                instr = true;
            } else if (ch == '[' or ch == '{') {
                depth += 1;
            } else if (ch == ']' or ch == '}') {
                if (depth == 0) break;
                depth -= 1;
            } else if (ch == ',' and depth == 0) break;
        }
        try keys.append(alloc, key);
        try vals.append(alloc, std.mem.trim(u8, s[vs..i], " \t\r\n"));
        if (i < s.len and s[i] == ',') {
            i += 1;
            continue;
        }
        return;
    }
}
pub fn unquote(alloc: std.mem.Allocator, s: []const u8) []const u8 {
    const t = std.mem.trim(u8, s, " \t\r\n");
    if (t.len < 2 or t[0] != '"') return t;
    var i: usize = 1;
    const r = parseString(alloc, t, &i, false);
    return switch (r) {
        .ok => |v| v,
        else => t[1 .. t.len - 1],
    };
}
