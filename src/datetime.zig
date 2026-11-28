const std = @import("std");

pub fn looksIsoTimestamp(s: []const u8) bool {
    const dash = std.mem.indexOfScalar(u8, s, '-') orelse return false;
    return dash >= 4 and dash <= 6 and std.ascii.isDigit(s[0]);
}
pub fn monthFromName(name: []const u8) ?u32 {
    const names = [_][]const u8{ "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december" };
    for (names, 0..) |m, i| if (std.ascii.eqlIgnoreCase(name, m)) return @intCast(i + 1);
    return null;
}
pub fn parseTimestampLoose(text: []const u8) ?i64 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (looksIsoTimestamp(s)) {
        const sp = std.mem.indexOfScalar(u8, s, ' ') orelse s.len;
        const date = s[0..sp];
        var dit = std.mem.splitScalar(u8, date, '-');
        const y = std.fmt.parseInt(i64, dit.next() orelse return null, 10) catch return null;
        const mo = std.fmt.parseInt(u32, dit.next() orelse return null, 10) catch return null;
        const d = std.fmt.parseInt(u32, dit.next() orelse return null, 10) catch return null;
        var hh: i64 = 0;
        var mi: i64 = 0;
        var ss: i64 = 0;
        var tstart: usize = s.len;
        if (sp < s.len) {
            tstart = sp + 1;
            if (tstart + 8 <= s.len) {
                hh = std.fmt.parseInt(i64, s[tstart .. tstart + 2], 10) catch return null;
                mi = std.fmt.parseInt(i64, s[tstart + 3 .. tstart + 5], 10) catch return null;
                ss = std.fmt.parseInt(i64, s[tstart + 6 .. tstart + 8], 10) catch return null;
            }
        }
        var off: i64 = 0;
        var i: usize = if (tstart + 8 <= s.len) tstart + 8 else s.len;
        while (i < s.len and (s[i] == '.' or std.ascii.isDigit(s[i]))) i += 1;
        if (i < s.len and (s[i] == '+' or s[i] == '-')) {
            const sign: i64 = if (s[i] == '-') -1 else 1;
            i += 1;
            const oh = std.fmt.parseInt(i64, s[i..@min(i + 2, s.len)], 10) catch 0;
            var om: i64 = 0;
            if (i + 3 <= s.len and s[i + 2] == ':') om = std.fmt.parseInt(i64, s[i + 3 .. @min(i + 5, s.len)], 10) catch 0;
            off = sign * (oh * 3600 + om * 60);
        }
        return daysFromCivil(y, mo, d) * 86400 + hh * 3600 + mi * 60 + ss - off;
    }
    if (std.mem.indexOfScalar(u8, s, ',') == null) return null;
    var it = std.mem.tokenizeAny(u8, s, " ");
    _ = it.next();
    const monname = it.next() orelse return null;
    const mo = monthFromName(monname) orelse return null;
    const daytok = it.next() orelse return null;
    const d = std.fmt.parseInt(u32, std.mem.trimEnd(u8, daytok, ","), 10) catch return null;
    const y = std.fmt.parseInt(i64, it.next() orelse return null, 10) catch return null;
    const tstr = it.next() orelse return null;
    var hms = std.mem.splitScalar(u8, tstr, ':');
    var hh = std.fmt.parseInt(i64, hms.next() orelse return null, 10) catch return null;
    const mi = std.fmt.parseInt(i64, hms.next() orelse return null, 10) catch return null;
    const ssec = hms.next() orelse "0";
    var ss: i64 = 0;
    {
        var sit = std.mem.splitScalar(u8, ssec, '.');
        ss = std.fmt.parseInt(i64, sit.next() orelse "0", 10) catch 0;
    }
    var off: i64 = 0;
    while (it.next()) |tok| {
        if (std.ascii.eqlIgnoreCase(tok, "AM") or std.ascii.eqlIgnoreCase(tok, "PM")) {
            if (std.ascii.eqlIgnoreCase(tok, "PM") and hh != 12) hh += 12;
            if (std.ascii.eqlIgnoreCase(tok, "AM") and hh == 12) hh = 0;
        } else if (std.mem.startsWith(u8, tok, "GMT") or std.mem.startsWith(u8, tok, "UTC")) {
            var rest = tok[3..];
            if (rest.len > 0 and (rest[0] == '+' or rest[0] == '-')) {
                const sign: i64 = if (rest[0] == '-') 1 else -1;
                rest = rest[1..];
                var pit = std.mem.splitScalar(u8, rest, ':');
                const oh = std.fmt.parseInt(i64, pit.next() orelse "0", 10) catch 0;
                const om = std.fmt.parseInt(i64, pit.next() orelse "0", 10) catch 0;
                off = sign * (oh * 3600 + om * 60);
            }
        }
    }
    return daysFromCivil(y, mo, d) * 86400 + hh * 3600 + mi * 60 + ss - off;
}
pub fn formatTimestamp(alloc: std.mem.Allocator, secs: i64) ![]const u8 {
    const base = try formatEpoch(alloc, secs);
    return std.fmt.allocPrint(alloc, "{s}+00", .{base});
}
const IntervalSecs = union(enum) { secs: f64, infinite, invalid };
pub fn parseIntervalSecs(text: []const u8) IntervalSecs {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (std.ascii.eqlIgnoreCase(s, "infinity") or std.ascii.eqlIgnoreCase(s, "-infinity")) return .infinite;
    {
        var neg = false;
        var clock = s;
        if (clock.len > 0 and (clock[0] == '-' or clock[0] == '+')) {
            neg = clock[0] == '-';
            clock = clock[1..];
        }
        if (std.mem.indexOfScalar(u8, clock, ':') != null) {
            var cit = std.mem.splitScalar(u8, clock, ':');
            const hs = cit.next() orelse "";
            if (hs.len > 0) {
                if (std.fmt.parseInt(i64, hs, 10)) |hh| {
                    const ms = std.fmt.parseInt(i64, cit.next() orelse "0", 10) catch 0;
                    var ss: f64 = 0;
                    if (cit.next()) |sstr| ss = std.fmt.parseFloat(f64, sstr) catch 0;
                    if (cit.next() == null) {
                        var total: f64 = @as(f64, @floatFromInt(hh * 3600 + ms * 60)) + ss;
                        if (neg) total = -total;
                        return .{ .secs = total };
                    }
                } else |_| {}
            }
        }
    }
    var it = std.mem.tokenizeAny(u8, s, " ");
    const num = it.next() orelse return .invalid;
    const n = std.fmt.parseFloat(f64, num) catch return .invalid;
    const unit = it.next() orelse return .{ .secs = n };
    var mult: f64 = 0;
    if (std.ascii.startsWithIgnoreCase(unit, "year")) mult = 31557600 else if (std.ascii.startsWithIgnoreCase(unit, "month")) mult = 2629800 else if (std.ascii.startsWithIgnoreCase(unit, "week")) mult = 604800 else if (std.ascii.startsWithIgnoreCase(unit, "day")) mult = 86400 else if (std.ascii.startsWithIgnoreCase(unit, "hour")) mult = 3600 else if (std.ascii.startsWithIgnoreCase(unit, "min")) mult = 60 else if (std.ascii.startsWithIgnoreCase(unit, "sec")) mult = 1;
    if (mult == 0) return .invalid;
    return .{ .secs = n * mult };
}

