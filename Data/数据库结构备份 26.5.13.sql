/*
 Navicat Premium Dump SQL

 Source Server         : DB4Class
 Source Server Type    : PostgreSQL
 Source Server Version : 170005 (170005)


 Target Server Type    : PostgreSQL
 Target Server Version : 170005 (170005)
 File Encoding         : 65001

 Date: 13/05/2026 17:53:52
*/


-- ----------------------------
-- Sequence structure for courses_id_seq
-- ----------------------------
DROP SEQUENCE IF EXISTS "public"."courses_id_seq";
CREATE SEQUENCE "public"."courses_id_seq" 
INCREMENT 1
MINVALUE  1
MAXVALUE 2147483647
START 1
CACHE 1;

-- ----------------------------
-- Table structure for courses
-- ----------------------------
DROP TABLE IF EXISTS "public"."courses";
CREATE TABLE "public"."courses" (
  "code" text COLLATE "pg_catalog"."default" NOT NULL,
  "title" text COLLATE "pg_catalog"."default" NOT NULL,
  "section" text COLLATE "pg_catalog"."default" NOT NULL,
  "instructor" text COLLATE "pg_catalog"."default" NOT NULL,
  "day" text COLLATE "pg_catalog"."default" NOT NULL,
  "startTime" text COLLATE "pg_catalog"."default" NOT NULL,
  "endTime" text COLLATE "pg_catalog"."default" NOT NULL,
  "classroom" text COLLATE "pg_catalog"."default" NOT NULL,
  "must" text COLLATE "pg_catalog"."default",
  "mustnot" text COLLATE "pg_catalog"."default",
  "id" int4 NOT NULL DEFAULT nextval('courses_id_seq'::regclass)
)
;

-- ----------------------------
-- Table structure for users
-- ----------------------------
DROP TABLE IF EXISTS "public"."users";
CREATE TABLE "public"."users" (
  "username" text COLLATE "pg_catalog"."default" NOT NULL,
  "passwordHash" text COLLATE "pg_catalog"."default" NOT NULL,
  "role" text COLLATE "pg_catalog"."default" NOT NULL
)
;

-- ----------------------------
-- Alter sequences owned by
-- ----------------------------
ALTER SEQUENCE "public"."courses_id_seq"
OWNED BY "public"."courses"."id";
SELECT setval('"public"."courses_id_seq"', 2396, true);

-- ----------------------------
-- Primary Key structure for table courses
-- ----------------------------
ALTER TABLE "public"."courses" ADD CONSTRAINT "courses_pkey" PRIMARY KEY ("id");

-- ----------------------------
-- Primary Key structure for table users
-- ----------------------------
ALTER TABLE "public"."users" ADD CONSTRAINT "users_pkey" PRIMARY KEY ("username");
