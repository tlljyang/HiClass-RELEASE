# Server API Documentation

This document describes the public interfaces of all modules in the Course Timetable Inquiry System Server.

> **Version Note**: `main.cpp` (Qt GUI version) and `main_cli.cpp` (CLI version) share exactly the same core interfaces. Only `SystemMonitor` is exclusive to the Qt GUI.

---

## Module Overview

| Module | File | Responsibility | GUI | CLI |
|:---|:---|:---|:---|:---:|
| `Server` | [Server.h](Server.h) / [Server.cpp](Server.cpp) | IOCP network engine, client management, message send/receive | ✔ | ✔ |
| `Database` | [Database.h](Database.h) / [Database.cpp](Database.cpp) | PostgreSQL course data CRUD, conflict detection | ✔ | ✔ |
| `UserManager` | [UserManager.h](UserManager.h) / [UserManager.cpp](UserManager.cpp) | User Authentication and Role Query (Argon2id) | ✔ | ✔ |
| `ClientHandler` | [ClientHandler.h](ClientHandler.h) / [ClientHandler.cpp](ClientHandler.cpp) | Single client request dispatch handler | ✔ | ✔ |
| `Protocol` | [Protocol.h](Protocol.h) | Data type definitions, message Serialization/Deserialization | ✔ | ✔ |
| `Crypto` | [Crypto.h](Crypto.h) | AES-256-GCM Encryption/Decryption (PBKDF2 key derivation), Base64 encoding/decoding | ✔ | ✔ |
| `Logger` | [Logger.h](Logger.h) | Singleton logging (file + callback) | ✔ | ✔ |
| `SystemMonitor` | [SystemMonitor.h](SystemMonitor.h) / [SystemMonitor.cpp](SystemMonitor.cpp) | CPU/memory/network real-time monitoring | ✔ | ❌ |
| `HashGen` | [HashGen.cpp](HashGen.cpp) | Offline Argon2id password hash generator utility | ✔ | ✔ |

---

## 1. Server — IOCP Network Engine

[Server.h](Server.h) L66-138

### 1.1 Constructor and Lifecycle

```cpp
Server(unsigned short listenPort, const PgConfig& pgCfg, int threadCount = 0);
~Server();
```

| Parameter | Type | Description |
|:---|:---|:---|
| `listenPort` | `unsigned short` | Listen port, default 50000 |
| `pgCfg` | `PgConfig` | PostgreSQL connection configuration |
| `threadCount` | `int` | IOCP worker thread count, 0 = `std::thread::hardware_concurrency()` |

### 1.2 Control Methods

```cpp
bool start();   // Start service: WSAStartup → connect DB → initialize IOCP → create worker threads → AcceptEx
void stop();    // Stop service: close listener → disconnect all clients → wait for worker threads to exit → WSACleanup
void run();     // Block and wait for stop signal (called in CLI version main)
```

`start()` returns: `true` on success, `false` on failure (reason logged).

### 1.3 State Queries

```cpp
bool isRunning() const;
int getClientCount() const;
uint64_t getTotalBytesSent() const;
uint64_t getTotalBytesReceived() const;
std::vector<ClientInfo> getClientList() const;
```

`ClientInfo` struct:

| Field | Type | Description |
|:---|:---|:---|
| `ip` | `std::string` | Client IP address |
| `port` | `uint16_t` | Client port |
| `user` | `std::string` | Logged-in username (empty means not logged in) |
| `role` | `std::string` | Role `student` / `admin` |
| `connectTime` | `steady_clock::time_point` | Connection established time |
| `bytesSent` | `uint64_t` | Bytes sent |
| `bytesReceived` | `uint64_t` | Bytes received |

### 1.4 Qt Signals (Only available when `USE_QT` is defined)

```cpp
signals:
    void clientConnected(const QString& ip, uint16_t port);
    void clientDisconnected(const QString& user, const QString& ip);
    void statsUpdated();
```

`MainWindow` binds to these signals via `QObject::connect` to drive UI updates.

### 1.5 Auxiliary Types

```cpp
struct PgConfig {
    std::string host;
    int port = 5432;
    std::string user;
    std::string password;
    std::string dbname;
};
```

### 1.6 Real-time Data Change Notification

