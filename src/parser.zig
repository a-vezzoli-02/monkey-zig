const std = @import("std");
const _lexer = @import("./lexer.zig");
const _token = @import("./token.zig");
const _ast = @import("./ast.zig");

const Precedence = enum {
    BLANK,
    LOWEST,
    EQUALS,
    LESSGREATER,
    SUM,
    PRODUCT,
    PREFIX,
    CALL,
};

const PrefixParseFn = *const fn (*Parser) anyerror!_ast.Expression;
const InfixParseFn = *const fn (*Parser, _ast.Expression) anyerror!_ast.Expression;

pub const Parser = struct {
    const Self = @This();

    allocator: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,

    lexer: *_lexer.Lexer,
    current_token: _token.Token,
    peek_token: _token.Token,

    prefix_parse_fns: std.AutoHashMapUnmanaged(_token.TokenType, PrefixParseFn),
    infix_parse_fns: std.AutoHashMapUnmanaged(_token.TokenType, InfixParseFn),

    errors: std.ArrayList([]const u8),

    pub fn init(allocator: std.mem.Allocator, lexer: *_lexer.Lexer) !*Self {
        const t = try allocator.create(Self);

        t.* = Self{
            .allocator = allocator,
            .arena = std.heap.ArenaAllocator.init(allocator),
            .lexer = lexer,
            .errors = std.ArrayList([]const u8).empty,
            .current_token = undefined,
            .peek_token = undefined,
            .prefix_parse_fns = std.AutoHashMapUnmanaged(_token.TokenType, PrefixParseFn).empty,
            .infix_parse_fns = std.AutoHashMapUnmanaged(_token.TokenType, InfixParseFn).empty,
        };

        try t.putPrefix(.IDENT, Self.parseIdentifier);
        try t.putPrefix(.INT, Self.parseIntegerLiteral);
        try t.putPrefix(.BANG, Self.parsePrefixExpression);
        try t.putPrefix(.MINUS, Self.parsePrefixExpression);

        t.nextToken();
        t.nextToken();

        return t;
    }

    pub fn deinit(self: *Self) void {
        self.arena.deinit();
        self.allocator.destroy(self);
    }

    fn nextToken(self: *Self) void {
        self.current_token = self.peek_token;
        self.peek_token = self.lexer.nextToken();
    }

    pub fn parseProgram(self: *Self) !*_ast.Program {
        const program = try self.arena.allocator().create(_ast.Program);

        var statements = std.ArrayList(_ast.Statement).empty;

        var got_error = false;
        while (!self.currentTokenIs(.EOF)) {
            const statement = self.parseStatement() catch null;
            if (statement) |s| {
                try statements.append(self.arena.allocator(), s);
            } else {
                while (!self.currentTokenIs(.SEMICOLON)) {
                    self.nextToken();
                }
                got_error = true;
            }
            self.nextToken();
        }

        if (got_error) {
            return error.ParseError;
        }

        program.statements = statements.items;

        return program;
    }

    fn parseStatement(self: *Self) !_ast.Statement {
        switch (self.current_token.type) {
            _token.TokenType.LET => {
                const let_statement = try self.parseLetStatement();
                return _ast.Statement{ .let_statement = let_statement };
            },
            _token.TokenType.RETURN => {
                const return_statement = try self.parseReturnStatement();
                return _ast.Statement{ .return_statement = return_statement };
            },
            else => {
                const expression_statement = try self.parseExpressionStatement();
                return _ast.Statement{ .expression_statement = expression_statement };
            },
        }
    }

    fn parseLetStatement(self: *Self) !*_ast.LetStatement {
        const statement = try self.arena.allocator().create(_ast.LetStatement);
        statement.token = self.current_token;

        try self.expectPeek(.IDENT);

        statement.name.token = self.current_token;
        statement.name.value = self.current_token.literal;

        try self.expectPeek(.ASSIGN);
        self.nextToken();

        statement.value = try self.parseExpression(.BLANK);

        try self.expectPeek(.SEMICOLON);

        return statement;
    }

    fn parseReturnStatement(self: *Self) !*_ast.ReturnStatement {
        const statement = try self.arena.allocator().create(_ast.ReturnStatement);
        statement.token = self.current_token;
        self.nextToken();
        statement.value = try self.parseExpression(.BLANK);
        try self.expectPeek(.SEMICOLON);
        return statement;
    }

    fn parseExpressionStatement(self: *Self) !*_ast.ExpressionStatement {
        const statement = try self.arena.allocator().create(_ast.ExpressionStatement);
        statement.token = self.current_token;

        statement.expression = try self.parseExpression(.LOWEST);

        if (self.peekTokenIs(.SEMICOLON)) {
            self.nextToken();
        }

        return statement;
    }

    fn parseExpression(self: *Self, precedence: Precedence) !_ast.Expression {
        _ = precedence;
        const prefix = self.prefix_parse_fns.get(self.current_token.type) orelse {
            try self.appendError("Unregistered prefix fn for TokenType: {}", .{self.current_token.type});
            return error.ParseError;
        };

        return prefix(self);
    }

    fn parseIdentifier(self: *Self) !_ast.Expression {
        const identifier = try self.arena.allocator().create(_ast.Identifier);
        identifier.token = self.current_token;
        identifier.value = self.current_token.literal;
        return _ast.Expression{ .identifier = identifier };
    }

    fn parseIntegerLiteral(self: *Self) !_ast.Expression {
        const integer_literal = try self.arena.allocator().create(_ast.IntegerLiteral);
        integer_literal.token = self.current_token;
        integer_literal.value = std.fmt.parseInt(u64, self.current_token.literal, 10) catch {
            try self.appendError("Could not parse {s} as integer", .{self.current_token.literal});
            return error.ParserError;
        };
        return _ast.Expression{ .integer_literal = integer_literal };
    }

    fn parsePrefixExpression(self: *Self) !_ast.Expression {
        const prefix_expression = try self.arena.allocator().create(_ast.PrefixExpression);
        prefix_expression.token = self.current_token;
        prefix_expression.operator = switch (self.current_token.type) {
            _token.TokenType.BANG => .BANG,
            _token.TokenType.MINUS => .MINUS,
            else => unreachable,
        };
        prefix_expression.right = try self.parseExpression(.PREFIX);
        return _ast.Expression{ .prefix_expression = prefix_expression };
    }

    fn skipUntilSemicolon(self: *Self) void {
        while (!self.currentTokenIs(.SEMICOLON)) {
            self.nextToken();
        }
    }

    fn currentTokenIs(self: *const Self, token_type: _token.TokenType) bool {
        return self.current_token.type == token_type;
    }

    fn peekTokenIs(self: *const Self, token_type: _token.TokenType) bool {
        return self.peek_token.type == token_type;
    }

    fn appendError(self: *Self, comptime fmt: []const u8, args: anytype) !void {
        const message = try std.fmt.allocPrint(self.arena.allocator(), fmt, args);
        try self.errors.append(self.arena.allocator(), message);
    }

    fn putInfix(self: *Self, key: _token.TokenType, value: InfixParseFn) !void {
        try self.infix_parse_fns.put(self.arena.allocator(), key, value);
    }

    fn putPrefix(self: *Self, key: _token.TokenType, value: PrefixParseFn) !void {
        try self.prefix_parse_fns.put(self.arena.allocator(), key, value);
    }

    fn expectPeek(self: *Self, token_type: _token.TokenType) !void {
        if (self.peek_token.type != token_type) {
            try self.appendError(
                "Found unexpected token. Expexted: {}, got: {}",
                .{ token_type, self.peek_token.type },
            );
            return error.InvalidTokenType;
        }
        self.nextToken();
    }
};

