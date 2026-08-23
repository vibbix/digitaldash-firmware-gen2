const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next(); // skip exe name
    const in_path = it.next() orelse {
        std.debug.print("Usage: gen_boot_header <input_raw_bin> <output_bin>\n", .{});
        return error.InvalidArguments;
    };
    const out_path = it.next() orelse {
        std.debug.print("Usage: gen_boot_header <input_raw_bin> <output_bin>\n", .{});
        return error.InvalidArguments;
    };

    var file = if (std.fs.path.isAbsolute(in_path))
        try std.Io.Dir.openFileAbsolute(init.io, in_path, .{})
    else
        try std.Io.Dir.cwd().openFile(init.io, in_path, .{});
    defer file.close(init.io);

    var file_reader = file.reader(init.io, &.{});
    const app_data = file_reader.interface.allocRemainingAlignedSentinel(init.gpa, .unlimited, .of(u8), null) catch |err| switch (err) {
        error.ReadFailed => return file_reader.err.?,
        else => |e| return e,
    };
    defer init.gpa.free(app_data);

    const app_size: u32 = @intCast(app_data.len + 0x2000);
    const crc32 = std.hash.Crc32.hash(app_data);
    var sha256_hash: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(app_data, &sha256_hash, .{});

    var header = [_]u8{0} ** 0x2000;
    std.mem.writeInt(u32, header[0..4], 0xB00710AD, .little); // magic
    std.mem.writeInt(u32, header[4..8], app_size, .little);   // img_size
    std.mem.writeInt(u32, header[8..12], crc32, .little);     // crc32
    std.mem.writeInt(u32, header[12..16], 1, .little);        // version
    std.mem.writeInt(u32, header[16..20], 0x08010000, .little); // load_addr
    std.mem.writeInt(u32, header[20..24], 0x08012000, .little); // entry

    for (0..8) |i| {
        const word = std.mem.readInt(u32, sha256_hash[i * 4 ..][0..4], .big);
        std.mem.writeInt(u32, header[24 + i * 4 ..][0..4], word, .little);
    }

    const total_data = try init.gpa.alloc(u8, header.len + app_data.len);
    defer init.gpa.free(total_data);
    @memcpy(total_data[0..header.len], &header);
    @memcpy(total_data[header.len..], app_data);

    var out_file = if (std.fs.path.isAbsolute(out_path))
        try std.Io.Dir.createFileAbsolute(init.io, out_path, .{})
    else
        try std.Io.Dir.cwd().createFile(init.io, out_path, .{});
    defer out_file.close(init.io);

    try out_file.writeStreamingAll(init.io, total_data);
}
