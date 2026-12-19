const libcaesar = @import("libcaesar");

const aes = libcaesar.aes;

const Aes128 = aes.Aes128;
const Aes192 = aes.Aes192;
const Aes256 = aes.Aes256;

pub export fn aes128_init_enc(chiper: *Aes128, key: *const [Aes128.key_size]u8) callconv(.c) void {
    chiper.* = .initEncryption(key.*);
}

pub export fn aes192_init_enc(chiper: *Aes192, key: *const [Aes192.key_size]u8) callconv(.c) void {
    chiper.* = .initEncryption(key.*);
}

pub export fn aes256_init_enc(chiper: *Aes256, key: *const [Aes256.key_size]u8) callconv(.c) void {
    chiper.* = .initEncryption(key.*);
}


pub export fn aes128_init_dec(chiper: *Aes128, key: *const [Aes128.key_size]u8) callconv(.c) void {
    chiper.* = .initDecryption(key.*);
}

pub export fn aes192_init_dec(chiper: *Aes192, key: *const [Aes192.key_size]u8) callconv(.c) void {
    chiper.* = .initDecryption(key.*);
}

pub export fn aes256_init_dec(chiper: *Aes256, key: *const [Aes256.key_size]u8) callconv(.c) void {
    chiper.* = .initDecryption(key.*);
}


pub export fn aes128_encrypt_block(chiper: *const Aes128, block: *[aes.block_size]u8) void {
    chiper.encryptBlock(block);
}

pub export fn aes192_encrypt_block(chiper: *const Aes192, block: *[aes.block_size]u8) void {
    chiper.encryptBlock(block);
}

pub export fn aes256_encrypt_block(chiper: *const Aes256, block: *[aes.block_size]u8) void {
    chiper.encryptBlock(block);
}


pub export fn aes128_decrypt_block(chiper: *const Aes128, block: *[aes.block_size]u8) void {
    chiper.decryptBlock(block);
}

pub export fn aes192_decrypt_block(chiper: *const Aes192, block: *[aes.block_size]u8) void {
    chiper.decryptBlock(block);
}

pub export fn aes256_decrypt_block(chiper: *const Aes256, block: *[aes.block_size]u8) void {
    chiper.decryptBlock(block);
}

