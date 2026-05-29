#include "MainWindow.h"
#include "Logger.h"
#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QGroupBox>
#include <QHeaderView>
#include <QSplitter>
#include <QToolBar>
#include <QCloseEvent>
#include <QMessageBox>
#include <QScrollBar>
#include <chrono>

MainWindow::MainWindow(QWidget* parent)
    : QMainWindow(parent) {
    // PostgreSQL config
    pgCfg_.host = "";
    pgCfg_.port = 0;
    pgCfg_.user = "";
    pgCfg_.password = "";
    pgCfg_.dbname = "";

    sysMonitor_ = new SystemMonitor(this);

    setupUI();

    // Logger callback -> GUI log display
    Logger::instance().setCallback([this](const std::string& msg) {
        QString qmsg = QString::fromStdString(msg);
        QMetaObject::invokeMethod(this, [this, qmsg]() {
            onLogMessage(qmsg);
        }, Qt::QueuedConnection);
    });

    uptimeTimer_ = new QTimer(this);
    connect(uptimeTimer_, &QTimer::timeout, this, &MainWindow::updateUptime);

    setWindowTitle("DCN Course Timetable Server");
    resize(1100, 750);
}

MainWindow::~MainWindow() {
    if (server_) {
        server_->stop();
        delete server_;
        server_ = nullptr;
    }
}

void MainWindow::setupUI() {
    // Central widget
    QSplitter* mainSplitter = new QSplitter(Qt::Vertical, this);
    setCentralWidget(mainSplitter);

    // === Top section: system monitor + client table ===
    QSplitter* topSplitter = new QSplitter(Qt::Horizontal, mainSplitter);

    topSplitter->addWidget(createSystemMonitorPanel());
    topSplitter->addWidget(createClientPanel());
    topSplitter->setStretchFactor(0, 1);
    topSplitter->setStretchFactor(1, 3);

    // === Bottom section: log ===
    mainSplitter->addWidget(createLogPanel());
    mainSplitter->setStretchFactor(0, 3);
    mainSplitter->setStretchFactor(1, 2);

    // === Toolbar ===
    QToolBar* toolbar = addToolBar("Server Control");
    toolbar->setMovable(false);

    btnStart_ = new QPushButton("Start");
    btnStop_ = new QPushButton("Stop");
    btnStop_->setEnabled(false);

    spinPort_ = new QSpinBox();
    spinPort_->setRange(1024, 65535);
    spinPort_->setValue(50000);
    spinPort_->setToolTip("Listen Port");

    lblStatus_ = new QLabel("Stopped");
    lblStatus_->setStyleSheet("font-weight: bold; padding: 0 10px;");

    toolbar->addWidget(btnStart_);
    toolbar->addSeparator();
    toolbar->addWidget(btnStop_);
    toolbar->addSeparator();
    toolbar->addWidget(new QLabel(" Port: "));
    toolbar->addWidget(spinPort_);
    toolbar->addSeparator();
    toolbar->addWidget(lblStatus_);

    btnStart_->setStyleSheet("QPushButton { background-color: #4CAF50; color: white; padding: 5px 15px; font-weight: bold; }");
    btnStop_->setStyleSheet("QPushButton { background-color: #f44336; color: white; padding: 5px 15px; font-weight: bold; }");

    connect(btnStart_, &QPushButton::clicked, this, &MainWindow::onStartClicked);
    connect(btnStop_, &QPushButton::clicked, this, &MainWindow::onStopClicked);

    // === Status bar ===
    statusBar()->showMessage("Ready");
}

