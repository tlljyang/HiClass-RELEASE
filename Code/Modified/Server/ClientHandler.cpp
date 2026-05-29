#include "ClientHandler.h"
#include "Logger.h"

ClientHandler::ClientHandler(SOCKET sock, Database& db, UserManager& userMgr)
    : clientSock_(sock), db_(db), userMgr_(userMgr) {}

SOCKET ClientHandler::getSocket() const { return clientSock_; }

void ClientHandler::closeSocket() {
    if (clientSock_ != INVALID_SOCKET) {
        closesocket(clientSock_);
        clientSock_ = INVALID_SOCKET;
    }
}

void ClientHandler::setCurrentUser(const std::string& user) { currentUser_ = user; }
void ClientHandler::setCurrentRole(const std::string& role) { currentRole_ = role; }
std::string ClientHandler::getCurrentUser() const { return currentUser_; }
std::string ClientHandler::getCurrentRole() const { return currentRole_; }

Response ClientHandler::handleRequest(const Request& req) {
    switch (req.type) {
        case RequestType::LOGIN:
            return handleLogin(req);
        case RequestType::LOGOUT:
            Logger::instance().info("User '" + currentUser_ + "' logged out");
            currentUser_.clear();
            currentRole_.clear();
            return {ResponseStatus::SUCCESS, "Logged out"};
        case RequestType::QUERY_COURSE:
        case RequestType::QUERY_INSTRUCTOR:
        case RequestType::QUERY_ALL:
        case RequestType::QUERY_TIMESLOT:
            return handleQuery(req);
        case RequestType::ADD_COURSE:
            return handleAdd(req);
        case RequestType::UPDATE_COURSE:
            return handleUpdate(req);
        case RequestType::DELETE_COURSE:
            return handleDelete(req);
        case RequestType::UPDATE_PROFILE:
            return handleUpdateProfile(req);
        case RequestType::LIST_USERS:
            return handleListUsers();
        case RequestType::CREATE_USER:
            return handleCreateUser(req);
        case RequestType::UPDATE_USER:
            return handleUpdateUser(req);
        case RequestType::DISABLE_USER:
            return handleDisableUser(req);
        case RequestType::ENABLE_USER:
            return handleEnableUser(req);
        case RequestType::DELETE_USER:
            return handleDeleteUser(req);
        default:
            return {ResponseStatus::ERROR_MALFORMED, "Unknown command"};
    }
}

Response ClientHandler::handleLogin(const Request& req) {
    if (req.username.empty() || req.password.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Missing username or password"};
    }
    auto result = userMgr_.authenticate(req.username, req.password);
    if (result == UserManager::AuthResult::SUCCESS) {
        currentUser_ = req.username;
        currentRole_ = userMgr_.getRole(req.username);
        return {ResponseStatus::SUCCESS, "Login successful|" + currentRole_};
    } else if (result == UserManager::AuthResult::USER_DISABLED) {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Account is disabled"};
    } else if (result == UserManager::AuthResult::INVALID_PASSWORD) {
        return {ResponseStatus::FAILURE, "Invalid password"};
    } else {
        return {ResponseStatus::ERROR_NOT_FOUND, "User not found"};
    }
}

Response ClientHandler::handleQuery(const Request& req) {
    switch (req.type) {
        case RequestType::QUERY_COURSE: {
            auto results = db_.queryByCourse(req.param1);
            if (results.empty()) return {ResponseStatus::ERROR_NOT_FOUND, "No courses found"};
            return {ResponseStatus::SUCCESS, "Found " + std::to_string(results.size()) + " course(s)", results};
        }
        case RequestType::QUERY_INSTRUCTOR: {
            auto results = db_.queryByInstructor(req.param1);
            if (results.empty()) return {ResponseStatus::ERROR_NOT_FOUND, "No courses found for instructor"};
            return {ResponseStatus::SUCCESS, "Found " + std::to_string(results.size()) + " course(s)", results};
        }
        case RequestType::QUERY_ALL: {
            auto results = db_.queryAll();
            return {ResponseStatus::SUCCESS, "Total " + std::to_string(results.size()) + " course(s)", results};
        }
        case RequestType::QUERY_TIMESLOT: {
            auto results = db_.queryByTimeSlot(req.param1, req.param2);
            if (results.empty()) return {ResponseStatus::ERROR_NOT_FOUND, "No courses found for timeslot"};
            return {ResponseStatus::SUCCESS, "Found " + std::to_string(results.size()) + " course(s)", results};
        }
        default:
            return {ResponseStatus::ERROR_MALFORMED, "Invalid query type"};
    }
}

