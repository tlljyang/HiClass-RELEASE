/*
 * Database.cpp
 * 数据库 已换成Postgres，sqlite3废弃
 * 李珺阳 26/5/4
 */
#include "Database.h"
#include "Logger.h"
#include <libpq-fe.h>
#include <cstring>

Database::Database(const std::string& host, int port,
                   const std::string& user, const std::string& password,
                   const std::string& dbname)
    : conn_(nullptr) {
    connInfo_ = "host=" + host + " port=" + std::to_string(port) +
                " user=" + user + " password=" + password +
                " dbname=" + dbname + " connect_timeout=10";
}

Database::~Database() {
    if (conn_) {
        PQfinish(conn_);
        conn_ = nullptr;
    }
}

bool Database::ensureConnection() {
    if (conn_ && PQstatus(conn_) == CONNECTION_OK) return true;
    if (conn_) PQfinish(conn_);
    conn_ = PQconnectdb(connInfo_.c_str());
    if (PQstatus(conn_) != CONNECTION_OK) {
        Logger::instance().error(std::string("PostgreSQL connection failed: ") + PQerrorMessage(conn_));
        PQfinish(conn_);
        conn_ = nullptr;
        return false;
    }
    return true;
}

bool Database::init() {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    PGresult* res = PQexec(conn_, "SELECT COUNT(*) FROM courses;");
    int count = 0;
    if (PQresultStatus(res) == PGRES_TUPLES_OK && PQntuples(res) > 0) {
        count = atoi(PQgetvalue(res, 0, 0));
    }
    PQclear(res);

    Logger::instance().info("Database has " + std::to_string(count) + " courses");
    return true;
}

Course Database::rowToCourse(int row, void* resPtr) {
    PGresult* res = static_cast<PGresult*>(resPtr);
    Course c;
    c.code = PQgetvalue(res, row, 0);
    c.title = PQgetvalue(res, row, 1);
    c.section = PQgetvalue(res, row, 2);
    c.instructor = PQgetvalue(res, row, 3);
    c.day = PQgetvalue(res, row, 4);
    c.startTime = PQgetvalue(res, row, 5);
    c.endTime = PQgetvalue(res, row, 6);
    c.classroom = PQgetvalue(res, row, 7);
    int ncols = PQnfields(res);
    if (ncols > 8 && !PQgetisnull(res, row, 8)) c.must = PQgetvalue(res, row, 8);
    if (ncols > 9 && !PQgetisnull(res, row, 9)) c.mustnot = PQgetvalue(res, row, 9);
    return c;
}

