const std = @import("std");

const shared_includes = [_][]const u8{
    ".",
    "lvgl",
    "ui",
    "Core/Inc",
    "lib/lib_pid/src",
    "lib/lib_digital_dash/inc",
    "lib/lib_digitaldash_config/inc",
    "lib/lib_unit_conversion/inc",
    "lib/lib_vehicle_data/inc",
    "lib/lib_obdii/inc",
    "lib/lib_can_bus_sniffer/inc",
    "lib/lib_ke_protocol/inc",
};

const fw_includes = [_][]const u8{
    "Drivers/STM32U5xx_HAL_Driver/Inc",
    "Drivers/STM32U5xx_HAL_Driver/Inc/Legacy",
    "Drivers/CMSIS/Device/ST/STM32U5xx/Include",
    "Drivers/CMSIS/Include",
    "lvgl/libs/nema_gfx/include",
};

const c_flags = [_][]const u8{
    "-std=gnu11",
    "-Wall",
    "-Wno-unused-parameter",
    "-Wno-missing-field-initializers",
    "-Wno-missing-braces",
    "-ffunction-sections",
    "-fdata-sections",
};

fn addCSourceTree(b: *std.Build, mod: *std.Build.Module, rel_path: []const u8, excludes: []const []const u8) void {
    var dir = std.Io.Dir.cwd().openDir(b.graph.io, rel_path, .{ .iterate = true }) catch return;
    defer dir.close(b.graph.io);
    var walker = dir.walk(b.allocator) catch return;
    defer walker.deinit();

    while (walker.next(b.graph.io) catch null) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.path, ".c")) continue;
        var skip = false;
        for (excludes) |exc| {
            if (std.mem.indexOf(u8, entry.path, exc) != null) {
                skip = true;
                break;
            }
        }
        if (skip) continue;
        const full_rel = std.fs.path.join(b.allocator, &.{ rel_path, entry.path }) catch continue;
        mod.addCSourceFile(.{ .file = b.path(full_rel), .flags = &c_flags });
    }
}

fn addNewlib(b: *std.Build, mod: *std.Build.Module) void {
    const newlib_include = "/usr/include/newlib";
    const newlib_lib = "/usr/lib/arm-none-eabi/newlib/thumb/v8-m.main+fp/hard";
    const gcc_lib = "/usr/lib/gcc/arm-none-eabi/14.2.1/thumb/v8-m.main+fp/hard";

    mod.addSystemIncludePath(.{ .cwd_relative = newlib_include });
    mod.addLibraryPath(.{ .cwd_relative = newlib_lib });
    mod.addLibraryPath(.{ .cwd_relative = gcc_lib });

    mod.linkSystemLibrary("c_nano", .{
        .needed = true,
        .preferred_link_mode = .static,
        .use_pkg_config = .no,
    });
    mod.linkSystemLibrary("m", .{
        .needed = true,
        .preferred_link_mode = .static,
        .use_pkg_config = .no,
    });
    mod.linkSystemLibrary("gcc", .{
        .needed = true,
        .preferred_link_mode = .static,
        .use_pkg_config = .no,
    });

    mod.addObjectFile(.{ .cwd_relative = b.fmt("{s}/crtbegin.o", .{gcc_lib}) });
    mod.addObjectFile(.{ .cwd_relative = b.fmt("{s}/crtend.o", .{gcc_lib}) });
    mod.addObjectFile(.{ .cwd_relative = b.fmt("{s}/crti.o", .{gcc_lib}) });
    mod.addObjectFile(.{ .cwd_relative = b.fmt("{s}/crtn.o", .{gcc_lib}) });
}

