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

const PrefixParseFn = *const fn () _ast.Expression;
const InfixParseFn = *const fn (_ast.Expression) _ast.Expression;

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

        t.putPrefix(.IDENT, t.parseIdentifier);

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
        std.debug.print("Parsing let statement. Current token type {}\n", .{self.current_token.type});
        const statement = try self.arena.allocator().create(_ast.LetStatement);
        statement.token = self.current_token;

        try self.expectPeek(.IDENT);

        const identifier = try self.arena.allocator().create(_ast.Identifier);
        identifier.token = self.current_token;
        identifier.value = self.current_token.literal;
        statement.name = identifier;

        try self.expectPeek(.ASSIGN);

        // TODO: Change with parse expression
        self.skipUntilSemicolon();

        return statement;
    }

    fn parseReturnStatement(self: *Self) !*_ast.ReturnStatement {
        const statement = try self.arena.allocator().create(_ast.ReturnStatement);
        statement.token = self.current_token;

        // TODO: Change with parse expression
        self.skipUntilSemicolon();

        return statement;
    }

    fn parseExpressionStatement(self: *Self) !*_ast.ExpressionStatement {
        const statement = try self.arena.allocator().create(_ast.ExpressionStatement);
        statement.token = self.current_token;

        statement.expression = self.parseExpression(.LOWEST);

        if (self.peekTokenIs(.SEMICOLON)) {
            self.nextToken();
        }

        return statement;
    }

    fn parseExpression(self: *Self, precedence: Precedence) !_ast.Expression {
        _ = precedence;
        const prefix = self.prefix_parse_fns.get(self.current_token.type) orelse {
            self.appendError("Unregistered prefix fn for TokenType: {}", .{self.current_token.type});
        };

        return prefix();
    }

    fn parseIdentifier(self: *Self) !_ast.Expression {
        const identifier = try self.arena.allocator().create(_ast.Identifier);
        identifier.token = self.current_token;
        identifier.value = self.current_token.literal;
        return identifier;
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
        self.infix_parse_fns.put(self.arena.allocator(), key, value);
    }

    fn putPrefix(self: *Self, key: _token.TokenType, value: PrefixParseFn) !void {
        self.prefix_parse_fns.put(self.arena.allocator(), key, value);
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

test "let statements" {
    const input =
        \\let x = 5;
        \\let y = 10;
        \\let foobar = 838383;
    ;

    var lexer = _lexer.Lexer.init(input);
    var parser = Parser.init(std.testing.allocator, &lexer);
    defer parser.deinit();

    const program = parser.parseProgram() catch |err| {
        std.debug.print("Error: {}\n", .{err});
        for (parser.errors.items) |e| {
            std.debug.print("Error: {s}\n", .{e});
        }
        return err;
    };

    std.debug.print("{any}", .{program});
}

test "return statements" {
    const input =
        \\return 5;
        \\return 10;
        \\return 993322;
    ;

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

    std.debug.print("{any}", .{program});
}

test "identifier expression" {
    const input = "foobar;";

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

    std.debug.print("{any}", .{program});
}
