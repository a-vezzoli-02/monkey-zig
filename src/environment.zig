const std = @import("std");
const _object = @import("./object.zig");

pub const Environment = struct {
    const Self = @This();

    allocator: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    parent: ?*Environment,
    store: std.StringArrayHashMapUnmanaged(_object.ObjectValue),

    pub fn init(allocator: std.mem.Allocator) error{OutOfMemory}!*Self {
        const t = try allocator.create(Self);

        t.allocator = allocator;
        t.parent = null;
        t.arena = std.heap.ArenaAllocator.init(allocator);
        t.store = std.StringArrayHashMapUnmanaged(_object.ObjectValue).empty;

        return t;
    }

    pub fn deinit(self: *Self) void {
        self.arena.deinit();
        self.allocator.destroy(self);
    }

    pub fn set(self: *Self, key: []const u8, value: _object.ObjectValue) error{OutOfMemory}!void {
        const owned_key = try self.arena.allocator().dupe(u8, key);
        const owned_value = try value.own(self.arena.allocator());
        try self.store.put(self.arena.allocator(), owned_key, owned_value);
    }

    pub fn get(self: *Self, key: []const u8) ?_object.ObjectValue {
        return self.store.get(key) orelse if (self.parent) |p| p.get(key) else null;
    }

    pub fn createChild(self: *Self) error{OutOfMemory}!*Self {
        const child = try Self.init(self.arena.allocator());
        child.parent = self;
        return child;
    }

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        try writer.print("Environment{{\n", .{});

        var iter = self.store.iterator();
        while (iter.next()) |e| {
            if (e.value_ptr.* == .BUILTIN) continue;
            try writer.print("  {s}: {f}\n", .{ e.key_ptr.*, e.value_ptr.* });
        }

        try writer.print("}}\n", .{});
    }
};