std::vector<Course> Database::queryByCourse(const std::string& code) {
    std::lock_guard<std::mutex> lock(mtx_);
    std::vector<Course> result;
    if (!ensureConnection()) return result;

    const char* sql = "SELECT code,title,section,instructor,day,\"startTime\",\"endTime\",classroom,must,mustnot "
                      "FROM courses WHERE UPPER(code) LIKE '%' || UPPER($1) || '%';";
    const char* params[1] = {code.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    if (PQresultStatus(res) == PGRES_TUPLES_OK) {
        for (int i = 0; i < PQntuples(res); i++)
            result.push_back(rowToCourse(i, res));
    }
    PQclear(res);
    return result;
}

std::vector<Course> Database::queryByInstructor(const std::string& instructor) {
    std::lock_guard<std::mutex> lock(mtx_);
    std::vector<Course> result;
    if (!ensureConnection()) return result;

    const char* sql = "SELECT code,title,section,instructor,day,\"startTime\",\"endTime\",classroom,must,mustnot "
                      "FROM courses WHERE UPPER(instructor) LIKE '%' || UPPER($1) || '%';";
    const char* params[1] = {instructor.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 1, nullptr, params, nullptr, nullptr, 0);

    if (PQresultStatus(res) == PGRES_TUPLES_OK) {
        for (int i = 0; i < PQntuples(res); i++)
            result.push_back(rowToCourse(i, res));
    }
    PQclear(res);
    return result;
}

std::vector<Course> Database::queryAll() {
    std::lock_guard<std::mutex> lock(mtx_);
    std::vector<Course> result;
    if (!ensureConnection()) return result;

    PGresult* res = PQexec(conn_,
        "SELECT code,title,section,instructor,day,\"startTime\",\"endTime\",classroom,must,mustnot FROM courses;");

    if (PQresultStatus(res) == PGRES_TUPLES_OK) {
        for (int i = 0; i < PQntuples(res); i++)
            result.push_back(rowToCourse(i, res));
    }
    PQclear(res);
    return result;
}

std::vector<Course> Database::queryByTimeSlot(const std::string& day, const std::string& timeRange) {
    std::lock_guard<std::mutex> lock(mtx_);
    std::vector<Course> result;
    if (!ensureConnection()) return result;

    const char* sql = "SELECT code,title,section,instructor,day,\"startTime\",\"endTime\",classroom,must,mustnot "
                      "FROM courses WHERE UPPER(day) LIKE '%' || UPPER($1) || '%' "
                      "AND \"startTime\" LIKE '%' || $2 || '%';";
    const char* params[2] = {day.c_str(), timeRange.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 2, nullptr, params, nullptr, nullptr, 0);

    if (PQresultStatus(res) == PGRES_TUPLES_OK) {
        for (int i = 0; i < PQntuples(res); i++)
            result.push_back(rowToCourse(i, res));
    }
    PQclear(res);
    return result;
}

std::string Database::checkConflict(const Course& c, const std::string& excludeCode, const std::string& excludeSection) {
    std::string sql =
        "SELECT code, section, instructor, classroom FROM courses "
        "WHERE day = $1 "
        "AND \"startTime\" < $2 AND \"endTime\" > $3 "
        "AND (instructor = $4 OR classroom = $5) "
        "AND NOT (code = $6 AND section = $7);";
    const char* params[7] = {
        c.day.c_str(), c.endTime.c_str(), c.startTime.c_str(),
        c.instructor.c_str(), c.classroom.c_str(),
        excludeCode.c_str(), excludeSection.c_str()
    };
    PGresult* res = PQexecParams(conn_, sql.c_str(), 7, nullptr, params, nullptr, nullptr, 0);

    std::string msg;
    if (PQresultStatus(res) == PGRES_TUPLES_OK) {
        for (int i = 0; i < PQntuples(res); i++) {
            std::string confCode = PQgetvalue(res, i, 0);
            std::string confSec = PQgetvalue(res, i, 1);
            std::string confInst = PQgetvalue(res, i, 2);
            std::string confRoom = PQgetvalue(res, i, 3);
            if (!msg.empty()) msg += "; ";
            msg += confCode + " Sec." + confSec;
            if (confInst == c.instructor) msg += " (instructor conflict)";
            if (confRoom == c.classroom) msg += " (classroom conflict)";
        }
    }
    PQclear(res);
    return msg;
}

bool Database::addCourse(const Course& c, std::string& conflictMsg) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    if (c.day.empty() || c.startTime.empty() || c.endTime.empty() ||
        c.instructor.empty() || c.classroom.empty()) {
    } else {
        std::string conflict = checkConflict(c, "", "");
        if (!conflict.empty()) {
            conflictMsg = "Time conflict: " + conflict;
            return false;
        }
    }

    const char* sql = "INSERT INTO courses(code,title,section,instructor,day,\"startTime\",\"endTime\",classroom) "
                      "SELECT $1,$2,$3,$4,$5,$6,$7,$8 "
                      "WHERE NOT EXISTS (SELECT 1 FROM courses WHERE code=$1 AND section=$3 AND day=$5 AND \"startTime\"=$6);";
    const char* params[8] = {
        c.code.c_str(), c.title.c_str(), c.section.c_str(),
        c.instructor.c_str(), c.day.c_str(), c.startTime.c_str(),
        c.endTime.c_str(), c.classroom.c_str()
    };
    PGresult* res = PQexecParams(conn_, sql, 8, nullptr, params, nullptr, nullptr, 0);
    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK) && strcmp(PQcmdTuples(res), "1") == 0;
    if (!ok && PQresultStatus(res) != PGRES_COMMAND_OK) {
        Logger::instance().error(std::string("addCourse failed: ") + PQerrorMessage(conn_));
    }
    PQclear(res);
    return ok;
}

