const std = @import("std");
const _repl = @import("./repl.zig");

pub fn main() !void {
    var stdout_writer = std.fs.File.stdout().writerStreaming(&.{});
    const stdout = &stdout_writer.interface;

    var input_buffer: [4096]u8 = undefined;
    var reader = std.fs.File.stdin().readerStreaming(&input_buffer);
    const stdin = &reader.interface;

    try _repl.start(stdin, stdout);
}
