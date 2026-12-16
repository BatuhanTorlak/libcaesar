const std = @import("std");
const Allocator = std.mem.Allocator;

const KeySize = enum {
    @"128",
    @"192",
    @"256",
    pub inline fn toSize(comptime self: KeySize) usize {
        return switch (self) {
            .@"128" => 128/8,
            .@"192" => 192/8,
            .@"256" => 256/8,
        };
    }
    pub inline fn roundCount(comptime self: KeySize) usize {
        return switch (self) {
            .@"128" => 10,
            .@"192" => 12,
            .@"256" => 14,
        };
    }
};

pub const block_size: usize = 128/8;

const BlockVector = @Vector(8, u8);

const ColumnVector = [4]u8;

inline fn ParamType(comptime f: anytype, comptime order: comptime_int) type {
    const info = @typeInfo(@TypeOf(f)).@"fn";

    return info.param_types[order].?;
}

inline fn bitCastTo(comptime T: type, value: anytype) T {
    const V = @TypeOf(value);
    if (@sizeOf(T) > @sizeOf(V)) {
        @compileError("bitCastTo target type is bigger than source: " ++ @typeName(T) ++ " > " ++ @typeName(V));
    }
    const u: extern union {
        t: T,
        v: V
    } = .{
        .v = value
    };
    return u.t;
}

const BlockMatrix = extern struct {
    const Self = @This();
    value: [4*4]u8 = undefined,
    pub fn fromArray(array: [4][4]u8) Self {
        var arr = array;

        var transposed: *Self = .fromArrayPointer(@alignCast(@ptrCast(&arr)));

        return transposed.transpose();
    }
    pub fn fromArrayPointer(array: *[16]u8) *Self {
        return @alignCast(@ptrCast(array));
    }
    pub fn transposeThis(self: *Self) void {
        inline for (0..3) |y| {
            inline for ((y+1)..4) |x| {
                const tmp: u8 = self.getValue(x, y);
                self.get(x, y).* = self.getValue(y, x);
                self.get(y, x).* = tmp;
            }
        }
    }
    pub fn transpose(self: *const Self) Self {
        var result: Self = .{};
        inline for (0..4) |x| {
            inline for (0..4) |y| {
                result.get(x, y).* = self.getValue(y, x);
            }
        }
        return result;
    }
    pub fn getColumn(self: *Self, column: usize) *ColumnVector {
        return @alignCast(@ptrCast(&self.value[column*4]));
    }
    pub fn getColumnValue(self: Self, column: usize) ColumnVector {
        return self.value[column*4..][0..4];
    }
    pub fn getColumnWord(self: *Self, column: usize) *u32 {
        return @alignCast(@ptrCast(&self.value[column*4]));
    }
    pub fn getColumnWordValue(self: Self, column: usize) u32 {
        return @bitCast(self.value[column*4..][0..4].*);
    }
    pub fn getRowValue(self: Self, row: usize) ColumnVector {
        return .{ 
            self.value[row], 
            self.value[4 + row], 
            self.value[8 + row], 
            self.value[12 + row], 
        };
    }
    pub fn setRowValue(self: *Self, row: usize, value: ColumnVector) ColumnVector {
        self.value[row] = value[0];
        self.value[4 + row] = value[1]; 
        self.value[8 + row] = value[2]; 
        self.value[12 + row] = value[3]; 
    }
    pub fn get(self: *Self, column: usize, row: usize) *u8 {
        return &self.value[column*4 + row];
    }
    pub fn getValue(self: Self, column: usize, row: usize) u8 {
        return self.value[column*4 + row];
    }
    pub fn xorThis(self: *Self, other: Self) void {
        inline for (0..4) |column| {
            self.getColumnWord(column).* ^= other.getColumnWordValue(column);
        }
    }
    pub fn mulVector(self: Self, vector: ColumnVector) ColumnVector {
        var result: ColumnVector = undefined;
        inline for (0..4) |row| {
            result[row] = dot(self.getRowValue(row), vector);
        }
        return result;
    }
};

fn dot(vec0: [4]u8, vec1: [4]u8) u8 {
    var result: u8 = 0;
    inline for (0..4) |x| {
        result ^= simpleGmul(vec1[x], vec0[x]);
    }
    return result;
}

