const std = @import("std");
const hex = @import("hex");

pub fn parseUuid(text: []const u8) ?[16]u8 {
    var t = std.mem.trim(u8, text, " \t\r\n");
    if (t.len >= 2 and t[0] == '{' and t[t.len - 1] == '}') t = t[1 .. t.len - 1];
    var hexbuf: [32]u8 = undefined;
    var n: usize = 0;
    if (t.len == 32) {
        @memcpy(hexbuf[0..32], t);
        n = 32;
    } else if (t.len == 36) {
        if (t[8] != '-' or t[13] != '-' or t[18] != '-' or t[23] != '-') return null;
        for (t, 0..) |c, i| {
            if (i == 8 or i == 13 or i == 18 or i == 23) continue;
            if (n >= 32) return null;
            hexbuf[n] = c;
            n += 1;
        }
    } else return null;
    if (n != 32) return null;
    var out: [16]u8 = undefined;
    for (0..16) |i| {
        const hi = hex.val(hexbuf[i * 2]) orelse return null;
        const lo = hex.val(hexbuf[i * 2 + 1]) orelse return null;
        out[i] = hi * 16 + lo;
    }
    return out;
}
pub fn formatUuid(alloc: std.mem.Allocator, b: [16]u8) ![]const u8 {
    const hd = "0123456789abcdef";
    const out = try alloc.alloc(u8, 36);
    var oi: usize = 0;
    for (b, 0..) |byte, i| {
        if (i == 4 or i == 6 or i == 8 or i == 10) {
            out[oi] = '-';
            oi += 1;
        }
        out[oi] = hd[byte >> 4];
        out[oi + 1] = hd[byte & 0xf];
        oi += 2;
    }
    return out;
}

pub fn uuidVariantOk(b: [16]u8) bool {
    return (b[8] & 0xC0) == 0x80;
}

pub fn uuidExtractTimestamp(b: [16]u8) ?i64 {
    if (!uuidVariantOk(b)) return null;
    const v = b[6] >> 4;
    if (v == 7) {
        var ms: u64 = 0;
        for (b[0..6]) |byte| ms = (ms << 8) | byte;
        return @intCast(ms / 1000);
    }
    if (v == 1) {
        const time_low: u64 = (@as(u64, b[0]) << 24) | (@as(u64, b[1]) << 16) | (@as(u64, b[2]) << 8) | b[3];
        const time_mid: u64 = (@as(u64, b[4]) << 8) | b[5];
        const time_hi: u64 = (@as(u64, (b[6] & 0x0f)) << 8) | b[7];
        const ticks: i128 = @as(i128, time_hi) << 48 | @as(i128, time_mid) << 32 | @as(i128, time_low);
        const unix_100ns = ticks - 122192928000000000;
        if (unix_100ns < 0) return null;
        return @intCast(@divTrunc(unix_100ns, 10_000_000));
    }
    return null;
}
