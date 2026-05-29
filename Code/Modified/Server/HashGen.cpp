#include <iostream>
#include <string>
#include <cstdint>
#include <cstring>
#include <argon2.h>
#include <openssl/rand.h>

int main() {
    std::cout << "=== Password Hash Generator (Argon2id) ===" << std::endl;
    std::cout << "Parameters: m=65536, t=3, p=4, hash_len=32, salt_len=16" << std::endl;
    std::cout << "Enter password to hash (empty to exit):" << std::endl;
    while (true) {
        std::cout << "> ";
        std::string input;
        std::getline(std::cin, input);
        if (input.empty()) break;

        uint8_t salt[16];
        RAND_bytes(salt, sizeof(salt));

        size_t encoded_len = argon2_encodedlen(3, 65536, 4, 16, 32, Argon2_id);
        std::string encoded(encoded_len, '\0');

        int rc = argon2id_hash_encoded(3, 65536, 4,
                                        input.c_str(), input.size(),
                                        salt, sizeof(salt),
                                        32,
                                        &encoded[0], encoded_len);
        if (rc != ARGON2_OK) {
            std::cerr << "Error: " << argon2_error_message(rc) << std::endl;
            continue;
        }

        while (!encoded.empty() && encoded.back() == '\0')
            encoded.pop_back();

        std::cout << "Hash: " << encoded << std::endl;

        int vrc = argon2id_verify(encoded.c_str(), input.c_str(), input.size());
        std::cout << "Verify: " << (vrc == ARGON2_OK ? "OK" : "FAILED") << std::endl;
    }
    return 0;
}
