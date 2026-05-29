#pragma once
#include <winsock2.h>
#include <string>
#include <vector>
#include <thread>
#include <mutex>
#include <atomic>
#include <unordered_map>
#include <chrono>

#ifdef USE_QT
#include <QObject>
#include <QTimer>
#endif

#include "Database.h"
#include "UserManager.h"
#include "ClientHandler.h"

enum class IoOperation {
    Accept,
    Read,
    Write
};

enum class ReadState { HEADER, PAYLOAD };

struct IoContext {
    OVERLAPPED overlapped;
    WSABUF wsaBuf;
    char buffer[8192];
    std::vector<uint8_t> writeData;
    IoOperation opType;
    SOCKET socket;

    IoContext(IoOperation op, SOCKET sock = INVALID_SOCKET);
    void reset(IoOperation op, SOCKET sock = INVALID_SOCKET);
};

struct ClientContext {
    SOCKET socket;
    std::string ip;
    uint16_t port = 0;
    std::vector<uint8_t> recvBuffer;
    ReadState readState = ReadState::HEADER;
    uint8_t headerBuf[8] = {};
    size_t headerBytesRead = 0;
    uint32_t expectedPayloadLen = 0;
    std::string currentUser;
    std::string currentRole;
    IoContext* pendingRead;
    IoContext* pendingWrite;
    std::mutex notifMtx_;
    std::vector<std::vector<uint8_t>> pendingNotifications_;
    std::chrono::steady_clock::time_point connectTime;
    std::atomic<uint64_t> bytesSent{0};
    std::atomic<uint64_t> bytesReceived{0};

    ClientContext(SOCKET sock);
    ~ClientContext();
    void queueNotification(const std::vector<uint8_t>& frame);
};

struct PgConfig {
    std::string host;
    int port = 5432;
    std::string user;
    std::string password;
    std::string dbname;
};

#ifdef USE_QT
class Server : public QObject {
    Q_OBJECT
#else
class Server {
#endif
public:
    Server(unsigned short listenPort, const PgConfig& pgCfg, int threadCount = 0);
    ~Server();
    bool start();
    void stop();
    void run();

    struct ClientInfo {
        std::string ip;
        uint16_t port;
        std::string user;
        std::string role;
        std::chrono::steady_clock::time_point connectTime;
        uint64_t bytesSent;
        uint64_t bytesReceived;
    };

    std::vector<ClientInfo> getClientList() const;
    uint64_t getTotalBytesSent() const;
    uint64_t getTotalBytesReceived() const;
    int getClientCount() const;
    bool isRunning() const { return running_.load(); }

#ifdef USE_QT
signals:
    void clientConnected(const QString& ip, uint16_t port);
    void clientDisconnected(const QString& user, const QString& ip);
    void statsUpdated();

private slots:
    void emitPeriodicStats();
#endif

private:
    unsigned short port_;
    SOCKET listenSock_;
    Database database_;
    UserManager userMgr_;
    int threadCount_;

    HANDLE iocpPort_;
    std::vector<std::thread> workerThreads_;
    std::atomic<bool> running_;

    std::recursive_mutex clientsMtx_;
    std::unordered_map<SOCKET, ClientContext*> clients_;

    std::mutex blockedMtx_;
    std::unordered_map<std::string, std::unordered_set<std::string>> blockedCourses_;

    IoContext* acceptCtx_;
    SOCKET acceptSock_;

#ifdef USE_QT
    QTimer* statsTimer_;
#endif

    bool setupListenSocket();
    bool setupIOCP();
    void startWorkers();
    void postAccept();
    void workerLoop();
    void handleAccept();
    void handleRead(ClientContext* client, DWORD bytesTransferred);
    void postRead(ClientContext* client);
    void postWrite(ClientContext* client, const std::vector<uint8_t>& payload, uint8_t flags);
    void associateWithIOCP(SOCKET sock);
    void broadcastNotification(const std::string& msg, SOCKET excludeSock);
    void flushNotifications(ClientContext* client);
    Response handleBlock(const std::string& username, const std::string& code, const std::string& section);
    Response handleUnblock(const std::string& username, const std::string& code, const std::string& section);
    void filterBlockedCourses(const std::string& username, std::vector<Course>& courses);
    void notifyUserClients(const std::string& username, const std::string& msg, SOCKET excludeSock);
};
