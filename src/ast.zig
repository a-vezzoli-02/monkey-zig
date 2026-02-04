const _token = @import("./token.zig");

pub const Node = struct {
    token_literal: []const u8,
};

pub const Expression = union(enum) {
    identifier: *Identifier,
};

pub const Statement = union(enum) {
    let_statement: *LetStatement,
    return_statement: *ReturnStatement,
    expression_statement: *ExpressionStatement,
};

pub const Identifier = struct {
    token: _token.Token,
    value: []const u8,
};

pub const LetStatement = struct {
    token: _token.Token,
    name: *Identifier,
    value: Expression,
};

pub const ReturnStatement = struct {
    token: _token.Token,
    value: Expression,
};

pub const ExpressionStatement = struct {
    token: _token.Token,
    expression: Expression,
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
