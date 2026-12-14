pub const aes = @import("aes.zig");

test "Run All Subtests" {
    const testing = @import("std").testing;

    testing.refAllDecls(@This());
}
