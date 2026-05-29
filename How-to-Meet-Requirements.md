# How to Meet Requirements

## This document maps each requirement of **Assignment 2: Course Timetable Inquiry System** to the project's implementation and corresponding source code locations.

---

## IV. Functional Requirements

### (1) Database Module

> Store course timetable data, including: Course code, Course title, Section, Instructor, Time (day and duration), and Classroom.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Course data storage | PostgreSQL database, `courses` table contains all fields: `code`, `title`, `section`, `instructor`, `day`, `startTime`, `endTime`, `classroom`, `must`, `mustnot` | [init.sql](Code/Modified/Docker/init_db/init.sql) L1-13 / [数据库结构备份](../../Data/数据库结构备份%2026.5.13.sql) |
| Database access layer | `Database` class wraps libpq, provides `init()`, `queryBy*()`, `addCourse()` (with conflict detection), `updateCourse()` (with conflict detection), `deleteCourse()`, `getAllCourses()` | [Database.cpp](Code/Modified/Server/Database.cpp) / [Database.h](Code/Modified/Server/Database.h) |
| Conflict detection | `checkConflict()` method detects instructor and classroom time overlaps before ADD/UPDATE operations | [Database.cpp](Code/Modified/Server/Database.cpp) L143-172 |
| Course data model | C++ side: `struct Course` with 10 fields (including `must`/`mustnot`); C# side: `class Course` with corresponding properties; Dart: `class Course` | [Protocol.h](Code/Modified/Server/Protocol.h) L38-49 / [Course.cs](Code/Modified/ClientGUI/Models/Course.cs) / [course.dart](Code/Modified/AndroidApp/lib/models/course.dart) |
| Real course data | Provides AY2025-26 Semester 2 complete course Excel and Python import script | [Data/](Data/) |

**Note**: The assignment allows file-based (CSV/TXT) or embedded database (SQLite); this project uses **PostgreSQL** with full SQL support.

---

### (2) Query Module (Client-Side)

> Allow users to: search by course code, search by instructor, view all courses for a given semester. Display results in a clear and readable format.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Search by course code | Client builds `QUERY COURSE <code>` request, server uses fuzzy matching (`LIKE '%' || UPPER($1) || '%'`) | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) / [Protocol.h](Code/Modified/Server/Protocol.h) `QUERY_COURSE` / [Database.cpp](Code/Modified/Server/Database.cpp) L72-88 |
| Search by instructor | Client builds `QUERY INSTRUCTOR <name>` request, supports autocomplete suggestions | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) / [query_screen.dart](Code/Modified/AndroidApp/lib/screens/query_screen.dart) |
| View all courses | Client builds `QUERY ALL` request | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) |
| Result display | WinUI 3 uses ListView/DataGrid for table display; Flutter uses ListView + Card widget; Web uses table with Radix UI | [QueryPage.xaml](Code/Modified/ClientGUI/Views/QueryPage.xaml) / [query_screen.dart](Code/Modified/AndroidApp/lib/screens/query_screen.dart) / [dashboard/page.tsx](Code/Modified/Docker/web/src/app/dashboard/page.tsx) |
| Advanced search (Bonus) | Supports timeslot-based (Day + Time) query `QUERY TIMESLOT` | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) |

---

### (3) User Management Module

