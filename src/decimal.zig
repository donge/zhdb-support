const std = @import("std");

pub const Dec = struct { neg: bool, unscaled: i128, scale: u8 };
pub fn pow10u(scale: u8) i128 {
    var r: i128 = 1;
    var i: u8 = 0;
    while (i < scale) : (i += 1) r *= 10;
    return r;
}
pub fn parseDec(text: []const u8) ?Dec {
    var t = std.mem.trim(u8, text, " \t\r\n");
    if (t.len == 0) return null;
    var neg = false;
    if (t[0] == '+' or t[0] == '-') {
        neg = t[0] == '-';
        t = t[1..];
    }
    if (t.len == 0) return null;
    var digits = std.ArrayList(u8).empty;
    defer digits.deinit(std.heap.page_allocator);
    var int_digits: usize = 0;
    var frac_digits: usize = 0;
    var seen_dot = false;
    var i: usize = 0;
    while (i < t.len) : (i += 1) {
        const c = t[i];
        if (c >= '0' and c <= '9') {
            digits.append(std.heap.page_allocator, c) catch return null;
            if (seen_dot) frac_digits += 1 else int_digits += 1;
        } else if (c == '.' and !seen_dot) {
            seen_dot = true;
        } else break;
    }
    if (digits.items.len == 0) return null;
    var exp: i64 = 0;
    if (i < t.len and (t[i] == 'e' or t[i] == 'E')) {
        i += 1;
        var eneg = false;
        if (i < t.len and (t[i] == '+' or t[i] == '-')) {
            eneg = t[i] == '-';
            i += 1;
        }
        if (i >= t.len) return null;
        var ev: i64 = 0;
        while (i < t.len and t[i] >= '0' and t[i] <= '9') : (i += 1) {
            if (ev < 1_000_000_000) ev = ev * 10 + (t[i] - '0');
        }
        exp = if (eneg) -ev else ev;
    }
    if (i != t.len) return null;
    var scale: i64 = @as(i64, @intCast(frac_digits)) - exp;
    if (scale < 0) {
        var z: i64 = -scale;
        if (z > 40) return null;
        while (z > 0) : (z -= 1) digits.append(std.heap.page_allocator, '0') catch return null;
        scale = 0;
    }
    if (scale > 30) return null;
    var unscaled: i128 = 0;
    for (digits.items) |c| {
        unscaled = unscaled * 10 + (c - '0');
        if (unscaled > 10_000_000_000_000_000_000_000_000_000_000_000_000) return null;
    }
    return .{ .neg = neg, .unscaled = unscaled, .scale = @intCast(scale) };
}
pub fn decText(alloc: std.mem.Allocator, d: Dec) ![]const u8 {
    var out = std.ArrayList(u8).empty;
    errdefer out.deinit(alloc);
    if (d.neg and d.unscaled != 0) try out.append(alloc, '-');
    const ds = try std.fmt.allocPrint(alloc, "{d}", .{d.unscaled});
    if (d.scale == 0) {
        try out.appendSlice(alloc, ds);
        return out.toOwnedSlice(alloc);
    }
    const s = d.scale;
    if (ds.len <= s) {
        try out.appendSlice(alloc, "0.");
        var z: usize = s - ds.len;
        while (z > 0) : (z -= 1) try out.append(alloc, '0');
        try out.appendSlice(alloc, ds);
    } else {
        try out.appendSlice(alloc, ds[0 .. ds.len - s]);
        try out.append(alloc, '.');
        try out.appendSlice(alloc, ds[ds.len - s ..]);
    }
    return out.toOwnedSlice(alloc);
}
