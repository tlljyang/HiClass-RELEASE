/*
 * ClientHandler.h
 * 客户端处理类，处理业务IO
 * 李珺阳 26/5/4
*/
#pragma once
#include <winsock2.h>
#include <string>
#include "Protocol.h"
#include "Database.h"
#include "UserManager.h"

class ClientHandler {
public:
    ClientHandler(SOCKET sock, Database& db, UserManager& userMgr);
    ~ClientHandler() = default;

    SOCKET getSocket() const;
    void closeSocket();

    Response handleRequest(const Request& req);

    void setCurrentUser(const std::string& user);
    void setCurrentRole(const std::string& role);
    std::string getCurrentUser() const;
    std::string getCurrentRole() const;
//处理登录请求

private:
    SOCKET clientSock_;
    Database& db_;
    UserManager& userMgr_;
    std::string currentUser_;
    std::string currentRole_;

    Response handleLogin(const Request& req);
    Response handleQuery(const Request& req);
    Response handleAdd(const Request& req);
    Response handleUpdate(const Request& req);
    Response handleDelete(const Request& req);
    Response handleUpdateProfile(const Request& req);
    Response handleListUsers();
    Response handleCreateUser(const Request& req);
    Response handleUpdateUser(const Request& req);
    Response handleDisableUser(const Request& req);
    Response handleEnableUser(const Request& req);
    Response handleDeleteUser(const Request& req);
};
//处理查询请求