When an admin client successfully executes an `ADD_COURSE`, `UPDATE_COURSE`, or `DELETE_COURSE` operation, the Server automatically broadcasts a notification to **all other connected clients**:

```
NOTIFY DATA_CHANGED
```

| Behavior | Description |
|:---|:---|
| Trigger condition | ADD / UPDATE / DELETE operation returns `SUCCESS` |
| Broadcast scope | All connected clients except the operation initiator |
| Transport method | Encrypted with AES-256-GCM, written to client send queue, flushed on next read operation |
| Client handling | Upon receiving this notification, clients should **re-query** to refresh local data and keep the UI in sync |

Internal implementation involves three private methods:

```cpp
// Server private methods (not directly exposed externally)
void broadcastNotification(const std::string& msg, SOCKET excludeSock);
void flushNotifications(ClientContext* client);
```

`ClientContext` implements notification queuing and thread-safe delivery via `queueNotification()` + `notifMtx_`.

---

## 2. Database — PostgreSQL Data Access Layer

[Database.h](Database.h) L10-36

### 2.1 Constructor and Initialization

```cpp
Database(const std::string& host, int port,
         const std::string& user, const std::string& password,
         const std::string& dbname);
~Database();
bool init();
```

`init()` establishes the database connection and verifies that the `courses` table exists. Returns `true` on success.

### 2.2 Query Methods

```cpp
std::vector<Course> queryByCourse(const std::string& code);
std::vector<Course> queryByInstructor(const std::string& instructor);
std::vector<Course> queryAll();
std::vector<Course> queryByTimeSlot(const std::string& day, const std::string& timeRange);
```

| Method | Description | Returns |
|:---|:---|:---|
| `queryByCourse(code)` | Fuzzy query by course code (`LIKE '%' || UPPER($1) || '%'`) | List of matching courses |
| `queryByInstructor(name)` | Fuzzy query by instructor name (`LIKE '%' || UPPER($1) || '%'`) | List of matching courses |
| `queryAll()` | Retrieve all courses in the table | Full list of courses |
| `queryByTimeSlot(day, time)` | Query by day of week + time | List of matching courses |

### 2.3 Write Methods (Admin Only)

```cpp
bool addCourse(const Course& c, std::string& conflictMsg);
bool updateCourse(const std::string& code, const std::string& section, const Course& newData, std::string& conflictMsg);
bool deleteCourse(const std::string& code, const std::string& section);
```

| Method | Parameter | Returns |
|:---|:---|:---|
| `addCourse(c, conflictMsg)` | New course object | `false` = already exists **or time conflict detected** |
| `updateCourse(code, section, newData, conflictMsg)` | Primary key lookup + new data | `false` = course not found **or time conflict detected** |
| `deleteCourse(code, section)` | Primary key lookup | `false` = course not found |

### 2.4 Conflict Detection

```cpp
std::string checkConflict(const Course& c, const std::string& excludeCode, const std::string& excludeSection);
```

Before adding or updating a course, the server automatically checks for **instructor and classroom time conflicts**:

- If the new/updated course's time range overlaps with an existing course taught by the same instructor, a conflict is reported.
- If the new/updated course's time range overlaps with an existing course in the same classroom, a conflict is reported.

Returns a human-readable conflict description (e.g., `"COMP3003 Sec.A (instructor conflict); COMP3021 Sec.A (classroom conflict)"`), or empty string if no conflict.

### 2.5 Internal Implementation Details

- Database connection string: `host=... port=... user=... password=... dbname=... connect_timeout=10`
- Thread Safe: all public methods are protected by `std::mutex mtx_`
- Automatic reconnection on disconnect: `ensureConnection()` checks `PQstatus` before each operation and reconnects automatically if the status is abnormal
- Query results use `rowToCourse()` helper which handles both 8-field and 10-field (with `must`/`mustnot`) schemas

---

## 3. UserManager — User Authentication and Management

[UserManager.h](UserManager.h) L20-44

### 3.1 Constructor and Initialization

```cpp
UserManager(const std::string& host, int port,
            const std::string& user, const std::string& password,
            const std::string& dbname);
~UserManager();
bool init();
```

### 3.2 Authentication

```cpp
enum class AuthResult { SUCCESS, INVALID_PASSWORD, USER_NOT_FOUND, USER_DISABLED };
AuthResult authenticate(const std::string& username, const std::string& password);
```