> Support at least two roles: Student (default): query-only access; Administrator: full access. Administrator functions: add, update, and delete timetable records. Authentication (simple username/password) is required for administrator access.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Role system | `users` table `role` column distinguishes `student`, `admin`, and `sudo` | [init.sql](Code/Modified/Docker/init_db/init.sql) L15-19 |
| User authentication | `UserManager::authenticate()` — reads Argon2id hash from database and verifies password, checks `enabled` status (soft-delete) | [UserManager.cpp](Code/Modified/Server/UserManager.cpp) L79-101 / [UserManager.h](Code/Modified/Server/UserManager.h) |
| Password storage | **Argon2id** password hashing (m=65536, t=3, p=4, hash_len=32, salt_len=16); includes `HashGen.cpp` tool | [UserManager.cpp](Code/Modified/Server/UserManager.cpp) L36-62 / [HashGen.cpp](Code/Modified/Server/HashGen.cpp) |
| Access control | `ClientHandler::handleRequest()` checks role before processing: `admin` for course CRUD, `sudo` for user management, rejects with `ERROR_UNAUTHORIZED` | [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) |
| User management (sudo) | Full user account management: create, update (username/password/role), enable/disable (soft-delete), delete. Cannot modify sudo accounts. | [UserManager.cpp](Code/Modified/Server/UserManager.cpp) / [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) |
| Profile update | Users can update their own username and password via `UPDATE_PROFILE` request | [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) L148-173 |
| Default accounts | Pre-configured 6 accounts: admin / student1~3 / guest / sudo with Argon2id hashes | [init.sql](Code/Modified/Docker/init_db/init.sql) L59-67 |
| Client login | WinUI 3 LoginPage + Flutter LoginScreen + Web login page, all with IP/Port/Username/Password inputs | [LoginPage.xaml](Code/Modified/ClientGUI/Views/LoginPage.xaml) / [login_screen.dart](Code/Modified/AndroidApp/lib/screens/login_screen.dart) / [login/page.tsx](Code/Modified/Docker/web/src/app/login/page.tsx) |

---

### (4) Information Update Module

> Allow administrators to: modify specific fields (e.g., time or classroom), add new course entries, and delete outdated entries. Changes must be reflected immediately for all connected clients.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Add course | Admin builds `ADD\n<serialized-course>` request, Server calls `Database::addCourse()` with conflict detection | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) / [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) L88-104 |
| Update course | Admin builds `UPDATE <code> <section>\n<serialized-course>` request, Server merges fields and checks conflicts | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) / [Database.cpp](Code/Modified/Server/Database.cpp) L205-270 |
| Delete course | Admin builds `DELETE <code> <section>` request | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) |
| Conflict detection | Server validates instructor/classroom time conflicts on ADD and UPDATE, returns descriptive error message | [Database.cpp](Code/Modified/Server/Database.cpp) L143-172 `checkConflict()` |
| Real-time broadcast | On successful ADD/UPDATE/DELETE, Server iterates all connected clients, pushes notification into `pendingNotifications_` queue, sends on next write | [Server.h](Code/Modified/Server/Server.h) L48,136-137 / [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) |
| Admin UI (Windows) | Pivot tabs: View All / Add / Update / Delete | [AdminPage.xaml](Code/Modified/ClientGUI/Views/AdminPage.xaml) |
| Admin UI (Android) | Tabs: Add / Update / Delete / View All | [admin_screen.dart](Code/Modified/AndroidApp/lib/screens/admin_screen.dart) |
| Admin UI (Web) | Dashboard Admin tab (admin role only) | [dashboard/page.tsx](Code/Modified/Docker/web/src/app/dashboard/page.tsx) |
| Sudo UI (Windows) | User management: Create / Update / Disable-Enable / Delete users | [SudoPage.xaml](Code/Modified/ClientGUI/Views/SudoPage.xaml) |
| Sudo UI (Android) | User management: View All / Create / Update / Disable-Enable users | [sudo_screen.dart](Code/Modified/AndroidApp/lib/screens/sudo_screen.dart) |

---

### (5) Networking and Concurrency Module

