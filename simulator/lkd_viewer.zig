const std = @import("std");
const zigimg = @import("zigimg");
// const io = @import("@std/io");

// Decode Pioneer `.lkd` OEL car-stereo animations to modern formats.

// Format (reverse-engineered):
//     0x00  "zLKD" magic
//     0x04  uint32  version (=3)
//     0x08  uint32  (=1)
//     0x0C  uint32  (=7)
//     0x10  uint32  frame count (=60)
//     0x14  gzip stream -> TAR -> single 24-bit BMP (256 x 3840, bottom-up)
//           = `frame_count` vertically stacked frames of 256 x 64

// Everything downstream of the 20-byte header is standard (gzip + tar + BMP),
// so decoding needs only the Python stdlib plus Pillow.
const _MAGIC = "zLKD";

pub fn read_lkd_file(reader: *std.Io.Reader, io: std.Io) !i32 {
    _ = io;
    if (reader.buffer.len < 100) {
        return -1;
    }

    const allocator = std.heap.page_allocator;
    const magic = try reader.take(4);
    // std.debug.print("{any} -> {any}\n", .{ magic, _MAGIC });
    if (!std.mem.eql(u8, magic, _MAGIC)) {
        std.debug.print("{any} -> {any}; MAGIC MISMATCH\n", .{ magic, _MAGIC });
        return -1;
    }
    const VERSION = try reader.takeInt(u32, .little);
    const UNKNOWN_1 = try reader.takeInt(u32, .little);
    const UNKNOWN_2 = try reader.takeInt(u32, .little);
    const FRAMES = try reader.takeInt(u32, .little);
    std.debug.print("V:{any}; UNKNOWN:{any}; UNKNOWN_2:{any}; FRAMES={any}; POS={x}\n", .{
        VERSION,
        UNKNOWN_1,
        UNKNOWN_2,
        FRAMES,
        reader.seek,
    });

    const compression_buffer = try allocator.alloc(u8, std.compress.flate.max_window_len);
    defer allocator.free(compression_buffer);
    var gzip_stream = std.compress.flate.Decompress.init(reader, .gzip, compression_buffer);
    // defer gzip_stream.deinit();
    const gz_reader = &gzip_stream.reader;

    const fname_buffer = try allocator.alloc(u8, std.fs.max_path_bytes);
    defer allocator.free(fname_buffer);

    const lname_buffer = try allocator.alloc(u8, std.fs.max_path_bytes);
    defer allocator.free(lname_buffer);
    var iter: std.tar.Iterator = std.tar.Iterator.init(gz_reader, .{
        .file_name_buffer = fname_buffer,
        .link_name_buffer = lname_buffer,
    });

    while (try iter.next()) |tar_item| {
        switch (tar_item.kind) {
            .file => {
                // if (std.mem.startsWith(u8, tar_item.name, prefix)) {
                // try tar_writer.writeFileStream(tar_item.name, tar_item.size, tar_item.reader(), .{ .mode = tar_item.mode });
                // }
                std.debug.print("filepath='{any}'; filename={s}, size={any}\n", .{
                    "",
                    tar_item.name,
                    tar_item.size,
                });
                var writer = std.Io.Writer.Allocating.init(allocator);
                // const iwriter = allocator.writer;
                defer writer.deinit();
                //  = try allocator.alloc(tar_item.size);
                try iter.streamRemaining(tar_item, &writer.writer);
                const data = try writer.toOwnedSlice();
                defer allocator.free(data);
                std.debug.print("sizeof={any}\n", .{
                    data.len,
                });

                // const format = try zigimg.Image.detectFormatFromMemory(data);
                // std.debug.print("format={any}", .{format});
                // const img_buffer = try iter.reader.readAlloc(allocator, tar_item.size);
                // defer allocator.free(img_buffer);
                return try process_image(data, allocator);
            },
            else => continue,
        }
    }

    std.debug.print("diagnostics: {any}", .{
        iter.diagnostics,
    });
    return -1;
    //return 0;
}

pub fn process_image(img: []u8, allocator: std.mem.Allocator) !i32 {
    const format = try zigimg.Image.detectFormatFromMemory(img);
    std.debug.print("format={any}\n", .{format});
    var image = try zigimg.Image.fromMemory(allocator, img);
    defer image.deinit(allocator);
    return -1;
    // defer image.deinit();
}
