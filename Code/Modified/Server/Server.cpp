#include "Server.h"
#include "Logger.h"
#include "Crypto.h"
#include <mswsock.h>
#include <ws2tcpip.h>
#include <algorithm>
#include <atomic>

static LPFN_ACCEPTEX fnAcceptEx = nullptr;
static LPFN_GETACCEPTEXSOCKADDRS fnGetAcceptExSockaddrs = nullptr;

IoContext::IoContext(IoOperation op, SOCKET sock) {
    reset(op, sock);
}

void IoContext::reset(IoOperation op, SOCKET sock) {
    memset(&overlapped, 0, sizeof(OVERLAPPED));
    opType = op;
    socket = sock;
    memset(buffer, 0, sizeof(buffer));
    wsaBuf.buf = buffer;
    wsaBuf.len = sizeof(buffer);
}

ClientContext::ClientContext(SOCKET sock)
    : socket(sock), pendingRead(nullptr), pendingWrite(nullptr),
      connectTime(std::chrono::steady_clock::now()) {}

ClientContext::~ClientContext() {
    delete pendingRead;
    delete pendingWrite;
    if (socket != INVALID_SOCKET) closesocket(socket);
}

void ClientContext::queueNotification(const std::vector<uint8_t>& frame) {
    std::lock_guard<std::mutex> lock(notifMtx_);
    pendingNotifications_.push_back(frame);
}

Server::Server(unsigned short listenPort, const PgConfig& pgCfg, int threadCount)
    :
#ifdef USE_QT
      QObject(nullptr),
#endif
      port_(listenPort), listenSock_(INVALID_SOCKET),
      database_(pgCfg.host, pgCfg.port, pgCfg.user, pgCfg.password, pgCfg.dbname),
      userMgr_(pgCfg.host, pgCfg.port, pgCfg.user, pgCfg.password, pgCfg.dbname),
      threadCount_(threadCount), iocpPort_(nullptr), running_(false),
      acceptCtx_(nullptr), acceptSock_(INVALID_SOCKET) {
#ifdef USE_QT
    statsTimer_ = new QTimer(this);
    connect(statsTimer_, &QTimer::timeout, this, &Server::emitPeriodicStats);
#endif
}

Server::~Server() {
    stop();
}

bool Server::start() {
    WSADATA wsaData;
    if (WSAStartup(MAKEWORD(2, 2), &wsaData) != 0) {
        Logger::instance().error("WSAStartup failed: " + std::to_string(WSAGetLastError()));
        return false;
    }

    if (!database_.init()) {
        Logger::instance().error("Failed to initialize course database");
        return false;
    }
    if (!userMgr_.init()) {
        Logger::instance().error("Failed to initialize user database");
        return false;
    }

    if (!setupListenSocket()) return false;
    if (!setupIOCP()) return false;
    running_ = true;
    startWorkers();
    postAccept();
#ifdef USE_QT
    statsTimer_->start(2000);
#endif

    Logger::instance().info("Server started on port " + std::to_string(port_) +
        " with " + std::to_string(threadCount_) + " IOCP worker threads");
    return true;
}

bool Server::setupListenSocket() {
    listenSock_ = WSASocket(AF_INET, SOCK_STREAM, 0, nullptr, 0, WSA_FLAG_OVERLAPPED);
    if (listenSock_ == INVALID_SOCKET) {
        Logger::instance().error("WSASocket failed: " + std::to_string(WSAGetLastError()));
        return false;
    }

    sockaddr_in addr;
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = INADDR_ANY;
    addr.sin_port = htons(port_);

    if (bind(listenSock_, (sockaddr*)&addr, sizeof(addr)) == SOCKET_ERROR) {
        Logger::instance().error("bind() failed: " + std::to_string(WSAGetLastError()));
        return false;
    }

    if (listen(listenSock_, SOMAXCONN) == SOCKET_ERROR) {
        Logger::instance().error("listen() failed: " + std::to_string(WSAGetLastError()));
        return false;
    }

    GUID guidAcceptEx = WSAID_ACCEPTEX;
    GUID guidGetAddr = WSAID_GETACCEPTEXSOCKADDRS;
    DWORD bytesReturned = 0;

    WSAIoctl(listenSock_, SIO_GET_EXTENSION_FUNCTION_POINTER,
        &guidAcceptEx, sizeof(guidAcceptEx), &fnAcceptEx, sizeof(fnAcceptEx),
        &bytesReturned, nullptr, nullptr);

    WSAIoctl(listenSock_, SIO_GET_EXTENSION_FUNCTION_POINTER,
        &guidGetAddr, sizeof(guidGetAddr), &fnGetAcceptExSockaddrs, sizeof(fnGetAcceptExSockaddrs),
        &bytesReturned, nullptr, nullptr);

    return true;
}

