const _lexer = @import("./lexer.zig");
const _token = @import("./token.zig");

pub const Parser = struct {
    const Self = @This();

    lexer: *_lexer.Lexer,
    curToken: _token.Token,
    peekToken: _token.Token,

    pub fn init() Self {}
};