fn testCreateIdentToken(comptime value: []const u8) _token.Token {
    return _token.Token{
        .type = _token.TokenType.IDENT,
        .literal = value,
    };
}

fn testCreateReturnStatementStat(comptime value: _ast.Expression) _ast.Statement {
    return _ast.Statement{
        .return_statement = &_ast.ReturnStatement{
            .token = _token.Token{ .literal = "return", .type = .RETURN },
            .value = value,
        },
    };
}

fn testCreateExpressionStatementStat(comptime token: _token.Token, comptime value: _ast.Expression) _ast.Statement {
    return _ast.Statement{
        .expression_statement = &_ast.ExpressionStatement{
            .token = token,
            .expression = value,
        },
    };
}

fn testCreateLetStatementStat(
    comptime name: _ast.Identifier,
    comptime value: _ast.Expression,
) _ast.Statement {
    return _ast.Statement{
        .let_statement = &_ast.LetStatement{
            .token = _token.Token{ .literal = "let", .type = .LET },
            .name = name,
            .value = value,
        },
    };
}

fn testCreateIdentifier(comptime value: []const u8) _ast.Identifier {
    return _ast.Identifier{
        .token = _token.Token{ .type = _token.TokenType.IDENT, .literal = value },
        .value = value,
    };
}

fn testCreateIntegerLiteralExpr(comptime value: u64) _ast.Expression {
    return _ast.Expression{
        .integer_literal = &_ast.IntegerLiteral{
            .token = _token.Token{
                .type = _token.TokenType.INT,
                .literal = std.fmt.comptimePrint("{}", .{value}),
            },
            .value = value,
        },
    };
}