bool Server::setupIOCP() {
    iocpPort_ = CreateIoCompletionPort(INVALID_HANDLE_VALUE, nullptr, 0, threadCount_);
    if (!iocpPort_) {
        Logger::instance().error("CreateIoCompletionPort failed: " + std::to_string(GetLastError()));
        return false;
    }

    if (CreateIoCompletionPort((HANDLE)listenSock_, iocpPort_, 0, 0) != iocpPort_) {
        Logger::instance().error("Associate listen socket with IOCP failed");
        return false;
    }

    return true;
}

void Server::startWorkers() {
    if (threadCount_ <= 0) {
        SYSTEM_INFO si;
        GetSystemInfo(&si);
        threadCount_ = si.dwNumberOfProcessors * 2;
    }

    for (int i = 0; i < threadCount_; i++) {
        workerThreads_.emplace_back(&Server::workerLoop, this);
    }
}

void Server::postAccept() {
    acceptSock_ = WSASocket(AF_INET, SOCK_STREAM, 0, nullptr, 0, WSA_FLAG_OVERLAPPED);
    if (acceptSock_ == INVALID_SOCKET) {
        Logger::instance().error("AcceptEx socket creation failed");
        return;
    }

    acceptCtx_ = new IoContext(IoOperation::Accept, acceptSock_);
    DWORD bytesReceived = 0;

    BOOL result = fnAcceptEx(listenSock_, acceptSock_,
        acceptCtx_->buffer, 0,
        sizeof(sockaddr_in) + 16, sizeof(sockaddr_in) + 16,
        &bytesReceived, &acceptCtx_->overlapped);

    if (!result && WSAGetLastError() != ERROR_IO_PENDING) {
        Logger::instance().error("AcceptEx failed: " + std::to_string(WSAGetLastError()));
        delete acceptCtx_;
        acceptCtx_ = nullptr;
        closesocket(acceptSock_);
    } else {
        Logger::instance().info("AcceptEx posted, waiting for connections...");
    }
}

void Server::associateWithIOCP(SOCKET sock) {
    CreateIoCompletionPort((HANDLE)sock, iocpPort_, (ULONG_PTR)sock, 0);
}

void Server::workerLoop() {
    static std::atomic<int> started{0};
    if (started.fetch_add(1) == 0)
        Logger::instance().info("Worker threads started (" + std::to_string(threadCount_) + ")");
    DWORD bytesTransferred = 0;
    ULONG_PTR completionKey = 0;
    LPOVERLAPPED overlapped = nullptr;

    while (running_) {
        BOOL ok = GetQueuedCompletionStatus(iocpPort_,
            &bytesTransferred, &completionKey, &overlapped, 1000);

        if (!running_) break;

        if (!ok) {
            if (!overlapped) continue;
            DWORD err = GetLastError();
            if (err == ERROR_NETNAME_DELETED || err == ERROR_CONNECTION_ABORTED) {
                SOCKET sock = (SOCKET)completionKey;
                std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
                auto it = clients_.find(sock);
                if (it != clients_.end()) {
                    std::string user = it->second->currentUser.empty() ? "unknown" : it->second->currentUser;
                    std::string ip = it->second->ip;
                    Logger::instance().info("Client " + user + " (" + ip + ") disconnected (error)");
#ifdef USE_QT
                    emit clientDisconnected(QString::fromStdString(user), QString::fromStdString(ip));
#endif
                    delete it->second;
                    clients_.erase(it);
                }
            }
            continue;
        }

        if (!overlapped) continue;

        IoContext* ctx = CONTAINING_RECORD(overlapped, IoContext, overlapped);
        IoOperation opType = ctx->opType;
        SOCKET opSock = ctx->socket;

        if (opType == IoOperation::Accept) {
            delete ctx;
            handleAccept();
            continue;
        }

        if (opType == IoOperation::Write) {
            delete ctx;
            continue;
        }

        {
            std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
            auto it = clients_.find(opSock);
            if (it == clients_.end()) {
                delete ctx;
                continue;
            }

            if (bytesTransferred == 0) {
                std::string user = it->second->currentUser.empty() ? "unknown" : it->second->currentUser;
                std::string ip = it->second->ip;
                Logger::instance().info("Client " + user + " (" + ip + ") disconnected");
#ifdef USE_QT
                emit clientDisconnected(QString::fromStdString(user), QString::fromStdString(ip));
#endif
                delete it->second;
                clients_.erase(it);
                continue;
            }

            it->second->bytesReceived += bytesTransferred;
            handleRead(it->second, bytesTransferred);
        }
    }
}