Authentication Flow:
1. Query the `users` table for the row matching `username`
2. Check if account is disabled (`enabled = false`) → return `USER_DISABLED`
3. Use **Argon2id** to verify the password against the stored hash
4. Return `SUCCESS` / `INVALID_PASSWORD` / `USER_NOT_FOUND` / `USER_DISABLED`

### 3.3 Password Hashing

```cpp
static std::string hashPassword(const std::string& password);
static bool verifyPassword(const std::string& encodedHash, const std::string& password);
```

Password hashing uses **Argon2id** (Password Hashing Competition winner):

| Parameter | Value |
|:---|:---|
| Time cost | 3 iterations |
| Memory cost | 65536 KiB (64 MB) |
| Parallelism | 4 threads |
| Hash length | 32 bytes |
| Salt length | 16 bytes (random via OpenSSL `RAND_bytes`) |

### 3.4 Role and Status Query

```cpp
std::string getRole(const std::string& username);
bool userExists(const std::string& username);
bool isEnabled(const std::string& username);
```

`getRole()` returns `"admin"`, `"student"`, or `"sudo"`.

### 3.5 User Management (Sudo Only)

```cpp
bool createUser(const std::string& username, const std::string& password, const std::string& role);
bool updateUser(const std::string& oldUsername, const std::string& newUsername, const std::string& password, const std::string& role);
bool updateUsername(const std::string& oldUsername, const std::string& newUsername);
bool updatePassword(const std::string& username, const std::string& newPassword);
bool updateRole(const std::string& username, const std::string& newRole);
bool disableUser(const std::string& username);
bool enableUser(const std::string& username);
bool deleteUser(const std::string& username);
std::vector<UserRecord> listUsers();
```

| Method | Description |
|:---|:---|
| `createUser()` | Create new user with Argon2id hashed password. Cannot create sudo accounts. |
| `updateUser()` | Full update: username + password + role in one operation |
| `updateUsername()` | Rename a user |
| `updatePassword()` | Change password (re-hashes with Argon2id) |
| `updateRole()` | Change user role |
| `disableUser()` | Soft-disable: sets `enabled = false`. Disabled users cannot log in. |
| `enableUser()` | Re-enable a disabled account |
| `deleteUser()` | Permanently remove from database. Cannot delete sudo accounts. |
| `listUsers()` | Returns all users with username, role, and enabled status |

### 3.6 Internal Details

- Password hash: uses **Argon2id** via `argon2.h` (reference implementation compiled from source)
- Thread Safe: `std::mutex mtx_` protects all database operations
- Automatic reconnection on disconnect: same `ensureConnection()` logic as `Database`

---

## 4. ClientHandler — Request Dispatch Handler

[ClientHandler.h](ClientHandler.h) / [ClientHandler.cpp](ClientHandler.cpp)

### 4.1 Constructor

```cpp
ClientHandler(SOCKET sock, Database& db, UserManager& userMgr);
```

Binds to a client socket and holds references to `Database` and `UserManager`.

### 4.2 Core Methods

```cpp
Response handleRequest(const Request& req);
```

Dispatches to internal handler functions based on `RequestType`:

