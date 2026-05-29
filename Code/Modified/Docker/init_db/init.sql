CREATE TABLE IF NOT EXISTS courses (
    code TEXT NOT NULL,
    title TEXT NOT NULL,
    section TEXT NOT NULL,
    instructor TEXT NOT NULL,
    day TEXT NOT NULL,
    "startTime" TEXT NOT NULL,
    "endTime" TEXT NOT NULL,
    classroom TEXT NOT NULL,
    must TEXT DEFAULT '',
    mustnot TEXT DEFAULT '',
    PRIMARY KEY (code, section)
);

CREATE TABLE IF NOT EXISTS users (
    username TEXT PRIMARY KEY,
    "passwordHash" TEXT NOT NULL,
    role TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS server_logs (
    id SERIAL PRIMARY KEY,
    timestamp TIMESTAMPTZ DEFAULT NOW(),
    level TEXT NOT NULL DEFAULT 'INFO',
    message TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS tcp_connections (
    id SERIAL PRIMARY KEY,
    ip TEXT NOT NULL,
    port INTEGER NOT NULL,
    username TEXT,
    role TEXT,
    connected_at TIMESTAMPTZ DEFAULT NOW(),
    bytes_sent BIGINT DEFAULT 0,
    bytes_received BIGINT DEFAULT 0,
    active BOOLEAN DEFAULT TRUE
);

DELETE FROM courses;
DELETE FROM users;

INSERT INTO courses (code, title, section, instructor, day, "startTime", "endTime", classroom) VALUES
('COMP3003', 'Data Communications and Networking', 'A', 'Prof. Zhang', 'Mon', '10:00', '11:30', 'T301'),
('COMP3003', 'Data Communications and Networking', 'B', 'Prof. Li', 'Wed', '14:00', '15:30', 'T302'),
('COMP3013', 'Database Management Systems', 'B', 'Prof. Chen', 'Thu', '14:00', '15:30', 'T402'),
('COMP3021', 'Operating Systems', 'A', 'Prof. Liu', 'Mon', '14:00', '15:30', 'T201'),
('COMP3021', 'Operating Systems', 'B', 'Prof. Yang', 'Wed', '10:00', '11:30', 'T202'),
('COMP3032', 'Software Engineering', 'A', 'Prof. Wu', 'Tue', '14:00', '15:30', 'T501'),
('COMP3041', 'Computer Architecture', 'A', 'Prof. Zhao', 'Thu', '10:00', '11:30', 'T101'),
('COMP3051', 'Artificial Intelligence', 'A', 'Prof. Sun', 'Fri', '10:00', '11:30', 'T601'),
('COMP3061', 'Algorithm Design and Analysis', 'A', 'Prof. Zhou', 'Mon', '16:00', '17:30', 'T301'),
('COMP3071', 'Computer Graphics', 'A', 'Prof. Ma', 'Wed', '16:00', '17:30', 'T401'),
('COMP3081', 'Cybersecurity', 'A', 'Prof. Huang', 'Fri', '14:00', '15:30', 'T501'),
('MATH3011', 'Linear Algebra', 'A', 'Prof. Gao', 'Tue', '08:30', '10:00', 'M201'),
('MATH3021', 'Probability and Statistics', 'A', 'Prof. Lin', 'Thu', '08:30', '10:00', 'M202'),
('STAT3011', 'Regression Analysis', 'A', 'Prof. Xu', 'Fri', '16:00', '17:30', 'M301');

-- Argon2id hashes: m=65536, t=3, p=4, hash_len=32, salt_len=16
-- Passwords: admin/admin123, student1-3/student123, guest/guest123
INSERT INTO users (username, "passwordHash", role) VALUES
('admin', '$argon2id$v=19$m=65536,t=3,p=4$ghgIQJQUmzFWoodZ9/7BDw$SkzH/KKh8mlBtrNl5nnkOvRKK+DwNThW7aVtTFLkaLI', 'admin'),
('student1', '$argon2id$v=19$m=65536,t=3,p=4$o/nR+kS6+eZFl+p+AAsyDg$oE/jdQ6TNMPu7gAxacFMJLMpGYvlgSU17mXUZvVWVqY', 'student'),
('student2', '$argon2id$v=19$m=65536,t=3,p=4$WhjxWcF9ewCgJ4TouoXsXA$INnM2QAGXyvI+YzekRDt/R0HyYVUpfNmSaGQc4w/jv0', 'student'),
('student3', '$argon2id$v=19$m=65536,t=3,p=4$TedNC22n3/YGEG47eYBxpw$cOm4YE8XlZ/pWYl4EhQbwVZn3SemFG54BYSg3SvxYVs', 'student'),
('guest', '$argon2id$v=19$m=65536,t=3,p=4$BGhyg+7u1fBvV3zmmXiChQ$ihAAcMWNpOxIS0UbuM3ZEdFTRPg9qKRSxdENIV0F6Y4', 'student'),
('sudo', '$argon2id$v=19$m=65536,t=3,p=4$sKGpqxhtBPRWMjfWJcVXaQ$6ZPxqmFqf6O3W2Q2J8ge5Vm7kJC7Kl8cAchG4Qjdyls', 'sudo');