void Server::handleAccept() {
    SOCKET newSock = acceptSock_;
    acceptSock_ = INVALID_SOCKET;
    acceptCtx_ = nullptr;

    setsockopt(newSock, SOL_SOCKET, SO_UPDATE_ACCEPT_CONTEXT,
        (char*)&listenSock_, sizeof(listenSock_));

    associateWithIOCP(newSock);

    std::string clientIp = "unknown";
    uint16_t clientPort = 0;
    sockaddr_in clientAddr;
    int addrLen = sizeof(clientAddr);
    if (getpeername(newSock, (sockaddr*)&clientAddr, &addrLen) == 0) {
        char ipStr[INET_ADDRSTRLEN];
        inet_ntop(AF_INET, &clientAddr.sin_addr, ipStr, sizeof(ipStr));
        clientIp = ipStr;
        clientPort = ntohs(clientAddr.sin_port);
    }

    ClientContext* client = new ClientContext(newSock);
    client->ip = clientIp;
    client->port = clientPort;
    {
        std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
        clients_[newSock] = client;
    }

    Logger::instance().info("New connection from " + clientIp + ":" + std::to_string(clientPort));
#ifdef USE_QT
    emit clientConnected(QString::fromStdString(clientIp), clientPort);
#endif

    postRead(client);
    postAccept();
}

