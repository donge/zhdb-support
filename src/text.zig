const std = @import("std");

pub const CaseKind = enum { lower, upper, title, fold };
pub fn utf8NextCp(s: []const u8, i: *usize) u21 {
    const b0 = s[i.*];
    if (b0 < 0x80) {
        i.* += 1;
        return b0;
    }
    var n: usize = 1;
    var cp: u21 = 0;
    if (b0 & 0xE0 == 0xC0) {
        n = 2;
        cp = b0 & 0x1F;
    } else if (b0 & 0xF0 == 0xE0) {
        n = 3;
        cp = b0 & 0x0F;
    } else if (b0 & 0xF8 == 0xF0) {
        n = 4;
        cp = b0 & 0x07;
    } else {
        i.* += 1;
        return b0;
    }
    if (i.* + n > s.len) {
        i.* = s.len;
        return b0;
    }
    var k: usize = 1;
    while (k < n) : (k += 1) {
        cp = (cp << 6) | (s[i.* + k] & 0x3F);
    }
    i.* += n;
    return cp;
}
pub fn appendCp(out: *std.ArrayList(u8), alloc: std.mem.Allocator, cp: u21) !void {
    var b: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(cp, &b) catch return;
    try out.appendSlice(alloc, b[0..n]);
}
pub fn isWordCp(cp: u21, collation: u8) bool {
    if (cp >= 0xFF10 and cp <= 0xFF19) return collation == 2;
    if (cp < 0x80) return std.ascii.isAlphanumeric(@intCast(cp));
    return (cp >= 0xC0 and cp <= 0x2AF) or (cp >= 0x370 and cp <= 0x3FF) or (cp >= 0x2C60 and cp <= 0x2C7F);
}
pub fn isCasedCp(cp: u21, collation: u8) bool {
    return isWordCp(cp, collation) and !(cp >= '0' and cp <= '9');
}
pub fn lowerCp(cp: u21) u21 {
    if (cp >= 'A' and cp <= 'Z') return cp + 32;
    if (cp >= 0xC0 and cp <= 0xDE and cp != 0xD7) return cp + 32;
    if (cp == 0x1C4 or cp == 0x1C5) return 0x1C6;
    if (cp == 0x1E9E) return 0xDF;
    if (cp >= 0x391 and cp <= 0x3AB and cp != 0x3A2) return cp + 0x20;
    if (cp == 0x23A) return 0x2C65;
    return cp;
}
pub fn upperCp(cp: u21) u21 {
    if (cp >= 'a' and cp <= 'z') return cp - 32;
    if (cp >= 0xE0 and cp <= 0xFE and cp != 0xF7 and cp != 0xDF) return cp - 32;
    if (cp >= 0x1C4 and cp <= 0x1C6) return 0x1C4;
    if (cp >= 0x3B1 and cp <= 0x3C9) return if (cp == 0x3C2) 0x3A3 else cp - 0x20;
    if (cp == 0x2C65) return 0x23A;
    return cp;
}
pub fn mapCase(alloc: std.mem.Allocator, s: []const u8, kind: CaseKind, collation: u8) ![]const u8 {
    var cps = std.ArrayList(u21).empty;
    defer cps.deinit(alloc);
    var i: usize = 0;
    while (i < s.len) cps.append(alloc, utf8NextCp(s, &i)) catch {};
    var out = std.ArrayList(u8).empty;
    var word_start = true;
    for (cps.items, 0..) |cp0, idx| {
        var cp = cp0;
        var k = kind;
        if (kind == .title) {
            if (isWordCp(cp, collation)) {
                k = if (word_start) .title else .lower;
                word_start = false;
            } else {
                if (!(cp >= '0' and cp <= '9')) word_start = true;
                k = .lower;
            }
        }
        if ((k == .lower or k == .fold) and cp >= 'A' and cp <= 'Z') cp = cp + 32 else if (k == .lower) {
            if (cp == 0x3A3 and collation == 2) {
                var prev: u21 = 0;
                var pi: usize = idx;
                while (pi > 0) {
                    pi -= 1;
                    const q = cps.items[pi];
                    if (q >= 0x300 and q <= 0x36F) continue;
                    prev = q;
                    break;
                }
                var next: u21 = 0;
                var ni: usize = idx + 1;
                while (ni < cps.items.len) {
                    const q = cps.items[ni];
                    ni += 1;
                    if (q >= 0x300 and q <= 0x36F) continue;
                    next = q;
                    break;
                }
                cp = if (isCasedCp(prev, collation) and !isCasedCp(next, collation)) 0x3C2 else 0x3C3;
            } else if (collation != 0) cp = lowerCp(cp);
        } else if (k == .upper) {
            if (cp == 0xDF and collation == 2) {
                try out.appendSlice(alloc, "SS");
                continue;
            }
            if (cp == 0x1E9E and collation == 2) {
                try out.appendSlice(alloc, "SS");
                continue;
            }
            if (collation != 0) cp = upperCp(cp);
        } else if (k == .title) {
            if (cp == 0xDF) {
                if (collation == 2) {
                    try out.appendSlice(alloc, "Ss");
                    continue;
                }
                cp = 0xDF;
            } else if (cp >= 0x1C4 and cp <= 0x1C6 and collation == 2) cp = 0x1C5 else if (collation != 0) cp = upperCp(cp);
        } else if (k == .fold) {
            if (cp == 0x130) {
                if (collation == 2) {
                    try out.appendSlice(alloc, "i\xCC\x87");
                    continue;
                }
                cp = 0x130;
            } else if (cp == 0xDF or cp == 0x1E9E) {
                if (collation == 2) {
                    try out.appendSlice(alloc, "ss");
                    continue;
                }
                cp = 0xDF;
            } else if (cp >= 0x1C4 and cp <= 0x1C6) cp = 0x1C6 else if (cp == 0x3A3 or cp == 0x3C2 or cp == 0x3C3) cp = 0x3C3 else cp = lowerCp(cp);
        }
        try appendCp(&out, alloc, cp);
    }
    return out.toOwnedSlice(alloc);
}
pub fn collationFlavorName(low: []const u8) u8 {
    if (std.mem.indexOf(u8, low, "builtin") != null and std.mem.indexOf(u8, low, "utf8") == null) return 0;
    if (std.ascii.eqlIgnoreCase(low, "pg_unicode_fast") or std.ascii.eqlIgnoreCase(low, "unicode")) return 2;
    if (std.ascii.eqlIgnoreCase(low, "c") or std.ascii.eqlIgnoreCase(low, "posix")) return 0;
    return 1;
}

pub fn parseSize(text: []const u8) !u64 {
    if (text.len == 0) return error.InvalidSize;
    var mult: u64 = 1;
    var end = text.len;
    switch (text[text.len - 1]) {
        'k', 'K' => {
            mult = 1024;
            end -= 1;
        },
        'm', 'M' => {
            mult = 1024 * 1024;
            end -= 1;
        },
        'g', 'G' => {
            mult = 1024 * 1024 * 1024;
            end -= 1;
        },
        else => {},
    }
    const n = try std.fmt.parseInt(u64, text[0..end], 10);
    return n * mult;
}
