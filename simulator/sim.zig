const std = @import("std");

const math = @import("std").math;

const c = @cImport({
    @cInclude("pid.h");
    @cInclude("ui.h");
    @cInclude("ke_config.h");
    @cInclude("lvgl.h");
    @cInclude("lib_digital_dash.h");
    @cInclude("SDL2/SDL.h");
});

const lkd_viewer = @import("lkd_viewer.zig");

extern var ui_gauge_data: [c.MAX_VIEWS][c.MAX_GAUGES_PER_VIEW]c.GAUGE_DATA; // = [MAX_VIEWS][MAX_GAUGES_PER_VIEW];

var sim_eeprom = [_]u8{0} ** 8192;

fn sim_eeprom_read(addr: u16) callconv(.c) u8 {
    if (addr < sim_eeprom.len) {
        return sim_eeprom[addr];
    }
    return 0xFF;
}

fn sim_eeprom_write(addr: u16, val: u8) callconv(.c) void {
    if (addr < sim_eeprom.len) {
        sim_eeprom[addr] = val;
    }
}

fn dummy_ecu_tx(d: [*c]u8, len: u8) callconv(.c) u8 {
    _ = d;
    _ = len;
    return 1;
}
fn dummy_host_ctrl(state: c.HOST_PWR_STATE) callconv(.c) void {
    _ = state;
}
fn dummy_set_backlight(b: u8) callconv(.c) void {
    _ = b;
}
fn dummy_filter(id: u16, enable: u8) callconv(.c) void {
    _ = enable;
    _ = id;
}
fn dummy_bg_save(b: [*c]u8, s: u32, idx: u8) callconv(.c) bool {
    _ = b;
    _ = s;
    _ = idx;
    return true;
}
fn dummy_esp32_tx(d: [*c]u8, len: u32) callconv(.c) c_int {
    _ = d;
    _ = len;
    return 1;
}
fn dummy_splash_override() callconv(.c) bool {
    return true;
}
fn dummy_bootloader_activate() callconv(.c) void {}

//fix for zig's translate C not mapping some variables correctly
fn get_uuid(mode: u32, pid: u32) u32 {
    return (mode << 16) | pid;
}

fn setup_sim_config() void {
    // View 0
    _ = c.set_view_enable(0, c.VIEW_STATE_ENABLED, true);
    _ = c.set_view_num_gauges(0, 3, true);
    _ = c.set_view_background(0, c.VIEW_BACKGROUND_USER1, true);
    _ = c.set_view_gauge_theme(0, 0, c.GAUGE_THEME_LINEAR, true);
    _ = c.set_view_gauge_theme(0, 1, c.GAUGE_THEME_STOCK_ST, true);
    _ = c.set_view_gauge_theme(0, 2, c.GAUGE_THEME_DIGITAL, true);

    _ = c.set_view_gauge_pid(0, 0, get_uuid(c.MODE1, c.MODE1_ENGINE_SPEED_PID), true);
    _ = c.set_view_gauge_units(0, 0, c.PID_UNITS_RPM, true);

    _ = c.set_view_gauge_pid(0, 1, get_uuid(c.CALC1, c.CALC1_BOOST_VACUUM_PID), true);
    _ = c.set_view_gauge_units(0, 1, c.PID_UNITS_PSI, true);

    _ = c.set_view_gauge_pid(0, 2, get_uuid(c.MODE1, c.MODE1_OIL_TEMP_PID), true);
    _ = c.set_view_gauge_units(0, 2, c.PID_UNITS_FAHRENHEIT, true);
}

const FILE_NAME = "/home/vibbix/git/youxufkhan/carozerra/assets/clips/alt_airship.lkd";
pub fn main(init: std.process.Init) !void {
    //setup stuff for `io`
    // var io_init = try std.process.Init.init(.{});
    // defer io_init.deinit();
    // const io = io_init.io;
    //
    const arena: std.mem.Allocator = init.arena.allocator();
    //
    const cwd = std.Io.Dir.cwd();
    const file = try cwd.openFile(init.io, FILE_NAME, .{ .mode = .read_only });
    defer file.close(init.io);

    const buffer = try arena.alloc(u8, 4096);
    var reader = file.reader(init.io, buffer);
    defer arena.free(buffer);

    const ireader = &reader.interface;

    const res = try lkd_viewer.read_lkd_file(ireader, init.io);

    if (res != 0) {
        return;
    }

    try std.Io.File.stdout().writeStreamingAll(init.io, "Hello, World!\n");

    // Initialize EEPROM Handlers
    c.settings_setReadHandler(sim_eeprom_read);
    c.settings_setWriteHandler(sim_eeprom_write);

    c.lv_init();

    const disp = c.lv_sdl_window_create(1024, 200);
    _ = disp;
    _ = c.lv_sdl_mouse_create();
    _ = c.lv_sdl_keyboard_create();

    var config: c.DIGITALDASH_CONFIG = .{
        .dd_ecu_tx = dummy_ecu_tx,
        .dd_host_ctrl = dummy_host_ctrl,
        .dd_set_backlight = dummy_set_backlight,
        .dd_filter = dummy_filter,
        .dd_background_save = dummy_bg_save,
        .dd_ke_tx = dummy_esp32_tx,
        .dd_splash_override = dummy_splash_override,
        .dd_bootloader_activate = dummy_bootloader_activate,
    };
    _ = c.digitaldash_init(&config);
    setup_sim_config();

    _ = ui_gauge_data;

    c.build_ui();

    var t: f32 = 0.0;
    var sim_ts: u32 = 1;

    while (true) {
        //if `.timestamp` isn't set, it doesn't update the data (stale check)
        //RPM - linear
        if (ui_gauge_data[0][0].pid != null) {
            ui_gauge_data[0][0].pid.*.pid_value = 3500.0 + 2500.0 * math.sin(t);
            ui_gauge_data[0][0].timestamp = sim_ts;
        }
        // boost
        if (ui_gauge_data[0][1].pid != null) {
            ui_gauge_data[0][1].pid.*.pid_value = 10.0 + 12.0 * math.sin(t);
            ui_gauge_data[0][1].timestamp = sim_ts;
        }
        //oil temp
        if (ui_gauge_data[0][2].pid != null) {
            ui_gauge_data[0][2].pid.*.pid_value = 195.0 + 15.0 * math.cos(t * 0.3);
            ui_gauge_data[0][2].timestamp = sim_ts;
        }

        t += 0.04;
        c.ui_service();
        var stime: u32 = c.lv_timer_handler();
        if (stime == 0) {
            stime = 5;
        }
        sim_ts += 1;
        c.SDL_Delay(stime);
        c.ui_tick();
    }
}
