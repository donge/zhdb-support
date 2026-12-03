const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    _ = b.addModule("btree", .{
        .root_source_file = b.path("src/btree.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("lz4", .{
        .root_source_file = b.path("src/lz4.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("regex", .{
        .root_source_file = b.path("src/regex.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("tls", .{
        .root_source_file = b.path("src/tls.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("mutex_alloc", .{
        .root_source_file = b.path("src/mutex_alloc.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("geometry", .{
        .root_source_file = b.path("src/geometry.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("json", .{
        .root_source_file = b.path("src/json.zig"),
        .target = target,
        .optimize = optimize,
    });
    const net_mod = b.addModule("net", .{
        .root_source_file = b.path("src/net.zig"),
        .target = target,
        .optimize = optimize,
    });
    const hex_mod = b.addModule("hex", .{
        .root_source_file = b.path("src/hex.zig"),
        .target = target,
        .optimize = optimize,
    });
    net_mod.addImport("hex", hex_mod);
    const uuid_mod = b.addModule("uuid", .{
        .root_source_file = b.path("src/uuid.zig"),
        .target = target,
        .optimize = optimize,
    });
    uuid_mod.addImport("hex", hex_mod);
    _ = b.addModule("csv", .{
        .root_source_file = b.path("src/csv.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("datetime", .{
        .root_source_file = b.path("src/datetime.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("text", .{
        .root_source_file = b.path("src/text.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("decimal", .{
        .root_source_file = b.path("src/decimal.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("jit", .{
        .root_source_file = b.path("src/jit.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("lockmgr", .{
        .root_source_file = b.path("src/lockmgr.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("value", .{
        .root_source_file = b.path("src/value.zig"),
        .target = target,
        .optimize = optimize,
    });
    _ = b.addModule("mmap_alloc", .{
        .root_source_file = b.path("src/mmap_alloc.zig"),
        .target = target,
        .optimize = optimize,
    });


    const tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/btree.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run support library tests");
    test_step.dependOn(&run_tests.step);
}