void Server::handleRead(ClientContext* client, DWORD bytesTransferred) {
    auto* ctx = client->pendingRead;
    client->recvBuffer.insert(client->recvBuffer.end(), ctx->buffer, ctx->buffer + bytesTransferred);
    delete ctx;
    client->pendingRead = nullptr;

    flushNotifications(client);

    while (true) {
        if (client->readState == ReadState::HEADER) {
            size_t needed = Protocol::HEADER_SIZE - client->headerBytesRead;
            if (client->recvBuffer.size() < needed) break;

            memcpy(client->headerBuf + client->headerBytesRead,
                   client->recvBuffer.data(), needed);
            client->recvBuffer.erase(client->recvBuffer.begin(),
                                     client->recvBuffer.begin() + needed);
            client->headerBytesRead = 0;

            uint8_t flags = 0;
            uint32_t payloadLen = 0;
            if (!Protocol::parseHeader(client->headerBuf, flags, payloadLen)) {
                client->recvBuffer.clear();
                break;
            }
            client->expectedPayloadLen = payloadLen;
            client->readState = ReadState::PAYLOAD;
        }

        if (client->readState == ReadState::PAYLOAD) {
            if (client->recvBuffer.size() < client->expectedPayloadLen) break;

            std::vector<uint8_t> payload(client->recvBuffer.begin(),
                                         client->recvBuffer.begin() + client->expectedPayloadLen);
            client->recvBuffer.erase(client->recvBuffer.begin(),
                                     client->recvBuffer.begin() + client->expectedPayloadLen);

            std::vector<uint8_t> decrypted = Crypto::decryptRaw(payload);
            if (!decrypted.empty()) {
                Request req = Protocol::parseRequest(decrypted);

                Response resp;
                bool isBlockOp = false;

                if (req.type == RequestType::BLOCK_COURSE) {
                    resp = handleBlock(client->currentUser, req.param1, req.param2);
                    isBlockOp = true;
                } else if (req.type == RequestType::UNBLOCK_COURSE) {
                    resp = handleUnblock(client->currentUser, req.param1, req.param2);
                    isBlockOp = true;
                } else if (req.type == RequestType::UPDATE_PROFILE) {
                    ClientHandler handler(client->socket, database_, userMgr_);
                    handler.setCurrentUser(client->currentUser);
                    handler.setCurrentRole(client->currentRole);
                    resp = handler.handleRequest(req);
                    if (resp.status == ResponseStatus::SUCCESS && !req.param1.empty()) {
                        client->currentUser = req.param1;
                    }
                } else {
                    ClientHandler handler(client->socket, database_, userMgr_);
                    handler.setCurrentUser(client->currentUser);
                    handler.setCurrentRole(client->currentRole);
                    resp = handler.handleRequest(req);
                    client->currentUser = handler.getCurrentUser();
                    client->currentRole = handler.getCurrentRole();

                    // Filter blocked courses from query results
                    if ((req.type == RequestType::QUERY_COURSE || req.type == RequestType::QUERY_INSTRUCTOR ||
                         req.type == RequestType::QUERY_ALL || req.type == RequestType::QUERY_TIMESLOT)
                        && !client->currentUser.empty()) {
                        filterBlockedCourses(client->currentUser, resp.courses);
                    }
                }

                std::vector<uint8_t> respProto = Protocol::serializeResponse(resp);
                std::vector<uint8_t> encrypted = Crypto::encryptRaw(respProto);
                postWrite(client, encrypted, Protocol::FLAG_RESPONSE);

                if ((req.type == RequestType::ADD_COURSE || req.type == RequestType::UPDATE_COURSE || req.type == RequestType::DELETE_COURSE)
                    && resp.status == ResponseStatus::SUCCESS) {
                    broadcastNotification("NOTIFY DATA_CHANGED", client->socket);
                }

                if (isBlockOp && resp.status == ResponseStatus::SUCCESS) {
                    notifyUserClients(client->currentUser, "NOTIFY BLOCK_CHANGED", client->socket);
                }

                if ((req.type == RequestType::DISABLE_USER || req.type == RequestType::DELETE_USER)
                    && resp.status == ResponseStatus::SUCCESS) {
                    std::string targetUser = req.param1;
                    notifyUserClients(targetUser, "NOTIFY ACCOUNT_KICKED", INVALID_SOCKET);
                    broadcastNotification("NOTIFY USERS_CHANGED", client->socket);
                }

                if (req.type == RequestType::ENABLE_USER
                    && resp.status == ResponseStatus::SUCCESS) {
                    broadcastNotification("NOTIFY USERS_CHANGED", client->socket);
                }
            }

            client->readState = ReadState::HEADER;
            client->expectedPayloadLen = 0;
        }
    }

    if (client->recvBuffer.size() > Protocol::MAX_PAYLOAD) {
        client->recvBuffer.clear();
        client->readState = ReadState::HEADER;
        client->headerBytesRead = 0;
    }

    postRead(client);
}

void Server::postRead(ClientContext* client) {
    IoContext* ctx = new IoContext(IoOperation::Read, client->socket);
    DWORD flags = 0;
    SOCKET sock = client->socket;

    int result = WSARecv(client->socket, &ctx->wsaBuf, 1, nullptr, &flags,
        &ctx->overlapped, nullptr);

    if (result == SOCKET_ERROR && WSAGetLastError() != ERROR_IO_PENDING) {
        Logger::instance().error("WSARecv failed: " + std::to_string(WSAGetLastError()));
        delete ctx;
        client->pendingRead = nullptr;
        closesocket(sock);
        client->socket = INVALID_SOCKET;
        {
            std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
#ifdef USE_QT
            std::string user = client->currentUser.empty() ? "unknown" : client->currentUser;
            emit clientDisconnected(QString::fromStdString(user), QString::fromStdString(client->ip));
#endif
            clients_.erase(sock);
            delete client;
        }
    } else {
        delete client->pendingRead;
        client->pendingRead = ctx;
    }
}

