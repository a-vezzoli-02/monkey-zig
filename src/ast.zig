const std = @import("std");
const _token = @import("./token.zig");

pub const Node = struct {
    token_literal: []const u8,
};

pub const Expression = union(enum) {
    identifier: *const Identifier,
    integer_literal: *const IntegerLiteral,
    boolean_expression: *const BooleanLiteral,
    prefix_expression: *const PrefixExpression,
    infix_expression: *const InfixExpression,
    if_expression: *const IfExpression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        switch (self) {
            Expression.identifier => |x| try writer.print("{f}", .{x}),
            Expression.integer_literal => |x| try writer.print("{f}", .{x}),
            Expression.prefix_expression => |x| try writer.print("{f}", .{x}),
            Expression.infix_expression => |x| try writer.print("{f}", .{x}),
            Expression.boolean_expression => |x| try writer.print("{f}", .{x}),
            Expression.if_expression => |x| try writer.print("{f}", .{x}),
        }
    }
};

pub const Identifier = struct {
    token: _token.Token,
    value: []const u8,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("Identifier({s})", .{self.value});
    }
};

pub const IntegerLiteral = struct {
    token: _token.Token,
    value: u64,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("IntegerLiteral({d})", .{self.value});
    }
};

pub const BooleanLiteral = struct {
    token: _token.Token,
    value: bool,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("BooleanLiteral({})", .{self.value});
    }
};

pub const PrefixExpression = struct {
    token: _token.Token,
    operator: enum { BANG, MINUS },
    right: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("PrefixExpression({}, {f})", .{ self.operator, self.right });
    }
};

pub const InfixExpression = struct {
    token: _token.Token, // the operator
    left: Expression,
    operator: enum { PLUS, MINUS, ASTERISK, SLASH, LT, GT, EQ, NOT_EQ },
    right: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("InfixExpression({f}, {}, {f})", .{ self.left, self.operator, self.right });
    }
};

pub const IfExpression = struct {
    token: _token.Token, // the 'if' keyword
    condition: Expression,
    consequence: BlockStatement,
    alternative: ?BlockStatement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        try writer.print("IfExpression({f}, {f}", .{ self.condition, self.consequence });
        if (self.alternative) |alt| {
            try writer.print(", {f})\n", .{alt});
        } else {
            try writer.print(")\n", .{});
        }
    }
};

pub const BlockStatement = struct {
    token: _token.Token, // the '{' token
    statements: []const Statement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        try writer.print("BlockStatement(\n", .{});
        for (self.statements) |stat| {
            try writer.print("  {f}\n", .{stat});
        }
        try writer.print(")\n", .{});
    }
};

pub const Statement = union(enum) {
    let_statement: *const LetStatement,
    return_statement: *const ReturnStatement,
    expression_statement: *const ExpressionStatement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        switch (self) {
            Statement.let_statement => |x| try writer.print("{f}", .{x}),
            Statement.return_statement => |x| try writer.print("{f}", .{x}),
            Statement.expression_statement => |x| try writer.print("{f}", .{x}),
        }
    }
};

pub const LetStatement = struct {
    token: _token.Token,
    name: Identifier,
    value: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("LetStatement({f}, {f})", .{ self.name, self.value });
    }
};

pub const ReturnStatement = struct {
    token: _token.Token,
    value: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("ReturnStatement({f})", .{self.value});
    }
};

pub const ExpressionStatement = struct {
    expression: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return writer.print("ExpressionStatement({f})", .{self.expression});
    }
};

pub const Program = struct {
    statements: []const Statement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        try writer.print("Program(\n", .{});
        for (self.statements) |stat| {
            try writer.print("  {f}\n", .{stat});
        }
        try writer.print(")\n", .{});
    }
};