pub const Civil = struct { y: i64, m: u32, d: u32 };
pub fn civilFromDays(days: i64) Civil {
    const z = days + 719468;
    const era = @divFloor(z, 146097);
    const doe = z - era * 146097;
    const yoe = @divFloor(doe - @divFloor(doe, 1460) + @divFloor(doe, 36524) - @divFloor(doe, 146096), 365);
    var y = yoe + era * 400;
    const doy = doe - (365 * yoe + @divFloor(yoe, 4) - @divFloor(yoe, 100));
    const mp = @divFloor(5 * doy + 2, 153);
    const d = doy - @divFloor(153 * mp + 2, 5) + 1;
    const m = mp + (if (mp < 10) @as(i64, 3) else -9);
    if (m <= 2) y += 1;
    return .{ .y = y, .m = @intCast(m), .d = @intCast(d) };
}
pub fn daysFromCivil(y_in: i64, m: u32, d: u32) i64 {
    const y = if (m <= 2) y_in - 1 else y_in;
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const mp: i64 = if (m > 2) @as(i64, m) - 3 else @as(i64, m) + 9;
    const doy = @divFloor(153 * mp + 2, 5) + @as(i64, d) - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}

pub fn isTimeTypeName(type_name: []const u8) bool {
    var buf: [64]u8 = undefined;
    const n = @min(type_name.len, buf.len);
    const lower = std.ascii.lowerString(buf[0..n], type_name[0..n]);
    if (!std.mem.startsWith(u8, lower, "time")) return false;
    if (std.mem.startsWith(u8, lower, "timestamp")) return false;
    return true;
}
pub fn timeTypeScale(type_name: []const u8) u8 {
    if (std.mem.indexOfScalar(u8, type_name, '(')) |lp| {
        var d: u32 = 0;
        var i = lp + 1;
        while (i < type_name.len and std.ascii.isWhitespace(type_name[i])) i += 1;
        while (i < type_name.len and std.ascii.isDigit(type_name[i])) : (i += 1) d = d * 10 + (type_name[i] - '0');
        return @intCast(@min(d, 6));
    }
    return 6;
}
const TimeParse = union(enum) { us: i64, invalid, out_of_range };
pub fn parseTimeRaw(text: []const u8, scale: u8) TimeParse {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (s.len == 0) return .invalid;
    var rest = s;
    var had_date = false;
    if (std.mem.indexOfScalar(u8, s, ' ')) |sp| {
        const first = s[0..sp];
        if (std.mem.indexOfScalar(u8, first, '-') != null and first.len >= 8) {
            had_date = true;
            rest = std.mem.trim(u8, s[sp + 1 ..], " \t\r\n");
        }
    }
    var toks = std.mem.tokenizeAny(u8, rest, " \t");
    const tstr = toks.next() orelse return .invalid;
    var ampm: ?[]const u8 = null;
    while (toks.next()) |tok| {
        if (std.ascii.eqlIgnoreCase(tok, "am") or std.ascii.eqlIgnoreCase(tok, "pm")) {
            ampm = tok;
        } else if (std.mem.indexOfScalar(u8, tok, '/') != null and !had_date) {
            return .invalid;
        }
    }
    var h: i64 = 0;
    var m: i64 = 0;
    var sec: i64 = 0;
    var frac_us: i64 = 0;
    var it = std.mem.splitScalar(u8, tstr, ':');
    const hs = it.next() orelse return .invalid;
    h = std.fmt.parseInt(i64, hs, 10) catch return .invalid;
    if (it.next()) |ms| {
        m = std.fmt.parseInt(i64, ms, 10) catch return .invalid;
    }
    if (it.next()) |ss| {
        if (std.mem.indexOfAny(u8, ss, ".,")) |dp| {
            sec = std.fmt.parseInt(i64, ss[0..dp], 10) catch return .invalid;
            const frac = ss[dp + 1 ..];
            if (frac.len == 0 or frac.len > 9) return .invalid;
            var digits: usize = 0;
            for (frac) |c| {
                if (!std.ascii.isDigit(c)) return .invalid;
                if (digits < 6) {
                    frac_us = frac_us * 10 + @as(i64, c - '0');
                    digits += 1;
                } else if (digits == 6) {
                    if (c >= '5') frac_us += 1;
                    digits += 1;
                } else digits += 1;
            }
            while (digits < 6) : (digits += 1) frac_us *= 10;
        } else {
            sec = std.fmt.parseInt(i64, ss, 10) catch return .invalid;
        }
    }
    if (it.next() != null) return .invalid;
    if (ampm) |ap| {
        if (h < 1 or h > 12) return .invalid;
        if (std.ascii.eqlIgnoreCase(ap, "am")) {
            if (h == 12) h = 0;
        } else {
            if (h != 12) h += 12;
        }
    }
    if (m < 0 or m > 59 or sec < 0 or sec > 60) return .out_of_range;
    var total: i64 = ((h * 60 + m) * 60 + sec) * 1_000_000 + frac_us;
    var unit: i64 = 1;
    var k: u8 = 0;
    while (k < 6 - @min(scale, 6)) : (k += 1) unit *= 10;
    if (unit > 1) total = @divFloor(total + @divTrunc(unit, 2), unit) * unit;
    if (total > 86_400_000_000) return .out_of_range;
    return .{ .us = total };
}
pub fn formatTime(alloc: std.mem.Allocator, us: i64, scale: u8) ![]const u8 {
    const total = us;
    const hours = @divTrunc(total, 3_600_000_000);
    const rem = @mod(total, 3_600_000_000);
    const mins = @divTrunc(rem, 60_000_000);
    const secs = @divTrunc(@mod(rem, 60_000_000), 1_000_000);
    const frac = @mod(total, 1_000_000);
    var buf = std.ArrayList(u8).empty;
    errdefer buf.deinit(alloc);
    const head = try std.fmt.allocPrint(alloc, "{d:0>2}:{d:0>2}:{d:0>2}", .{ @as(u64, @intCast(hours)), @as(u64, @intCast(mins)), @as(u64, @intCast(secs)) });
    try buf.appendSlice(alloc, head);
    var pow: i64 = 1;
    var k: u8 = 0;
    while (k < scale) : (k += 1) pow *= 10;
    const scaled = @divTrunc(frac, @divTrunc(1_000_000, pow));
    if (scaled != 0) {
        const fs = try std.fmt.allocPrint(alloc, "{d:0>6}", .{@as(u64, @intCast(frac))});
        const cut: usize = scale;
        var trimmed = std.mem.trimEnd(u8, fs[0..cut], "0");
        if (trimmed.len == 0) trimmed = "0";
        try buf.append(alloc, '.');
        try buf.appendSlice(alloc, trimmed);
    }
    return buf.toOwnedSlice(alloc);
}

