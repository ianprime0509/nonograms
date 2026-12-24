entries: []const Entry,
arena: ArenaAllocator,

const std = @import("std");
const build_options = @import("build_options");
const mem = std.mem;
const Allocator = mem.Allocator;
const ArenaAllocator = std.heap.ArenaAllocator;
const glib = @import("glib");
const default_puzzles = @import("puzzles").default_puzzles;
const pbn = @import("libpbn");

const Library = @This();

pub const Entry = struct {
    path: [:0]const u8,
    title: ?[:0]const u8,
};

pub fn deinit(library: *Library) void {
    library.arena.deinit();
}

pub fn load(parent_allocator: Allocator, io: std.Io) !Library {
    const library_path = try libraryPathAlloc(parent_allocator);
    defer parent_allocator.free(library_path);
    var library_dir = try std.Io.Dir.cwd().createDirPathOpen(io, library_path, .{ .open_options = .{ .iterate = true } });
    defer library_dir.close(io);

    var arena = ArenaAllocator.init(parent_allocator);
    errdefer arena.deinit();
    const allocator = arena.allocator();

    var entries: std.ArrayList(Entry) = .empty;
    var library_dir_iter = library_dir.iterate();
    while (try library_dir_iter.next(io)) |child| {
        if (child.kind != .file or !(mem.endsWith(u8, child.name, ".pbn") or mem.endsWith(u8, child.name, ".xml"))) {
            continue;
        }

        const child_file = library_dir.openFile(io, child.name, .{}) catch continue;
        defer child_file.close(io);
        var buf: [1024]u8 = undefined;
        var file_reader = child_file.reader(io, &buf);
        var diag: pbn.Diagnostics = .init(allocator);
        defer diag.deinit();
        var puzzle_set = pbn.PuzzleSet.parseReader(allocator, &file_reader.interface, &diag) catch continue;
        defer puzzle_set.deinit();
        try entries.append(allocator, .{
            .path = try std.fs.path.joinZ(allocator, &.{ library_path, child.name }),
            .title = if (puzzle_set.title(.root)) |title| try allocator.dupeSentinel(u8, title, 0) else null,
        });
    }

    return .{ .entries = try entries.toOwnedSlice(allocator), .arena = arena };
}

pub fn copyDefaultPuzzles(allocator: Allocator, io: std.Io) !void {
    const library_path = try libraryPathAlloc(allocator);
    defer allocator.free(library_path);
    var library_dir = try std.Io.Dir.cwd().createDirPathOpen(io, library_path, .{});
    defer library_dir.close(io);

    for (default_puzzles) |default_puzzle| {
        try library_dir.writeFile(io, .{ .sub_path = default_puzzle.name, .data = default_puzzle.data });
    }
}

fn libraryPathAlloc(allocator: Allocator) ![]u8 {
    return std.fs.path.join(allocator, &.{ mem.span(glib.getUserDataDir()), build_options.app_id });
}
