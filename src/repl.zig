const std = @import("std");
const _lexer = @import("./lexer.zig");
const _token = @import("./token.zig");
const _parser = @import("./parser.zig");
const _evaluator = @import("./evaluator.zig");

const PROMPT = ">> ";

pub fn start(allocator: std.mem.Allocator, reader: *std.Io.Reader, writer: *std.Io.Writer) !void {
    var evaluator = try _evaluator.Evaluator.init(allocator);
    defer evaluator.deinit();

    while (true) {
        try writer.print(PROMPT, .{});
        const line = try reader.takeDelimiter('\n') orelse return;

        var lexer = _lexer.Lexer.init(line);
        var parser = try _parser.Parser.init(allocator, &lexer);
        defer parser.deinit();

        const program = parser.parseProgram() catch |err| {
            std.debug.print("Error: {}\n", .{err});
            for (parser.errors.items) |e| {
                std.debug.print("Error: {s}\n", .{e});
            }
            continue;
        };

        const object = try evaluator.evaluateProgram(program);

        std.debug.print("{f}\n", .{evaluator.environment});
        try writer.print("{f}\n", .{object});
    }
}