// Proper implementation of GF(2^8) multiplication
// Taken from Zig standard library
// MIT licence
// This function belongs to Zig Software Foundation
fn gmul(f: u8, s: u8) u8 {
    @setEvalBranchQuota(30000);

    var i: u8 = f;
    var j: u9 = s;
    var r: u9 = 0;

    while (i > 0) : (i >>= 1) {
        if (i & 1 != 0) {
            r ^= j;
        }

        j *= 2;
        if (j & 0x100 != 0) {
            j ^= @as(u9, 0x11B);
        }
    }

    return @as(u8, @truncate(r));
}

// Fast implementation of GF(2^8) for our use case
fn simpleGmul(f: u8, s: u8) u8 {
    if (s == 1) {
        return f;
    }
    if (s > 3) {
        return gmul(f, s);
    }
    var mul: u9 = @as(u9, f) << 1;
    if (mul >= 0x100) {
        mul ^= 0x11B;
    }
    if (s == 3) {
        mul ^= f;
    }
    return @truncate(mul);
}

const sbox: [256]u8 = .{
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
};

const inv_sbox: [256]u8 = .{
    0x52, 0x09, 0x6a, 0xd5, 0x30, 0x36, 0xa5, 0x38, 0xbf, 0x40, 0xa3, 0x9e, 0x81, 0xf3, 0xd7, 0xfb,
    0x7c, 0xe3, 0x39, 0x82, 0x9b, 0x2f, 0xff, 0x87, 0x34, 0x8e, 0x43, 0x44, 0xc4, 0xde, 0xe9, 0xcb,
    0x54, 0x7b, 0x94, 0x32, 0xa6, 0xc2, 0x23, 0x3d, 0xee, 0x4c, 0x95, 0x0b, 0x42, 0xfa, 0xc3, 0x4e,
    0x08, 0x2e, 0xa1, 0x66, 0x28, 0xd9, 0x24, 0xb2, 0x76, 0x5b, 0xa2, 0x49, 0x6d, 0x8b, 0xd1, 0x25,
    0x72, 0xf8, 0xf6, 0x64, 0x86, 0x68, 0x98, 0x16, 0xd4, 0xa4, 0x5c, 0xcc, 0x5d, 0x65, 0xb6, 0x92,
    0x6c, 0x70, 0x48, 0x50, 0xfd, 0xed, 0xb9, 0xda, 0x5e, 0x15, 0x46, 0x57, 0xa7, 0x8d, 0x9d, 0x84,
    0x90, 0xd8, 0xab, 0x00, 0x8c, 0xbc, 0xd3, 0x0a, 0xf7, 0xe4, 0x58, 0x05, 0xb8, 0xb3, 0x45, 0x06,
    0xd0, 0x2c, 0x1e, 0x8f, 0xca, 0x3f, 0x0f, 0x02, 0xc1, 0xaf, 0xbd, 0x03, 0x01, 0x13, 0x8a, 0x6b,
    0x3a, 0x91, 0x11, 0x41, 0x4f, 0x67, 0xdc, 0xea, 0x97, 0xf2, 0xcf, 0xce, 0xf0, 0xb4, 0xe6, 0x73,
    0x96, 0xac, 0x74, 0x22, 0xe7, 0xad, 0x35, 0x85, 0xe2, 0xf9, 0x37, 0xe8, 0x1c, 0x75, 0xdf, 0x6e,
    0x47, 0xf1, 0x1a, 0x71, 0x1d, 0x29, 0xc5, 0x89, 0x6f, 0xb7, 0x62, 0x0e, 0xaa, 0x18, 0xbe, 0x1b,
    0xfc, 0x56, 0x3e, 0x4b, 0xc6, 0xd2, 0x79, 0x20, 0x9a, 0xdb, 0xc0, 0xfe, 0x78, 0xcd, 0x5a, 0xf4,
    0x1f, 0xdd, 0xa8, 0x33, 0x88, 0x07, 0xc7, 0x31, 0xb1, 0x12, 0x10, 0x59, 0x27, 0x80, 0xec, 0x5f,
    0x60, 0x51, 0x7f, 0xa9, 0x19, 0xb5, 0x4a, 0x0d, 0x2d, 0xe5, 0x7a, 0x9f, 0x93, 0xc9, 0x9c, 0xef,
    0xa0, 0xe0, 0x3b, 0x4d, 0xae, 0x2a, 0xf5, 0xb0, 0xc8, 0xeb, 0xbb, 0x3c, 0x83, 0x53, 0x99, 0x61,
    0x17, 0x2b, 0x04, 0x7e, 0xba, 0x77, 0xd6, 0x26, 0xe1, 0x69, 0x14, 0x63, 0x55, 0x21, 0x0c, 0x7d,
};