> Implement using Windows Sockets (Winsock) in C++, support at least 5 concurrent client connections, use multithreading or I/O multiplexing.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Network API | Winsock2 (`WSAStartup`, `WSASocket`, `WSARecv`, `WSASend`) | [Server.cpp](Code/Modified/Server/Server.cpp) `start()` function |
| Concurrency model | **I/O Completion Port (IOCP)** — uses `CreateIoCompletionPort` + `GetQueuedCompletionStatus`, with `AcceptEx` for async connection accepting. Configurable thread count (default: `std::thread::hardware_concurrency`) | [Server.cpp](Code/Modified/Server/Server.cpp) / [Server.h](Code/Modified/Server/Server.h) L20-25 |
| Concurrency capacity | IOCP + thread pool model; tested up to 100 concurrent connections (see [Conclusion.md](Pressure%20Test/Conclusion.md)) | [Server.h](Code/Modified/Server/Server.h) `threadCount_` |
| Client connection | Each client gets dedicated `ClientContext` (socket, buffer, user, role, stats) | [Server.h](Code/Modified/Server/Server.h) L38-56 |
| Logging | `Logger` singleton logs all connections/disconnections/requests/errors to `server.log` | [Logger.h](Code/Modified/Server/Logger.h) |
| Docker TCP server | Python asyncio TCP server as alternative implementation | [server.py](Code/Modified/Docker/tcp-server/server.py) |

**Note**: The assignment requires multithreading or select(); this project uses **multithreading + IOCP** (the most efficient async I/O model on Windows).

---

### (6) Communication Protocol

> Define a simple application-layer protocol. Protocol must include: request format, response format, and error messages.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Protocol definition | Binary Protobuf protocol with 8-byte length-prefix framing (`[0xDC 0xA1][0x01][flags][uint32_BE len]`), all transmissions AES-256-GCM encrypted. Protobuf definition in `dcn.proto`. | [Protocol.h](Code/Modified/Server/Protocol.h) / [dcn.proto](Protocol/dcn.proto) / [protocol.py](Code/Modified/Docker/tcp-server/protocol.py) |
| Request format | 18 Protobuf request types: LOGIN, LOGOUT, QUERY_COURSE/INSTRUCTOR/ALL/TIMESLOT, ADD/UPDATE/DELETE_COURSE, BLOCK/UNBLOCK_COURSE, UPDATE_PROFILE, LIST/CREATE/UPDATE/DISABLE/ENABLE/DELETE_USER | [Protocol.h](Code/Modified/Server/Protocol.h) L14-34 `RequestType` enum / [dcn.proto](Protocol/dcn.proto) |
| Response format | Protobuf `dcn.Response` message: `status` + `message` + repeated `courses[]` + repeated `users[]` | [Protocol.h](Code/Modified/Server/Protocol.h) L233-249 `serializeResponse()` |
| Error codes | `SUCCESS` / `FAILURE` / `ERROR_MALFORMED` / `ERROR_UNAUTHORIZED` / `ERROR_NOT_FOUND` — 5 status types total | [Protocol.h](Code/Modified/Server/Protocol.h) L40-46 `ResponseStatus` enum |

---

## V. Non-Functional Requirements

> Handle invalid or malformed requests gracefully, prevent crashes, ensure reasonable response time under concurrent access, maintain clean and modular code structure.

| Requirement | Implementation | Source Location |
|:---|:---|:---|
| Invalid input handling | `RequestParser` returns `UNKNOWN` type on failure; Server responds with `ERROR_MALFORMED` | [Protocol.h](Code/Modified/Server/Protocol.h) L135-191 `parseRequest()` |
| Crash prevention | All DB operations wrapped in error checks; graceful socket closure on network errors; signal handling (SIGINT/SIGTERM) for graceful shutdown | [Server.cpp](Code/Modified/Server/Server.cpp) `stop()` / [Database.cpp](Code/Modified/Server/Database.cpp) `ensureConnection()` |
| Concurrency performance | IOCP async I/O + thread pool, non-blocking handling of multiple clients, ensuring controllable response latency | [Server.cpp](Code/Modified/Server/Server.cpp) |
| Modular structure | Server is split into 8 independent modules: `Server` (Networking), `ClientHandler` (Business), `Database` (Data + Conflicts), `UserManager` (Auth), `Protocol` (Protocol), `Crypto` (Encryption), `Logger` (Logging), `SystemMonitor` (Monitoring) | All files under `Server/` directory |
| Client modularization | C# side separates Models/Services/Views; Flutter side uses screens/models/services/providers/widgets | [ClientGUI/](Code/Modified/ClientGUI/) / [AndroidApp/](Code/Modified/AndroidApp/) |
| Security | Argon2id password hashing, PBKDF2 key derivation, AES-256-GCM authenticated encryption, parameterized SQL queries | [UserManager.cpp](Code/Modified/Server/UserManager.cpp) / [Crypto.h](Code/Modified/Server/Crypto.h) / [Database.cpp](Code/Modified/Server/Database.cpp) |

