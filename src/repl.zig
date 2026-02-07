const std = @import("std");
const _lexer = @import("./lexer.zig");
const _token = @import("./token.zig");
const _parser = @import("./parser.zig");
const PROMPT = ">> ";

pub fn start(allocator: std.mem.Allocator, reader: *std.Io.Reader, writer: *std.Io.Writer) !void {
    while (true) {
        try writer.print(PROMPT, .{});
        const line = try reader.takeDelimiter('\n') orelse return;

        var lexer = _lexer.Lexer.init(line);
        var parser = try _parser.Parser.init(allocator, &lexer);
        defer parser.deinit();

        const program = try parser.parseProgram();

        try writer.print("{f}\n", .{program});
    }
}
