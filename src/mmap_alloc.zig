const std = @import("std");

/// A bump allocator over a sparse file-backed mapping. The kernel can write
/// dirty pages back to the file and evict them, so a load whose working set
/// exceeds RAM still completes instead of being OOM-killed. Intended for the
/// one-shot columnar import path (ZHDB_MMAP_LOAD=<size>); freeing is a no-op.
pub const MmapAlloc = struct {
    map: []align(std.heap.page_size_min) u8,
    used: usize = 0,
    file: std.Io.File,
    io: std.Io,
    path: []const u8,

    pub fn init(io: std.Io, path: []const u8, size: usize) !*MmapAlloc {
        const file = try std.Io.Dir.cwd().createFile(io, path, .{ .read = true });
        errdefer file.close(io);
        try file.setLength(io, @intCast(size));
        const map = try std.posix.mmap(
            null,
            size,
            .{ .READ = true, .WRITE = true },
            .{ .TYPE = .SHARED },
            file.handle,
            0,
        );
        const self = try std.heap.page_allocator.create(MmapAlloc);
        self.* = .{ .map = map, .file = file, .io = io, .path = path };
        return self;
    }

    pub fn allocator(self: *MmapAlloc) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    fn a(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        _ = ra;
        const self: *MmapAlloc = @ptrCast(@alignCast(ctx));
        const start = std.mem.alignForward(usize, self.used, alignment.toByteUnits());
        if (start + len > self.map.len) return null;
        self.used = start + len;
        return self.map.ptr + start;
    }

    fn r(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) bool {
        _ = ctx;
        _ = alignment;
        _ = ra;
        return new_len <= memory.len;
    }

    fn m(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        if (new_len <= memory.len) return memory.ptr;
        const p = a(ctx, new_len, alignment, ra) orelse return null;
        @memcpy(p[0..memory.len], memory);
        return p;
    }

    fn f(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        _ = ctx;
        _ = memory;
        _ = alignment;
        _ = ra;
    }

    pub fn deinit(self: *MmapAlloc) void {
        std.posix.munmap(self.map);
        self.file.close(self.io);
        std.Io.Dir.cwd().deleteFile(self.io, self.path) catch {};
        std.heap.page_allocator.destroy(self);
    }

    const vtable = std.mem.Allocator.VTable{ .alloc = a, .resize = r, .remap = m, .free = f };
};
