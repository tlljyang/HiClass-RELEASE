/*
 * Crypto.h
 * AES-256-GCM encryption with SHA-256 key derivation (OpenSSL EVP)
 * 李珺阳 26/5/14
 */
#pragma once
#include <string>
#include <vector>
#include <cstdint>
#include <cstring>
#include <openssl/evp.h>
#include <openssl/rand.h>

namespace Crypto {

static const uint8_t SBOX[256] = {
    0x63,0x7C,0x77,0x7B,0xF2,0x6B,0x6F,0xC5,0x30,0x01,0x67,0x2B,0xFE,0xD7,0xAB,0x76,
    0xCA,0x82,0xC9,0x7D,0xFA,0x59,0x47,0xF0,0xAD,0xD4,0xA2,0xAF,0x9C,0xA4,0x72,0xC0,
    0xB7,0xFD,0x93,0x26,0x36,0x3F,0xF7,0xCC,0x34,0xA5,0xE5,0xF1,0x71,0xD8,0x31,0x15,
    0x04,0xC7,0x23,0xC3,0x18,0x96,0x05,0x9A,0x07,0x12,0x80,0xE2,0xEB,0x27,0xB2,0x75,
    0x09,0x83,0x2C,0x1A,0x1B,0x6E,0x5A,0xA0,0x52,0x3B,0xD6,0xB3,0x29,0xE3,0x2F,0x84,
    0x53,0xD1,0x00,0xED,0x20,0xFC,0xB1,0x5B,0x6A,0xCB,0xBE,0x39,0x4A,0x4C,0x58,0xCF,
    0xD0,0xEF,0xAA,0xFB,0x43,0x4D,0x33,0x85,0x45,0xF9,0x02,0x7F,0x50,0x3C,0x9F,0xA8,
    0x51,0xA3,0x40,0x8F,0x92,0x9D,0x38,0xF5,0xBC,0xB6,0xDA,0x21,0x10,0xFF,0xF3,0xD2,
    0xCD,0x0C,0x13,0xEC,0x5F,0x97,0x44,0x17,0xC4,0xA7,0x7E,0x3D,0x64,0x5D,0x19,0x73,
    0x60,0x81,0x4F,0xDC,0x22,0x2A,0x90,0x88,0x46,0xEE,0xB8,0x14,0xDE,0x5E,0x0B,0xDB,
    0xE0,0x32,0x3A,0x0A,0x49,0x06,0x24,0x5C,0xC2,0xD3,0xAC,0x62,0x91,0x95,0xE4,0x79,
    0xE7,0xC8,0x37,0x6D,0x8D,0xD5,0x4E,0xA9,0x6C,0x56,0xF4,0xEA,0x65,0x7A,0xAE,0x08,
    0xBA,0x78,0x25,0x2E,0x1C,0xA6,0xB4,0xC6,0xE8,0xDD,0x74,0x1F,0x4B,0xBD,0x8B,0x8A,
    0x70,0x3E,0xB5,0x66,0x48,0x03,0xF6,0x0E,0x61,0x35,0x57,0xB9,0x86,0xC1,0x1D,0x9E,
    0xE1,0xF8,0x98,0x11,0x69,0xD9,0x8E,0x94,0x9B,0x1E,0x87,0xE9,0xCE,0x55,0x28,0xDF,
    0x8C,0xA1,0x89,0x0D,0xBF,0xE6,0x42,0x68,0x41,0x99,0x2D,0x0F,0xB0,0x54,0xBB,0x16
};

static const uint8_t RCON[10] = {
    0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1B, 0x36
};

inline std::string toBase64(const std::vector<uint8_t>& data) {
    static const char table[] =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string result;
    result.reserve(((data.size() + 2) / 3) * 4);
    size_t i = 0;
    for (; i + 2 < data.size(); i += 3) {
        uint32_t n = ((uint32_t)data[i] << 16) | ((uint32_t)data[i+1] << 8) | data[i+2];
        result.push_back(table[(n >> 18) & 0x3F]);
        result.push_back(table[(n >> 12) & 0x3F]);
        result.push_back(table[(n >> 6) & 0x3F]);
        result.push_back(table[n & 0x3F]);
    }
    if (i < data.size()) {
        uint32_t n = (uint32_t)data[i] << 16;
        if (i + 1 < data.size()) n |= (uint32_t)data[i+1] << 8;
        result.push_back(table[(n >> 18) & 0x3F]);
        result.push_back(table[(n >> 12) & 0x3F]);
        result.push_back((i + 1 < data.size()) ? table[(n >> 6) & 0x3F] : '=');
        result.push_back('=');
    }
    return result;
}

inline std::vector<uint8_t> fromBase64(const std::string& input) {
    static const int8_t lut[256] = {
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,62,-1,-1,-1,63,
        52,53,54,55,56,57,58,59,60,61,-1,-1,-1,-1,-1,-1,
        -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10,11,12,13,14,
        15,16,17,18,19,20,21,22,23,24,25,-1,-1,-1,-1,-1,
        -1,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,
        41,42,43,44,45,46,47,48,49,50,51,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
    };
    std::vector<uint8_t> result;
    result.reserve((input.size() / 4) * 3);
    int val = 0, bits = -8;
    for (unsigned char c : input) {
        if (lut[c] == -1) break;
        val = (val << 6) | lut[c];
        bits += 6;
        if (bits >= 0) {
            result.push_back(static_cast<uint8_t>((val >> bits) & 0xFF));
            bits -= 8;
        }
    }
    return result;
}

inline std::vector<uint8_t> deriveKey(const std::string& passphrase) {
    static const unsigned char salt[] = "DCN2026SALT";
    static const int iterations = 310000;
    std::vector<uint8_t> key(32);
    PKCS5_PBKDF2_HMAC(passphrase.c_str(), (int)passphrase.size(),
                       salt, (int)sizeof(salt) - 1,
                       iterations, EVP_sha256(), 32, key.data());
    return key;
}

inline std::string encrypt(const std::string& plaintext, const std::string& passphrase = "DCN2026SECURE") {
    auto key = deriveKey(passphrase);

    uint8_t nonce[12];
    RAND_bytes(nonce, sizeof(nonce));

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    EVP_EncryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr, nullptr, nullptr);
    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_IVLEN, 12, nullptr);
    EVP_EncryptInit_ex(ctx, nullptr, nullptr, key.data(), nonce);

    std::vector<uint8_t> plainBytes(plaintext.begin(), plaintext.end());
    std::vector<uint8_t> cipher(plainBytes.size() + 16);
    int outlen = 0;
    EVP_EncryptUpdate(ctx, cipher.data(), &outlen, plainBytes.data(), (int)plainBytes.size());
    int finallen = 0;
    EVP_EncryptFinal_ex(ctx, cipher.data() + outlen, &finallen);
    int ctLen = outlen + finallen;

    uint8_t tag[16];
    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_GET_TAG, 16, tag);
    EVP_CIPHER_CTX_free(ctx);

    std::vector<uint8_t> output;
    output.reserve(12 + ctLen + 16);
    output.insert(output.end(), nonce, nonce + 12);
    output.insert(output.end(), cipher.begin(), cipher.begin() + ctLen);
    output.insert(output.end(), tag, tag + 16);

    return toBase64(output);
}

