const std = @import("std");
pub const Record = struct { fields: []?[]const u8, raw: []const u8, end_marker: bool = false, bad_marker: bool = false };

pub fn copyUnescape(alloc: std.mem.Allocator, s: []const u8) ![]const u8 {
    if (std.mem.indexOfScalar(u8, s, '\\') == null) return s;
    var b = std.ArrayList(u8).empty;
    defer b.deinit(alloc);
    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        if (s[i] != '\\' or i + 1 >= s.len) {
            try b.append(alloc, s[i]);
            continue;
        }
        i += 1;
        try b.append(alloc, switch (s[i]) {
            'b' => 8,
            'f' => 12,
            'n' => '\n',
            'r' => '\r',
            't' => '\t',
            'v' => 11,
            else => s[i],
        });
    }
    return try b.toOwnedSlice(alloc);
}

pub fn nextTextRecord(alloc: std.mem.Allocator, data: []const u8, pos: *usize, delim: u8, esc: u8) !?Record {
    _ = esc;
    if (pos.* >= data.len) return null;
    const start = pos.*;
    var end = std.mem.indexOfScalarPos(u8, data, start, '\n') orelse data.len;
    if (end < data.len) pos.* = end + 1 else pos.* = data.len;
    if (end > start and data[end - 1] == '\r') end -= 1;
    const raw = data[start..end];
    if (std.mem.eql(u8, raw, "\\.")) return .{ .fields = &.{}, .raw = raw, .end_marker = true };
    if (std.mem.indexOf(u8, raw, "\\.") != null) return .{ .fields = &.{}, .raw = raw, .bad_marker = true };
    var list = std.ArrayList(?[]const u8).empty;
    defer list.deinit(alloc);
    var it = std.mem.splitScalar(u8, raw, delim);
    while (it.next()) |f| {
        if (std.mem.eql(u8, f, "\\N")) {
            try list.append(alloc, null);
        } else {
            try list.append(alloc, try copyUnescape(alloc, f));
        }
    }
    return .{ .fields = try list.toOwnedSlice(alloc), .raw = raw };
}

pub fn nextCsvRecord(alloc: std.mem.Allocator, data: []const u8, pos: *usize, delim: u8, quote_ch: u8, esc: u8) !?Record {
    if (pos.* >= data.len) return null;
    const start = pos.*;
    var list = std.ArrayList(?[]const u8).empty;
    defer list.deinit(alloc);
    var field = std.ArrayList(u8).empty;
    defer field.deinit(alloc);
    var in_quotes = false;
    var ended = false;
    var raw_end = data.len;
    var i = pos.*;
    while (i < data.len) {
        const ch = data[i];
        if (in_quotes) {
            if (ch == quote_ch) {
                if (i + 1 < data.len and data[i + 1] == quote_ch) {
                    try field.append(alloc, quote_ch);
                    i += 2;
                    continue;
                }
                in_quotes = false;
                i += 1;
                continue;
            }
            if (esc != quote_ch and ch == esc and i + 1 < data.len and (data[i + 1] == quote_ch or data[i + 1] == esc)) {
                try field.append(alloc, data[i + 1]);
                i += 2;
                continue;
            }
            try field.append(alloc, ch);
            i += 1;
            continue;
        }
        if (ch == quote_ch and field.items.len == 0) {
            in_quotes = true;
            i += 1;
            continue;
        }
        if (ch == delim) {
            try list.append(alloc, try field.toOwnedSlice(alloc));
            field = .empty;
            i += 1;
            continue;
        }
        if (ch == '\n') {
            raw_end = i;
            i += 1;
            ended = true;
            break;
        }
        if (ch == '\r' and i + 1 < data.len and data[i + 1] == '\n') {
            raw_end = i;
            i += 2;
            ended = true;
            break;
        }
        if (esc != quote_ch and ch == esc and i + 1 < data.len and (data[i + 1] == quote_ch or data[i + 1] == esc)) {
            try field.append(alloc, data[i + 1]);
            i += 2;
            continue;
        }
        try field.append(alloc, ch);
        i += 1;
    }
    if (!ended) raw_end = i;
    try list.append(alloc, try field.toOwnedSlice(alloc));
    pos.* = i;
    var raw_stop = raw_end;
    if (raw_stop > start and data[raw_stop - 1] == '\r') raw_stop -= 1;
    return .{ .fields = try list.toOwnedSlice(alloc), .raw = data[start..raw_stop] };
}

