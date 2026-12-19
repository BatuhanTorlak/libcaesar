#if !defined(__LIBCAESAR_H)
#define __LIBCAESAR_H

#if defined(__cplusplus)
extern "C" {
#endif

#include <stddef.h>
#include <stdint.h>

#define AES128_KEY_SIZE ((size_t)16)
#define AES192_KEY_SIZE ((size_t)24)
#define AES256_KEY_SIZE ((size_t)32)

#define AES128_ROUND_COUNT ((size_t)10)
#define AES192_ROUND_COUNT ((size_t)12)
#define AES256_ROUND_COUNT ((size_t)14)

#define AES_BLOCK_SIZE ((size_t)16)

struct aes128_t {
    uint8_t expended_key[(AES128_ROUND_COUNT+1)*AES_BLOCK_SIZE];
};

struct aes192_t {
    uint8_t expended_key[(AES192_ROUND_COUNT+1)*AES_BLOCK_SIZE];
};

struct aes256_t {
    uint8_t expended_key[(AES256_ROUND_COUNT+1)*AES_BLOCK_SIZE];
};

typedef uint8_t aes_key128_t[AES128_KEY_SIZE];
typedef uint8_t aes_key192_t[AES192_KEY_SIZE];
typedef uint8_t aes_key256_t[AES256_KEY_SIZE];

typedef uint8_t aes_block_t[AES_BLOCK_SIZE];

extern void aes128_init_enc(struct aes128_t *aes, const aes_key128_t *key);
extern void aes192_init_enc(struct aes192_t *aes, const aes_key192_t *key);
extern void aes256_init_enc(struct aes256_t *aes, const aes_key256_t *key);

extern void aes128_init_dec(struct aes128_t *aes, const aes_key128_t *key);
extern void aes192_init_dec(struct aes192_t *aes, const aes_key192_t *key);
extern void aes256_init_dec(struct aes256_t *aes, const aes_key256_t *key);

extern void aes128_encrypt_block(const struct aes128_t *aes, aes_block_t *block);
extern void aes192_encrypt_block(const struct aes192_t *aes, aes_block_t *block);
extern void aes256_encrypt_block(const struct aes256_t *aes, aes_block_t *block);

extern void aes128_decrypt_block(const struct aes128_t *aes, aes_block_t *block);
extern void aes192_decrypt_block(const struct aes192_t *aes, aes_block_t *block);
extern void aes256_decrypt_block(const struct aes256_t *aes, aes_block_t *block);

#if defined(__cplusplus)
}
#endif

#endif
