const std = @import("std");
const _token = @import("./token.zig");

pub const Node = struct {
    token_literal: []const u8,
};

pub const Expression = union(enum) {
    identifier: *const Identifier,
    integer_literal: *const IntegerLiteral,
    prefix_expression: *const PrefixExpression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        switch (self) {
            Expression.identifier => |x| try writer.print("{f}", .{x}),
            Expression.integer_literal => |x| try writer.print("{f}", .{x}),
            Expression.prefix_expression => |x| try writer.print("{f}", .{x}),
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
    token: _token.Token,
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