pub fn build(b: *std.Build) void {
    const optimize = b.standardOptimizeOption(.{});
    const host_target = b.standardTargetOptions(.{});

    // Build Metadata (Deterministic Git queries)
    var code: u8 = 0;
    const commit = std.mem.trim(u8, b.runAllowFail(&.{ "git", "rev-parse", "--short", "HEAD" }, &code, .ignore) catch "unknown", " \r\n\t");
    const version = std.mem.trim(u8, b.runAllowFail(&.{ "git", "describe", "--tags", "--abbrev=0" }, &code, .ignore) catch "v0.0.0", " \r\n\t");
    const timestamp = std.mem.trim(u8, b.runAllowFail(&.{ "git", "log", "-1", "--format=%cd", "--date=format:%Y-%m-%d %H:%M" }, &code, .ignore) catch "2026-01-01 00:00", " \r\n\t");

    // =========================================================================
    // 1. Desktop Simulator Target (`zig build sim`)
    // =========================================================================
    const sim_mod = b.createModule(.{
        .root_source_file = b.path("simulator/sim.zig"),
        .target = host_target,
        .optimize = optimize,
        .link_libc = true,
    });
    for (shared_includes) |inc| sim_mod.addIncludePath(b.path(inc));

    sim_mod.addCMacro("LV_CONF_INCLUDE_SIMPLE", "1");
    sim_mod.addCMacro("LV_LVGL_H_INCLUDE_SIMPLE", "1");
    sim_mod.addCMacro("USE_KE_CONF", "1");
    sim_mod.addCMacro("FORD_FOCUS_STRS_2013_2018", "1");
    sim_mod.addCMacro("LV_USE_SDL", "1");
    sim_mod.addCMacro("LV_USE_NEMA_GFX", "0");
    sim_mod.addCMacro("BUILD_VERSION", b.fmt("\"{s}\"", .{version}));
    sim_mod.addCMacro("BUILD_COMMIT", b.fmt("\"{s}\"", .{commit}));
    sim_mod.addCMacro("BUILD_TIMESTAMP", b.fmt("\"{s}\"", .{timestamp}));

    sim_mod.linkSystemLibrary("SDL2", .{});
    sim_mod.linkSystemLibrary("m", .{});

    addCSourceTree(b, sim_mod, "lib", &.{ "test", "tests" });
    addCSourceTree(b, sim_mod, "ui", &.{});
    addCSourceTree(b, sim_mod, "lvgl/src", &.{ "drivers/display", "draw/nema_gfx" });
    // sim_mod.addCSourceFile(.{ .file = b.path("simulator/main.c"), .flags = &c_flags });
    sim_mod.addCSourceFile(.{ .file = b.path("Core/Src/cJSON.c"), .flags = &c_flags });

    const zigimg_dependency = b.dependency("zigimg", .{
        .target = host_target,
        .optimize = optimize,
    });

    sim_mod.addImport("zigimg", zigimg_dependency.module("zigimg"));

    const sim_exe = b.addExecutable(.{
        .name = "digitaldash_sim",
        .root_module = sim_mod,
        .use_llvm = true,
    });

    b.installArtifact(sim_exe);

    const install_sim = b.addInstallArtifact(sim_exe, .{});
    b.step("sim-build", "Build the desktop simulator without running it")
        .dependOn(&install_sim.step);

    const run_sim = b.addRunArtifact(sim_exe);
    b.step("sim", "Build and run the desktop simulator").dependOn(&run_sim.step);

    // =========================================================================
    // 2. Bare-Metal STM32 Target (`zig build firmware`)
    // =========================================================================
    const arm_target = b.resolveTargetQuery(.{
        .cpu_arch = .thumb,
        .os_tag = .freestanding,
        .abi = .eabihf,
        .cpu_model = .{ .explicit = &std.Target.arm.cpu.cortex_m33 },
    });

    const fw_mod = b.createModule(.{
        .target = arm_target,
        .optimize = optimize,
        .link_libc = false,
        .single_threaded = true,
        .sanitize_c = .off,
    });

    addNewlib(b, fw_mod);

    for (shared_includes) |inc| fw_mod.addIncludePath(b.path(inc));
    for (fw_includes) |inc| fw_mod.addIncludePath(b.path(inc));

    fw_mod.addCMacro("USE_HAL_DRIVER", "1");
    fw_mod.addCMacro("STM32U5G9xx", "1");
    fw_mod.addCMacro("LV_CONF_INCLUDE_SIMPLE", "1");
    fw_mod.addCMacro("LV_LVGL_H_INCLUDE_SIMPLE", "1");
    fw_mod.addCMacro("USE_KE_CONF", "1");
    fw_mod.addCMacro("FORD_FOCUS_STRS_2013_2018", "1");
    fw_mod.addCMacro("LV_USE_NEMA_GFX", "1");
    fw_mod.addCMacro("LV_USE_SDL", "0");
    fw_mod.addCMacro("BUILD_VERSION", b.fmt("\"{s}\"", .{version}));
    fw_mod.addCMacro("BUILD_COMMIT", b.fmt("\"{s}\"", .{commit}));
    fw_mod.addCMacro("BUILD_TIMESTAMP", b.fmt("\"{s}\"", .{timestamp}));

    fw_mod.addAssemblyFile(b.path("Core/Startup/startup_stm32u5g9zjtxq.s"));
    fw_mod.addObjectFile(b.path("lvgl/libs/nema_gfx/lib/core/cortex_m33_revC/gcc/libnemagfx-float-abi-hard.a"));

    addCSourceTree(b, fw_mod, "Drivers/STM32U5xx_HAL_Driver/Src", &.{});
    addCSourceTree(b, fw_mod, "lib", &.{ "test", "tests" });
    addCSourceTree(b, fw_mod, "ui", &.{});
    addCSourceTree(b, fw_mod, "lvgl/src", &.{ "drivers/sdl", "draw/sdl" });
    addCSourceTree(b, fw_mod, "Core/Src", &.{});

    const firmware = b.addExecutable(.{
        .name = "digitaldash-firmware-gen2-stm32u5g.elf",
        .root_module = fw_mod,
    });
    firmware.link_gc_sections = true;
    firmware.link_data_sections = true;
    firmware.link_function_sections = true;
    firmware.setLinkerScript(b.path("STM32U5G9ZJTXQ_FLASH.ld"));
    firmware.entry = .{ .symbol_name = "Reset_Handler" };

    b.installArtifact(firmware);

    const bin = b.addObjCopy(firmware.getEmittedBin(), .{ .format = .bin });
    const hex = b.addObjCopy(firmware.getEmittedBin(), .{ .format = .hex });

    const install_raw_bin = b.addInstallBinFile(bin.getOutput(), "digitaldash-firmware-gen2-stm32u5g.raw.bin");
    const install_hex = b.addInstallBinFile(hex.getOutput(), "digitaldash-firmware-gen2-stm32u5g.hex");

    const gen_boot = b.addExecutable(.{
        .name = "gen_boot_header",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/gen_boot_header.zig"),
            .target = host_target,
            .optimize = optimize,
        }),
    });
    const run_gen_boot = b.addRunArtifact(gen_boot);
    run_gen_boot.addFileArg(bin.getOutput());
    const final_bin = run_gen_boot.addOutputFileArg("digitaldash-firmware-gen2-stm32u5g.bin");
    const install_bin = b.addInstallBinFile(final_bin, "digitaldash-firmware-gen2-stm32u5g.bin");

    const fw_step = b.step("firmware", "Build bare-metal STM32 firmware binary");
    fw_step.dependOn(&install_bin.step);
    fw_step.dependOn(&install_raw_bin.step);
    fw_step.dependOn(&install_hex.step);
}
