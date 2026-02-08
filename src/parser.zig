const std = @import("std");
const _lexer = @import("./lexer.zig");
const _token = @import("./token.zig");
const _ast = @import("./ast.zig");

const Precedence = enum {
    LOWEST,
    EQUALS,
    LESSGREATER,
    SUM,
    PRODUCT,
    PREFIX,
    CALL,
};

fn getPrecedence(token_type: _token.TokenType) ?Precedence {
    return switch (token_type) {
        .EQ => Precedence.EQUALS,
        .NOT_EQ => Precedence.EQUALS,
        .LT => Precedence.LESSGREATER,
        .GT => Precedence.LESSGREATER,
        .PLUS => Precedence.SUM,
        .MINUS => Precedence.SUM,
        .SLASH => Precedence.PRODUCT,
        .ASTERISK => Precedence.PRODUCT,
        .LPAREN => Precedence.CALL,
        else => null,
    };
}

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
        try t.putPrefix(.STRING, Self.parseStringLiteral);
        try t.putPrefix(.TRUE, Self.parseBooleanLiteral);
        try t.putPrefix(.FALSE, Self.parseBooleanLiteral);
        try t.putPrefix(.BANG, Self.parsePrefixExpression);
        try t.putPrefix(.MINUS, Self.parsePrefixExpression);
        try t.putPrefix(.LPAREN, Self.parseGroupedExpression);
        try t.putPrefix(.IF, Self.parseIfExpression);
        try t.putPrefix(.FUNCTION, Self.parseFunctionLiteral);

        try t.putInfix(.PLUS, Self.parseInfixExpression);
        try t.putInfix(.MINUS, Self.parseInfixExpression);
        try t.putInfix(.ASTERISK, Self.parseInfixExpression);
        try t.putInfix(.SLASH, Self.parseInfixExpression);
        try t.putInfix(.LT, Self.parseInfixExpression);
        try t.putInfix(.GT, Self.parseInfixExpression);
        try t.putInfix(.EQ, Self.parseInfixExpression);
        try t.putInfix(.NOT_EQ, Self.parseInfixExpression);
        try t.putInfix(.LPAREN, Self.parseCallExpression);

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

    pub fn parseProgram(self: *Self) !_ast.Program {
        var program: _ast.Program = undefined;

        var statements = std.ArrayList(_ast.Statement).empty;

        var got_error = false;
        while (!self.currentTokenIs(.EOF)) {
            const statement = self.parseStatement() catch null;
            if (statement) |s| {
                try statements.append(self.arena.allocator(), s);
            } else {
                while (!self.currentTokenIs(.SEMICOLON) and !self.currentTokenIs(.EOF)) {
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

        statement.value = try self.parseExpression(.LOWEST);

        if (self.peekTokenIs(.SEMICOLON)) {
            self.nextToken();
        }

        return statement;
    }

    fn parseReturnStatement(self: *Self) !*_ast.ReturnStatement {
        const statement = try self.arena.allocator().create(_ast.ReturnStatement);
        statement.token = self.current_token;
        self.nextToken();
        statement.value = try self.parseExpression(.LOWEST);
        if (self.peekTokenIs(.SEMICOLON)) {
            self.nextToken();
        }
        return statement;
    }

    fn parseExpressionStatement(self: *Self) !*_ast.ExpressionStatement {
        const statement = try self.arena.allocator().create(_ast.ExpressionStatement);
        statement.expression = try self.parseExpression(.LOWEST);

        if (self.peekTokenIs(.SEMICOLON)) {
            self.nextToken();
        }

        return statement;
    }

    fn parseBlockStatement(self: *Self) !_ast.BlockStatement {
        var block_statement: _ast.BlockStatement = undefined;
        block_statement.token = self.current_token;

        var statements = std.ArrayList(_ast.Statement).empty;

        self.nextToken();

        while (!self.currentTokenIs(.RBRACE) and !self.currentTokenIs(.EOF)) {
            const statement = try self.parseStatement();
            try statements.append(self.arena.allocator(), statement);
            self.nextToken();
        }

        block_statement.statements = statements.items;

        return block_statement;
    }

    fn parseExpression(self: *Self, precedence: Precedence) !_ast.Expression {
        const prefix = self.prefix_parse_fns.get(self.current_token.type) orelse {
            try self.appendError("Unregistered prefix fn for TokenType: {}", .{self.current_token.type});
            return error.ParseError;
        };

        var left_expression = try prefix(self);

        const int_precedence = @intFromEnum(precedence);
        const int_peek_precedence = @intFromEnum(self.peekPrecedence());
        while (!self.peekTokenIs(.SEMICOLON) and int_precedence < int_peek_precedence) {
            const infix = self.infix_parse_fns.get(self.peek_token.type) orelse return left_expression;
            self.nextToken();
            left_expression = try infix(self, left_expression);
        }

        return left_expression;
    }

    fn parseIdentifierUnwrapped(self: *Self) _ast.Identifier {
        return .{
            .token = self.current_token,
            .value = self.current_token.literal,
        };
    }
    fn parseIdentifier(self: *Self) !_ast.Expression {
        return _ast.Expression{ .identifier = self.parseIdentifierUnwrapped() };
    }

    fn parseIntegerLiteral(self: *Self) !_ast.Expression {
        var integer_literal: _ast.IntegerLiteral = undefined;
        integer_literal.token = self.current_token;
        integer_literal.value = std.fmt.parseInt(i64, self.current_token.literal, 10) catch {
            try self.appendError("Could not parse {s} as integer", .{self.current_token.literal});
            return error.ParserError;
        };
        return _ast.Expression{ .integer_literal = integer_literal };
    }

    fn parseStringLiteral(self: *Self) !_ast.Expression {
        return _ast.Expression{
            .string_literal = .{
                .token = self.current_token,
                .value = self.current_token.literal,
            },
        };
    }

    fn parseBooleanLiteral(self: *Self) !_ast.Expression {
        var boolean_literal: _ast.BooleanLiteral = undefined;
        boolean_literal.token = self.current_token;
        boolean_literal.value = self.currentTokenIs(.TRUE);
        return _ast.Expression{ .boolean_literal = boolean_literal };
    }

    fn parsePrefixExpression(self: *Self) !_ast.Expression {
        const prefix_expression = try self.arena.allocator().create(_ast.PrefixExpression);
        prefix_expression.token = self.current_token;
        prefix_expression.operator = switch (self.current_token.type) {
            _token.TokenType.BANG => .BANG,
            _token.TokenType.MINUS => .MINUS,
            else => unreachable,
        };
        self.nextToken();
        prefix_expression.right = try self.parseExpression(.PREFIX);
        return _ast.Expression{ .prefix_expression = prefix_expression };
    }

    fn parseGroupedExpression(self: *Self) !_ast.Expression {
        self.nextToken();

        const expression = try self.parseExpression(.LOWEST);
        try self.expectPeek(.RPAREN);

        return expression;
    }

    fn parseIfExpression(self: *Self) !_ast.Expression {
        const if_expression = try self.arena.allocator().create(_ast.IfExpression);
        if_expression.token = self.current_token;

        try self.expectPeek(.LPAREN);

        self.nextToken();

        if_expression.condition = try self.parseExpression(.LOWEST);
        try self.expectPeek(.RPAREN);

        try self.expectPeek(.LBRACE);
        if_expression.consequence = try self.parseBlockStatement();

        if (self.peekTokenIs(.ELSE)) {
            self.nextToken();
            try self.expectPeek(.LBRACE);
            if_expression.alternative = try self.parseBlockStatement();
        } else {
            if_expression.alternative = null;
        }

        return _ast.Expression{ .if_expression = if_expression };
    }

    fn parseFunctionLiteral(self: *Self) !_ast.Expression {
        const function_literal = try self.arena.allocator().create(_ast.FunctionLiteral);

        function_literal.token = self.current_token;
        try self.expectPeek(.LPAREN);
        self.nextToken();

        var parameters = std.ArrayList(_ast.Identifier).empty;

        while (self.currentTokenIs(.IDENT)) {
            const identifier = self.parseIdentifierUnwrapped();
            try parameters.append(self.arena.allocator(), identifier);

            if (self.peekTokenIs(.COMMA)) {
                self.nextToken();
                self.nextToken();
            } else {
                break;
            }
        }

        try self.expectPeek(.RPAREN);
        try self.expectPeek(.LBRACE);

        const block = try self.parseBlockStatement();

        function_literal.parameters = parameters.items;
        function_literal.body = block;

        return _ast.Expression{ .function_literal = function_literal };
    }

    fn parseInfixExpression(self: *Self, left: _ast.Expression) !_ast.Expression {
        const infix_expression = try self.arena.allocator().create(_ast.InfixExpression);
        infix_expression.left = left;
        infix_expression.token = self.current_token;
        infix_expression.operator = switch (self.current_token.type) {
            _token.TokenType.PLUS => .PLUS,
            _token.TokenType.MINUS => .MINUS,
            _token.TokenType.ASTERISK => .ASTERISK,
            _token.TokenType.SLASH => .SLASH,
            _token.TokenType.LT => .LT,
            _token.TokenType.GT => .GT,
            _token.TokenType.EQ => .EQ,
            _token.TokenType.NOT_EQ => .NOT_EQ,
            else => unreachable,
        };

        const precedence = self.currentPrecedence();
        self.nextToken();

        infix_expression.right = try self.parseExpression(precedence);
        return _ast.Expression{ .infix_expression = infix_expression };
    }

    fn parseCallExpression(self: *Self, left: _ast.Expression) !_ast.Expression {
        const call_expression = try self.arena.allocator().create(_ast.CallExpression);

        call_expression.token = self.current_token;
        call_expression.function = left;

        self.nextToken();

        var arguments = std.ArrayList(_ast.Expression).empty;

        if (!self.currentTokenIs(.RPAREN)) {
            {
                const expression = try self.parseExpression(.LOWEST);
                try arguments.append(self.arena.allocator(), expression);
            }

            self.nextToken();

            while (self.currentTokenIs(.COMMA)) {
                self.nextToken();

                const expression = try self.parseExpression(.LOWEST);
                try arguments.append(self.arena.allocator(), expression);

                self.nextToken();
            }
        }

        call_expression.arguments = arguments.items;

        return _ast.Expression{ .call_expression = call_expression };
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

    fn peekPrecedence(self: *const Self) Precedence {
        return getPrecedence(self.peek_token.type) orelse Precedence.LOWEST;
    }

    fn currentPrecedence(self: *const Self) Precedence {
        return getPrecedence(self.current_token.type) orelse Precedence.LOWEST;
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

    fn debugCursor(self: *const Self, comptime flag: u8) void {
        std.debug.print("CURSOR {d}; {f}, {f}\n", .{ flag, self.current_token, self.peek_token });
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

fn testCreateExpressionStatementStat(comptime value: _ast.Expression) _ast.Statement {
    return _ast.Statement{
        .expression_statement = &_ast.ExpressionStatement{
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
        .integer_literal = _ast.IntegerLiteral{
            .token = _token.Token{
                .type = _token.TokenType.INT,
                .literal = std.fmt.comptimePrint("{}", .{value}),
            },
            .value = value,
        },
    };
}

fn testCreateStringLiteralExpr(comptime value: []const u8) _ast.Expression {
    return _ast.Expression{
        .string_literal = _ast.StringLiteral{
            .token = _token.Token{
                .type = _token.TokenType.STRING,
                .literal = value,
            },
            .value = value,
        },
    };
}

fn testCreateIdentifierExpr(comptime value: []const u8) _ast.Expression {
    return _ast.Expression{
        .identifier = testCreateIdentifier(value),
    };
}

fn testCreateBooleanLiteralExpr(comptime value: bool) _ast.Expression {
    return _ast.Expression{ .boolean_literal = _ast.BooleanLiteral{
        .token = if (value)
            _token.Token{ .type = .TRUE, .literal = "true" }
        else
            _token.Token{ .type = .FALSE, .literal = "false" },
        .value = value,
    } };
}

fn testCreateBlockStatement(comptime statements: []const _ast.Statement) _ast.BlockStatement {
    return _ast.BlockStatement{
        .token = _token.Token{ .type = .LBRACE, .literal = "{" },
        .statements = statements,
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

fn testCreateInfixExpressionExpr(
    comptime left: _ast.Expression,
    comptime token: _token.Token,
    comptime right: _ast.Expression,
) _ast.Expression {
    return _ast.Expression{
        .infix_expression = &_ast.InfixExpression{
            .left = left,
            .token = token,
            .operator = switch (token.type) {
                _token.TokenType.PLUS => .PLUS,
                _token.TokenType.MINUS => .MINUS,
                _token.TokenType.ASTERISK => .ASTERISK,
                _token.TokenType.SLASH => .SLASH,
                _token.TokenType.LT => .LT,
                _token.TokenType.GT => .GT,
                _token.TokenType.EQ => .EQ,
                _token.TokenType.NOT_EQ => .NOT_EQ,
                else => unreachable,
            },
            .right = right,
        },
    };
}

fn testCreateIfExpressionExpr(
    comptime condition: _ast.Expression,
    comptime consequence: _ast.BlockStatement,
) _ast.Expression {
    return _ast.Expression{
        .if_expression = &_ast.IfExpression{
            .token = _token.Token{ .type = .IF, .literal = "if" },
            .condition = condition,
            .consequence = consequence,
            .alternative = null,
        },
    };
}

fn testCreateIfElseExpressionExpr(
    comptime condition: _ast.Expression,
    comptime consequence: _ast.BlockStatement,
    comptime alternative: _ast.BlockStatement,
) _ast.Expression {
    return _ast.Expression{
        .if_expression = &_ast.IfExpression{
            .token = _token.Token{ .type = .IF, .literal = "if" },
            .condition = condition,
            .consequence = consequence,
            .alternative = alternative,
        },
    };
}

fn testCreateFunctionLiteralExpr(
    comptime parameters: []const _ast.Identifier,
    comptime body: _ast.BlockStatement,
) _ast.Expression {
    return _ast.Expression{
        .function_literal = &_ast.FunctionLiteral{
            .token = _token.Token{ .type = .FUNCTION, .literal = "fn" },
            .parameters = parameters,
            .body = body,
        },
    };
}

fn testCreateCallExpressionExpr(
    comptime function: _ast.Expression,
    comptime arguments: []const _ast.Expression,
) _ast.Expression {
    return _ast.Expression{
        .call_expression = &_ast.CallExpression{
            .token = _token.Token{ .type = .LPAREN, .literal = "(" },
            .function = function,
            .arguments = arguments,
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

    // std.debug.print("{f}\n", .{program.*});

    try std.testing.expectEqualDeep(expected, program);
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
        \\!-3;
    ;

    const bang_token = _token.Token{ .type = _token.TokenType.BANG, .literal = "!" };
    const minus_token = _token.Token{ .type = _token.TokenType.MINUS, .literal = "-" };

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreatePrefixExpressionExpr(
                    bang_token,
                    testCreateIntegerLiteralExpr(5),
                ),
            ),
            testCreateExpressionStatementStat(
                testCreatePrefixExpressionExpr(
                    minus_token,
                    testCreateIntegerLiteralExpr(15),
                ),
            ),
            testCreateExpressionStatementStat(
                testCreatePrefixExpressionExpr(
                    bang_token,
                    testCreatePrefixExpressionExpr(
                        minus_token,
                        testCreateIntegerLiteralExpr(3),
                    ),
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "infix expressions" {
    const input =
        \\5+5;
        \\5-5;
        \\5*5;
        \\5/5;
        \\5<5;
        \\5>5;
        \\5==5;
        \\5!=5;
        \\5>5==-5<5;
    ;

    const five = comptime testCreateIntegerLiteralExpr(5);

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .PLUS, .literal = "+" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .MINUS, .literal = "-" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .ASTERISK, .literal = "*" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .SLASH, .literal = "/" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .LT, .literal = "<" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .GT, .literal = ">" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .EQ, .literal = "==" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    five,
                    _token.Token{ .type = .NOT_EQ, .literal = "!=" },
                    five,
                ),
            ),
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    testCreateInfixExpressionExpr(
                        five,
                        _token.Token{ .type = .GT, .literal = ">" },
                        five,
                    ),
                    _token.Token{ .type = .EQ, .literal = "==" },
                    testCreateInfixExpressionExpr(
                        testCreatePrefixExpressionExpr(
                            _token.Token{ .type = .MINUS, .literal = "-" },
                            five,
                        ),
                        _token.Token{ .type = .LT, .literal = "<" },
                        five,
                    ),
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "boolean expression" {
    const input =
        \\false;
        \\true;
    ;

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(testCreateBooleanLiteralExpr(false)),
            testCreateExpressionStatementStat(testCreateBooleanLiteralExpr(true)),
        },
    };

    try testParser(input, expected);
}

test "grouped expression" {
    const input =
        \\(5+1)*2;
    ;

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateInfixExpressionExpr(
                    testCreateInfixExpressionExpr(
                        testCreateIntegerLiteralExpr(5),
                        _token.Token{ .type = .PLUS, .literal = "+" },
                        testCreateIntegerLiteralExpr(1),
                    ),
                    _token.Token{ .type = .ASTERISK, .literal = "*" },
                    testCreateIntegerLiteralExpr(2),
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "if expression" {
    const input = "if (true) { 10; };";

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateIfExpressionExpr(
                    testCreateBooleanLiteralExpr(true),
                    testCreateBlockStatement(
                        &[_]_ast.Statement{
                            testCreateExpressionStatementStat(
                                testCreateIntegerLiteralExpr(10),
                            ),
                        },
                    ),
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "if else expression" {
    const input = "if (true) { 10; } else {11;};";

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateIfElseExpressionExpr(
                    testCreateBooleanLiteralExpr(true),
                    testCreateBlockStatement(
                        &[_]_ast.Statement{
                            testCreateExpressionStatementStat(
                                testCreateIntegerLiteralExpr(10),
                            ),
                        },
                    ),
                    testCreateBlockStatement(
                        &[_]_ast.Statement{
                            testCreateExpressionStatementStat(
                                testCreateIntegerLiteralExpr(11),
                            ),
                        },
                    ),
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "function literal" {
    const input = "fn(x, y) { x + y }";

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateFunctionLiteralExpr(
                    &[_]_ast.Identifier{
                        testCreateIdentifier("x"),
                        testCreateIdentifier("y"),
                    },
                    testCreateBlockStatement(
                        &[_]_ast.Statement{
                            testCreateExpressionStatementStat(
                                testCreateInfixExpressionExpr(
                                    testCreateIdentifierExpr("x"),
                                    _token.Token{ .type = .PLUS, .literal = "+" },
                                    testCreateIdentifierExpr("y"),
                                ),
                            ),
                        },
                    ),
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "call expression" {
    const input = "add(1, 2*3,4+5);";

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateCallExpressionExpr(
                    testCreateIdentifierExpr("add"),
                    &[_]_ast.Expression{
                        testCreateIntegerLiteralExpr(1),
                        testCreateInfixExpressionExpr(
                            testCreateIntegerLiteralExpr(2),
                            .{ .type = .ASTERISK, .literal = "*" },
                            testCreateIntegerLiteralExpr(3),
                        ),
                        testCreateInfixExpressionExpr(
                            testCreateIntegerLiteralExpr(4),
                            .{ .type = .PLUS, .literal = "+" },
                            testCreateIntegerLiteralExpr(5),
                        ),
                    },
                ),
            ),
        },
    };

    try testParser(input, expected);
}

test "string expression" {
    const input = "\"hello world\"";

    const expected = _ast.Program{
        .statements = &[_]_ast.Statement{
            testCreateExpressionStatementStat(
                testCreateStringLiteralExpr("hello world"),
            ),
        },
    };

    try testParser(input, expected);
}