bool Database::updateCourse(const std::string& code, const std::string& section, const Course& newData, std::string& conflictMsg) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    Course merged;
    {
        const char* qSql = "SELECT code,title,section,instructor,day,\"startTime\",\"endTime\",classroom,must,mustnot "
                           "FROM courses WHERE code=$1 AND section=$2;";
        const char* qParams[2] = {code.c_str(), section.c_str()};
        PGresult* qRes = PQexecParams(conn_, qSql, 2, nullptr, qParams, nullptr, nullptr, 0);
        if (PQresultStatus(qRes) != PGRES_TUPLES_OK || PQntuples(qRes) == 0) {
            PQclear(qRes);
            return false;
        }
        merged = rowToCourse(0, qRes);
        PQclear(qRes);
    }

    if (!newData.title.empty())      merged.title = newData.title;
    if (!newData.section.empty())    merged.section = newData.section;
    if (!newData.instructor.empty()) merged.instructor = newData.instructor;
    if (!newData.day.empty())        merged.day = newData.day;
    if (!newData.startTime.empty())  merged.startTime = newData.startTime;
    if (!newData.endTime.empty())    merged.endTime = newData.endTime;
    if (!newData.classroom.empty())  merged.classroom = newData.classroom;

    {
        std::string conflict = checkConflict(merged, code, section);
        if (!conflict.empty()) {
            conflictMsg = "Time conflict: " + conflict;
            return false;
        }
    }

    std::string sql = "UPDATE courses SET ";
    std::vector<std::string> clauses;
    std::vector<std::string> values;
    if (!newData.title.empty())     { clauses.push_back("title=$" + std::to_string(values.size()+1)); values.push_back(newData.title); }
    if (!newData.section.empty())   { clauses.push_back("\"section\"=$" + std::to_string(values.size()+1)); values.push_back(newData.section); }
    if (!newData.instructor.empty()){ clauses.push_back("instructor=$" + std::to_string(values.size()+1)); values.push_back(newData.instructor); }
    if (!newData.day.empty())       { clauses.push_back("day=$" + std::to_string(values.size()+1)); values.push_back(newData.day); }
    if (!newData.startTime.empty()) { clauses.push_back("\"startTime\"=$" + std::to_string(values.size()+1)); values.push_back(newData.startTime); }
    if (!newData.endTime.empty())   { clauses.push_back("\"endTime\"=$" + std::to_string(values.size()+1)); values.push_back(newData.endTime); }
    if (!newData.classroom.empty()) { clauses.push_back("classroom=$" + std::to_string(values.size()+1)); values.push_back(newData.classroom); }

    if (clauses.empty()) return false;

    for (size_t i = 0; i < clauses.size(); i++) {
        sql += clauses[i];
        if (i + 1 < clauses.size()) sql += ",";
    }
    int codeIdx = (int)values.size() + 1;
    int sectionIdx = codeIdx + 1;
    sql += " WHERE code=$" + std::to_string(codeIdx) + " AND section=$" + std::to_string(sectionIdx) + ";";

    values.push_back(code);
    values.push_back(section);

    std::vector<const char*> params;
    for (auto& v : values) params.push_back(v.c_str());

    PGresult* res = PQexecParams(conn_, sql.c_str(), (int)params.size(), nullptr, params.data(), nullptr, nullptr, 0);
    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK) && strcmp(PQcmdTuples(res), "0") != 0;
    PQclear(res);
    return ok;
}

bool Database::deleteCourse(const std::string& code, const std::string& section) {
    std::lock_guard<std::mutex> lock(mtx_);
    if (!ensureConnection()) return false;

    const char* sql = "DELETE FROM courses WHERE code=$1 AND section=$2;";
    const char* params[2] = {code.c_str(), section.c_str()};
    PGresult* res = PQexecParams(conn_, sql, 2, nullptr, params, nullptr, nullptr, 0);
    bool ok = (PQresultStatus(res) == PGRES_COMMAND_OK) && strcmp(PQcmdTuples(res), "0") != 0;
    PQclear(res);
    return ok;
}
