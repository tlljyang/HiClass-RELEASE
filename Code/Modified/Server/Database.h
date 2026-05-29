#pragma once
#include "Protocol.h"
#include <vector>
#include <string>
#include <mutex>

struct pg_conn;
typedef pg_conn PGconn;

class Database {
public:
    Database(const std::string& host, int port,
             const std::string& user, const std::string& password,
             const std::string& dbname);
    ~Database();

    bool init();

    std::vector<Course> queryByCourse(const std::string& code);
    std::vector<Course> queryByInstructor(const std::string& instructor);
    std::vector<Course> queryAll();
    std::vector<Course> queryByTimeSlot(const std::string& day, const std::string& timeRange);

    bool addCourse(const Course& c, std::string& conflictMsg);
    bool updateCourse(const std::string& code, const std::string& section, const Course& newData, std::string& conflictMsg);
    bool deleteCourse(const std::string& code, const std::string& section);

private:
    std::string connInfo_;
    PGconn* conn_;
    std::mutex mtx_;

    bool ensureConnection();
    Course rowToCourse(int rowIndex, void* res);
    std::string checkConflict(const Course& c, const std::string& excludeCode, const std::string& excludeSection);
};