void Server::postWrite(ClientContext* client, const std::vector<uint8_t>& payload, uint8_t flags) {
    IoContext* ctx = new IoContext(IoOperation::Write, client->socket);

    uint8_t header[Protocol::HEADER_SIZE];
    Protocol::buildHeader(header, flags, (uint32_t)payload.size());

    ctx->writeData.reserve(Protocol::HEADER_SIZE + payload.size());
    ctx->writeData.insert(ctx->writeData.end(), header, header + Protocol::HEADER_SIZE);
    ctx->writeData.insert(ctx->writeData.end(), payload.begin(), payload.end());

    ctx->wsaBuf.buf = reinterpret_cast<char*>(ctx->writeData.data());
    ctx->wsaBuf.len = (ULONG)ctx->writeData.size();

    client->bytesSent += ctx->writeData.size();

    int result = WSASend(client->socket, &ctx->wsaBuf, 1, nullptr, 0,
        &ctx->overlapped, nullptr);

    if (result == SOCKET_ERROR && WSAGetLastError() != ERROR_IO_PENDING) {
        Logger::instance().error("WSASend failed: " + std::to_string(WSAGetLastError()));
        delete ctx;
        closesocket(client->socket);
        client->socket = INVALID_SOCKET;
    }
}

void Server::broadcastNotification(const std::string& msg, SOCKET excludeSock) {
    std::vector<uint8_t> notifProto = Protocol::serializeNotification(msg);
    std::vector<uint8_t> encrypted = Crypto::encryptRaw(notifProto);

    uint8_t header[Protocol::HEADER_SIZE];
    Protocol::buildHeader(header, Protocol::FLAG_NOTIFY, (uint32_t)encrypted.size());

    std::vector<uint8_t> frame;
    frame.reserve(Protocol::HEADER_SIZE + encrypted.size());
    frame.insert(frame.end(), header, header + Protocol::HEADER_SIZE);
    frame.insert(frame.end(), encrypted.begin(), encrypted.end());

    std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
    for (auto& pair : clients_) {
        if (pair.first != excludeSock) {
            pair.second->queueNotification(frame);
        }
    }
}

void Server::flushNotifications(ClientContext* client) {
    std::vector<std::vector<uint8_t>> toSend;
    {
        std::lock_guard<std::mutex> lock(client->notifMtx_);
        toSend.swap(client->pendingNotifications_);
    }
    for (const auto& frame : toSend) {
        std::vector<uint8_t> payload(frame.begin() + Protocol::HEADER_SIZE, frame.end());
        uint8_t flags = frame[3];
        postWrite(client, payload, flags);
    }
}

void Server::stop() {
    running_ = false;
#ifdef USE_QT
    statsTimer_->stop();
#endif

    if (iocpPort_) {
        for (int i = 0; i < (int)workerThreads_.size(); i++) {
            PostQueuedCompletionStatus(iocpPort_, 0, 0, nullptr);
        }
    }

    for (auto& t : workerThreads_) {
        if (t.joinable()) t.join();
    }
    workerThreads_.clear();

    {
        std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
        for (auto& pair : clients_) {
            delete pair.second;
        }
        clients_.clear();
    }

    if (acceptCtx_) { delete acceptCtx_; acceptCtx_ = nullptr; }
    if (acceptSock_ != INVALID_SOCKET) { closesocket(acceptSock_); acceptSock_ = INVALID_SOCKET; }
    if (listenSock_ != INVALID_SOCKET) { closesocket(listenSock_); listenSock_ = INVALID_SOCKET; }
    if (iocpPort_) { CloseHandle(iocpPort_); iocpPort_ = nullptr; }

    WSACleanup();
    Logger::instance().info("Server stopped");
}

void Server::run() {
    Logger::instance().info("IOCP server running. Press Ctrl+C to stop.");
    while (running_) {
        Sleep(500);
    }
}

