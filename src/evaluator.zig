const std = @import("std");
const _ast = @import("./ast.zig");
const _object = @import("./object.zig");
const _lexer = @import("./lexer.zig");
const _parser = @import("./parser.zig");
const _environment = @import("./environment.zig");
const _builtin = @import("./builtin.zig");

pub const FALSE_OK = _object.FALSE_OK;
pub const TRUE_OK = _object.TRUE_OK;
pub const NULL_OK = _object.NULL_OK;
pub const integerOk = _object.integerOk;
pub const stringOk = _object.stringOk;
pub const booleanOk = _object.booleanOk;
pub const functionOk = _object.functionOk;

const EvalResult = error{OutOfMemory}!_object.ObjectOrError;

pub const Evaluator = struct {
    const Self = @This();

    allocator: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    environment: *_environment.Environment,

    pub fn init(allocator: std.mem.Allocator) !*Self {
        const t = try allocator.create(Self);
        t.allocator = allocator;
        t.arena = std.heap.ArenaAllocator.init(allocator);
        t.environment = try _environment.Environment.init(t.arena.allocator());

        try t.environment.set("print", _builtin.PrintBuiltin);

        return t;
    }

    pub fn deinit(self: *Self) void {
        self.arena.deinit();
        self.allocator.destroy(self);
    }

    pub fn evaluateProgram(self: *Self, node: _ast.Program) EvalResult {
        return self.evaluateStatements(node.statements, self.environment);
    }

    pub fn evaluateStatements(
        self: *Self,
        statements: []const _ast.Statement,
        environment: *_environment.Environment,
    ) EvalResult {
        var result: _object.ObjectOrError = NULL_OK;

        for (statements) |stat| {
            result = try self.evaluateStatement(stat, environment);
            if (result == .eval_error or result.object.object_type == .RETURN) {
                break;
            }
        }

        return result;
    }

    fn evaluateStatement(
        self: *Self,
        node: _ast.Statement,
        environment: *_environment.Environment,
    ) EvalResult {
        return switch (node) {
            .expression_statement => |x| self.evaluateExpression(x.expression, environment),
            .return_statement => |x| blk: {
                var result = try self.evaluateExpression(x.value, environment);
                if (result == .eval_error) return result;
                result.object.object_type = .RETURN;
                break :blk result;
            },
            .let_statement => |x| blk: {
                const value = try self.evaluateExpression(x.value, environment);
                if (value == .eval_error) return value;
                try environment.set(x.name.value, value.object.value);
                break :blk value;
            },
        };
    }

    fn evaluateExpression(
        self: *Self,
        node: _ast.Expression,
        environment: *_environment.Environment,
    ) EvalResult {
        return switch (node) {
            .integer_literal => |x| integerOk(x.value),
            .string_literal => |x| stringOk(x.value),
            .boolean_literal => |x| booleanOk(x.value),
            .prefix_expression => |x| try self.evaluatePrefixExpression(x.*, environment),
            .infix_expression => |x| self.evaluateInfixExpression(x.*, environment),
            .if_expression => |x| self.evaluateIfExpression(x.*, environment),
            .identifier => |x| self.evaluateIdentifier(x, environment),
            .function_literal => |x| evaluateFunctionLiteral(x.*, environment),
            .call_expression => |x| self.evaluateCallExpression(x.*, environment),
        };
    }

    fn evaluatePrefixExpression(
        self: *Self,
        node: _ast.PrefixExpression,
        environment: *_environment.Environment,
    ) EvalResult {
        const right = try self.evaluateExpression(node.right, environment);
        if (right == .eval_error) return right;

        return switch (node.operator) {
            .BANG => switch (right.object.value) {
                .BOOLEAN => |x| booleanOk(!x),
                else => FALSE_OK,
            },
            .MINUS => switch (right.object.value) {
                .INTEGER => |x| integerOk(-x),
                else => try self.evalError(
                    "Invalid operator {} on {f}",
                    .{ node.operator, right.object.value },
                ),
            },
        };
    }

    fn evaluateInfixExpression(
        self: *Self,
        node: _ast.InfixExpression,
        environment: *_environment.Environment,
    ) EvalResult {
        const left = try self.evaluateExpression(node.left, environment);
        if (left == .eval_error) return left;

        const right = try self.evaluateExpression(node.right, environment);
        if (right == .eval_error) return right;

        const left_value = left.object.value;
        const right_value = right.object.value;

        const left_type: _object.ObjectValueType = left_value;
        const right_type: _object.ObjectValueType = right_value;

        if (left_type != right_type) {
            return self.evalError("Cannot operate on different types {} and {}", .{ left_type, right_type });
        } else if (left_type == .INTEGER) {
            const left_int = left_value.INTEGER;
            const right_int = right_value.INTEGER;

            return switch (node.operator) {
                .PLUS => integerOk(left_int + right_int),
                .MINUS => integerOk(left_int - right_int),
                .ASTERISK => integerOk(left_int * right_int),
                .SLASH => integerOk(@divTrunc(left_int, right_int)),
                .LT => booleanOk(left_int < right_int),
                .GT => booleanOk(left_int > right_int),
                .EQ => booleanOk(left_int == right_int),
                .NOT_EQ => booleanOk(left_int != right_int),
            };
        } else if (left_type == .BOOLEAN) {
            const left_bool = left_value.BOOLEAN;
            const right_bool = right_value.BOOLEAN;

            return switch (node.operator) {
                .EQ => booleanOk(left_bool == right_bool),
                .NOT_EQ => booleanOk(left_bool != right_bool),
                else => NULL_OK,
            };
        } else if (left_type == .STRING) {
            const left_string = left_value.STRING;
            const right_string = right_value.STRING;

            return switch (node.operator) {
                .PLUS => blk: {
                    const concat = try std.mem.concat(
                        self.arena.allocator(),
                        u8,
                        &[_][]const u8{ left_string, right_string },
                    );
                    break :blk stringOk(concat);
                },
                else => NULL_OK,
            };
        } else {
            @panic("Unreachable branch in infix evaluation");
        }
    }

    fn evaluateIfExpression(
        self: *Self,
        node: _ast.IfExpression,
        environment: *_environment.Environment,
    ) EvalResult {
        const condition = try self.evaluateExpression(node.condition, environment);
        if (condition == .eval_error) return condition;

        if (isTruthy(condition.object)) {
            var env = try environment.createChild();
            defer env.deinit();
            return self.evaluateStatements(node.consequence.statements, env);
        } else if (node.alternative) |alt| {
            var env = try environment.createChild();
            defer env.deinit();
            return self.evaluateStatements(alt.statements, env);
        } else {
            return NULL_OK;
        }
    }

    fn evaluateIdentifier(
        self: *Self,
        node: _ast.Identifier,
        environment: *_environment.Environment,
    ) EvalResult {
        if (environment.get(node.value)) |obj| {
            return _object.ObjectOrError{ .object = .{ .value = obj } };
        } else {
            return self.evalError("Identifier not found {s}", .{node.value});
        }
    }

    fn evaluateFunctionLiteral(
        node: _ast.FunctionLiteral,
        environment: *_environment.Environment,
    ) EvalResult {
        return functionOk(_object.FunctionObject{
            .environment = try environment.createChild(),
            .parameters = node.parameters,
            .body = node.body,
        });
    }

    fn evaluateCallExpression(
        self: *Self,
        node: _ast.CallExpression,
        environment: *_environment.Environment,
    ) EvalResult {
        const func_or_err = try self.evaluateExpression(node.function, environment);
        if (func_or_err == .eval_error) return func_or_err;

        const func_or_other = func_or_err.object;
        if (func_or_other.value != .FUNCTION and func_or_other.value != .BUILTIN) {
            return self.evalError("Cannot invoke non function {f}", .{func_or_other.value});
        }

        const parameter_count = switch (func_or_other.value) {
            .FUNCTION => func_or_other.value.FUNCTION.parameters.len,
            .BUILTIN => func_or_other.value.BUILTIN.parameter_count,
            else => unreachable,
        };
        // const func = func_or_other.value.FUNCTION;

        if (parameter_count != node.arguments.len) {
            return self.evalError(
                "Invalid arguments count {d}; expected {d}",
                .{ node.arguments.len, parameter_count },
            );
        }

        var arena = std.heap.ArenaAllocator.init(self.allocator);
        defer arena.deinit();
        const args = try arena.allocator().alloc(_object.ObjectValue, node.arguments.len);
        for (node.arguments, 0..) |a, i| {
            const evaluated_a = try self.evaluateExpression(a, environment);
            if (evaluated_a == .eval_error) return evaluated_a;
            args[i] = evaluated_a.object.value;
        }

        return switch (func_or_other.value) {
            .FUNCTION => |x| self.invokeFunction(x, args),
            .BUILTIN => |x| x.body(args) catch |err|
                try self.evalError("Error while invoking builtin: {}", .{err}),
            else => unreachable,
        };
    }

    fn invokeFunction(self: *Self, func: _object.FunctionObject, args: []const _object.ObjectValue) EvalResult {
        for (args, func.parameters) |a, p| {
            try func.environment.set(p.value, a);
        }

        return try self.evaluateStatements(func.body.statements, func.environment);
    }

    fn isTruthy(object: _object.Object) bool {
        return object.value != .NULL and (object.value != .BOOLEAN or object.value.BOOLEAN);
    }

    fn comptimeEvalResult(eval_error: _object.EvalError) _object.ObjectOrError {
        return .{ .eval_error = eval_error };
    }

    fn evalError(self: *Self, comptime fmt: []const u8, args: anytype) EvalResult {
        const message = try std.fmt.allocPrint(self.arena.allocator(), fmt, args);
        return .{ .eval_error = message };
    }
};