inline std::string decrypt(const std::string& ciphertext, const std::string& passphrase = "DCN2026SECURE") {
    std::vector<uint8_t> raw = fromBase64(ciphertext);
    if (raw.size() < 28) return "";

    auto key = deriveKey(passphrase);

    const uint8_t* nonce = raw.data();
    size_t ctLen = raw.size() - 12 - 16;
    const uint8_t* ct = raw.data() + 12;
    uint8_t tag[16];
    memcpy(tag, raw.data() + raw.size() - 16, 16);

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    EVP_DecryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr, nullptr, nullptr);
    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_IVLEN, 12, nullptr);
    EVP_DecryptInit_ex(ctx, nullptr, nullptr, key.data(), nonce);

    std::vector<uint8_t> plain(ctLen);
    int outlen = 0;
    EVP_DecryptUpdate(ctx, plain.data(), &outlen, ct, (int)ctLen);

    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_TAG, 16, tag);

    int finallen = 0;
    if (EVP_DecryptFinal_ex(ctx, plain.data() + outlen, &finallen) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        return "";
    }

    EVP_CIPHER_CTX_free(ctx);
    return std::string(plain.begin(), plain.begin() + outlen + finallen);
}

inline std::vector<uint8_t> encryptRaw(const std::vector<uint8_t>& plaintext, const std::string& passphrase = "DCN2026SECURE") {
    auto key = deriveKey(passphrase);
    uint8_t nonce[12];
    RAND_bytes(nonce, sizeof(nonce));

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    EVP_EncryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr, nullptr, nullptr);
    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_IVLEN, 12, nullptr);
    EVP_EncryptInit_ex(ctx, nullptr, nullptr, key.data(), nonce);

    std::vector<uint8_t> cipher(plaintext.size() + 16);
    int outlen = 0;
    EVP_EncryptUpdate(ctx, cipher.data(), &outlen, plaintext.data(), (int)plaintext.size());
    int finallen = 0;
    EVP_EncryptFinal_ex(ctx, cipher.data() + outlen, &finallen);
    int ctLen = outlen + finallen;

    uint8_t tag[16];
    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_GET_TAG, 16, tag);
    EVP_CIPHER_CTX_free(ctx);

    std::vector<uint8_t> output;
    output.reserve(12 + ctLen + 16);
    output.insert(output.end(), nonce, nonce + 12);
    output.insert(output.end(), cipher.begin(), cipher.begin() + ctLen);
    output.insert(output.end(), tag, tag + 16);
    return output;
}