QWidget* MainWindow::createSystemMonitorPanel() {
    QGroupBox* group = new QGroupBox("System Monitor");
    QVBoxLayout* layout = new QVBoxLayout(group);

    // CPU
    QHBoxLayout* cpuLayout = new QHBoxLayout();
    cpuLayout->addWidget(new QLabel("CPU:"));
    cpuBar_ = new QProgressBar();
    cpuBar_->setRange(0, 100);
    cpuBar_->setFormat("%v%");
    cpuBar_->setStyleSheet("QProgressBar::chunk { background-color: #2196F3; }");
    cpuLayout->addWidget(cpuBar_);
    lblCpuValue_ = new QLabel("0%");
    lblCpuValue_->setMinimumWidth(45);
    cpuLayout->addWidget(lblCpuValue_);
    layout->addLayout(cpuLayout);

    // Memory
    QHBoxLayout* memLayout = new QHBoxLayout();
    memLayout->addWidget(new QLabel("MEM:"));
    memBar_ = new QProgressBar();
    memBar_->setRange(0, 100);
    memBar_->setFormat("%v%");
    memBar_->setStyleSheet("QProgressBar::chunk { background-color: #FF9800; }");
    memLayout->addWidget(memBar_);
    lblMemValue_ = new QLabel("0%");
    lblMemValue_->setMinimumWidth(45);
    memLayout->addWidget(lblMemValue_);
    layout->addLayout(memLayout);

    layout->addSpacing(10);

    // Network stats
    QGroupBox* netGroup = new QGroupBox("Network");
    QVBoxLayout* netLayout = new QVBoxLayout(netGroup);

    lblNetTx_ = new QLabel("TX Rate: 0 B/s");
    lblNetRx_ = new QLabel("RX Rate: 0 B/s");
    lblTotalTx_ = new QLabel("Total TX: 0 B");
    lblTotalRx_ = new QLabel("Total RX: 0 B");
    lblClientCount_ = new QLabel("Clients: 0");

    netLayout->addWidget(lblNetTx_);
    netLayout->addWidget(lblNetRx_);
    netLayout->addWidget(lblTotalTx_);
    netLayout->addWidget(lblTotalRx_);
    netLayout->addWidget(lblClientCount_);

    layout->addWidget(netGroup);
    layout->addStretch();

    group->setMinimumWidth(250);
    return group;
}

QWidget* MainWindow::createClientPanel() {
    QGroupBox* group = new QGroupBox("Client Connections");
    QVBoxLayout* layout = new QVBoxLayout(group);

    clientTable_ = new QTableWidget();
    clientTable_->setColumnCount(6);
    clientTable_->setHorizontalHeaderLabels(
        {"IP:Port", "Username", "Role", "Connected", "Bytes Sent", "Bytes Received"});
    clientTable_->horizontalHeader()->setStretchLastSection(true);
    clientTable_->horizontalHeader()->setSectionResizeMode(QHeaderView::ResizeToContents);
    clientTable_->setEditTriggers(QAbstractItemView::NoEditTriggers);
    clientTable_->setSelectionBehavior(QAbstractItemView::SelectRows);
    clientTable_->setAlternatingRowColors(true);

    layout->addWidget(clientTable_);
    return group;
}

QWidget* MainWindow::createLogPanel() {
    QGroupBox* group = new QGroupBox("Server Log");
    QVBoxLayout* layout = new QVBoxLayout(group);

    logEdit_ = new QTextEdit();
    logEdit_->setReadOnly(true);
    logEdit_->setFont(QFont("Consolas", 9));

    layout->addWidget(logEdit_);
    return group;
}

void MainWindow::onStartClicked() {
    if (serverRunning_) return;

    unsigned short port = (unsigned short)spinPort_->value();

    server_ = new Server(port, pgCfg_, 0);
    connect(server_, &Server::clientConnected, this, &MainWindow::onClientConnected);
    connect(server_, &Server::clientDisconnected, this, &MainWindow::onClientDisconnected);
    connect(server_, &Server::statsUpdated, this, &MainWindow::updateStats);

    if (!server_->start()) {
        QMessageBox::critical(this, "Error", "Failed to start server. Check logs for details.");
        delete server_;
        server_ = nullptr;
        return;
    }

    sysMonitor_->start(2000);
    connect(sysMonitor_, &SystemMonitor::statsUpdated, this, &MainWindow::updateStats);

    serverRunning_ = true;
    startTime_ = std::chrono::steady_clock::now();
    uptimeTimer_->start(1000);

    setServerRunning(true);
}

void MainWindow::onStopClicked() {
    if (!serverRunning_) return;

    uptimeTimer_->stop();
    sysMonitor_->stop();

    if (server_) {
        server_->stop();
        server_->deleteLater();
        server_ = nullptr;
    }

    serverRunning_ = false;
    setServerRunning(false);
    clientTable_->setRowCount(0);
    statusBar()->showMessage("Server stopped");
}

void MainWindow::onLogMessage(const QString& msg) {
    QTextCursor cursor = logEdit_->textCursor();
    cursor.movePosition(QTextCursor::End);

    QTextCharFormat fmt;
    if (msg.contains("[ERROR]")) {
        fmt.setForeground(QColor(200, 0, 0));
    } else if (msg.contains("[WARN]")) {
        fmt.setForeground(QColor(200, 120, 0));
    } else {
        fmt.setForeground(QColor(0, 0, 0));
    }

    cursor.setCharFormat(fmt);
    cursor.insertText(msg + "\n");
    logEdit_->setTextCursor(cursor);
    logEdit_->ensureCursorVisible();
}

