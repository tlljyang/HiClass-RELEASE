/*
 * MainWindow.h
 * QT 改后的主窗口类
 * 李珺阳 26/5/5
*/
#pragma once
#include <winsock2.h>
#include <windows.h>
#include <QMainWindow>
#include <QPushButton>
#include <QSpinBox>
#include <QTextEdit>
#include <QTableWidget>
#include <QProgressBar>
#include <QLabel>
#include <QStatusBar>
#include <QSplitter>
#include <QTimer>
#include <chrono>
#include "Server.h"
#include "SystemMonitor.h"

class MainWindow : public QMainWindow {
    Q_OBJECT
public:
    explicit MainWindow(QWidget* parent = nullptr);
    ~MainWindow();

protected:
    void closeEvent(QCloseEvent* event) override;

private slots:
    void onStartClicked();
    void onStopClicked();
    void onLogMessage(const QString& msg);
    void onClientConnected(const QString& ip, uint16_t port);
    void onClientDisconnected(const QString& user, const QString& ip);
    void updateStats();
    void updateUptime();

private:
    void setupUI();
    QWidget* createSystemMonitorPanel();
    QWidget* createClientPanel();
    QWidget* createLogPanel();
    void setServerRunning(bool running);
    QString formatBytes(uint64_t bytes);
    QString formatDuration(std::chrono::steady_clock::time_point since);

    // Server
    Server* server_ = nullptr;
    SystemMonitor* sysMonitor_ = nullptr;
    std::chrono::steady_clock::time_point startTime_;
    bool serverRunning_ = false;

    // UI elements
    QPushButton* btnStart_;
    QPushButton* btnStop_;
    QSpinBox* spinPort_;
    QLabel* lblStatus_;

    // System monitor
    QProgressBar* cpuBar_;
    QProgressBar* memBar_;
    QLabel* lblCpuValue_;
    QLabel* lblMemValue_;
    QLabel* lblNetTx_;
    QLabel* lblNetRx_;
    QLabel* lblTotalTx_;
    QLabel* lblTotalRx_;
    QLabel* lblClientCount_;

    // Client table
    QTableWidget* clientTable_;

    // Log
    QTextEdit* logEdit_;

    // Uptime timer
    QTimer* uptimeTimer_;

    // PgConfig
    PgConfig pgCfg_;
};
