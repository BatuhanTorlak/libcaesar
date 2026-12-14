pub const aes256 = @import("aes256.zig");

test "Run All Subtests" {
    const testing = @import("std").testing;

    testing.refAllDecls(@This());
}