---

## VI. Bonus Features

> GUI client, advanced search (by time slot), data caching, encryption / secure communication.

| Bonus Feature | Implementation | Source Location |
|:---|:---|:---|
| **GUI Client (Windows)** | WinUI 3 desktop app with Login, Query (with timetable grid + AI), Admin, and Sudo (user management) pages, Frame navigation architecture | [ClientGUI/](Code/Modified/ClientGUI/) |
| **GUI Client (Android)** | Flutter app, Material Design 3, chip-based search toggle, Riverpod state management, timetable grid, AI queries, sudo user management | [AndroidApp/](Code/Modified/AndroidApp/) |
| **Web Dashboard** | Next.js 14 single-page app with Dashboard, Courses, Timetable, Admin, Connections, Logs tabs | [web/](Code/Modified/Docker/web/) |
| **Advanced search: by timeslot** | `QUERY TIMESLOT <day> <time>` command, client includes Day Spinner + Time input | [Protocol.cs](Code/Modified/ClientGUI/Models/Protocol.cs) / [query_screen.dart](Code/Modified/AndroidApp/lib/screens/query_screen.dart) |
| **Data Caching** | Windows client `CacheService` + Flutter `CacheService` cache query results, reducing network requests | [CacheService.cs](Code/Modified/ClientGUI/Services/CacheService.cs) / [cache_service.dart](Code/Modified/AndroidApp/lib/services/cache_service.dart) |
| **AES-256-GCM encrypted communication** | AES-256-GCM authenticated encryption with PBKDF2-HMAC-SHA256 key derivation (310,000 iterations). Uses OpenSSL (C++), `cryptography` (Python), `pointycastle` (Flutter/Dart), `AesGcm` (C#). Random 12-byte nonce per message. | [Crypto.h](Code/Modified/Server/Crypto.h) / [crypto.py](Code/Modified/Docker/tcp-server/crypto.py) / [crypto_service.dart](Code/Modified/AndroidApp/lib/services/crypto_service.dart) / [NetworkService.cs](Code/Modified/ClientGUI/Services/NetworkService.cs) |
| **Binary Protobuf protocol** | Protocol Buffers (Protobuf) binary serialization with 8-byte fixed header framing (magic + version + flags + length prefix). Defined in `dcn.proto` with generated code for C++, C#, Dart, Python. | [dcn.proto](Protocol/dcn.proto) / [Protocol.h](Code/Modified/Server/Protocol.h) / [protocol.py](Code/Modified/Docker/tcp-server/protocol.py) |
| **Server monitoring dashboard** | Qt6 GUI: CPU/memory progress bars, network TX/RX stats, client connection table, scrolling log, uptime | [MainWindow.cpp](Code/Modified/Server/MainWindow.cpp) / [MainWindow.h](Code/Modified/Server/MainWindow.h) |
| **System monitoring** | `SystemMonitor` class collects CPU usage, memory usage, and network throughput; Docker: Celery worker + Redis + Web dashboard | [SystemMonitor.cpp](Code/Modified/Server/SystemMonitor.cpp) / [tasks.py](Code/Modified/Docker/celery-worker/tasks.py) |
| **Real-time notification** | After Admin add/update/delete, broadcasts `NOTIFY DATA_CHANGED` to all connected clients for auto-refresh | [Server.h](Code/Modified/Server/Server.h) L136-137 / [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) |
| **Multi-platform client** | Windows Desktop (WinUI 3) + Android Mobile (Flutter/Dart) + Web Browser (Next.js) | All of [ClientGUI/](Code/Modified/ClientGUI/) + [AndroidApp/](Code/Modified/AndroidApp/) + [web/](Code/Modified/Docker/web/) |
| **One-click launcher (OneKeyStart)** | Avalonia UI desktop app with toggle buttons to start/stop Server & Client, binary detection (red if missing), process monitoring, Docker compose launcher, and ADB installer | [Launcher/MainWindow.axaml.cs](Code/Modified/Launcher/MainWindow.axaml.cs) |
| **Timetable visualization** | Interactive weekly grid (Mon-Fri, 8AM-10PM) on all platforms with color-coded course blocks, conflict/prerequisite indicators, and PNG/image export | [QueryPage.xaml](Code/Modified/ClientGUI/Views/QueryPage.xaml) / [query_screen.dart](Code/Modified/AndroidApp/lib/screens/query_screen.dart) / [dashboard/page.tsx](Code/Modified/Docker/web/src/app/dashboard/page.tsx) |
| **Course prerequisites & conflicts** | `must` (prerequisites) and `mustnot` (conflicts) fields on courses with server-side conflict detection and client-side color-coded validation | [Protocol.h](Code/Modified/Server/Protocol.h) L47-48 / [Database.cpp](Code/Modified/Server/Database.cpp) L143-172 |
| **AI-powered queries** | Windows and Android clients integrate SearXNG web search with OpenAI-compatible LLM to answer questions about teachers and courses | [AIService.cs](Code/Modified/ClientGUI/Services/AIService.cs) / [ai_config.yaml](Code/Modified/ClientGUI/ai_config.yaml) / [ai_service.dart](Code/Modified/AndroidApp/lib/services/ai_service.dart) |
| **Docker stack** | Full containerized deployment: PostgreSQL, Redis, Web Dashboard, Python TCP server, Celery worker — one `docker compose up -d` to start | [docker-compose.yml](Code/Modified/Docker/docker-compose.yml) |
| **User management (sudo)** | Sudo role with full user account management via GUI: create, update (username/password/role), enable/disable (soft-delete), delete. Implemented in WinUI 3 SudoPage and Flutter SudoScreen. | [SudoPage.xaml](Code/Modified/ClientGUI/Views/SudoPage.xaml) / [sudo_screen.dart](Code/Modified/AndroidApp/lib/screens/sudo_screen.dart) |
| **Course blocking** | Users can block/unblock courses to personalize search results via `BLOCK_COURSE` / `UNBLOCK_COURSE` requests | [ClientHandler.cpp](Code/Modified/Server/ClientHandler.cpp) / [query_screen.dart](Code/Modified/AndroidApp/lib/screens/query_screen.dart) |

---

## VII. Assessment Criteria Mapping

| Criterion | Score | Project Strengths |
|:---|:---|:---|
| **Overall Presentation** | 10 | Clear architecture diagrams, comprehensive README, detailed requirements mapping document, well-modularized code, extensive API documentation |
| **Overall Implementation** | 10 | IOCP high concurrency, PostgreSQL enterprise database, Argon2id password security, conflict detection, Protobuf binary protocol, role-based access control (3 tiers), soft-delete, real-time broadcast notifications, multi-platform clients |
| **Bonus Features** | 10 | All bonus items implemented and exceeded: GUI x3 (WinUI 3 + Android + Web), timeslot search, data caching, AES-256-GCM encrypted communication, binary Protobuf protocol, Server monitoring dashboard, system monitoring, real-time notification, multi-platform client, one-click launcher, timetable visualization, AI queries, Docker stack, user management (sudo), course blocking |

---
