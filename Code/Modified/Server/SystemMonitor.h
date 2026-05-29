#pragma once
#include <winsock2.h>
#include <windows.h>
#include <QObject>
#include <QTimer>
#include <cstdint>
#include <iphlpapi.h>

class SystemMonitor : public QObject {
    Q_OBJECT
public:
    explicit SystemMonitor(QObject* parent = nullptr);
    ~SystemMonitor();

    void start(int intervalMs = 2000);
    void stop();

    double cpuUsage() const { return cpuUsage_; }
    double memoryUsage() const { return memoryUsage_; }
    quint64 totalMemoryMB() const { return totalMemoryMB_; }
    quint64 usedMemoryMB() const { return usedMemoryMB_; }
    quint64 netBytesSent() const { return netBytesSent_; }
    quint64 netBytesReceived() const { return netBytesReceived_; }
    double netSendRate() const { return netSendRate_; }
    double netRecvRate() const { return netRecvRate_; }

signals:
    void statsUpdated();

private slots:
    void pollStats();

private:
    QTimer* timer_;

    double cpuUsage_ = 0;
    double memoryUsage_ = 0;
    quint64 totalMemoryMB_ = 0;
    quint64 usedMemoryMB_ = 0;
    quint64 netBytesSent_ = 0;
    quint64 netBytesReceived_ = 0;
    double netSendRate_ = 0;
    double netRecvRate_ = 0;

    // CPU tracking
    uint64_t prevIdleTime_ = 0;
    uint64_t prevKernelTime_ = 0;
    uint64_t prevUserTime_ = 0;

    // Network tracking
    quint64 prevNetBytesSent_ = 0;
    quint64 prevNetBytesReceived_ = 0;
    DWORD lastPollTick_ = 0;

    void updateCpu();
    void updateMemory();
    void updateNetwork();
};
