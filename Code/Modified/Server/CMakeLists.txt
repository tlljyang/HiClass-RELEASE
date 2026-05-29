cmake_minimum_required(VERSION 3.16)
project(TimetableServer CXX C)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ============================================================
# 外部依赖
# ============================================================
find_package(OpenSSL REQUIRED)
find_package(PostgreSQL REQUIRED)
find_package(Protobuf REQUIRED)

# Qt6 — 可选，仅在有 Qt 的机器上启用
find_package(Qt6 QUIET COMPONENTS Widgets)
if(Qt6_FOUND)
    set(CMAKE_AUTOMOC ON)
    message(STATUS "Qt6 found — building GUI Server + CLI + HashGen")
else()
    message(STATUS "Qt6 not found — building CLI Server + HashGen only")
endif()

# Argon2 — 使用本地源码 (手动克隆: git clone --depth 1 https://gitclone.com/github.com/P-H-C/phc-winner-argon2.git)
set(argon2_src_SOURCE_DIR "${CMAKE_SOURCE_DIR}/../../../Apps/Server/argon2_local")

add_library(argon2 STATIC
    ${argon2_src_SOURCE_DIR}/src/argon2.c
    ${argon2_src_SOURCE_DIR}/src/core.c
    ${argon2_src_SOURCE_DIR}/src/blake2/blake2b.c
    ${argon2_src_SOURCE_DIR}/src/thread.c
    ${argon2_src_SOURCE_DIR}/src/encoding.c
    ${argon2_src_SOURCE_DIR}/src/ref.c
)
target_include_directories(argon2 PUBLIC
    ${argon2_src_SOURCE_DIR}/include
    ${argon2_src_SOURCE_DIR}/src
)
target_compile_definitions(argon2 PRIVATE _CRT_SECURE_NO_WARNINGS)

# ============================================================
# 公共源文件 (无平台依赖)
# ============================================================
add_library(common_src OBJECT
    Database.cpp
    UserManager.cpp
    ClientHandler.cpp
    dcn.pb.cc
)
target_include_directories(common_src PUBLIC ${PostgreSQL_INCLUDE_DIRS} ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(common_src PUBLIC
    ws2_32
    mswsock
    iphlpapi
    ${PostgreSQL_LIBRARIES}
    OpenSSL::Crypto
    argon2
    protobuf::libprotobuf
)

# ============================================================
# ServerCLI — 无 GUI，始终构建
# ============================================================
add_executable(ServerCLI main_cli.cpp Server.cpp)
target_link_libraries(ServerCLI PRIVATE common_src)

# ============================================================
# Server (GUI) — 仅 Qt 可用时构建
# ============================================================
if(Qt6_FOUND)
    add_executable(Server WIN32
        main.cpp
        MainWindow.cpp
        MainWindow.h
        SystemMonitor.cpp
        SystemMonitor.h
        Server.h
        Server.cpp
    )
    target_compile_definitions(Server PRIVATE USE_QT)
    target_link_libraries(Server PRIVATE common_src Qt6::Widgets)
endif()

# ============================================================
# HashGen — 离线密码哈希生成器
# ============================================================
add_executable(HashGen HashGen.cpp)
target_include_directories(HashGen PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(HashGen PRIVATE OpenSSL::Crypto argon2)