inline fn subBytes(data: *BlockMatrix) void {
    inline for (0..4) |x| {
        inline for (0..4) |y| {
            const value: *u8 = data.get(x, y);
            value.* = sbox[value.*];
        }
    }
}

inline fn invSubBytes(data: *BlockMatrix) void {
    inline for (0..4) |x| {
        inline for (0..4) |y| {
            const value: *u8 = data.get(x, y);
            value.* = inv_sbox[value.*];
        }
    }
}

inline fn shiftRows(data: *BlockMatrix) void {
    var result: BlockMatrix = .{};

    for (0..4) |x| {
        for (0..4) |y| {
            result.get(x, y).* = data.getValue((x + y) % 4, y);
        }
    }

    data.* = result;
}

inline fn invShiftRows(data: *BlockMatrix) void {
    var result: BlockMatrix = .{};

    for (0..4) |x| {
        for (0..4) |y| {
            result.get((x + y) % 4, y).* = data.getValue(x, y);
        }
    }

    data.* = result;
}

inline fn mixSingleColumn(data: *BlockMatrix, comptime column: u2) void {
    const mult_matrix: BlockMatrix = BlockMatrix.fromArray(.{
        .{2, 3, 1, 1},
        .{1, 2, 3, 1},
        .{1, 1, 2, 3},
        .{3, 1, 1, 2}
    });

    const c = data.getColumn(column);

    c.* = mult_matrix.mulVector(c.*);
}

inline fn invMixSingleColumn(data: *BlockMatrix, comptime column: u2) void {
    const mult_matrix: BlockMatrix = BlockMatrix.fromArray(.{
        .{0x0E, 0x0B, 0x0D, 0x09},
        .{0x09, 0x0E, 0x0B, 0x0D},
        .{0x0D, 0x09, 0x0E, 0x0B},
        .{0x0B, 0x0D, 0x09, 0x0E}
    });

    const c = data.getColumn(column);

    c.* = mult_matrix.mulVector(c.*);
}

inline fn mixColumns(data: *BlockMatrix) void {
    mixSingleColumn(data, 0);
    mixSingleColumn(data, 1);
    mixSingleColumn(data, 2);
    mixSingleColumn(data, 3);
}

inline fn invMixColumns(data: *BlockMatrix) void {
    invMixSingleColumn(data, 0);
    invMixSingleColumn(data, 1);
    invMixSingleColumn(data, 2);
    invMixSingleColumn(data, 3);
}

inline fn addRoundKey(data: *BlockMatrix, key: *const BlockMatrix) void {
    data.xorThis(key.*);
}

test "Aes-AddRoundKey" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0x32, 0x88, 0x31, 0xe0 },
        .{ 0x43, 0x5a, 0x31, 0x37 },
        .{ 0xf6, 0x30, 0x98, 0x07 },
        .{ 0xa8, 0x8d, 0xa2, 0x34 },
    });
    const round_key_block: BlockMatrix = .fromArray(.{
        .{ 0x2b, 0x28, 0xab, 0x09 },
        .{ 0x7e, 0xae, 0xf7, 0xcf },
        .{ 0x15, 0xd2, 0x15, 0x4f },
        .{ 0x16, 0xa6, 0x88, 0x3c },
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0x19, 0xa0, 0x9a, 0xe9 },
        .{ 0x3d, 0xf4, 0xc6, 0xf8 },
        .{ 0xe3, 0xe2, 0x8d, 0x48 },
        .{ 0xbe, 0x2b, 0x2a, 0x08 },
    });

    addRoundKey(&state_block, &round_key_block);

    try expectBlockByte(&state_block, expected_block.value);
}

test "Aes-SubBytes" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0x19, 0xa0, 0x9a, 0xe9 },
        .{ 0x3d, 0xf4, 0xc6, 0xf8 },
        .{ 0xe3, 0xe2, 0x8d, 0x48 },
        .{ 0xbe, 0x2b, 0x2a, 0x08 },
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0xd4, 0xe0, 0xb8, 0x1e },
        .{ 0x27, 0xbf, 0xb4, 0x41 },
        .{ 0x11, 0x98, 0x5d, 0x52 },
        .{ 0xae, 0xf1, 0xe5, 0x30 },
    });

    subBytes(&state_block);

    try expectBlockByte(&state_block, expected_block.value);
}