fn testCreateIdentifierExpr(comptime value: []const u8) _ast.Expression {
    return _ast.Expression{
        .identifier = &testCreateIdentifier(value),
    };
}

fn testCreatePrefixExpressionExpr(
    comptime token: _token.Token,
    comptime right: _ast.Expression,
) _ast.Expression {
    return _ast.Expression{
        .prefix_expression = &_ast.PrefixExpression{
            .token = token,
            .operator = switch (token.type) {
                _token.TokenType.BANG => .BANG,
                _token.TokenType.MINUS => .MINUS,
                else => unreachable,
            },
            .right = right,
        },
    };
}

fn testParser(comptime input: []const u8, expected: _ast.Program) !void {
    var lexer = _lexer.Lexer.init(input);
    var parser = try Parser.init(std.testing.allocator, &lexer);
    defer parser.deinit();

    const program = parser.parseProgram() catch |err| {
        std.debug.print("Error: {}\n", .{err});
        for (parser.errors.items) |e| {
            std.debug.print("Error: {s}\n", .{e});
        }
        return err;
    };

    std.debug.print("{f}\n", .{program.*});

    try std.testing.expectEqualDeep(expected, program.*);
}

test "return statements" {
    const input =
        \\return 5;
        \\return 10;
        \\return 993322;
    ;

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateReturnStatementStat(testCreateIntegerLiteralExpr(5)),
            testCreateReturnStatementStat(testCreateIntegerLiteralExpr(10)),
            testCreateReturnStatementStat(testCreateIntegerLiteralExpr(993322)),
        },
    };

    try testParser(input, expected);
}

test "identifier expression" {
    const input = "foobar;";

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateIdentToken("foobar"),
                testCreateIdentifierExpr("foobar"),
            ),
        },
    };

    try testParser(input, expected);
}

test "let statements" {
    const input =
        \\let x = 5;
        \\let y = 10;
        \\let foobar = 838383;
    ;

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateLetStatementStat(
                testCreateIdentifier("x"),
                testCreateIntegerLiteralExpr(5),
            ),
            testCreateLetStatementStat(
                testCreateIdentifier("y"),
                testCreateIntegerLiteralExpr(10),
            ),
            testCreateLetStatementStat(
                testCreateIdentifier("foobar"),
                testCreateIntegerLiteralExpr(838383),
            ),
        },
    };

    try testParser(input, expected);
}

test "prefix expressions" {
    const input =
        \\!5;
        \\-15;
    ;

    const bang_token = _token.Token{ .type = _token.TokenType.BANG, .literal = "!" };
    const minus_token = _token.Token{ .type = _token.TokenType.MINUS, .literal = "-" };

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                bang_token,
                testCreatePrefixExpressionExpr(
                    bang_token,
                    testCreateIntegerLiteralExpr(5),
                ),
            ),
            testCreateExpressionStatementStat(
                minus_token,
                testCreatePrefixExpressionExpr(
                    minus_token,
                    testCreateIntegerLiteralExpr(15),
                ),
            ),
        },
    };

    std.debug.print("expected: {f}\n", .{expected});

    try testParser(input, expected);
}
