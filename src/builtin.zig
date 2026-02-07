const std = @import("std");
const _object = @import("./object.zig");
const _ast = @import("./ast.zig");

fn print(parameters: []const _object.ObjectValue) anyerror!_object.ObjectOrError {
    std.debug.print("{f}\n", .{parameters[0]});
    return _object.NULL_OK;
}

pub const PrintBuiltin: _object.ObjectValue = .{ .BUILTIN = .{ .body = &print, .parameter_count = 1 } };
