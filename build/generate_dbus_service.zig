pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;

    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 2) return error.Usage; // Usage: generate_dbus_service EXE_PATH
    const exe_path = args[1];

    var buf: [1024]u8 = undefined;
    var stdout_writer = Io.File.stdout().writer(io, &buf);
    const stdout = &stdout_writer.interface;
    try stdout.print(
        \\[D-BUS Service]
        \\Name=dev.ianjohnson.Nonograms
        \\Exec={s} --gapplication-service
    , .{exe_path});
    try stdout.flush();
}

const std = @import("std");
const Io = std.Io;
