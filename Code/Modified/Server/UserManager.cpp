#include "UserManager.h"
#include "Crypto.h"
#include "Logger.h"
#include <argon2.h>
#include <libpq-fe.h>

UserManager::UserManager(const std::string& host, int port,
                         const std::string& user, const std::string& password,
                         const std::string& dbname)
    : conn_(nullptr) {
    connInfo_ = "host=" + host + " port=" + std::to_string(port) +
                " user=" + user + " password=" + password +
                " dbname=" + dbname + " connect_timeout=10";
}

UserManager::~UserManager() {
    if (conn_) {
        PQfinish(conn_);
        conn_ = nullptr;
    }
}

bool UserManager::ensureConnection() {
    if (conn_ && PQstatus(conn_) == CONNECTION_OK) return true;
    if (conn_) PQfinish(conn_);
    conn_ = PQconnectdb(connInfo_.c_str());
    if (PQstatus(conn_) != CONNECTION_OK) {
        Logger::instance().error(std::string("UserManager PostgreSQL connection failed: ") + PQerrorMessage(conn_));
        PQfinish(conn_);
        conn_ = nullptr;
        return false;
    }
    return true;
}

std::string UserManager::hashPassword(const std::string& password) {
    uint8_t salt[16];
    RAND_bytes(salt, sizeof(salt));

    size_t encoded_len = argon2_encodedlen(3, 65536, 4, 16, 32, Argon2_id);
    std::string encoded(encoded_len, '\0');

    int rc = argon2id_hash_encoded(3, 65536, 4,
                                    password.c_str(), password.size(),
                                    salt, sizeof(salt),
                                    32,
                                    &encoded[0], encoded_len);
    if (rc != ARGON2_OK) {
        Logger::instance().error(std::string("Argon2id hash failed: ") + argon2_error_message(rc));
        return "";
    }

    while (!encoded.empty() && encoded.back() == '\0')
        encoded.pop_back();

    return encoded;
}

bool UserManager::verifyPassword(const std::string& encodedHash, const std::string& password) {
    int rc = argon2id_verify(encodedHash.c_str(), password.c_str(), password.size());
    return rc == ARGON2_OK;
}

bool UserManager::init() {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    PGresult* colRes = PQexec(conn_, "SELECT column_name FROM information_schema.columns WHERE table_name='users' AND column_name='enabled';");
    bool hasEnabledCol = (PQresultStatus(colRes) == PGRES_TUPLES_OK && PQntuples(colRes) > 0);
    PQclear(colRes);

    if (!hasEnabledCol) {
        PGresult* alterRes = PQexec(conn_, "ALTER TABLE users ADD COLUMN enabled BOOLEAN NOT NULL DEFAULT TRUE;");
        if (PQresultStatus(alterRes) != PGRES_COMMAND_OK) {
            Logger::instance().error("Failed to add enabled column: " + std::string(PQerrorMessage(conn_)));
        } else {
            Logger::instance().info("Added 'enabled' column to users table");
        }
        PQclear(alterRes);
    }

    PGresult* res = PQexec(conn_, "SELECT COUNT(*) FROM users;");
    int count = 0;
    if (PQresultStatus(res) == PGRES_TUPLES_OK && PQntuples(res) > 0) {
        count = atoi(PQgetvalue(res, 0, 0));
    }
    PQclear(res);

    Logger::instance().info("Database has " + std::to_string(count) + " users");
    return true;
}

UserManager::AuthResult UserManager::authenticate(const std::string& username, const std::string& password) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return AuthResult::USER_NOT_FOUND;

    const char* sql = "SELECT \"passwordHash\", enabled FROM users WHERE username=$1;";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    AuthResult result = AuthResult::USER_NOT_FOUND;
    if (PQresultStatus(res) == PGRES_TUPLES_OK && PQntuples(res) > 0) {
        std::string isEnabled = PQgetvalue(res, 0, 1);
        if (isEnabled == "f" || isEnabled == "0" || isEnabled == "false") {
            Logger::instance().warn("Login attempt for disabled user '" + username + "'");
            result = AuthResult::USER_DISABLED;
        } else {
            std::string storedHash = PQgetvalue(res, 0, 0);
            if (verifyPassword(storedHash, password)) {
                Logger::instance().info("User '" + username + "' authenticated successfully");
                result = AuthResult::SUCCESS;
            } else {
                Logger::instance().warn("Failed login attempt for user '" + username + "'");
                result = AuthResult::INVALID_PASSWORD;
            }
        }
    } else {
        Logger::instance().warn("Login attempt for unknown user '" + username + "'");
    }
    PQclear(res);
    return result;
}

