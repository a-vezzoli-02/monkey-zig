const std = @import("std");
const Token = @import("token.zig").Token;
const TokenType = @import("token.zig").TokenType;
const lookupIdent = @import("token.zig").lookupIdent;

const String = []const u8;

pub const Lexer = struct {
    const Self = @This();

    input: String,
    position: usize,
    read_position: usize,
    current_char: u8,

    pub fn init(input: String) Self {
        var t = Self{
            .input = input,
            .position = 0,
            .read_position = 0,
            .current_char = 0,
        };

        t.readChar();
        return t;
    }

    pub fn nextToken(self: *Self) Token {
        self.skipWhitespace();

        if (self.current_char == 0) {
            return Token{ .type = .EOF, .literal = "" };
        }

        const current_slice = self.input[self.position..(self.position + 1)];
        const token: Token = switch (self.current_char) {
            '=' => blk: {
                if (self.peekChar() == '=') {
                    const start = self.position;
                    self.readChar();
                    break :blk Token{ .type = .EQ, .literal = self.input[start..(self.position + 1)] };
                } else {
                    break :blk Token{ .type = .ASSIGN, .literal = current_slice };
                }
            },
            ';' => Token{ .type = .SEMICOLON, .literal = current_slice },
            '(' => Token{ .type = .LPAREN, .literal = current_slice },
            ')' => Token{ .type = .RPAREN, .literal = current_slice },
            ',' => Token{ .type = .COMMA, .literal = current_slice },
            '+' => Token{ .type = .PLUS, .literal = current_slice },
            '{' => Token{ .type = .LBRACE, .literal = current_slice },
            '}' => Token{ .type = .RBRACE, .literal = current_slice },
            '-' => Token{ .type = .MINUS, .literal = current_slice },
            '!' => blk: {
                if (self.peekChar() == '=') {
                    const start = self.position;
                    self.readChar();
                    break :blk Token{ .type = .NOT_EQ, .literal = self.input[start..(self.position + 1)] };
                } else {
                    break :blk Token{ .type = .BANG, .literal = current_slice };
                }
            },
            '/' => Token{ .type = .SLASH, .literal = current_slice },
            '*' => Token{ .type = .ASTERISK, .literal = current_slice },
            '<' => Token{ .type = .LT, .literal = current_slice },
            '>' => Token{ .type = .GT, .literal = current_slice },
            '"' => blk: {
                const start = self.position + 1;
                self.readChar();
                while (self.current_char != '"' and self.current_char != 0) {
                    self.readChar();
                }
                break :blk Token{ .type = .STRING, .literal = self.input[start..(self.position)] };
            },
            else => blk: {
                if (isLetter(self.current_char)) {
                    const ident = self.readIdentifier();
                    const token_type = lookupIdent(ident);
                    return Token{ .type = token_type, .literal = ident };
                } else if (isDigit(self.current_char)) {
                    const ident = self.readNumber();
                    return Token{ .type = .INT, .literal = ident };
                } else {
                    break :blk Token{ .type = .ILLEGAL, .literal = current_slice };
                }
            },
        };

        self.readChar();
        return token;
    }

    fn readIdentifier(self: *Self) String {
        const position = self.position;
        while (isLetter(self.current_char)) {
            self.readChar();
        }
        return self.input[position..self.position];
    }

    fn readNumber(self: *Self) String {
        const position = self.position;
        while (isDigit(self.current_char)) {
            self.readChar();
        }
        return self.input[position..self.position];
    }

    fn isLetter(char: u8) bool {
        return std.ascii.isAlphabetic(char) or char == '_';
    }

    fn isDigit(char: u8) bool {
        return std.ascii.isDigit(char);
    }

    fn readChar(self: *Self) void {
        if (self.read_position >= self.input.len) {
            self.current_char = 0;
        } else {
            self.current_char = self.input[self.read_position];
        }

        self.position = self.read_position;
        self.read_position += 1;
    }

    fn peekChar(self: *const Self) u8 {
        if (self.read_position >= self.input.len) {
            return 0;
        } else {
            return self.input[self.read_position];
        }
    }

    fn skipWhitespace(self: *Self) void {
        while (std.ascii.isWhitespace(self.current_char)) {
            self.readChar();
        }
    }
};

