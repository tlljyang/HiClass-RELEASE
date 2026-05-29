#pragma once
#include <iostream>
#include <cstdio>
#include <string>
#include <ctime>
#include <chrono>
#include <functional>
#include <windows.h>

using LogCallback = std::function<void(const std::string&)>;

class Logger {
public:
    static Logger& instance() {
        static Logger inst;
        return inst;
    }

    void setLogFile(const std::string& path) {
        EnterCriticalSection(&cs_);
        if (logFile_) { std::fclose(logFile_); logFile_ = nullptr; }
        logFile_ = std::fopen(path.c_str(), "a");
        LeaveCriticalSection(&cs_);
    }

    void setCallback(LogCallback cb) {
        EnterCriticalSection(&cs_);
        callback_ = cb;
        LeaveCriticalSection(&cs_);
    }

    void info(const std::string& msg)  { log("INFO", msg); }
    void warn(const std::string& msg)  { log("WARN", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }

    ~Logger() {
        if (logFile_) { std::fclose(logFile_); logFile_ = nullptr; }
        DeleteCriticalSection(&cs_);
    }

private:
    Logger() : logFile_(nullptr) {
        InitializeCriticalSection(&cs_);
    }

    CRITICAL_SECTION cs_;
    FILE* logFile_;
    LogCallback callback_;

    std::string timestamp() {
        auto now = std::chrono::system_clock::now();
        auto time = std::chrono::system_clock::to_time_t(now);
        struct tm tmBuf;
        localtime_s(&tmBuf, &time);
        char buf[64];
        std::strftime(buf, sizeof(buf), "%Y-%m-%d %H:%M:%S", &tmBuf);
        return std::string(buf);
    }

    void log(const std::string& level, const std::string& msg) {
        EnterCriticalSection(&cs_);
        std::string line = "[" + timestamp() + "] [" + level + "] " + msg;
        if (logFile_) {
            std::fprintf(logFile_, "%s\n", line.c_str());
            std::fflush(logFile_);
        }
        if (callback_) {
            LogCallback cb = callback_;  // copy under lock
            LeaveCriticalSection(&cs_);
            cb(line);
            return;
        }
        LeaveCriticalSection(&cs_);
    }
};
