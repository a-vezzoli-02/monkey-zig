const std = @import("std");
const _token = @import("./token.zig");
const _commons = @import("./commons.zig");
const OOM = _commons.OOM;

pub const Node = union(enum) {
    expression: *const Expression,
    statement: *const Statement,
    program: *const Program,
};

const formatReturn = std.io.Writer.Error!void;

pub const Expression = union(enum) {
    identifier: Identifier,
    integer_literal: IntegerLiteral,
    string_literal: StringLiteral,
    boolean_literal: BooleanLiteral,
    prefix_expression: *const PrefixExpression,
    infix_expression: *const InfixExpression,
    if_expression: *const IfExpression,
    function_literal: *const FunctionLiteral,
    call_expression: *const CallExpression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        switch (self) {
            Expression.identifier => |x| try x.formatIndent(w, indent),
            Expression.integer_literal => |x| try x.formatIndent(w, indent),
            Expression.string_literal => |x| try x.formatIndent(w, indent),
            Expression.prefix_expression => |x| try x.formatIndent(w, indent),
            Expression.infix_expression => |x| try x.formatIndent(w, indent),
            Expression.boolean_literal => |x| try x.formatIndent(w, indent),
            Expression.if_expression => |x| try x.formatIndent(w, indent),
            Expression.function_literal => |x| try x.formatIndent(w, indent),
            Expression.call_expression => |x| try x.formatIndent(w, indent),
        }
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return switch (self) {
            Expression.identifier => |x| .{ .identifier = try x.own(allocator) },
            Expression.integer_literal => self,
            Expression.string_literal => |x| .{ .string_literal = try x.own(allocator) },
            Expression.boolean_literal => self,
            Expression.prefix_expression => |x| blk: {
                const p = try allocator.create(PrefixExpression);
                p.* = try x.own(allocator);
                break :blk .{ .prefix_expression = p };
            },
            Expression.infix_expression => |x| blk: {
                const p = try allocator.create(InfixExpression);
                p.* = try x.own(allocator);
                break :blk .{ .infix_expression = p };
            },
            Expression.if_expression => |x| blk: {
                const p = try allocator.create(IfExpression);
                p.* = try x.own(allocator);
                break :blk .{ .if_expression = p };
            },
            Expression.function_literal => |x| blk: {
                const p = try allocator.create(FunctionLiteral);
                p.* = try x.own(allocator);
                break :blk .{ .function_literal = p };
            },
            Expression.call_expression => |x| blk: {
                const p = try allocator.create(CallExpression);
                p.* = try x.own(allocator);
                break :blk .{ .call_expression = p };
            },
        };
    }
};

pub const Identifier = struct {
    token: _token.Token,
    value: []const u8,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        return printWithIndent(w, "Identifier({s})", .{self.value}, indent);
    }

    pub fn own(self: *const @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .value = try allocator.dupe(u8, self.value),
            .token = self.token,
        };
    }
};

pub const IntegerLiteral = struct {
    token: _token.Token,
    value: i64,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        return printWithIndent(w, "IntegerLiteral({d})", .{self.value}, indent);
    }
};

pub const StringLiteral = struct {
    token: _token.Token, // "
    value: []const u8,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        return printWithIndent(w, "StringLiteral({s})", .{self.value}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .token = self.token,
            .value = try allocator.dupe(u8, self.value),
        };
    }
};

pub const BooleanLiteral = struct {
    token: _token.Token,
    value: bool,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        return printWithIndent(w, "BooleanLiteral({})", .{self.value}, indent);
    }
};

pub const PrefixExpression = struct {
    token: _token.Token,
    operator: enum { BANG, MINUS },
    right: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "PrefixExpression(\n", .{}, indent);
        try printWithIndent(w, "{}\n", .{self.operator}, indent + 1);
        try self.right.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .token = self.token,
            .operator = self.operator,
            .right = try self.right.own(allocator),
        };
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
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "InfixEpression(\n", .{}, indent);
        try self.left.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try printWithIndent(w, "{}\n", .{self.operator}, indent + 1);
        try self.right.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .token = self.token,
            .operator = self.operator,
            .left = try self.left.own(allocator),
            .right = try self.right.own(allocator),
        };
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
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "IfExpression(\n", .{}, indent);

        try self.condition.formatIndent(w, indent + 1);
        try w.print("\n", .{});

        try self.consequence.formatIndent(w, indent + 1);
        try w.print("\n", .{});

        if (self.alternative) |alt| {
            try alt.formatIndent(w, indent + 1);
            try w.print("\n", .{});
        }

        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .token = self.token,
            .condition = try self.condition.own(allocator),
            .consequence = try self.consequence.own(allocator),
            .alternative = if (self.alternative) |a| try a.own(allocator) else null,
        };
    }
};