void MainWindow::onClientConnected(const QString& ip, uint16_t port) {
    Q_UNUSED(ip);
    Q_UNUSED(port);
    updateStats();
}

void MainWindow::onClientDisconnected(const QString& user, const QString& ip) {
    Q_UNUSED(user);
    Q_UNUSED(ip);
    updateStats();
}

void MainWindow::updateStats() {
    // System stats
    double cpu = sysMonitor_->cpuUsage();
    double mem = sysMonitor_->memoryUsage();
    cpuBar_->setValue((int)cpu);
    memBar_->setValue((int)mem);
    lblCpuValue_->setText(QString::number((int)cpu) + "%");
    lblMemValue_->setText(QString::number((int)mem) + "%");

    lblNetTx_->setText("TX Rate: " + formatBytes((uint64_t)sysMonitor_->netSendRate()) + "/s");
    lblNetRx_->setText("RX Rate: " + formatBytes((uint64_t)sysMonitor_->netRecvRate()) + "/s");

    // Server network stats
    if (server_) {
        uint64_t srvTx = server_->getTotalBytesSent();
        uint64_t srvRx = server_->getTotalBytesReceived();
        int clientCount = server_->getClientCount();

        lblTotalTx_->setText("Server TX: " + formatBytes(srvTx));
        lblTotalRx_->setText("Server RX: " + formatBytes(srvRx));
        lblClientCount_->setText("Clients: " + QString::number(clientCount));

        // Update client table
        auto clients = server_->getClientList();
        clientTable_->setRowCount((int)clients.size());

        for (int i = 0; i < (int)clients.size(); i++) {
            const auto& c = clients[i];
            clientTable_->setItem(i, 0, new QTableWidgetItem(
                QString::fromStdString(c.ip) + ":" + QString::number(c.port)));
            clientTable_->setItem(i, 1, new QTableWidgetItem(
                c.user.empty() ? "-" : QString::fromStdString(c.user)));
            clientTable_->setItem(i, 2, new QTableWidgetItem(
                c.role.empty() ? "-" : QString::fromStdString(c.role)));
            clientTable_->setItem(i, 3, new QTableWidgetItem(
                formatDuration(c.connectTime)));
            clientTable_->setItem(i, 4, new QTableWidgetItem(formatBytes(c.bytesSent)));
            clientTable_->setItem(i, 5, new QTableWidgetItem(formatBytes(c.bytesReceived)));
        }
    }
}

void MainWindow::updateUptime() {
    if (!serverRunning_) return;
    QString uptime = formatDuration(startTime_);
    int clientCount = server_ ? server_->getClientCount() : 0;
    statusBar()->showMessage(
        "Running | Uptime: " + uptime + " | Clients: " + QString::number(clientCount));
}

void MainWindow::setServerRunning(bool running) {
    btnStart_->setEnabled(!running);
    btnStop_->setEnabled(running);
    spinPort_->setEnabled(!running);
    lblStatus_->setText(running ? "Running" : "Stopped");
    lblStatus_->setStyleSheet(running
        ? "font-weight: bold; color: green; padding: 0 10px;"
        : "font-weight: bold; color: red; padding: 0 10px;");
}

QString MainWindow::formatBytes(uint64_t bytes) {
    if (bytes < 1024) return QString::number(bytes) + " B";
    if (bytes < 1024 * 1024) return QString::number(bytes / 1024.0, 'f', 1) + " KB";
    if (bytes < 1024ULL * 1024 * 1024) return QString::number(bytes / (1024.0 * 1024), 'f', 1) + " MB";
    return QString::number(bytes / (1024.0 * 1024 * 1024), 'f', 1) + " GB";
}

QString MainWindow::formatDuration(std::chrono::steady_clock::time_point since) {
    auto now = std::chrono::steady_clock::now();
    auto secs = std::chrono::duration_cast<std::chrono::seconds>(now - since).count();
    int h = (int)(secs / 3600);
    int m = (int)((secs % 3600) / 60);
    int s = (int)(secs % 60);
    return QString("%1:%2:%3")
        .arg(h, 2, 10, QChar('0'))
        .arg(m, 2, 10, QChar('0'))
        .arg(s, 2, 10, QChar('0'));
}

void MainWindow::closeEvent(QCloseEvent* event) {
    if (serverRunning_) {
        auto reply = QMessageBox::question(this, "Confirm Exit",
            "Server is still running. Stop and exit?",
            QMessageBox::Yes | QMessageBox::No);
        if (reply == QMessageBox::No) {
            event->ignore();
            return;
        }
        onStopClicked();
    }
    event->accept();
}
