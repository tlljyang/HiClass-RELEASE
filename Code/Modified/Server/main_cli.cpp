/*
 * main_cli.cpp
 * Cli入口
 * 李珺阳 26/5/13 更改：改成了外部配置数据库，模块化
*/
#define _WINSOCK_DEPRECATED_NO_WARNINGS
#define _CRT_SECURE_NO_WARNINGS

#include "Server.h"
#include "Logger.h"
#include <iostream>
#include <string>
#include <csignal>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <algorithm>

Server* g_server = nullptr;

static void trim(std::string& s) {
    s.erase(s.begin(), std::find_if(s.begin(), s.end(), [](unsigned char ch) {
        return !std::isspace(ch);
    }));
    s.erase(std::find_if(s.rbegin(), s.rend(), [](unsigned char ch) {
        return !std::isspace(ch);
    }).base(), s.end());
}

static bool loadConfig(const std::string& filePath, PgConfig& cfg) {
    std::ifstream file(filePath);
    if (!file.is_open()) {
        std::cerr << "Warning: Cannot open config file " << filePath
                  << ", using default values." << std::endl;
        return false;
    }
    std::string line;
    while (std::getline(file, line)) {
        trim(line);
        if (line.empty() || line[0] == '#') continue;
        auto eqPos = line.find('=');
        if (eqPos == std::string::npos) continue;
        std::string key = line.substr(0, eqPos);
        std::string value = line.substr(eqPos + 1);
        trim(key);
        trim(value);
        if (key == "host") cfg.host = value;
        else if (key == "port") cfg.port = std::stoi(value);
        else if (key == "user") cfg.user = value;
        else if (key == "password") cfg.password = value;
        else if (key == "dbname") cfg.dbname = value;
    }
    return true;
}

void signalHandler(int) {
    if (g_server) {
        std::cout << "\nShutting down server..." << std::endl;
        g_server->stop();
    }
}

int main(int argc, char* argv[]) {
    unsigned short listenPort = 50000;
    PgConfig pgCfg;
    loadConfig("server.cfg", pgCfg);
    int threadCount = 0;
    if (argc >= 2) listenPort = (unsigned short)atoi(argv[1]);
    if (argc >= 3) threadCount = atoi(argv[2]);

    Logger::instance().setLogFile("server.log");
    Logger::instance().info("Course Server CLI");

    Server server(listenPort, pgCfg, threadCount);
    g_server = &server;

    signal(SIGINT, signalHandler);
    signal(SIGTERM, signalHandler);

    if (!server.start()) {
        Logger::instance().error("Failed to start server");
        return 1;
    }

    std::cout << "Server running on port " << listenPort << "." << std::endl;
    server.run();

    return 0;
}
