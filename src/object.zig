const std = @import("std");
const _ast = @import("./ast.zig");
const _environment = @import("./environment.zig");
const _common = @import("./commons.zig");
const OOM = _common.OOM;

pub const FALSE_OK = booleanOk(false);
pub const TRUE_OK = booleanOk(true);
pub const NULL_OK = ObjectOrError{
    .object = Object{ .value = ObjectValue{ .NULL = {} }, .object_type = .VALUE },
};

pub inline fn integer(n: i64) Object {
    return Object{ .value = ObjectValue{ .INTEGER = n }, .object_type = .VALUE };
}

pub inline fn string(s: []const u8) Object {
    return Object{ .value = ObjectValue{ .STRING = s }, .object_type = .VALUE };
}

pub inline fn boolean(b: bool) Object {
    return Object{ .value = ObjectValue{ .BOOLEAN = b }, .object_type = .VALUE };
}

pub inline fn function(f: FunctionObject) Object {
    return Object{ .value = ObjectValue{ .FUNCTION = f }, .object_type = .VALUE };
}

pub inline fn integerOk(n: i64) ObjectOrError {
    return .{ .object = integer(n) };
}

pub inline fn stringOk(s: []const u8) ObjectOrError {
    return .{ .object = string(s) };
}

pub inline fn booleanOk(b: bool) ObjectOrError {
    return .{ .object = boolean(b) };
}

pub inline fn functionOk(f: FunctionObject) ObjectOrError {
    return .{ .object = function(f) };
}

pub const ObjectValueType = enum {
    INTEGER,
    STRING,
    BOOLEAN,
    FUNCTION,
    BUILTIN,
    NULL,
};

pub const FunctionObject = struct {
    const Self = @This();

    parameters: []const _ast.Identifier,
    body: _ast.BlockStatement,
    environment: *_environment.Environment,

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        const parameters = try allocator.alloc(_ast.Identifier, self.parameters.len);
        for (self.parameters, 0..) |s, i| {
            parameters[i] = try s.own(allocator);
        }

        return .{
            .body = try self.body.own(allocator),
            .parameters = parameters,
            .environment = self.environment,
        };
    }
};

pub const BuiltinObject = struct {
    parameter_count: u8,
    body: *const fn ([]const ObjectValue) anyerror!ObjectOrError,
};

pub const ObjectValue = union(ObjectValueType) {
    INTEGER: i64,
    STRING: []const u8,
    BOOLEAN: bool,
    FUNCTION: FunctionObject,
    BUILTIN: BuiltinObject,
    NULL,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return switch (self) {
            .INTEGER => |x| writer.print("{}", .{x}),
            .STRING => |x| writer.print("\"{s}\"", .{x}),
            .BOOLEAN => |x| writer.print("{}", .{x}),
            .FUNCTION => writer.print("FN", .{}),
            .BUILTIN => writer.print("BUILTIN", .{}),
            .NULL => writer.print("null", .{}),
        };
    }

    pub fn own(self: @This(), allocator: std.mem.Allocator) OOM(@This()) {
        return switch (self) {
            .FUNCTION => |x| blk: {
                const owned = try x.own(allocator);
                break :blk .{ .FUNCTION = owned };
            },
            else => self,
        };
    }
};

pub const ObjectType = enum {
    VALUE,
    RETURN,
};

pub const Object = struct {
    object_type: ObjectType = .VALUE,
    value: ObjectValue,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        try writer.print("Object(", .{});
        if (self.object_type == .RETURN) {
            try writer.print("RETURN ", .{});
        }
        return writer.print("{f})", .{self.value});
    }
};

pub const EvalError = []const u8;

pub const ObjectOrError = union(enum) {
    object: Object,
    eval_error: EvalError,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        if (self == .object) {
            try self.object.format(writer);
        } else {
            try writer.print("Error({s})", .{self.eval_error});
        }
    }
};
