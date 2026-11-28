const std = @import("std");
const hex = @import("hex");

pub fn parseMacaddr(text: []const u8) ?[6]u8 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    var out: [6]u8 = undefined;
    if (s.len == 12) {
        var i: usize = 0;
        while (i < 6) : (i += 1) {
            const hi = hex.val(s[i * 2]) orelse return null;
            const lo = hex.val(s[i * 2 + 1]) orelse return null;
            out[i] = hi * 16 + lo;
        }
        return out;
    }
    var sep_n: usize = 0;
    for (s) |ch| if (ch == ':' or ch == '-') {
        sep_n += 1;
    };
    if (sep_n == 5) {
        var parts: [6][]const u8 = undefined;
        var np: usize = 0;
        var pit = std.mem.splitAny(u8, s, ":-");
        while (pit.next()) |pt| {
            if (np >= 6) return null;
            if (pt.len == 0 or pt.len > 2) return null;
            parts[np] = pt;
            np += 1;
        }
        if (np == 6) {
            var k: usize = 0;
            while (k < 6) : (k += 1) {
                var vv: u8 = 0;
                for (parts[k]) |ch| {
                    const hv = hex.val(ch) orelse return null;
                    vv = vv * 16 + hv;
                }
                out[k] = vv;
            }
            return out;
        }
    }
    if (s.len == 17 and (s[2] == ':' or s[2] == '-')) {
        const sep = s[2];
        var i: usize = 0;
        while (i < 6) : (i += 1) {
            const p = i * 3;
            if (i < 5 and s[p + 2] != sep) return null;
            const hi = hex.val(s[p]) orelse return null;
            const lo = hex.val(s[p + 1]) orelse return null;
            out[i] = hi * 16 + lo;
        }
        return out;
    }
    if (s.len == 14 and (s[4] == '.' or s[4] == '-')) {
        const sep = s[4];
        var i: usize = 0;
        while (i < 3) : (i += 1) {
            const p = i * 5;
            if (i < 2 and s[p + 4] != sep) return null;
            const h0 = hex.val(s[p]) orelse return null;
            const h1 = hex.val(s[p + 1]) orelse return null;
            const h2 = hex.val(s[p + 2]) orelse return null;
            const h3 = hex.val(s[p + 3]) orelse return null;
            out[i * 2] = h0 * 16 + h1;
            out[i * 2 + 1] = h2 * 16 + h3;
        }
        return out;
    }
    if (s.len == 13 and (s[6] == ':' or s[6] == '-')) {
        const sep = s[6];
        var i: usize = 0;
        while (i < 2) : (i += 1) {
            const p = i * 7;
            if (i == 0 and s[p + 6] != sep) return null;
            var j: usize = 0;
            while (j < 3) : (j += 1) {
                const hi = hex.val(s[p + j * 2]) orelse return null;
                const lo = hex.val(s[p + j * 2 + 1]) orelse return null;
                out[i * 3 + j] = hi * 16 + lo;
            }
        }
        return out;
    }
    return null;
}
pub fn formatMacaddr(alloc: std.mem.Allocator, m: [6]u8) ![]const u8 {
    const hd = "0123456789abcdef";
    const out = try alloc.alloc(u8, 17);
    var i: usize = 0;
    while (i < 6) : (i += 1) {
        out[i * 3] = hd[m[i] >> 4];
        out[i * 3 + 1] = hd[m[i] & 0xf];
        if (i < 5) out[i * 3 + 2] = ':';
    }
    return out;
}

pub fn mac8From6(m: [6]u8) [8]u8 {
    return .{ m[0], m[1], m[2], 0xff, 0xfe, m[3], m[4], m[5] };
}
pub fn mac6From8(m: [8]u8) [6]u8 {
    if (m[3] == 0xff and m[4] == 0xfe) return .{ m[0], m[1], m[2], m[5], m[6], m[7] };
    return .{ m[0], m[1], m[2], m[3], m[4], m[5] };
}
pub fn formatMacaddr8(alloc: std.mem.Allocator, m: [8]u8) ![]const u8 {
    const hd = "0123456789abcdef";
    const out = try alloc.alloc(u8, 23);
    for (0..8) |i| {
        out[i * 3] = hd[m[i] >> 4];
        out[i * 3 + 1] = hd[m[i] & 0xf];
        if (i < 7) out[i * 3 + 2] = ':';
    }
    return out;
}
pub fn parseMacaddr8(text: []const u8) ?[8]u8 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (parseMacaddr(s)) |m6| return mac8From6(m6);
    var sep: u8 = 0;
    var groups = std.ArrayList(usize).empty;
    defer groups.deinit(std.heap.page_allocator);
    var cur: usize = 0;
    var hexbuf: [16]u8 = undefined;
    var n: usize = 0;
    for (s) |c| {
        if (hex.val(c)) |_| {
            if (n >= 16) return null;
            hexbuf[n] = c;
            n += 1;
            cur += 1;
        } else if (c == ':' or c == '-' or c == '.') {
            if (sep == 0) sep = c else if (sep != c) return null;
            if (cur == 0) return null;
            groups.append(std.heap.page_allocator, cur) catch return null;
            cur = 0;
        } else return null;
    }
    if (cur > 0) groups.append(std.heap.page_allocator, cur) catch return null;
    const g = groups.items;
    var ok = sep == 0;
    if (g.len == 8) {
        ok = true;
        for (g) |x| if (x != 2) {
            ok = false;
        };
    }
    if (g.len == 4) {
        ok = true;
        for (g) |x| if (x != 4) {
            ok = false;
        };
    }
    if (g.len == 3) {
        ok = true;
        for (g) |x| if (x != 4) {
            ok = false;
        };
    }
    if (g.len == 6) {
        ok = true;
        for (g) |x| if (x != 2) {
            ok = false;
        };
    }
    if (g.len == 2) {
        ok = true;
        for (g) |x| if (x % 2 != 0) {
            ok = false;
        };
    }
    if (!ok) return null;
    if (n == 12) {
        var m6: [6]u8 = undefined;
        for (0..6) |i| {
            const hi = hex.val(hexbuf[i * 2]) orelse return null;
            const lo = hex.val(hexbuf[i * 2 + 1]) orelse return null;
            m6[i] = hi * 16 + lo;
        }
        return mac8From6(m6);
    }
    if (n != 16) return null;
    var out: [8]u8 = undefined;
    for (0..8) |i| {
        const hi = hex.val(hexbuf[i * 2]) orelse return null;
        const lo = hex.val(hexbuf[i * 2 + 1]) orelse return null;
        out[i] = hi * 16 + lo;
    }
    return out;
}
