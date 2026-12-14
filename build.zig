const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    const mod = b.addModule("libcaesar", .{
        .root_source_file = b.path("src/libcaesar.zig"),
        .target = target,
        .optimize = .Debug,
    });

    buildTest(b, mod);
    buildDotnet(b, mod);
    buildC(b, mod);
}

fn buildDotnet(b: *std.Build, libcaesar: *std.Build.Module) void {
    const target = b.resolveTargetQuery(.{
        .abi = .msvc,
        .ofmt = .coff,
        .os_tag = .windows,
    });

    const mod = b.addModule("caesardotnet", .{
        .root_source_file = b.path("exports/caesar.net.zig"),
        .target = target,
        .optimize = .Debug,
        .imports = &.{
            .{
                .name = "libcaesar",
                .module = libcaesar
            }
        }
    });

    const lib = b.addLibrary(.{
        .name = "caesar.net",
        .root_module = mod,
        .linkage = .dynamic,
        .use_llvm = true,
        .use_lld = true
    });

    const install = b.addInstallArtifact(lib, .{});

    const build_dotnet = b.step("dotnet", "Build library for .NET runtime");
    build_dotnet.dependOn(&install.step);
}

fn buildC(b: *std.Build, libcaesar: *std.Build.Module) void {
    const target = b.resolveTargetQuery(.{
        .ofmt = .elf
    });

    const mod = b.addModule("libcaesar_h", .{
        .root_source_file = b.path("exports/libcaesar.c.zig"),
        .target = target,
        .optimize = .Debug,
        .imports = &.{
            .{
                .name = "libcaesar",
                .module = libcaesar
            }
        }
    });

    const libcaesar_lib = b.addLibrary(.{
        .name = "libcaesar",
        .root_module = mod,
        .linkage = if (b.option(bool, "dynamic", "Force linking dynamicly")) |opt| (if (opt) .dynamic else .static) else .static
    });

    const library_install = b.addInstallArtifact(libcaesar_lib, .{});

    const build_c = b.step("library", "Build library for C interface");
    build_c.dependOn(&library_install.step);
}

fn buildTest(b: *std.Build, libcaesar: *std.Build.Module) void {
    const mod_tests = b.addTest(.{
        .root_module = libcaesar,
    });

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_mod_tests.step);
}
