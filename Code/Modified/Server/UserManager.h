/*
 * UserManager.h
 * 用户管理类 - Argon2id 密码哈希
 * 26/5/6
*/
#pragma once
#include <string>
#include <vector>
#include <mutex>

struct pg_conn;
typedef pg_conn PGconn;

struct UserRecord {
    std::string username;
    std::string passwordHash;
    std::string role;
    bool enabled = true;
};

class UserManager {
public:
    UserManager(const std::string& host, int port,
                const std::string& user, const std::string& password,
                const std::string& dbname);
    ~UserManager();

    bool init();

    enum class AuthResult { SUCCESS, INVALID_PASSWORD, USER_NOT_FOUND, USER_DISABLED };
    AuthResult authenticate(const std::string& username, const std::string& password);

    std::string getRole(const std::string& username);
    bool userExists(const std::string& username);

    bool updatePassword(const std::string& username, const std::string& newPassword);
    bool updateUsername(const std::string& oldUsername, const std::string& newUsername);
    std::vector<UserRecord> listUsers();
    bool createUser(const std::string& username, const std::string& password, const std::string& role);
    bool updateUser(const std::string& oldUsername, const std::string& newUsername,
                    const std::string& newPassword, const std::string& newRole);
    bool updateRole(const std::string& username, const std::string& newRole);

    bool disableUser(const std::string& username);
    bool enableUser(const std::string& username);
    bool deleteUser(const std::string& username);
    bool isDisabled(const std::string& username);
    bool isEnabled(const std::string& username);

    static std::string hashPassword(const std::string& password);
    static bool verifyPassword(const std::string& encodedHash, const std::string& password);

private:
    std::string connInfo_;
    PGconn* conn_;
    std::mutex mtx_;

    bool ensureConnection();
};