test "Aes-InvSubBytes" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0xd4, 0xe0, 0xb8, 0x1e },
        .{ 0x27, 0xbf, 0xb4, 0x41 },
        .{ 0x11, 0x98, 0x5d, 0x52 },
        .{ 0xae, 0xf1, 0xe5, 0x30 },
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0x19, 0xa0, 0x9a, 0xe9 },
        .{ 0x3d, 0xf4, 0xc6, 0xf8 },
        .{ 0xe3, 0xe2, 0x8d, 0x48 },
        .{ 0xbe, 0x2b, 0x2a, 0x08 },
    });

    invSubBytes(&state_block);

    try expectBlockByte(&state_block, expected_block.value);
}

test "Aes-ShiftRows" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0xd4, 0xe0, 0xb8, 0x1e },
        .{ 0x27, 0xbf, 0xb4, 0x41 },
        .{ 0x11, 0x98, 0x5d, 0x52 },
        .{ 0xae, 0xf1, 0xe5, 0x30 },
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0xD4, 0xE0, 0xB8, 0x1E },
        .{ 0xBF, 0xB4, 0x41, 0x27 },
        .{ 0x5D, 0x52, 0x11, 0x98 },
        .{ 0x30, 0xAE, 0xF1, 0xE5 }
    });

    shiftRows(&state_block);

    try expectBlockByte(&state_block, expected_block.value);
}

test "Aes-InvShiftRows" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0xD4, 0xE0, 0xB8, 0x1E },
        .{ 0xBF, 0xB4, 0x41, 0x27 },
        .{ 0x5D, 0x52, 0x11, 0x98 },
        .{ 0x30, 0xAE, 0xF1, 0xE5 }
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0xd4, 0xe0, 0xb8, 0x1e },
        .{ 0x27, 0xbf, 0xb4, 0x41 },
        .{ 0x11, 0x98, 0x5d, 0x52 },
        .{ 0xae, 0xf1, 0xe5, 0x30 },
    });

    invShiftRows(&state_block);

    try expectBlockByte(&state_block, expected_block.value);
}

test "Aes-MixColumns" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0xD4, 0xE0, 0xB8, 0x1E },
        .{ 0xBF, 0xB4, 0x41, 0x27 },
        .{ 0x5D, 0x52, 0x11, 0x98 },
        .{ 0x30, 0xAE, 0xF1, 0xE5 }
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0x04, 0xe0, 0x48, 0x28 },
        .{ 0x66, 0xcb, 0xf8, 0x06 },
        .{ 0x81, 0x19, 0xd3, 0x26 },
        .{ 0xe5, 0x9a, 0x7a, 0x4c },
    });

    mixColumns(&state_block);

    try expectBlockByte(&state_block, expected_block.value);
}

test "Aes-InvMixColumns" {
    var state_block: BlockMatrix = .fromArray(.{
        .{ 0x04, 0xe0, 0x48, 0x28 },
        .{ 0x66, 0xcb, 0xf8, 0x06 },
        .{ 0x81, 0x19, 0xd3, 0x26 },
        .{ 0xe5, 0x9a, 0x7a, 0x4c },
    });
    const expected_block: BlockMatrix = .fromArray(.{
        .{ 0xD4, 0xE0, 0xB8, 0x1E },
        .{ 0xBF, 0xB4, 0x41, 0x27 },
        .{ 0x5D, 0x52, 0x11, 0x98 },
        .{ 0x30, 0xAE, 0xF1, 0xE5 }
    });

    invMixColumns(&state_block);

    try expectBlockByte(&state_block, expected_block.value);
}

fn rotWord(word: u32) u32 {
    return (word >> 8) | (word << 24);
}

fn wordSubWord(word: u32) u32 {
    var byte_array: [4]u8 = @bitCast(word);

    inline for (0..4) |x| {
        byte_array[x] = sbox[byte_array[x]];
    }

    return @bitCast(byte_array);
}