| `RequestType` | Handler | Required Role | Logic Summary |
|:---|:---|:---|:---|
| `LOGIN` | `handleLogin()` | — | Calls `UserManager::authenticate()`, sets `currentUser_` / `currentRole_` on success. Returns role in message: `"Login successful\|admin"`. Checks for disabled accounts. |
| `LOGOUT` | Inline | — | Clears `currentUser_` / `currentRole_`, returns SUCCESS |
| `QUERY_COURSE` | `handleQuery()` | — | `db_.queryByCourse(param1)` |
| `QUERY_INSTRUCTOR` | `handleQuery()` | — | `db_.queryByInstructor(param1)` |
| `QUERY_ALL` | `handleQuery()` | — | `db_.queryAll()` |
| `QUERY_TIMESLOT` | `handleQuery()` | — | `db_.queryByTimeSlot(param1, param2)` |
| `ADD_COURSE` | `handleAdd()` | admin | Checks admin role → `db_.addCourse(courseData, conflictMsg)` → returns conflict message if time conflict |
| `UPDATE_COURSE` | `handleUpdate()` | admin | Checks admin role → `db_.updateCourse(param1, param2, courseData, conflictMsg)` → returns conflict message if time conflict |
| `DELETE_COURSE` | `handleDelete()` | admin | Checks admin role → `db_.deleteCourse(param1, param2)` |
| `UPDATE_PROFILE` | `handleUpdateProfile()` | logged-in | Updates own username (`param1`) and/or password. Sudo accounts cannot update profile. |
| `LIST_USERS` | `handleListUsers()` | sudo | Returns all users with username, role, and enabled status |
| `CREATE_USER` | `handleCreateUser()` | sudo | Creates user with username, password, role (`param1`). Cannot create sudo accounts. |
| `UPDATE_USER` | `handleUpdateUser()` | sudo | Updates target user (`param1`): new username (`param2`), password, role (`param3`). Cannot modify sudo. |
| `DISABLE_USER` | `handleDisableUser()` | sudo | Soft-disables user account (`param1`). Cannot disable self. |
| `ENABLE_USER` | `handleEnableUser()` | sudo | Re-enables a disabled user account (`param1`). |
| `DELETE_USER` | `handleDeleteUser()` | sudo | Permanently deletes user (`param1`). Cannot delete self or sudo. |
| `UNKNOWN` | Inline | — | Returns `ERROR_MALFORMED` |

### 4.3 State Management

```cpp
void setCurrentUser(const std::string& user);
void setCurrentRole(const std::string& role);
std::string getCurrentUser() const;
std::string getCurrentRole() const;
SOCKET getSocket() const;
void closeSocket();
```

---

## 5. Protocol — Binary Protobuf with Length-Prefix Framing

[Protocol.h](Protocol.h) / [dcn.proto](../../../Protocol/dcn.proto)

### 5.1 Wire Format

All messages use an 8-byte fixed header followed by an encrypted Protobuf payload:

```
[0xDC 0xA1][ver 0x01][flags][uint32_BE payload_length][encrypted protobuf payload]
 \_ magic _/ \_ ver _/ \_ 1B _/ \_____ 4B length _____/ \_____ variable ______/
```

| Field | Offset | Size | Description |
|:---|:---|:---|:---|
| Magic | 0 | 2 | `0xDC 0xA1` — packet identifier |
| Version | 2 | 1 | `0x01` — protocol version |
| Flags | 3 | 1 | `0x00` = request, `0x01` = response, `0x02` = notification |
| Payload length | 4 | 4 | Big-endian uint32, max 16 MiB |
| Payload | 8 | variable | AES-256-GCM encrypted `dcn.Request` / `dcn.Response` |

### 5.2 Enumerations

```cpp
enum class RequestType {
    LOGIN, LOGOUT,
    QUERY_COURSE, QUERY_INSTRUCTOR, QUERY_ALL, QUERY_TIMESLOT,
    ADD_COURSE, UPDATE_COURSE, DELETE_COURSE,
    BLOCK_COURSE, UNBLOCK_COURSE,
    UPDATE_PROFILE,
    LIST_USERS, CREATE_USER, UPDATE_USER,
    DISABLE_USER, ENABLE_USER, DELETE_USER,
    UNKNOWN
};

enum class ResponseStatus {
    SUCCESS, FAILURE,
    ERROR_MALFORMED, ERROR_UNAUTHORIZED, ERROR_NOT_FOUND
};
```

### 5.3 Data Structures

```cpp
struct Course {
    std::string code;       // Course code     e.g. "COMP3003"
    std::string title;      // Course name     e.g. "Data Communications and Networking"
    std::string section;    // Section         e.g. "A"
    std::string instructor; // Instructor      e.g. "Prof. Zhang"
    std::string day;        // Day of week     e.g. "Mon"
    std::string startTime;  // Start time      e.g. "10:00"
    std::string endTime;    // End time        e.g. "11:30"
    std::string classroom;  // Classroom       e.g. "T301"
    std::string must;       // Prerequisites   e.g. "COMP3013,COMP3021"
    std::string mustnot;    // Conflicts       e.g. "COMP3061"
};

struct UserInfo {
    std::string username;
    std::string role;       // "student", "admin", or "sudo"
    bool enabled = true;    // Soft-delete flag
};

struct Request {
    RequestType type = RequestType::UNKNOWN;
    std::string username;
    std::string password;
    std::string param1;    // Query param / target username / etc.
    std::string param2;    // Query param / new username / etc.
    std::string param3;    // Role / etc.
    Course courseData;     // Course data for ADD/UPDATE
};

struct Response {
    ResponseStatus status = ResponseStatus::FAILURE;
    std::string message;           // Response Message
    std::vector<Course> courses;   // Query Result, 0~N entries
    std::vector<UserInfo> users;   // User list (LIST_USERS), 0~N entries
};
```

