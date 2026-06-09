const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.addModule("cstring", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const tests = b.addTest(.{
        .root_module = mod,
    });

    const test_step = b.step("test", "Run tests");
    const check_step = b.step("check", "run checks");
    const test_cmd = b.addRunArtifact(tests);
    test_step.dependOn(&test_cmd.step);
    check_step.dependOn(&test_cmd.step);
}