Response ClientHandler::handleAdd(const Request& req) {
    if (currentRole_ != "admin") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Admin access required"};
    }
    if (req.courseData.code.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Course code is required"};
    }
    std::string conflictMsg;
    if (db_.addCourse(req.courseData, conflictMsg)) {
        Logger::instance().info("Admin '" + currentUser_ + "' added course: " + req.courseData.code);
        return {ResponseStatus::SUCCESS, "Course added successfully"};
    }
    if (!conflictMsg.empty()) {
        return {ResponseStatus::FAILURE, conflictMsg};
    }
    return {ResponseStatus::FAILURE, "Course already exists"};
}

Response ClientHandler::handleUpdate(const Request& req) {
    if (currentRole_ != "admin") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Admin access required"};
    }
    std::string conflictMsg;
    if (db_.updateCourse(req.param1, req.param2, req.courseData, conflictMsg)) {
        Logger::instance().info("Admin '" + currentUser_ + "' updated course: " + req.param1);
        return {ResponseStatus::SUCCESS, "Course updated successfully"};
    }
    if (!conflictMsg.empty()) {
        return {ResponseStatus::FAILURE, conflictMsg};
    }
    return {ResponseStatus::ERROR_NOT_FOUND, "Course not found"};
}

Response ClientHandler::handleDelete(const Request& req) {
    if (currentRole_ != "admin") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Admin access required"};
    }
    if (db_.deleteCourse(req.param1, req.param2)) {
        Logger::instance().info("Admin '" + currentUser_ + "' deleted course: " + req.param1);
        return {ResponseStatus::SUCCESS, "Course deleted successfully"};
    }
    return {ResponseStatus::ERROR_NOT_FOUND, "Course not found"};
}

Response ClientHandler::handleUpdateProfile(const Request& req) {
    if (currentUser_.empty()) {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Not logged in"};
    }
    if (currentRole_ == "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo cannot update own profile here"};
    }
    if (!req.param1.empty()) {
        // Update username
        if (userMgr_.userExists(req.param1)) {
            return {ResponseStatus::FAILURE, "Username already taken"};
        }
        if (!userMgr_.updateUsername(currentUser_, req.param1)) {
            return {ResponseStatus::FAILURE, "Failed to update username"};
        }
        Logger::instance().info("User '" + currentUser_ + "' renamed to '" + req.param1 + "'");
        currentUser_ = req.param1;
    }
    if (!req.password.empty()) {
        if (!userMgr_.updatePassword(currentUser_, req.password)) {
            return {ResponseStatus::FAILURE, "Failed to update password"};
        }
        Logger::instance().info("User '" + currentUser_ + "' updated password");
    }
    return {ResponseStatus::SUCCESS, "Profile updated"};
}

Response ClientHandler::handleListUsers() {
    if (currentRole_ != "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo access required"};
    }
    auto users = userMgr_.listUsers();
    std::vector<UserInfo> result;
    for (auto& u : users) {
        result.push_back({u.username, u.role, u.enabled});
    }
    return {ResponseStatus::SUCCESS, "Found " + std::to_string(result.size()) + " user(s)", {}, result};
}

Response ClientHandler::handleCreateUser(const Request& req) {
    if (currentRole_ != "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo access required"};
    }
    if (req.username.empty() || req.password.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Username and password are required"};
    }
    if (userMgr_.userExists(req.username)) {
        return {ResponseStatus::FAILURE, "User already exists"};
    }
    std::string role = req.param1.empty() ? "student" : req.param1;
    if (role != "admin" && role != "student") {
        return {ResponseStatus::ERROR_MALFORMED, "Invalid role"};
    }
    if (role == "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Cannot create sudo account"};
    }
    if (userMgr_.createUser(req.username, req.password, role)) {
        Logger::instance().info("Sudo '" + currentUser_ + "' created user: " + req.username + " (" + role + ")");
        return {ResponseStatus::SUCCESS, "User created successfully"};
    }
    return {ResponseStatus::FAILURE, "Failed to create user"};
}