fn Aes(comptime key_size_bits: KeySize) type {
    return struct {
        const Self = @This();
        pub const key_size: usize = key_size_bits.toSize();
        const round_count: usize = key_size_bits.roundCount();
        key: [round_count+1]BlockMatrix,
        pub fn initEncryption(key: [key_size]u8) Self {
            return .{
                .key = Self.keyExpansion(key, false)
            };
        }
        pub fn initDecryption(key: [key_size]u8) Self {
            return .{
                .key = Self.keyExpansion(key, true)
            };
        }
        inline fn keyExpansion(key: [key_size]u8, comptime decryption: bool) [round_count+1]BlockMatrix {
            const rcon: [11]u32 = .{
                0x00,
                0x01,
                0x02,
                0x04,
                0x08,
                0x10,
                0x20,
                0x40,
                0x80,
                0x1B,
                0x36,
            };

            const word_size: usize = 4;
            const word_key_size: usize = key_size/word_size;
            const word_block_size: usize = block_size/word_size;

            const key_as_word: *const [word_key_size]u32 = @alignCast(@ptrCast(&key));

            var w: [(round_count+1)*word_block_size]u32 align(64) = undefined;
            @memcpy(w[0..word_key_size], key_as_word[0..]);

            inline for (word_key_size..(round_count+1)*word_size) |r| {
                var tmp = w[r-1];
                if (r % word_key_size == 0) {
                    tmp = wordSubWord(rotWord(tmp)) ^ rcon[r/word_key_size];

                }
                else if (word_key_size > 6 and r % word_key_size == 4) {
                    tmp = wordSubWord(tmp);
                }
                w[r] = w[r-word_key_size] ^ tmp;
            }

            if (decryption) {
                const w_as_block: []BlockMatrix align(64) = @ptrCast(w[0..]);
                inline for (1..round_count) |r| {
                    invMixColumns(&w_as_block[r]);
                }
            }

            return bitCastTo([round_count+1]BlockMatrix, w);
        }
        fn internalEncrypt(self: *const Self, block: *BlockMatrix) void {
            addRoundKey(block, &self.key[0]);
            inline for (1..round_count) |r| {
                subBytes(block);
                shiftRows(block);
                mixColumns(block);
                addRoundKey(block, &self.key[r]);
            }
            subBytes(block);
            shiftRows(block);
            addRoundKey(block, &self.key[round_count]);
        }
        pub inline fn encryptTo(self: *const Self, dest: *[block_size]u8, src: *const [block_size]u8) void {
            dest.* = src.*;

            self.encryptBlock(dest);
        }
        pub inline fn encryptBlock(self: *const Self, block: *[block_size]u8) void {
            self.internalEncrypt(@alignCast(@ptrCast(block)));
        }
        pub inline fn encryptInteger(self: *const Self, int: *u128) void {
            self.internalEncrypt(@alignCast(@ptrCast(int)));
        }
        pub fn encryptArray(self: *const Self, arr: []u8) void {
            if (arr.len % block_size != 0) {
                unreachable;
            }

            const block_arr: []BlockMatrix = @alignCast(@ptrCast(arr));
            for (0..block_arr.len) |x| {
                self.internalEncrypt(&block_arr[x]);
            }
        }
        pub fn encryptAlloc(self: *const Self, arena: Allocator, input: []const u8) Allocator.Error![]u8 {
            const allocation_size = blk: {
                if (input.len == 0) {
                    break :blk block_size;
                }
                if (input.len % block_size == 0) {
                    break :blk input.len;
                }
                break :blk block_size + input.len - (input.len % block_size);
            };

            const arr: []u8 = try arena.alloc(u8, allocation_size);
            const block_arr: []BlockMatrix = @alignCast(@ptrCast(arr));

            @memcpy(arr[0..input.len], input);
            if (allocation_size != input.len) {
                @memset(arr[input.len..], 0);
            }

            for (0..block_arr.len) |x| {
                self.internalEncrypt(&block_arr[x]);
            }

            return arr;
        }
        fn internalDecrypt(self: *const Self, block: *BlockMatrix) void {
            addRoundKey(block, &self.key[round_count]);
            inline for (1..round_count) |rev| {
                const r = round_count - rev;
                invSubBytes(block);
                invShiftRows(block);
                invMixColumns(block);
                addRoundKey(block, &self.key[r]);
            }
            invSubBytes(block);
            invShiftRows(block);
            addRoundKey(block, &self.key[0]);
        }
        pub inline fn decryptTo(self: *const Self, dest: *[block_size]u8, src: *const [block_size]u8) void {
            dest.* = src.*;

            self.decryptBlock(dest);
        }
        pub inline fn decryptBlock(self: *const Self, block: *[block_size]u8) void {
            self.internalDencrypt(@alignCast(@ptrCast(block)));
        }
        pub inline fn decryptInteger(self: *const Self, int: *u128) void {
            self.internalDencrypt(@alignCast(@ptrCast(int)));
        }
        pub fn decryptArray(self: *const Self, arr: []u8) void {
            if (arr.len % block_size != 0) {
                unreachable;
            }

            const block_arr: []BlockMatrix = @alignCast(@ptrCast(arr));
            for (0..block_arr.len) |x| {
                self.internalDecrypt(&block_arr[x]);
            }
        }
        pub fn decryptAlloc(self: *const Self, arena: Allocator, output: []const u8) Allocator.Error![]u8 {
            const allocation_size = blk: {
                if (output.len == 0) {
                    break :blk block_size;
                }
                if (output.len % block_size == 0) {
                    break :blk output.len;
                }
                break :blk block_size + output.len - (output.len % block_size);
            };

            const arr: []u8 = try arena.alloc(u8, allocation_size);
            const block_arr: []BlockMatrix = @alignCast(@ptrCast(arr));

            for (0..block_arr.len) |x| {
                self.internalDecrypt(&block_arr[x]);
            }

            return arr;
        }
    };
}

