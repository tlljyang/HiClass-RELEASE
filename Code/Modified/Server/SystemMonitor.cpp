#include "SystemMonitor.h"
#include <cstring>

SystemMonitor::SystemMonitor(QObject* parent)
    : QObject(parent), timer_(new QTimer(this)) {
    connect(timer_, &QTimer::timeout, this, &SystemMonitor::pollStats);
    lastPollTick_ = GetTickCount();
}

SystemMonitor::~SystemMonitor() {
    stop();
}

void SystemMonitor::start(int intervalMs) {
    updateCpu();
    updateMemory();
    updateNetwork();
    lastPollTick_ = GetTickCount();
    timer_->start(intervalMs);
}

void SystemMonitor::stop() {
    timer_->stop();
}

void SystemMonitor::pollStats() {
    updateCpu();
    updateMemory();
    updateNetwork();
    lastPollTick_ = GetTickCount();
    emit statsUpdated();
}

void SystemMonitor::updateCpu() {
    FILETIME idleTime, kernelTime, userTime;
    if (!GetSystemTimes(&idleTime, &kernelTime, &userTime)) return;

    auto toUint64 = [](const FILETIME& ft) -> uint64_t {
        return ((uint64_t)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
    };

    uint64_t idle = toUint64(idleTime);
    uint64_t kernel = toUint64(kernelTime);
    uint64_t user = toUint64(userTime);

    uint64_t idleDelta = idle - prevIdleTime_;
    uint64_t totalDelta = (kernel - prevKernelTime_) + (user - prevUserTime_);

    if (totalDelta > 0) {
        cpuUsage_ = (1.0 - (double)idleDelta / (double)totalDelta) * 100.0;
    }

    prevIdleTime_ = idle;
    prevKernelTime_ = kernel;
    prevUserTime_ = user;
}

void SystemMonitor::updateMemory() {
    MEMORYSTATUSEX memInfo;
    memInfo.dwLength = sizeof(memInfo);
    if (GlobalMemoryStatusEx(&memInfo)) {
        totalMemoryMB_ = memInfo.ullTotalPhys / (1024 * 1024);
        usedMemoryMB_ = (memInfo.ullTotalPhys - memInfo.ullAvailPhys) / (1024 * 1024);
        memoryUsage_ = memInfo.dwMemoryLoad;
    }
}

void SystemMonitor::updateNetwork() {
    // Use GetIfTable (compatible with MinGW)
    DWORD bufSize = 0;
    GetIfTable(nullptr, &bufSize, FALSE);

    std::vector<uint8_t> buffer(bufSize);
    PMIB_IFTABLE ifTable = reinterpret_cast<PMIB_IFTABLE>(buffer.data());

    if (GetIfTable(ifTable, &bufSize, FALSE) != NO_ERROR) return;

    quint64 totalSent = 0;
    quint64 totalReceived = 0;

    for (DWORD i = 0; i < ifTable->dwNumEntries; i++) {
        MIB_IFROW& row = ifTable->table[i];
        // Skip loopback
        if (row.dwType == IF_TYPE_SOFTWARE_LOOPBACK) continue;
        // Skip non-operational interfaces
        if (row.dwOperStatus != IF_OPER_STATUS_OPERATIONAL) continue;

        totalSent += row.dwOutOctets;
        totalReceived += row.dwInOctets;
    }

    // Calculate rates
    DWORD currentTick = GetTickCount();
    DWORD elapsed = currentTick - lastPollTick_;
    if (elapsed > 0 && prevNetBytesSent_ > 0) {
        double elapsedSec = elapsed / 1000.0;
        netSendRate_ = (double)(totalSent - prevNetBytesSent_) / elapsedSec;
        netRecvRate_ = (double)(totalReceived - prevNetBytesReceived_) / elapsedSec;
    }

    netBytesSent_ = totalSent;
    netBytesReceived_ = totalReceived;
    prevNetBytesSent_ = totalSent;
    prevNetBytesReceived_ = totalReceived;
}