Response ClientHandler::handleUpdateUser(const Request& req) {
    if (currentRole_ != "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo access required"};
    }
    if (req.param1.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Target username is required"};
    }
    if (req.param1 == currentUser_) {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Cannot modify sudo account"};
    }
    if (!userMgr_.userExists(req.param1)) {
        return {ResponseStatus::ERROR_NOT_FOUND, "User not found"};
    }
    std::string newUsername = req.param2.empty() ? req.param1 : req.param2;
    std::string newRole = req.param3.empty() ? "student" : req.param3;

    // Check new username not taken by another user
    if (newUsername != req.param1 && userMgr_.userExists(newUsername)) {
        return {ResponseStatus::FAILURE, "Username already taken"};
    }

    if (!req.password.empty()) {
        // Full update with new password
        if (!userMgr_.updateUser(req.param1, newUsername, req.password, newRole)) {
            return {ResponseStatus::FAILURE, "Failed to update user"};
        }
    } else {
        // Update without changing password
        std::string currentUsername = req.param1;
        if (newUsername != req.param1) {
            if (!userMgr_.updateUsername(req.param1, newUsername)) {
                return {ResponseStatus::FAILURE, "Failed to update username"};
            }
            currentUsername = newUsername;
        }
        if (!newRole.empty()) {
            if (!userMgr_.updateRole(currentUsername, newRole)) {
                return {ResponseStatus::FAILURE, "Failed to update role"};
            }
        }
    }

    Logger::instance().info("Sudo '" + currentUser_ + "' updated user: " + req.param1);
    return {ResponseStatus::SUCCESS, "User updated successfully"};
}

Response ClientHandler::handleDisableUser(const Request& req) {
    if (currentRole_ != "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo access required"};
    }
    if (req.param1.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Target username is required"};
    }
    if (req.param1 == currentUser_) {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Cannot disable yourself"};
    }
    if (!userMgr_.userExists(req.param1)) {
        return {ResponseStatus::ERROR_NOT_FOUND, "User not found"};
    }
    if (!userMgr_.isEnabled(req.param1)) {
        return {ResponseStatus::FAILURE, "User is already disabled"};
    }
    if (userMgr_.disableUser(req.param1)) {
        Logger::instance().info("Sudo '" + currentUser_ + "' disabled user: " + req.param1);
        return {ResponseStatus::SUCCESS, "User disabled successfully"};
    }
    return {ResponseStatus::FAILURE, "Failed to disable user"};
}

Response ClientHandler::handleEnableUser(const Request& req) {
    if (currentRole_ != "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo access required"};
    }
    if (req.param1.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Target username is required"};
    }
    if (!userMgr_.userExists(req.param1)) {
        return {ResponseStatus::ERROR_NOT_FOUND, "User not found"};
    }
    if (userMgr_.isEnabled(req.param1)) {
        return {ResponseStatus::FAILURE, "User is already enabled"};
    }
    if (userMgr_.enableUser(req.param1)) {
        Logger::instance().info("Sudo '" + currentUser_ + "' enabled user: " + req.param1);
        return {ResponseStatus::SUCCESS, "User enabled successfully"};
    }
    return {ResponseStatus::FAILURE, "Failed to enable user"};
}

Response ClientHandler::handleDeleteUser(const Request& req) {
    if (currentRole_ != "sudo") {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Sudo access required"};
    }
    if (req.param1.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Target username is required"};
    }
    if (req.param1 == currentUser_) {
        return {ResponseStatus::ERROR_UNAUTHORIZED, "Cannot delete yourself"};
    }
    if (!userMgr_.userExists(req.param1)) {
        return {ResponseStatus::ERROR_NOT_FOUND, "User not found"};
    }
    if (userMgr_.deleteUser(req.param1)) {
        Logger::instance().info("Sudo '" + currentUser_ + "' deleted user: " + req.param1);
        return {ResponseStatus::SUCCESS, "User deleted permanently"};
    }
    return {ResponseStatus::FAILURE, "Failed to delete user (cannot delete sudo)"};
}
