const _token = @import("./token.zig");

pub const Node = struct {
    token_literal: []const u8,
};

pub const Expression = union(enum) {
    letStatement: LetStatement,
};

pub const Statement = union(enum) {
    Identifier: Identifier,
};

pub const Identifier = struct {
    token: _token.Token,
    value: []const u8,
};

pub const LetStatement = struct {
    token: _token.Token,
    name: *Identifier,
    value: *Expression,
};

pub const Program = struct {
    const Self = @This();
    statements: []Statement,

    pub fn tokenLiteral(self: *const Self) []const u8 {
        if (self.statements.len > 0) {
            return self.statements[0].statement_node.token_literal;
        } else {
            return "";
        }
    }
};
