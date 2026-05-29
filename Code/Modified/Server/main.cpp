/*
 * main.cpp
 * QT入口
 * 李珺阳 26/5/6
*/
#define _WINSOCK_DEPRECATED_NO_WARNINGS
#define _CRT_SECURE_NO_WARNINGS

#include <QApplication>
#include "MainWindow.h"
#include "Logger.h"

int main(int argc, char* argv[]) {
    QApplication app(argc, argv);
    app.setApplicationName("Course Server QT");
    app.setOrganizationName("SodaCandy's Group");

    Logger::instance().setLogFile("server.log");
    Logger::instance().info("Course Server");

    MainWindow window;
    window.show();

    return app.exec();
}