### 5.4 Serialization / Deserialization

```cpp
namespace Protocol {

    // 8-byte header constants
    constexpr uint16_t MAGIC = 0xDCA1;
    constexpr uint8_t VERSION = 0x01;
    constexpr uint8_t FLAG_RESPONSE = 0x01;
    constexpr uint8_t FLAG_NOTIFY = 0x02;
    constexpr size_t HEADER_SIZE = 8;
    constexpr uint32_t MAX_PAYLOAD = 16 * 1024 * 1024;

    // Header build/parse
    void buildHeader(uint8_t header[8], uint8_t flags, uint32_t payloadLen);
    bool parseHeader(const uint8_t header[8], uint8_t& flags, uint32_t& payloadLen);

    // Protobuf <-> internal types
    Request parseRequest(const std::vector<uint8_t>& data);       // Protobuf -> Request
    std::vector<uint8_t> serializeResponse(const Response& resp); // Response -> Protobuf
    std::vector<uint8_t> serializeNotification(const std::string& msg); // Notification -> Protobuf

}
```

### 5.5 Request Field Mapping

| `RequestType` | `username` | `password` | `param1` | `param2` | `param3` | `courseData` |
|:---|:---|:---|:---|:---|:---|:---|
| `LOGIN` | username | password | | | | |
| `LOGOUT` | username | | | | | |
| `QUERY_COURSE` | | | course code | | | |
| `QUERY_INSTRUCTOR` | | | instructor | | | |
| `QUERY_ALL` | | | | | | |
| `QUERY_TIMESLOT` | | | day | time | | |
| `ADD_COURSE` | | | | | | new course |
| `UPDATE_COURSE` | | | code | section | | updated fields |
| `DELETE_COURSE` | | | code | section | | |
| `BLOCK_COURSE` | | | code | section | | |
| `UNBLOCK_COURSE` | | | code | section | | |
| `UPDATE_PROFILE` | | new password | new username | | | |
| `LIST_USERS` | | | | | | |
| `CREATE_USER` | username | password | role | | | |
| `UPDATE_USER` | | new password | target user | new username | new role | |
| `DISABLE_USER` | | | target user | | | |
| `ENABLE_USER` | | | target user | | | |
| `DELETE_USER` | | | target user | | | |

---

## 6. Crypto — AES-256-GCM Encryption

[Crypto.h](Crypto.h)

### 6.1 Encryption Method

Uses **AES-256-GCM** (Galois/Counter Mode) authenticated encryption, depending on the OpenSSL library (`libcrypto`). Key derivation uses **PBKDF2-HMAC-SHA256** with 310,000 iterations.

| Property | Value |
|:---|:---|
| Algorithm | AES-256-GCM |
| Key length | 256 bit (32 bytes) |
| Key derivation | PBKDF2-HMAC-SHA256, 310,000 iterations, salt: `DCN2026SALT` |
| Nonce length | 96 bit (12 bytes), randomly generated per encryption |
| Authentication tag | 128 bit (16 bytes), automatically appended to ciphertext |
| Encryption mode | Non-deterministic: same plaintext produces different ciphertext due to random Nonce |
| Dependency | OpenSSL 3.x (`EVP_EncryptInit_ex` / `EVP_DecryptInit_ex` / `PKCS5_PBKDF2_HMAC`) |

### 6.2 Core Functions

```cpp
namespace Crypto {

    std::string encrypt(const std::string& plaintext,
                        const std::string& passphrase = "DCN2026SECURE");

    std::string decrypt(const std::string& ciphertext,
                        const std::string& passphrase = "DCN2026SECURE");
}
```