test "test next token" {
    const input =
        \\let five = 5;
        \\let ten = 10;
        \\
        \\let add = fn(x, y) {
        \\  x + y;
        \\};
        \\
        \\let result = add(five, ten);
        \\!-/*5;
        \\5 < 10 > 5;
        \\
        \\if (5 < 10) {
        \\    return true;
        \\} else {
        \\    return false;
        \\}
        \\
        \\10 == 10;
        \\10 != 9;
        \\"foobar"
        \\"foo bar"
    ;

    const expected = &[_]Token{
        Token{ .type = .LET, .literal = "let" },
        Token{ .type = .IDENT, .literal = "five" },
        Token{ .type = .ASSIGN, .literal = "=" },
        Token{ .type = .INT, .literal = "5" },
        Token{ .type = .SEMICOLON, .literal = ";" },
        Token{ .type = .LET, .literal = "let" },
        Token{ .type = .IDENT, .literal = "ten" },
        Token{ .type = .ASSIGN, .literal = "=" },
        Token{ .type = .INT, .literal = "10" },
        Token{ .type = .SEMICOLON, .literal = ";" },

        Token{ .type = .LET, .literal = "let" },
        Token{ .type = .IDENT, .literal = "add" },
        Token{ .type = .ASSIGN, .literal = "=" },
        Token{ .type = .FUNCTION, .literal = "fn" },
        Token{ .type = .LPAREN, .literal = "(" },
        Token{ .type = .IDENT, .literal = "x" },
        Token{ .type = .COMMA, .literal = "," },
        Token{ .type = .IDENT, .literal = "y" },
        Token{ .type = .RPAREN, .literal = ")" },
        Token{ .type = .LBRACE, .literal = "{" },
        Token{ .type = .IDENT, .literal = "x" },
        Token{ .type = .PLUS, .literal = "+" },
        Token{ .type = .IDENT, .literal = "y" },
        Token{ .type = .SEMICOLON, .literal = ";" },
        Token{ .type = .RBRACE, .literal = "}" },
        Token{ .type = .SEMICOLON, .literal = ";" },

        Token{ .type = .LET, .literal = "let" },
        Token{ .type = .IDENT, .literal = "result" },
        Token{ .type = .ASSIGN, .literal = "=" },
        Token{ .type = .IDENT, .literal = "add" },
        Token{ .type = .LPAREN, .literal = "(" },
        Token{ .type = .IDENT, .literal = "five" },
        Token{ .type = .COMMA, .literal = "," },
        Token{ .type = .IDENT, .literal = "ten" },
        Token{ .type = .RPAREN, .literal = ")" },
        Token{ .type = .SEMICOLON, .literal = ";" },

        Token{ .type = .BANG, .literal = "!" },
        Token{ .type = .MINUS, .literal = "-" },
        Token{ .type = .SLASH, .literal = "/" },
        Token{ .type = .ASTERISK, .literal = "*" },
        Token{ .type = .INT, .literal = "5" },
        Token{ .type = .SEMICOLON, .literal = ";" },
        Token{ .type = .INT, .literal = "5" },
        Token{ .type = .LT, .literal = "<" },
        Token{ .type = .INT, .literal = "10" },
        Token{ .type = .GT, .literal = ">" },
        Token{ .type = .INT, .literal = "5" },
        Token{ .type = .SEMICOLON, .literal = ";" },

        Token{ .type = .IF, .literal = "if" },
        Token{ .type = .LPAREN, .literal = "(" },
        Token{ .type = .INT, .literal = "5" },
        Token{ .type = .LT, .literal = "<" },
        Token{ .type = .INT, .literal = "10" },
        Token{ .type = .RPAREN, .literal = ")" },
        Token{ .type = .LBRACE, .literal = "{" },
        Token{ .type = .RETURN, .literal = "return" },
        Token{ .type = .TRUE, .literal = "true" },
        Token{ .type = .SEMICOLON, .literal = ";" },
        Token{ .type = .RBRACE, .literal = "}" },
        Token{ .type = .ELSE, .literal = "else" },
        Token{ .type = .LBRACE, .literal = "{" },
        Token{ .type = .RETURN, .literal = "return" },
        Token{ .type = .FALSE, .literal = "false" },
        Token{ .type = .SEMICOLON, .literal = ";" },
        Token{ .type = .RBRACE, .literal = "}" },

        Token{ .type = .INT, .literal = "10" },
        Token{ .type = .EQ, .literal = "==" },
        Token{ .type = .INT, .literal = "10" },
        Token{ .type = .SEMICOLON, .literal = ";" },
        Token{ .type = .INT, .literal = "10" },
        Token{ .type = .NOT_EQ, .literal = "!=" },
        Token{ .type = .INT, .literal = "9" },
        Token{ .type = .SEMICOLON, .literal = ";" },

        Token{ .type = .STRING, .literal = "foobar" },
        Token{ .type = .STRING, .literal = "foo bar" },

        Token{ .type = .EOF, .literal = "" },
    };

    var lexer = Lexer.init(input);

    for (expected) |exp| {
        const actual = lexer.nextToken();
        try std.testing.expectEqualDeep(exp, actual);
    }
}
