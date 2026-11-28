const std = @import("std");

pub fn geomFloat(text: []const u8) ?f64 {
    const t = std.mem.trim(u8, text, " \t\r\n");
    if (t.len == 0) return null;
    if (std.ascii.eqlIgnoreCase(t, "nan")) return std.math.nan(f64);
    if (std.ascii.eqlIgnoreCase(t, "inf") or std.ascii.eqlIgnoreCase(t, "infinity")) return std.math.inf(f64);
    if (std.ascii.eqlIgnoreCase(t, "-inf") or std.ascii.eqlIgnoreCase(t, "-infinity")) return -std.math.inf(f64);
    for (t) |c| {
        if (!(std.ascii.isDigit(c) or c == '.' or c == 'e' or c == 'E' or c == '+' or c == '-')) return null;
    }
    return std.fmt.parseFloat(f64, t) catch null;
}
pub fn geomNextNumber(s: []const u8, i: *usize) ?f64 {
    while (i.* < s.len and std.ascii.isWhitespace(s[i.*])) i.* += 1;
    const start = i.*;
    if (i.* < s.len and std.ascii.isAlphabetic(s[i.*])) {
        while (i.* < s.len and std.ascii.isAlphabetic(s[i.*])) i.* += 1;
    } else {
        while (i.* < s.len and !(std.ascii.isWhitespace(s[i.*]) or s[i.*] == ',' or s[i.*] == ')' or s[i.*] == ']')) i.* += 1;
    }
    if (i.* == start) return null;
    return geomFloat(s[start..i.*]);
}
pub fn geomSkipSpace(s: []const u8, i: *usize) void {
    while (i.* < s.len and std.ascii.isWhitespace(s[i.*])) i.* += 1;
}

pub fn parsePoint(text: []const u8) ?[2]f64 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    var i: usize = 0;
    var had_open = false;
    if (i < s.len and s[i] == '(') {
        i += 1;
        had_open = true;
    }
    const x = geomNextNumber(s, &i) orelse return null;
    geomSkipSpace(s, &i);
    if (i >= s.len or s[i] != ',') return null;
    i += 1;
    const y = geomNextNumber(s, &i) orelse return null;
    geomSkipSpace(s, &i);
    if (i < s.len and s[i] == ')') {
        i += 1;
    } else if (had_open) return null;
    geomSkipSpace(s, &i);
    if (i != s.len) return null;
    return .{ x, y };
}