inline std::vector<uint8_t> decryptRaw(const std::vector<uint8_t>& ciphertext, const std::string& passphrase = "DCN2026SECURE") {
    if (ciphertext.size() < 28) return {};
    auto key = deriveKey(passphrase);

    const uint8_t* nonce = ciphertext.data();
    size_t ctLen = ciphertext.size() - 12 - 16;
    const uint8_t* ct = ciphertext.data() + 12;
    uint8_t tag[16];
    memcpy(tag, ciphertext.data() + ciphertext.size() - 16, 16);

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    EVP_DecryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr, nullptr, nullptr);
    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_IVLEN, 12, nullptr);
    EVP_DecryptInit_ex(ctx, nullptr, nullptr, key.data(), nonce);

    std::vector<uint8_t> plain(ctLen);
    int outlen = 0;
    EVP_DecryptUpdate(ctx, plain.data(), &outlen, ct, (int)ctLen);

    EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_TAG, 16, tag);
    int finallen = 0;
    if (EVP_DecryptFinal_ex(ctx, plain.data() + outlen, &finallen) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        return {};
    }
    EVP_CIPHER_CTX_free(ctx);
    plain.resize(outlen + finallen);
    return plain;
}

inline std::string simpleHash(const std::string& input) {
    uint8_t state[16] = {0};
    for (size_t i = 0; i < input.size(); i++) {
        state[i % 16] ^= static_cast<uint8_t>(input[i]);
        state[i % 16] = SBOX[state[i % 16]];
    }
    for (int round = 0; round < 64; round++) {
        for (int i = 0; i < 16; i++)
            state[i] = SBOX[state[i]];
        state[0] ^= RCON[round % 10];
        for (int i = 1; i < 16; i++)
            state[i] ^= state[i - 1];
    }
    char buf[33];
    for (int i = 0; i < 16; i++)
        sprintf(buf + i * 2, "%02X", state[i]);
    return std::string(buf, 32);
}

}
