const std = @import("std");
pub const _repl = @import("./repl.zig");
pub const _parser = @import("./parser.zig");
pub const _evaluator = @import("./evaluator.zig");

test {
    std.testing.refAllDeclsRecursive(@This());
}

pub fn main() !void {
    var stdout_writer = std.fs.File.stdout().writerStreaming(&.{});
    const stdout = &stdout_writer.interface;

    var input_buffer: [4096]u8 = undefined;
    var reader = std.fs.File.stdin().readerStreaming(&input_buffer);
    const stdin = &reader.interface;

    var da = std.heap.DebugAllocator(.{}).init;
    defer _ = da.deinit();

    const allocator = da.allocator();

    try _repl.start(allocator, stdin, stdout);
}

const expect = std.testing.expect;

test "addition" {
    const result = 2 + 2;
    try expect(result == 4);
}
