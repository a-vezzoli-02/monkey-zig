const std = @import("std");
const _token = @import("./token.zig");

pub const Node = union(enum) {
    expression: *const Expression,
    statement: *const Statement,
    program: *const Program,
};

const formatReturn = std.io.Writer.Error!void;

pub const Expression = union(enum) {
    identifier: *const Identifier,
    integer_literal: *const IntegerLiteral,
    boolean_literal: *const BooleanLiteral,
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
            Expression.prefix_expression => |x| try x.formatIndent(w, indent),
            Expression.infix_expression => |x| try x.formatIndent(w, indent),
            Expression.boolean_literal => |x| try x.formatIndent(w, indent),
            Expression.if_expression => |x| try x.formatIndent(w, indent),
            Expression.function_literal => |x| try x.formatIndent(w, indent),
            Expression.call_expression => |x| try x.formatIndent(w, indent),
        }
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