pub fn parseLseg(text: []const u8) ?[4]f64 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    var i: usize = 0;
    var had_bracket = false;
    if (i < s.len and s[i] == '[') {
        i += 1;
        had_bracket = true;
    }
    geomSkipSpace(s, &i);
    var nums: [4]f64 = undefined;
    var n: usize = 0;
    if (i < s.len and s[i] == '(') {
        while (n < 4) {
            geomSkipSpace(s, &i);
            if (i >= s.len or s[i] != '(') return null;
            i += 1;
            nums[n] = geomNextNumber(s, &i) orelse return null;
            n += 1;
            geomSkipSpace(s, &i);
            if (i >= s.len or s[i] != ',') return null;
            i += 1;
            nums[n] = geomNextNumber(s, &i) orelse return null;
            n += 1;
            geomSkipSpace(s, &i);
            if (i >= s.len or s[i] != ')') return null;
            i += 1;
            geomSkipSpace(s, &i);
            if (n < 4) {
                if (i >= s.len or s[i] != ',') return null;
                i += 1;
            }
        }
    } else {
        while (n < 4) {
            nums[n] = geomNextNumber(s, &i) orelse return null;
            n += 1;
            geomSkipSpace(s, &i);
            if (n < 4) {
                if (i >= s.len or s[i] != ',') return null;
                i += 1;
            }
        }
    }
    geomSkipSpace(s, &i);
    if (i < s.len and s[i] == ']') {
        i += 1;
    } else if (had_bracket) return null;
    geomSkipSpace(s, &i);
    if (i != s.len) return null;
    return nums;
}
pub fn formatGeomNum(alloc: std.mem.Allocator, f: f64) ![]const u8 {
    if (std.math.isNan(f)) return "NaN";
    if (std.math.isInf(f)) return if (f < 0) "-Infinity" else "Infinity";
    if (f == 0) return "0";
    if (f == @trunc(f) and @abs(f) < 1e15) return std.fmt.allocPrint(alloc, "{d}", .{@as(i64, @intFromFloat(f))});
    var ebuf: [64]u8 = undefined;
    const es = std.fmt.bufPrint(&ebuf, "{e}", .{f}) catch return std.fmt.allocPrint(alloc, "{d}", .{f});
    const ep = std.mem.lastIndexOfScalar(u8, es, 'e') orelse return std.fmt.allocPrint(alloc, "{d}", .{f});
    const exp = std.fmt.parseInt(i32, es[ep + 1 ..], 10) catch 0;
    if (exp >= -4 and exp < 15) return std.fmt.allocPrint(alloc, "{d}", .{f});
    var mant: []const u8 = es[0..ep];
    if (std.mem.indexOfScalar(u8, mant, '.')) |_| {
        mant = std.mem.trimEnd(u8, mant, "0");
        mant = std.mem.trimEnd(u8, mant, ".");
    }
    return std.fmt.allocPrint(alloc, "{s}e{s}{d}", .{ mant, if (exp >= 0) "+" else "", exp });
}
pub fn formatLseg(alloc: std.mem.Allocator, p: [4]f64) ![]const u8 {
    return std.fmt.allocPrint(alloc, "[({s},{s}),({s},{s})]", .{
        try formatGeomNum(alloc, p[0]), try formatGeomNum(alloc, p[1]), try formatGeomNum(alloc, p[2]), try formatGeomNum(alloc, p[3]),
    });
}
pub fn parsePath(text: []const u8) ?[]const u8 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    var body = s;
    var open = false;
    if (body.len > 0 and body[0] == '[') {
        open = true;
        if (body.len < 2 or body[body.len - 1] != ']') return null;
        body = body[1 .. body.len - 1];
    } else if (body.len > 0 and body[0] == '(') {
        if (body[body.len - 1] != ')') return null;
        var depth: i32 = 0;
        for (body) |c| {
            if (c == '(') depth += 1;
            if (c == ')') {
                depth -= 1;
                if (depth < 0) return null;
            }
        }
        if (depth != 0) return null;
        body = body[1 .. body.len - 1];
    }
    var points = std.ArrayList([]const u8).empty;
    defer points.deinit(std.heap.page_allocator);
    var i: usize = 0;
    geomSkipSpace(body, &i);
    if (i < body.len and body[i] == '(') {
        while (i < body.len) {
            geomSkipSpace(body, &i);
            if (i >= body.len or body[i] != '(') return null;
            const start = i;
            var depth: usize = 0;
            while (i < body.len) {
                if (body[i] == '(') depth += 1;
                if (body[i] == ')') {
                    depth -= 1;
                    i += 1;
                    if (depth == 0) break;
                    continue;
                }
                i += 1;
            }
            if (depth != 0) return null;
            if (parsePoint(body[start..i]) == null) return null;
            points.append(std.heap.page_allocator, body[start..i]) catch return null;
            geomSkipSpace(body, &i);
            if (i < body.len) {
                if (body[i] != ',') return null;
                i += 1;
            }
        }
    } else {
        var nums = std.ArrayList(f64).empty;
        defer nums.deinit(std.heap.page_allocator);
        while (i < body.len) {
            const v = geomNextNumber(body, &i) orelse return null;
            nums.append(std.heap.page_allocator, v) catch return null;
            geomSkipSpace(body, &i);
            if (i < body.len) {
                if (body[i] != ',') return null;
                i += 1;
            }
        }
        if (nums.items.len < 2 or nums.items.len % 2 != 0) return null;
        var k: usize = 0;
        while (k < nums.items.len) : (k += 2) {
            const pt = std.fmt.allocPrint(std.heap.page_allocator, "({d},{d})", .{ nums.items[k], nums.items[k + 1] }) catch return null;
            points.append(std.heap.page_allocator, pt) catch return null;
        }
        var out = std.ArrayList(u8).empty;
        defer out.deinit(std.heap.page_allocator);
        out.append(std.heap.page_allocator, if (open) '[' else '(') catch return null;
        for (points.items, 0..) |p, pi| {
            if (pi > 0) out.append(std.heap.page_allocator, ',') catch return null;
            out.appendSlice(std.heap.page_allocator, normalizePoint(p)) catch return null;
        }
        out.append(std.heap.page_allocator, if (open) ']' else ')') catch return null;
        return out.toOwnedSlice(std.heap.page_allocator) catch null;
    }
    if (points.items.len == 0) return null;
    var out = std.ArrayList(u8).empty;
    defer out.deinit(std.heap.page_allocator);
    out.append(std.heap.page_allocator, if (open) '[' else '(') catch return null;
    for (points.items, 0..) |p, pi| {
        if (pi > 0) out.append(std.heap.page_allocator, ',') catch return null;
        out.appendSlice(std.heap.page_allocator, normalizePoint(p)) catch return null;
    }
    out.append(std.heap.page_allocator, if (open) ']' else ')') catch return null;
    return out.toOwnedSlice(std.heap.page_allocator) catch null;
}
pub fn normalizePoint(p: []const u8) []const u8 {
    const q = parsePoint(p) orelse return p;
    const buf = &geom_scratch;
    buf.clearRetainingCapacity();
    var tmp: [64]u8 = undefined;
    const x = geomFmtInto(&tmp, q[0]);
    buf.appendSlice(std.heap.page_allocator, "(") catch return p;
    buf.appendSlice(std.heap.page_allocator, x) catch return p;
    buf.appendSlice(std.heap.page_allocator, ",") catch return p;
    const y = geomFmtInto(&tmp, q[1]);
    buf.appendSlice(std.heap.page_allocator, y) catch return p;
    buf.appendSlice(std.heap.page_allocator, ")") catch return p;
    return buf.items;
}
threadlocal var geom_scratch: std.ArrayList(u8) = .empty;
pub fn geomFmtInto(buf: []u8, f: f64) []const u8 {
    if (std.math.isNan(f)) return "NaN";
    if (std.math.isInf(f)) return if (f < 0) "-Infinity" else "Infinity";
    if (f == @trunc(f) and @abs(f) < 1e15) {
        const n = std.fmt.bufPrint(buf, "{d}", .{@as(i64, @intFromFloat(f))}) catch return "0";
        return n;
    }
    return std.fmt.bufPrint(buf, "{d}", .{f}) catch "0";
}
const LineNum = union(enum) { value: f64, invalid, overflow: []const u8 };
pub fn lineNextNum(s: []const u8, i: *usize) LineNum {
    while (i.* < s.len and std.ascii.isWhitespace(s[i.*])) i.* += 1;
    const start = i.*;
    if (i.* < s.len and std.ascii.isAlphabetic(s[i.*])) {
        while (i.* < s.len and std.ascii.isAlphabetic(s[i.*])) i.* += 1;
    } else {
        while (i.* < s.len and !(std.ascii.isWhitespace(s[i.*]) or s[i.*] == ',' or s[i.*] == ')' or s[i.*] == ']' or s[i.*] == '>' or s[i.*] == '<' or s[i.*] == '}' or s[i.*] == '[' or s[i.*] == '(' or s[i.*] == '{')) i.* += 1;
    }
    if (i.* == start) return .invalid;
    const tok = s[start..i.*];
    const v = geomFloat(tok) orelse return .invalid;
    if (std.math.isInf(v) and std.mem.indexOf(u8, tok, "nf") == null and !std.ascii.eqlIgnoreCase(tok, "infinity")) {
        if (!std.mem.startsWith(u8, tok, "-inf") and !std.mem.startsWith(u8, tok, "+inf")) return .{ .overflow = tok };
    }
    return .{ .value = v };
}
const LineParse = union(enum) { line: [3]f64, bad_syntax, ab_zero, same_points, overflow: []const u8 };
pub fn parseLine(text: []const u8) LineParse {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (s.len == 0) return .bad_syntax;
    if (s[0] == '{') {
        if (s[s.len - 1] != '}') return .bad_syntax;
        var i: usize = 1;
        var vals: [3]f64 = undefined;
        var k: usize = 0;
        while (k < 3) : (k += 1) {
            switch (lineNextNum(s[0 .. s.len - 1], &i)) {
                .value => |v| vals[k] = v,
                .invalid => return .bad_syntax,
                .overflow => |tok| return .{ .overflow = tok },
            }
            while (i < s.len - 1 and std.ascii.isWhitespace(s[i])) i += 1;
            if (k < 2) {
                if (i >= s.len - 1 or s[i] != ',') return .bad_syntax;
                i += 1;
            }
        }
        while (i < s.len - 1 and std.ascii.isWhitespace(s[i])) i += 1;
        if (i != s.len - 1) return .bad_syntax;
        if (vals[0] == 0 and vals[1] == 0) return .ab_zero;
        return .{ .line = vals };
    }
    var body = s;
    if (body.len > 0 and body[0] == '[') {
        if (body.len < 2 or body[body.len - 1] != ']') return .bad_syntax;
        body = body[1 .. body.len - 1];
    } else if (body.len > 0 and body[body.len - 1] == ']') return .bad_syntax;
    var pts: [4]f64 = undefined;
    var i: usize = 0;
    var n: usize = 0;
    var point_form = false;
    while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
    if (i < body.len and body[i] == '(') point_form = true;
    if (point_form) {
        var p: usize = 0;
        while (p < 2) : (p += 1) {
            while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
            if (i >= body.len or body[i] != '(') return .bad_syntax;
            i += 1;
            var tmp: [2]f64 = undefined;
            var t: usize = 0;
            while (t < 2) : (t += 1) {
                switch (lineNextNum(body, &i)) {
                    .value => |v| tmp[t] = v,
                    .invalid => return .bad_syntax,
                    .overflow => |tok| return .{ .overflow = tok },
                }
                while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
                if (t == 0) {
                    if (i >= body.len or body[i] != ',') return .bad_syntax;
                    i += 1;
                }
            }
            while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
            if (i >= body.len or body[i] != ')') return .bad_syntax;
            i += 1;
            pts[p * 2] = tmp[0];
            pts[p * 2 + 1] = tmp[1];
            while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
            if (p == 0) {
                if (i >= body.len or body[i] != ',') return .bad_syntax;
                i += 1;
            }
        }
    } else {
        while (n < 4) : (n += 1) {
            switch (lineNextNum(body, &i)) {
                .value => |v| pts[n] = v,
                .invalid => return .bad_syntax,
                .overflow => |tok| return .{ .overflow = tok },
            }
            while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
            if (n < 3) {
                if (i >= body.len or body[i] != ',') return .bad_syntax;
                i += 1;
            }
        }
    }
    while (i < body.len and std.ascii.isWhitespace(body[i])) i += 1;
    if (i != body.len) return .bad_syntax;
    const x1 = pts[0];
    const y1 = pts[1];
    const x2 = pts[2];
    const y2 = pts[3];
    if (x1 == x2 and y1 == y2) return .same_points;
    var result: [3]f64 = undefined;
    if (x2 == x1) {
        result = .{ -1, 0, x1 };
    } else {
        const m = (y2 - y1) / (x2 - x1);
        if (m == 0) {
            result = .{ 0, -1, y1 };
        } else {
            result[0] = m;
            result[1] = -1;
            var c = y1 - m * x1;
            if (c == 0) c = 0;
            result[2] = c;
        }
    }
    return .{ .line = result };
}
pub fn formatLine(alloc: std.mem.Allocator, l: [3]f64) ![]const u8 {
    return std.fmt.allocPrint(alloc, "{{{s},{s},{s}}}", .{
        try formatGeomNum(alloc, l[0]),
        try formatGeomNum(alloc, l[1]),
        try formatGeomNum(alloc, l[2]),
    });
}
const CircleParse = union(enum) { circle: [3]f64, bad_syntax, negative_radius, overflow: []const u8 };
pub fn parseCircle(text: []const u8) CircleParse {
    const s = std.mem.trim(u8, text, " \t\r\n");
    if (s.len == 0) return .bad_syntax;
    var i: usize = 0;
    var depth: usize = 0;
    if (s[0] == '<') {
        depth = 1;
        i = 1;
        if (s[s.len - 1] != '>') return .bad_syntax;
    } else if (s[0] == '(') {
        var cp = i + 1;
        while (cp < s.len and std.ascii.isWhitespace(s[cp])) cp += 1;
        if (cp < s.len and s[cp] == '(') {
            depth = 1;
            i = cp;
            if (s[s.len - 1] != ')') return .bad_syntax;
        }
    }
    var c: [3]f64 = undefined;
    geomSkipSpace(s, &i);
    if (i < s.len and s[i] == '(') {
        i += 1;
        var t: usize = 0;
        while (t < 2) : (t += 1) {
            switch (lineNextNum(s, &i)) {
                .value => |v| c[t] = v,
                .invalid => return .bad_syntax,
                .overflow => |tok| return .{ .overflow = tok },
            }
            geomSkipSpace(s, &i);
            if (t == 0) {
                if (i >= s.len or s[i] != ',') return .bad_syntax;
                i += 1;
            }
        }
        geomSkipSpace(s, &i);
        if (i >= s.len or s[i] != ')') return .bad_syntax;
        i += 1;
        geomSkipSpace(s, &i);
        if (i >= s.len or s[i] != ',') return .bad_syntax;
        i += 1;
    } else {
        var t: usize = 0;
        while (t < 2) : (t += 1) {
            switch (lineNextNum(s, &i)) {
                .value => |v| c[t] = v,
                .invalid => return .bad_syntax,
                .overflow => |tok| return .{ .overflow = tok },
            }
            geomSkipSpace(s, &i);
            if (i >= s.len or s[i] != ',') return .bad_syntax;
            i += 1;
        }
    }
    switch (lineNextNum(s, &i)) {
        .value => |v| c[2] = v,
        .invalid => return .bad_syntax,
        .overflow => |tok| return .{ .overflow = tok },
    }
    if (c[2] < 0) return .negative_radius;
    geomSkipSpace(s, &i);
    while (depth > 0 and i < s.len and (s[i] == '>' or s[i] == ')')) {
        i += 1;
        depth -= 1;
        geomSkipSpace(s, &i);
    }
    if (i != s.len) return .bad_syntax;
    if (depth != 0) return .bad_syntax;
    return .{ .circle = c };
}
pub fn formatCircle(alloc: std.mem.Allocator, c: [3]f64) ![]const u8 {
    return std.fmt.allocPrint(alloc, "<({s},{s}),{s}>", .{
        try formatGeomNum(alloc, c[0]), try formatGeomNum(alloc, c[1]), try formatGeomNum(alloc, c[2]),
    });
}
const GEO_EPSILON: f64 = 1.0e-6;
pub fn fpeq(a: f64, b: f64) bool {
    return a == b or @abs(a - b) <= GEO_EPSILON;
}
pub fn fplt(a: f64, b: f64) bool {
    return a + GEO_EPSILON < b;
}
pub fn fpgt(a: f64, b: f64) bool {
    return b + GEO_EPSILON < a;
}
pub fn formatPoint(alloc: std.mem.Allocator, p: [2]f64) ![]const u8 {
    return std.fmt.allocPrint(alloc, "({s},{s})", .{ try formatGeomNum(alloc, p[0]), try formatGeomNum(alloc, p[1]) });
}
pub fn parseBox(text: []const u8) ?[4]f64 {
    const s = std.mem.trim(u8, text, " \t\r\n");
    var i: usize = 0;
    var nums: [4]f64 = undefined;
    var n: usize = 0;
    while (n < 4) {
        while (i < s.len and (std.ascii.isWhitespace(s[i]) or s[i] == '(' or s[i] == ')' or s[i] == ',')) i += 1;
        if (i >= s.len) return null;
        nums[n] = geomNextNumber(s, &i) orelse return null;
        n += 1;
    }
    while (i < s.len and (std.ascii.isWhitespace(s[i]) or s[i] == '(' or s[i] == ')' or s[i] == ']' or s[i] == ',')) i += 1;
    if (i != s.len) return null;
    return nums;
}
pub fn boxContains(b: [4]f64, p: [2]f64) bool {
    const xmin = @min(b[0], b[2]);
    const xmax = @max(b[0], b[2]);
    const ymin = @min(b[1], b[3]);
    const ymax = @max(b[1], b[3]);
    return p[0] >= xmin and p[0] <= xmax and p[1] >= ymin and p[1] <= ymax;
}
pub fn segDist2(p: [2]f64, a: [2]f64, b: [2]f64) f64 {
    const dx = b[0] - a[0];
    const dy = b[1] - a[1];
    const len2 = dx * dx + dy * dy;
    if (len2 == 0) return (p[0] - a[0]) * (p[0] - a[0]) + (p[1] - a[1]) * (p[1] - a[1]);
    var t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len2;
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    const qx = a[0] + t * dx;
    const qy = a[1] + t * dy;
    return (p[0] - qx) * (p[0] - qx) + (p[1] - qy) * (p[1] - qy);
}
pub fn pathContainsPoint(alloc: std.mem.Allocator, path_text: []const u8, p: [2]f64) bool {
    const canon = parsePath(path_text) orelse return false;
    var pts = std.ArrayList([2]f64).empty;
    defer pts.deinit(alloc);
    var i: usize = 0;
    const s = canon;
    while (i < s.len and (s[i] == '[' or s[i] == '(')) i += 1;
    while (i < s.len) {
        while (i < s.len and (std.ascii.isWhitespace(s[i]) or s[i] == ',' or s[i] == '[' or s[i] == '(' or s[i] == ')')) i += 1;
        if (i >= s.len or s[i] == ']') break;
        const x = geomNextNumber(s, &i) orelse break;
        while (i < s.len and (std.ascii.isWhitespace(s[i]) or s[i] == ',')) i += 1;
        const y = geomNextNumber(s, &i) orelse break;
        pts.append(alloc, .{ x, y }) catch break;
    }
    if (pts.items.len < 2) return false;
    const n = pts.items.len;
    for (0..n) |k| {
        const a = pts.items[k];
        const b = pts.items[(k + 1) % n];
        if (segDist2(p, a, b) <= 1e-30) return true;
    }
    var inside = false;
    var j = n - 1;
    for (0..n) |k| {
        const a = pts.items[k];
        const b = pts.items[j];
        if ((a[1] > p[1]) != (b[1] > p[1])) {
            const xint = (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0];
            if (p[0] < xint) inside = !inside;
        }
        j = k;
    }
    return inside;
}
pub fn circleOf(text: []const u8) ?[3]f64 {
    return switch (parseCircle(text)) {
        .circle => |c| c,
        else => null,
    };
}