pub const Aes128 = Aes(.@"128");
pub const Aes192 = Aes(.@"192");
pub const Aes256 = Aes(.@"256");

inline fn bytesToWord(comptime bytes: [4]u8) u32 {
    return @bitCast(bytes);
}

// Uses so much stack, maybe switch to threadlocal storage or heap
// Testing Tools

const builtin = @import("builtin");

fn expectByte(block: [block_size]u8, expected: [block_size]u8) !void {
    std.testing.expect(std.mem.eql(u8, block[0..], expected[0..])) catch |err| {
        std.debug.print("Block = {any}\nExpected = {any}\n", .{block[0..], expected[0..]});
        return err;
    };
}

fn expectBlock(block: *const BlockMatrix, expected: [block_size/4]u32) !void {
    try expectBlockArray(block, @bitCast(expected));
}

fn expectBlockByte(block: *const BlockMatrix, expected: [block_size]u8) !void {
    try expectBlock(block, @bitCast(expected));
}

fn expectBlockArray(block: *const BlockMatrix, expected: [4][4]u8) !void {
    const linear_block: [16]u8 = block.value;
    const linear_expected: [16]u8 = @bitCast(expected);

    std.testing.expect(std.mem.eql(u8, linear_block[0..], linear_expected[0..])) catch |err| {
        std.debug.print("Block = {any}\nExpected = {any}\n", .{block.value, expected});
        return err;
    };
}

fn expectRoundByte(round: usize, operation: []const u8, block: [block_size]u8, expected: [block_size]u8) !void {
    expectByte(block, expected) catch |err| {
        std.debug.print("Round = {}\nOperation = {s}\n", .{round, operation});
        return err;
    };
}

fn expectRoundBlock(round: usize, operation: []const u8, block: *const BlockMatrix, expected: [block_size/32]u32) !void {
    expectBlock(block, expected) catch |err| {
        std.debug.print("Round = {}\nOperation = {s}\n", .{round, operation});
        return err;
    };
}

fn expectRoundWord(round: usize, operation: []const u8, word: u32, expected: u32) !void {
    std.testing.expectEqual(expected, word) catch |err| {
        std.debug.print("Word = {}\nExpected = {}\n", .{word, expected});
        std.debug.print("Round = {}\nOperation = {s}\n", .{round, operation});
        return err;
    };
}

test "bitCastTo Checks" {
    try std.testing.expect(bitCastTo(u8, @as(u16, 0xFF0A)) == 0x0A);
    try std.testing.expect(bitCastTo(i16, @as(u16, 0xFFFF)) == -1);
}

test "AES256 (Encryption)" {
    const key = [_]u8{
        0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f,
        0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e, 0x1f,
    };
    const in = [_]u8{ 0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff };
    const exp_out = [_]u8{ 0x8e, 0xa2, 0xb7, 0xca, 0x51, 0x67, 0x45, 0xbf, 0xea, 0xfc, 0x49, 0x90, 0x4b, 0x49, 0x60, 0x89 };

    var out: [exp_out.len]u8 = undefined;
    var chiper = Aes256.initEncryption(key);
    chiper.encryptTo(out[0..], in[0..]);

    try expectByte(out, exp_out);
}