std::vector<Server::ClientInfo> Server::getClientList() const {
    std::lock_guard<std::recursive_mutex> lock(const_cast<std::recursive_mutex&>(clientsMtx_));
    std::vector<ClientInfo> result;
    for (const auto& pair : clients_) {
        ClientInfo info;
        info.ip = pair.second->ip;
        info.port = pair.second->port;
        info.user = pair.second->currentUser;
        info.role = pair.second->currentRole;
        info.connectTime = pair.second->connectTime;
        info.bytesSent = pair.second->bytesSent.load();
        info.bytesReceived = pair.second->bytesReceived.load();
        result.push_back(info);
    }
    return result;
}

uint64_t Server::getTotalBytesSent() const {
    std::lock_guard<std::recursive_mutex> lock(const_cast<std::recursive_mutex&>(clientsMtx_));
    uint64_t total = 0;
    for (const auto& pair : clients_) {
        total += pair.second->bytesSent.load();
    }
    return total;
}

uint64_t Server::getTotalBytesReceived() const {
    std::lock_guard<std::recursive_mutex> lock(const_cast<std::recursive_mutex&>(clientsMtx_));
    uint64_t total = 0;
    for (const auto& pair : clients_) {
        total += pair.second->bytesReceived.load();
    }
    return total;
}

int Server::getClientCount() const {
    std::lock_guard<std::recursive_mutex> lock(const_cast<std::recursive_mutex&>(clientsMtx_));
    return (int)clients_.size();
}

Response Server::handleBlock(const std::string& username, const std::string& code, const std::string& section) {
    if (username.empty() || code.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Missing username or course code"};
    }
    std::string key = code + "|" + section;
    {
        std::lock_guard<std::mutex> lock(blockedMtx_);
        blockedCourses_[username].insert(key);
    }
    Logger::instance().info("User '" + username + "' blocked course: " + key);
    return {ResponseStatus::SUCCESS, "Course blocked"};
}

Response Server::handleUnblock(const std::string& username, const std::string& code, const std::string& section) {
    if (username.empty()) {
        return {ResponseStatus::ERROR_MALFORMED, "Missing username"};
    }
    {
        std::lock_guard<std::mutex> lock(blockedMtx_);
        auto it = blockedCourses_.find(username);
        if (it == blockedCourses_.end()) {
            return {ResponseStatus::SUCCESS, "No blocked courses"};
        }
        if (code.empty()) {
            it->second.clear();
        } else {
            std::string key = code + "|" + section;
            it->second.erase(key);
        }
    }
    Logger::instance().info("User '" + username + "' unblocked course: " + (code.empty() ? "ALL" : code + "|" + section));
    return {ResponseStatus::SUCCESS, "Course unblocked"};
}

void Server::filterBlockedCourses(const std::string& username, std::vector<Course>& courses) {
    std::lock_guard<std::mutex> lock(blockedMtx_);
    auto it = blockedCourses_.find(username);
    if (it == blockedCourses_.end() || it->second.empty()) return;
    const auto& blocked = it->second;
    courses.erase(
        std::remove_if(courses.begin(), courses.end(), [&](const Course& c) {
            return blocked.count(c.code + "|" + c.section) > 0;
        }),
        courses.end());
}

void Server::notifyUserClients(const std::string& username, const std::string& msg, SOCKET excludeSock) {
    std::string notifProto = "dummy";
    std::vector<uint8_t> notifBytes = Protocol::serializeNotification(msg);
    std::vector<uint8_t> encrypted = Crypto::encryptRaw(notifBytes);

    uint8_t header[Protocol::HEADER_SIZE];
    Protocol::buildHeader(header, Protocol::FLAG_NOTIFY, (uint32_t)encrypted.size());

    std::vector<uint8_t> frame;
    frame.reserve(Protocol::HEADER_SIZE + encrypted.size());
    frame.insert(frame.end(), header, header + Protocol::HEADER_SIZE);
    frame.insert(frame.end(), encrypted.begin(), encrypted.end());

    std::lock_guard<std::recursive_mutex> lock(clientsMtx_);
    for (auto& pair : clients_) {
        if (pair.first != excludeSock && pair.second->currentUser == username) {
            pair.second->queueNotification(frame);
        }
    }
}

#ifdef USE_QT
void Server::emitPeriodicStats() {
    emit statsUpdated();
}
#endif