pub const FunctionLiteral = struct {
    token: _token.Token, // the 'fn' keyword
    parameters: []const Identifier,
    body: BlockStatement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        try self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "FunctionLiteral(\n", .{}, indent);

        try printWithIndent(w, "[\n", .{}, indent + 1);
        for (self.parameters) |param| {
            try param.formatIndent(w, indent + 2);
            try w.print("\n", .{});
        }
        try printWithIndent(w, "]\n", .{}, indent + 1);

        try self.body.formatIndent(w, indent + 1);
        try w.print("\n", .{});

        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        const parameters = try allocator.alloc(Identifier, self.parameters.len);
        for (self.parameters, 0..) |s, i| {
            parameters[i] = try s.own(allocator);
        }

        return .{
            .token = self.token,
            .parameters = parameters,
            .body = try self.body.own(allocator),
        };
    }
};

pub const CallExpression = struct {
    token: _token.Token, // the '(' token
    function: Expression,
    arguments: []const Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        try self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "CallExpression(\n", .{}, indent);

        try self.function.formatIndent(w, indent + 1);
        try w.print("\n", .{});

        try printWithIndent(w, "[\n", .{}, indent + 1);
        for (self.arguments) |arg| {
            try arg.formatIndent(w, indent + 2);
            try w.print("\n", .{});
        }
        try printWithIndent(w, "]\n", .{}, indent + 1);

        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        const arguments = try allocator.alloc(Expression, self.arguments.len);
        for (self.arguments, 0..) |s, i| {
            arguments[i] = try s.own(allocator);
        }

        return .{
            .token = self.token,
            .arguments = arguments,
            .function = try self.function.own(allocator),
        };
    }
};

pub const BlockStatement = struct {
    token: _token.Token, // the '{' token
    statements: []const Statement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "BlockStatement(\n", .{}, indent);
        for (self.statements) |stat| {
            try stat.formatIndent(w, indent + 1);
            try w.print("\n", .{});
        }
        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: *const @This(), allocator: std.mem.Allocator) OOM(@This()) {
        const statements = try allocator.alloc(Statement, self.statements.len);
        for (self.statements, 0..) |s, i| {
            statements[i] = try s.own(allocator);
        }

        return .{
            .token = self.token,
            .statements = statements,
        };
    }
};

pub const Statement = union(enum) {
    let_statement: *const LetStatement,
    return_statement: *const ReturnStatement,
    expression_statement: *const ExpressionStatement,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        switch (self) {
            Statement.let_statement => |x| try writer.print("{f}", .{x}),
            Statement.return_statement => |x| try writer.print("{f}", .{x}),
            Statement.expression_statement => |x| try writer.print("{f}", .{x}),
        }
    }

    pub fn formatIndent(
        self: @This(),
        writer: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        switch (self) {
            Statement.let_statement => |x| try x.formatIndent(writer, indent),
            Statement.return_statement => |x| try x.formatIndent(writer, indent),
            Statement.expression_statement => |x| try x.formatIndent(writer, indent),
        }
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return switch (self) {
            Statement.let_statement => |x| blk: {
                const p = try allocator.create(LetStatement);
                p.* = try x.own(allocator);
                break :blk .{ .let_statement = p };
            },
            Statement.return_statement => |x| blk: {
                const p = try allocator.create(ReturnStatement);
                p.* = try x.own(allocator);
                break :blk .{ .return_statement = p };
            },
            Statement.expression_statement => |x| blk: {
                const p = try allocator.create(ExpressionStatement);
                p.* = try x.own(allocator);
                break :blk .{ .expression_statement = p };
            },
        };
    }
};

pub const LetStatement = struct {
    token: _token.Token,
    name: Identifier,
    value: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "LetStatement(\n", .{}, indent);
        try self.name.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try self.value.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: *const @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .token = self.token,
            .name = try self.name.own(allocator),
            .value = try self.value.own(allocator),
        };
    }
};

pub const ReturnStatement = struct {
    token: _token.Token,
    value: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "ReturnStatement(\n", .{}, indent);
        try self.value.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{
            .token = self.token,
            .value = try self.value.own(allocator),
        };
    }
};

pub const ExpressionStatement = struct {
    expression: Expression,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) formatReturn {
        return self.formatIndent(writer, 0);
    }

    pub fn formatIndent(
        self: *const @This(),
        w: *std.Io.Writer,
        indent: u8,
    ) formatReturn {
        try printWithIndent(w, "ExpressionStatement(\n", .{}, indent);
        try self.expression.formatIndent(w, indent + 1);
        try w.print("\n", .{});
        try printWithIndent(w, ")", .{}, indent);
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return .{ .expression = try self.expression.own(allocator) };
    }
};

pub const Program = struct {
    statements: []const Statement,

    pub fn format(
        self: @This(),
        w: *std.Io.Writer,
    ) formatReturn {
        try w.print("Program(\n", .{});

        for (self.statements) |stat| {
            try stat.formatIndent(w, 1);
            try w.print("\n", .{});
        }

        try w.print(")", .{});
    }
};

fn printIndent(writer: *std.io.Writer, indent: u8) formatReturn {
    for (0..indent) |_| {
        try writer.print("  ", .{});
    }
}

fn printWithIndent(
    w: *std.io.Writer,
    comptime fmt: []const u8,
    args: anytype,
    indent: u8,
) formatReturn {
    try printIndent(w, indent);
    try w.print(fmt, args);
}