test "AES128 (Key Expansion)" {
    const key = [_]u8{ 0x2b, 0x7e, 0x15, 0x16, 0x28, 0xae, 0xd2, 0xa6, 0xab, 0xf7, 0x15, 0x88, 0x09, 0xcf, 0x4f, 0x3c };
    const exp_enc = [_]*const [32:0]u8{
        "2b7e151628aed2a6abf7158809cf4f3c", "a0fafe1788542cb123a339392a6c7605", "f2c295f27a96b9435935807a7359f67f", "3d80477d4716fe3e1e237e446d7a883b", "ef44a541a8525b7fb671253bdb0bad00", "d4d1c6f87c839d87caf2b8bc11f915bc", "6d88a37a110b3efddbf98641ca0093fd", "4e54f70e5f5fc9f384a64fb24ea6dc4f", "ead27321b58dbad2312bf5607f8d292f", "ac7766f319fadc2128d12941575c006e", "d014f9a8c9ee2589e13f0cc8b6630ca6",
    };

    const chiper = Aes128.initEncryption(key);
    var exp: [16]u8 = undefined;

    for (0..chiper.key.len) |x| {
        _ = try std.fmt.hexToBytes(&exp, exp_enc[x]);
        try expectRoundByte(x, "KeyExpansion-128", chiper.key[x].value, exp);
    }
}

test "AES256 (Key Expansion)" {
    const key = [_]u8{
        0x60, 0x3d, 0xeb, 0x10,
        0x15, 0xca, 0x71, 0xbe,
        0x2b, 0x73, 0xae, 0xf0,
        0x85, 0x7d, 0x77, 0x81,
        0x1f, 0x35, 0x2c, 0x07,
        0x3b, 0x61, 0x08, 0xd7,
        0x2d, 0x98, 0x10, 0xa3,
        0x09, 0x14, 0xdf, 0xf4,
    };
    const exp_enc = [_]*const [32:0]u8{
        "603deb1015ca71be2b73aef0857d7781", "1f352c073b6108d72d9810a30914dff4", "9ba354118e6925afa51a8b5f2067fcde",
        "a8b09c1a93d194cdbe49846eb75d5b9a", "d59aecb85bf3c917fee94248de8ebe96", "b5a9328a2678a647983122292f6c79b3",
        "812c81addadf48ba24360af2fab8b464", "98c5bfc9bebd198e268c3ba709e04214", "68007bacb2df331696e939e46c518d80",
        "c814e20476a9fb8a5025c02d59c58239", "de1369676ccc5a71fa2563959674ee15", "5886ca5d2e2f31d77e0af1fa27cf73c3",
        "749c47ab18501ddae2757e4f7401905a", "cafaaae3e4d59b349adf6acebd10190d", "fe4890d1e6188d0b046df344706c631e",
    };
    const chiper = Aes256.initEncryption(key);
    var exp: [16]u8 = undefined;

    for (0..chiper.key.len) |x| {
        _ = try std.fmt.hexToBytes(&exp, exp_enc[x]);
        try expectRoundByte(x, "KeyExpansion-256", chiper.key[x].value, exp);
    }
}

test "AES256 Encrpyt-Decrypt" {
    const key = [_]u8{
        0x60, 0x3d, 0xeb, 0x10,
        0x15, 0xca, 0x71, 0xbe,
        0x2b, 0x73, 0xae, 0xf0,
        0x85, 0x7d, 0x77, 0x81,
        0x1f, 0x35, 0x2c, 0x07,
        0x3b, 0x61, 0x08, 0xd7,
        0x2d, 0x98, 0x10, 0xa3,
        0x09, 0x14, 0xdf, 0xf4,
    };

    const plaintext = "Hello!";

    const encrpytor = Aes256.initEncryption(key);
    const dencrpytor = Aes256.initDecryption(key);

    const encrypted = try encrpytor.encryptAlloc(std.testing.allocator, plaintext);
    defer std.testing.allocator.free(encrypted);

    dencrpytor.decryptArray(encrypted);

    try std.testing.expectEqualSlices(u8, plaintext, encrypted[0..plaintext.len]);
}