| Function | Description | Returns |
|:---|:---|:---|
| `encrypt(plaintext, passphrase)` | Derives a 32-byte key using PBKDF2-HMAC-SHA256(passphrase, "DCN2026SALT", 310000), generates a random 12-byte Nonce, encrypts the plaintext, outputs Base64 encoding | Base64(Nonce[12] \|\| Ciphertext \|\| Tag[16]) |
| `decrypt(ciphertext, passphrase)` | Extracts Nonce, ciphertext, and Tag from Base64, decrypts using the same key and verifies the authentication tag | Plaintext, or empty string on authentication failure |

### 6.3 Encoding Utilities

```cpp
// Base64 encoding/decoding (custom implementation, no external library dependency)
inline std::string toBase64(const std::vector<uint8_t>& data);
inline std::vector<uint8_t> fromBase64(const std::string& input);

// Simple digest (AES SBOX-based hash, used for legacy purposes)
inline std::string simpleHash(const std::string& input);
```

### 6.4 Encryption Flow

```
plaintext -> PBKDF2-HMAC-SHA256(passphrase, "DCN2026SALT", 310000) -> 32B key
         -> RandomNonce[12]
         -> AES-256-GCM encrypt(key, nonce, plaintext) -> (ciphertext, tag[16])
         -> Base64(nonce[12] || ciphertext || tag[16]) -> wire

wire     -> Base64 decode -> nonce[12], ciphertext, tag[16]
         -> PBKDF2-HMAC-SHA256(passphrase, "DCN2026SALT", 310000) -> 32B key
         -> AES-256-GCM decrypt(key, nonce, ciphertext, tag) -> plaintext (or authentication failure)
```

### 6.5 Multi-platform Implementation

| Platform | Encryption Library | Key Derivation | File |
|:---|:---|:---|:---|
| C++ Server | OpenSSL `EVP_EncryptInit_ex` / `EVP_DecryptInit_ex` | OpenSSL `PKCS5_PBKDF2_HMAC` | [Crypto.h](Crypto.h) |
| Python TCP Server | `cryptography.hazmat.primitives.ciphers.aead.AESGCM` | `hashlib.pbkdf2_hmac` | [crypto.py](../../Docker/tcp-server/crypto.py) |
| Flutter/Dart | `pointycastle` (AES/GCM) | `KeyDerivator('SHA-256/HMAC/PBKDF2')` | [crypto_service.dart](../../AndroidApp/lib/services/crypto_service.dart) |
| C# Client GUI | `System.Security.Cryptography.AesGcm` | `System.Security.Cryptography.Rfc2898DeriveBytes` | [NetworkService.cs](../../ClientGUI/Services/NetworkService.cs) |

All platforms share the same key derivation parameters: PBKDF2-HMAC-SHA256 with salt `DCN2026SALT` and 310,000 iterations. The encryption format is fully compatible across platforms.

---

## 7. Logger — Logging System

[Logger.h](Logger.h)

### 7.1 Singleton Access

```cpp
Logger& logger = Logger::instance();
```

### 7.2 Configuration

```cpp
void setLogFile(const std::string& path);   // Set log file path (append mode), pass empty to stop file output
void setCallback(LogCallback cb);           // Set callback function for real-time log retrieval (Qt version uses this for UI display)
// typedef std::function<void(const std::string&)> LogCallback;
```

### 7.3 Write Log

```cpp
void info(const std::string& msg);    // [YYYY-MM-DD HH:MM:SS] [INFO]  ...
void warn(const std::string& msg);    // [YYYY-MM-DD HH:MM:SS] [WARN]  ...
void error(const std::string& msg);   // [YYYY-MM-DD HH:MM:SS] [ERROR] ...
```

Thread Safe: all output is protected by `CRITICAL_SECTION`, safe for multi-threaded concurrent writes.

---

## 8. SystemMonitor — System Monitoring (Only Qt GUI)

[SystemMonitor.h](SystemMonitor.h)

> **Dependency**: `QObject`, `QTimer`. Only used in `main.cpp` (Qt GUI version); the CLI version does not include this module.

### 8.1 Constructor and Control

```cpp
explicit SystemMonitor(QObject* parent = nullptr);
~SystemMonitor();
void start(int intervalMs = 2000);   // Start periodic collection, default 2-second interval
void stop();                         // Stop collection
```

### 8.2 Data Access