const TestInput = struct {
    input: []const u8,
    expected: _object.ObjectOrError,
};

fn testEvaluator(input: TestInput) !void {
    const allocator = std.testing.allocator;

    var lexer = _lexer.Lexer.init(input.input);
    var parser = try _parser.Parser.init(allocator, &lexer);
    defer parser.deinit();
    var evaluator = try Evaluator.init(allocator);
    defer evaluator.deinit();

    const program = parser.parseProgram() catch |err| {
        std.debug.print("Error: {}\n", .{err});
        for (parser.errors.items) |e| {
            std.debug.print("Error: {s}\n", .{e});
        }
        return err;
    };

    const object = try evaluator.evaluateProgram(program);
    if (input.expected == .eval_error) {
        try std.testing.expect(object == .eval_error);
    } else {
        if (object == .object) {
            try std.testing.expectEqualDeep(input.expected.object.value, object.object.value);
        } else {
            std.debug.print("{s}\n", .{object.eval_error});
            return error.UnexpectedError;
        }
    }
}

test "integer" {
    const input = [_]TestInput{
        .{ .input = "5", .expected = integerOk(5) },
        .{ .input = "10", .expected = integerOk(10) },
        .{ .input = "15", .expected = integerOk(15) },
        .{ .input = "999999999999", .expected = integerOk(999999999999) },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "boolean" {
    const input = [_]TestInput{
        .{ .input = "false;", .expected = FALSE_OK },
        .{ .input = "true;", .expected = TRUE_OK },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "! prefix" {
    const input = [_]TestInput{
        .{ .input = "!false;", .expected = TRUE_OK },
        .{ .input = "!true;", .expected = FALSE_OK },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "- prefix" {
    const input = [_]TestInput{
        .{ .input = "-10;", .expected = integerOk(-10) },
        .{ .input = "--10;", .expected = integerOk(10) },
        .{ .input = "-false;", .expected = .{ .eval_error = "" } },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "int expression" {
    const input = [_]TestInput{
        .{ .input = "1-10;", .expected = integerOk(-9) },
        .{ .input = "5", .expected = integerOk(5) },
        .{ .input = "10", .expected = integerOk(10) },
        .{ .input = "-5", .expected = integerOk(-5) },
        .{ .input = "-10", .expected = integerOk(-10) },
        .{ .input = "5 + 5 + 5 + 5 - 10", .expected = integerOk(10) },
        .{ .input = "2 * 2 * 2 * 2 * 2", .expected = integerOk(32) },
        .{ .input = "-50 + 100 + -50", .expected = integerOk(0) },
        .{ .input = "5 * 2 + 10", .expected = integerOk(20) },
        .{ .input = "5 + 2 * 10", .expected = integerOk(25) },
        .{ .input = "20 + 2 * -10", .expected = integerOk(0) },
        .{ .input = "50 / 2 * 2 + 10", .expected = integerOk(60) },
        .{ .input = "2 * (5 + 10)", .expected = integerOk(30) },
        .{ .input = "3 * 3 * 3 + 10", .expected = integerOk(37) },
        .{ .input = "3 * (3 * 3) + 10", .expected = integerOk(37) },
        .{ .input = "(5 + 10 * 2 + 15 / 3) * 2 + -10", .expected = integerOk(50) },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "bool expression" {
    const input = [_]TestInput{
        .{ .input = "true == true", .expected = TRUE_OK },
        .{ .input = "false == false", .expected = TRUE_OK },
        .{ .input = "true == false", .expected = FALSE_OK },
        .{ .input = "true != false", .expected = TRUE_OK },
        .{ .input = "false != true", .expected = TRUE_OK },
        .{ .input = "(1 < 2) == true", .expected = TRUE_OK },
        .{ .input = "(1 < 2) == false", .expected = FALSE_OK },
        .{ .input = "(1 > 2) == true", .expected = FALSE_OK },
        .{ .input = "(1 > 2) == false", .expected = TRUE_OK },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "if expression" {
    const input = [_]TestInput{
        .{ .input = "if (true) { 10 }", .expected = integerOk(10) },
        .{ .input = "if (false) { 10 }", .expected = NULL_OK },
        .{ .input = "if (1) { 10 }", .expected = integerOk(10) },
        .{ .input = "if (1 < 2) { 10 }", .expected = integerOk(10) },
        .{ .input = "if (1 > 2) { 10 }", .expected = NULL_OK },
        .{ .input = "if (1 > 2) { 10 } else { 20 }", .expected = integerOk(20) },
        .{ .input = "if (1 < 2) { 10 } else { 20 }", .expected = integerOk(10) },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "return statement" {
    const input = [_]TestInput{
        .{ .input = "return 10;", .expected = integerOk(10) },
        .{ .input = "return 10; 9;", .expected = integerOk(10) },
        .{ .input = "return 2 * 5; 9;", .expected = integerOk(10) },
        .{ .input = "9; return 2 * 5; 9;", .expected = integerOk(10) },
        .{ .input = "if (10 > 1) { if (10 > 1) { return 10; } return 1; }", .expected = integerOk(10) },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "let statements" {
    const input = [_]TestInput{
        .{ .input = "let a = 5; a;", .expected = integerOk(5) },
        .{ .input = "let a = 5 * 5; a;", .expected = integerOk(25) },
        .{ .input = "let a = 5; let b = a; b;", .expected = integerOk(5) },
        .{ .input = "let a = 5; let b = a; let c = a + b + 5; c;", .expected = integerOk(15) },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "string" {
    const input = [_]TestInput{
        .{ .input = "\"Hello world!\"", .expected = stringOk("Hello world!") },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}

test "string concat" {
    const input = [_]TestInput{
        .{ .input = "\"Hello\" + \" \" + \"world!\"", .expected = stringOk("Hello world!") },
    };

    for (input) |x| {
        try testEvaluator(x);
    }
}
