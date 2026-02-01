const std = @import("std");
const _lexer = @import("./lexer.zig");
const _token = @import("./token.zig");
const PROMPT = ">> ";

pub fn start(reader: *std.Io.Reader, writer: *std.Io.Writer) !void {
    while (true) {
        try writer.print(PROMPT, .{});
        const line = try reader.takeDelimiter('\n') orelse return;

        var lexer = _lexer.Lexer.init(line);

        var token: ?_token.Token = null;
        while (token == null or token.?.type != _token.TokenType.EOF) {
            token = lexer.nextToken();
            try writer.print("{any}\n", .{token});
        }
    }
}