std::string UserManager::getRole(const std::string& username) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return "student";

    const char* sql = "SELECT role FROM users WHERE username=$1;";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    std::string role = "student";
    if (PQresultStatus(res) == PGRES_TUPLES_OK && PQntuples(res) > 0) {
        role = PQgetvalue(res, 0, 0);
    }
    PQclear(res);
    return role;
}

bool UserManager::userExists(const std::string& username) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "SELECT 1 FROM users WHERE username=$1;";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    bool exists = (PQresultStatus(res) == PGRES_TUPLES_OK && PQntuples(res) > 0);
    PQclear(res);
    return exists;
}

bool UserManager::updatePassword(const std::string& username, const std::string& newPassword) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    std::string hash = hashPassword(newPassword);
    if (hash.empty()) return false;

    const char* sql = "UPDATE users SET \"passwordHash\"=$1 WHERE username=$2;";
    const char* params[2] = {hash.c_str(), username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 2, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

bool UserManager::updateUsername(const std::string& oldUsername, const std::string& newUsername) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "UPDATE users SET username=$1 WHERE username=$2;";
    const char* params[2] = {newUsername.c_str(), oldUsername.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 2, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

std::vector<UserRecord> UserManager::listUsers() {
    std::lock_guard<std::mutex> lock(mtx_);
    std::vector<UserRecord> result;
    if (!ensureConnection()) return result;

    PGresult* res = PQexec(conn_, "SELECT username, role, enabled FROM users ORDER BY username;");
    if (PQresultStatus(res) == PGRES_TUPLES_OK) {
        for (int i = 0; i < PQntuples(res); i++) {
            UserRecord ui;
            ui.username = PQgetvalue(res, i, 0);
            ui.role = PQgetvalue(res, i, 1);
            std::string en = PQgetvalue(res, i, 2);
            ui.enabled = !(en == "f" || en == "0" || en == "false");
            result.push_back(ui);
        }
    }
    PQclear(res);
    return result;
}

bool UserManager::createUser(const std::string& username, const std::string& password, const std::string& role) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    std::string hash = hashPassword(password);
    if (hash.empty()) return false;

    const char* sql = "INSERT INTO users (username, \"passwordHash\", role) VALUES ($1, $2, $3);";
    const char* params[3] = {username.c_str(), hash.c_str(), role.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 3, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK);
    PQclear(res);
    return ok;
}

bool UserManager::updateUser(const std::string& oldUsername, const std::string& newUsername,
                              const std::string& newPassword, const std::string& newRole) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    std::string hash = hashPassword(newPassword);

    const char* sql = "UPDATE users SET username=$1, \"passwordHash\"=$2, role=$3 WHERE username=$4;";
    const char* params[4] = {newUsername.c_str(), hash.c_str(), newRole.c_str(), oldUsername.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 4, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

bool UserManager::updateRole(const std::string& username, const std::string& newRole) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "UPDATE users SET role=$1 WHERE username=$2;";
    const char* params[2] = {newRole.c_str(), username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 2, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

bool UserManager::disableUser(const std::string& username) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "UPDATE users SET enabled=false WHERE username=$1 AND role!='sudo';";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

bool UserManager::enableUser(const std::string& username) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "UPDATE users SET enabled=true WHERE username=$1;";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

bool UserManager::deleteUser(const std::string& username) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "DELETE FROM users WHERE username=$1 AND role!='sudo';";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK && atoi(PQcmdTuples(res)) > 0);
    PQclear(res);
    return ok;
}

bool UserManager::isDisabled(const std::string& username) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "SELECT enabled FROM users WHERE username=$1;";
    const char* params[1] = {username.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    bool disabled = true;
    if (PQresultStatus(res) == PGRES_TUPLES_OK && PQntuples(res) > 0) {
        std::string en = PQgetvalue(res, 0, 0);
        disabled = (en == "f" || en == "0" || en == "false");
    }
    PQclear(res);
    return disabled;
}

bool UserManager::isEnabled(const std::string& username) {
    return !isDisabled(username);
}