```cpp
double cpuUsage() const;           // CPU usage (0.0 ~ 100.0)
double memoryUsage() const;        // Memory usage (0.0 ~ 100.0)
quint64 totalMemoryMB() const;     // Total memory (MB)
quint64 usedMemoryMB() const;      // Used memory (MB)
quint64 netBytesSent() const;      // Cumulative bytes sent
quint64 netBytesReceived() const;  // Cumulative bytes received
double netSendRate() const;        // Send rate (bytes/s)
double netRecvRate() const;        // Receive rate (bytes/s)
```

### 8.3 Qt Signals

```cpp
signals:
    void statsUpdated();  // Emitted after each collection completes, UI can bind to refresh
```

### 8.4 Collection Methods

| Metric | Collection API |
|:---|:---|
| CPU | `GetSystemTimes()` — computes idle/kernel/user time deltas |
| Memory | `GlobalMemoryStatusEx()` |
| Network | `GetIfTable2()` — aggregates send/receive bytes across all non-loopback interfaces |

---

## 9. HashGen — Password Hash Generator

[HashGen.cpp](HashGen.cpp)

A standalone CLI utility for generating Argon2id password hashes offline.

```bash
HashGen.exe
```

Prompts for a password and outputs the Argon2id encoded hash string, which can be directly inserted into the `users` table. Uses the same parameters as `UserManager::hashPassword()`: m=65536, t=3, p=4, hash_len=32, salt_len=16.

---

## Typical Call Flow

```
                        Client
                          | TCP connect
                          v
+----------------------------------------------------------+
|  Server::workerLoop()                                    |
|    +- WSARecv -> received 8-byte header + encrypted data |
|    +- Protocol::parseHeader() extract flags + length     |
|    +- Crypto::decryptRaw() decrypt protobuf payload      |
|    +- Protocol::parseRequest() protobuf -> Request       |
|    +- ClientHandler::handleRequest()                     |
|    |    +- UserManager::authenticate()  (on LOGIN)       |
|    |    |    +- Argon2id verify against stored hash      |
|    |    |    +- Check enabled status (soft-delete)       |
|    |    +- Database::queryByXxx()       (on QUERY)       |
|    |    +-- Database::add/update/delete  (on ADMIN)      |
|    |    |    +- checkConflict() (instructor/classroom)   |
|    |    +- UserManager::createUser()    (on CREATE_USER) |
|    |    +- UserManager::disableUser()   (on DISABLE_USER)|
|    +- Protocol::serializeResponse() Response -> protobuf |
|    +- Crypto::encryptRaw() encrypt protobuf payload      |
|    +- Protocol::buildHeader() 8-byte header              |
|    +- WSASend -> header + encrypted response             |
|    +- (on successful ADMIN write operation)              |
|    +- broadcastNotification("NOTIFY DATA_CHANGED")       |
|         +- broadcast to all other clients                |
+----------------------------------------------------------+
```

---

## Thread Safety Notes

| Class | Protection Mechanism | Description |
|:---|:---|:---|
| `Server` | `std::recursive_mutex clientsMtx_` | Protects `clients_` hash table |
| `Database` | `std::mutex mtx_` | All public methods are locked |
| `UserManager` | `std::mutex mtx_` | All public methods are locked |
| `ClientHandler` | No internal lock | Each instance is handled by only one IOCP worker thread; no additional lock needed |
| `Logger` | `CRITICAL_SECTION cs_` | Windows native critical section |
| `Crypto` | Stateless | Pure functions, naturally thread-safe |
| `SystemMonitor` | QTimer main thread | Qt event loop drives, only main thread accesses |

---

## Build Configuration

[CMakeLists.txt](CMakeLists.txt)

| Target | Source | Dependencies | Notes |
|:---|:---|:---|:---|
| `ServerCLI` | `main_cli.cpp`, `Server.cpp` + common | OpenSSL, PostgreSQL, Argon2, ws2_32 | Always built |
| `Server` (GUI) | `main.cpp`, `MainWindow.*`, `SystemMonitor.*`, `Server.cpp` + common | Qt6::Widgets + above | Only when Qt6 found |
| `HashGen` | `HashGen.cpp` | OpenSSL, Argon2 | Standalone utility |

Argon2 is compiled from local source at `Apps/Server/argon2_local/`.