pub fn isTimetzTypeName(type_name: []const u8) bool {
    var buf: [64]u8 = undefined;
    const n = @min(type_name.len, buf.len);
    const lower = std.ascii.lowerString(buf[0..n], type_name[0..n]);
    if (std.mem.startsWith(u8, lower, "timetz")) return true;
    return std.mem.startsWith(u8, lower, "time") and !std.mem.startsWith(u8, lower, "timestamp") and std.mem.indexOf(u8, lower, "with time zone") != null;
}
const TimetzVal = struct { us: i64, off_min: i32 };
const TimetzParse = union(enum) { ok: TimetzVal, invalid, out_of_range };
pub fn timetzZoneByName(name: []const u8, month: ?u32) ?i32 {
    if (std.ascii.eqlIgnoreCase(name, "UTC") or std.ascii.eqlIgnoreCase(name, "GMT") or std.ascii.eqlIgnoreCase(name, "Z")) return 0;
    if (std.ascii.eqlIgnoreCase(name, "PDT")) return -420;
    if (std.ascii.eqlIgnoreCase(name, "PST")) return -480;
    if (std.ascii.eqlIgnoreCase(name, "EDT")) return -240;
    if (std.ascii.eqlIgnoreCase(name, "EST")) return -300;
    if (std.ascii.eqlIgnoreCase(name, "MST")) return -420;
    if (std.ascii.eqlIgnoreCase(name, "MDT")) return -360;
    if (std.ascii.eqlIgnoreCase(name, "CST")) return -360;
    if (std.ascii.eqlIgnoreCase(name, "CDT")) return -300;
    if (std.ascii.eqlIgnoreCase(name, "America/New_York")) {
        const m = month orelse return null;
        return if (m >= 4 and m <= 10) -240 else -300;
    }
    if (name.len >= 2 and (name[0] == '+' or name[0] == '-')) {
        const sign: i32 = if (name[0] == '-') -1 else 1;
        const rest = name[1..];
        var hh: i32 = 0;
        var mm: i32 = 0;
        if (std.mem.indexOfScalar(u8, rest, ':')) |c| {
            hh = std.fmt.parseInt(i32, rest[0..c], 10) catch return null;
            mm = std.fmt.parseInt(i32, rest[c + 1 ..], 10) catch 0;
        } else {
            hh = std.fmt.parseInt(i32, rest, 10) catch return null;
        }
        if (hh < 0 or hh > 15 or mm < 0 or mm > 59) return null;
        return sign * (hh * 60 + mm);
    }
    return null;
}
pub fn parseTimetzText(text: []const u8, scale: u8) TimetzParse {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (s.len == 0) return .invalid;
    var toks = std.mem.tokenizeAny(u8, s, " \t");
    var first = toks.next() orelse return .invalid;
    var month: ?u32 = null;
    if (first.len >= 10 and first[4] == '-' and first[7] == '-' and std.ascii.isDigit(first[0])) {
        var dit = std.mem.splitScalar(u8, first, '-');
        _ = dit.next();
        month = std.fmt.parseInt(u32, dit.next() orelse "", 10) catch null;
        first = toks.next() orelse return .invalid;
    }
    var time_buf = std.ArrayList(u8).empty;
    defer time_buf.deinit(std.heap.page_allocator);
    var zone_name: ?[]const u8 = null;
    var time_txt: []const u8 = first;
    var zi: usize = 0;
    while (zi < first.len) : (zi += 1) {
        if ((first[zi] == '+' or first[zi] == '-') and zi >= 8) {
            time_txt = first[0..zi];
            zone_name = first[zi..];
            break;
        }
    }
    time_buf.appendSlice(std.heap.page_allocator, time_txt) catch return .invalid;
    while (toks.next()) |tok| {
        if (std.ascii.eqlIgnoreCase(tok, "AM") or std.ascii.eqlIgnoreCase(tok, "PM")) {
            time_buf.append(std.heap.page_allocator, ' ') catch return .invalid;
            time_buf.appendSlice(std.heap.page_allocator, tok) catch return .invalid;
            continue;
        }
        if (zone_name != null) return .invalid;
        zone_name = tok;
    }
    const parsed = parseTimeRaw(time_buf.items, scale);
    const us = switch (parsed) {
        .us => |v| v,
        .invalid => return .invalid,
        .out_of_range => return .out_of_range,
    };
    var off: i32 = 0;
    if (zone_name) |zn| {
        if (std.mem.indexOfScalar(u8, zn, '/') != null and month == null) return .invalid;
        off = timetzZoneByName(zn, month) orelse return .invalid;
    }
    return .{ .ok = .{ .us = us, .off_min = off } };
}
pub fn formatTimetz(alloc: std.mem.Allocator, us: i64, off_min: i32, scale: u8) ![]const u8 {
    const base = try formatTime(alloc, us, scale);
    const sign: u8 = if (off_min < 0) '-' else '+';
    const a: i32 = if (off_min < 0) -off_min else off_min;
    const hh = @divTrunc(a, 60);
    const mm = @rem(a, 60);
    if (mm == 0) return std.fmt.allocPrint(alloc, "{s}{c}{d:0>2}", .{ base, sign, @as(u64, @intCast(hh)) });
    return std.fmt.allocPrint(alloc, "{s}{c}{d:0>2}:{d:0>2}", .{ base, sign, @as(u64, @intCast(hh)), @as(u64, @intCast(mm)) });
}
pub fn timetzUtcUs(t: TimetzVal) i64 {
    return t.us - @as(i64, t.off_min) * 60_000_000;
}
pub fn looksTimetzText(s: []const u8) bool {
    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        if (s[i] == '+' or s[i] == '-') return i >= 8;
    }
    return false;
}
pub fn formatEpoch(alloc: std.mem.Allocator, secs: i64) ![]const u8 {
    const days = @divFloor(secs, 86400);
    const sod: u32 = @intCast(secs - days * 86400);
    const civil = civilFromDays(days);
    const year: u32 = @intCast(@max(civil.y, 0));
    return std.fmt.allocPrint(alloc, "{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}", .{
        year, civil.m, civil.d, sod / 3600, (sod % 3600) / 60, sod % 60,
    });
}
