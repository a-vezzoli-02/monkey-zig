const std = @import("std");

pub const ObjectValueType = enum {
    INTEGER,
    BOOLEAN,
    NULL,
};

pub const ObjectValue = union(ObjectValueType) {
    INTEGER: i64,
    BOOLEAN: bool,
    NULL,

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        return switch (self) {
            .INTEGER => |x| writer.print("{}", .{x}),
            .BOOLEAN => |x| writer.print("{}", .{x}),
            .NULL => writer.print("null", .{}),
        };
    }
};

pub const ObjectType = enum {
    VALUE,
    RETURN,
};

pub const Object = struct {
    object_type: ObjectType,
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
