"""User authentication - Argon2id password hashing"""

import psycopg2
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from argon2.low_level import Type

ph = PasswordHasher(
    time_cost=3,
    memory_cost=65536,
    parallelism=4,
    hash_len=32,
    salt_len=16,
    type=Type.ID,
)


class AuthResult:
    SUCCESS = "SUCCESS"
    INVALID_PASSWORD = "INVALID_PASSWORD"
    USER_NOT_FOUND = "USER_NOT_FOUND"


class UserManager:
    def __init__(self, host, port, user, password, dbname):
        self._dsn = (f"host={host} port={port} user={user} "
                     f"password={password} dbname={dbname} connect_timeout=10")
        self._conn = None

    def _ensure(self):
        if self._conn and not self._conn.closed:
            try:
                self._conn.cursor().execute("SELECT 1")
                return True
            except Exception:
                self._conn.close()
        try:
            self._conn = psycopg2.connect(self._dsn)
            return True
        except Exception as e:
            print(f"[UserMgr] connection failed: {e}")
            self._conn = None
            return False

    @staticmethod
    def hash_password(password: str) -> str:
        return ph.hash(password)

    @staticmethod
    def verify_password(stored_hash: str, password: str) -> bool:
        try:
            return ph.verify(stored_hash, password)
        except VerifyMismatchError:
            return False
        except Exception:
            return False

    def authenticate(self, username, password):
        if not self._ensure():
            return AuthResult.USER_NOT_FOUND
        with self._conn.cursor() as cur:
            cur.execute('SELECT "passwordHash" FROM users WHERE username=%s', (username,))
            row = cur.fetchone()
            if row is None:
                print(f"[Auth] unknown user '{username}'")
                return AuthResult.USER_NOT_FOUND
            if self.verify_password(row[0], password):
                print(f"[Auth] user '{username}' authenticated")
                return AuthResult.SUCCESS
            print(f"[Auth] bad password for '{username}'")
            return AuthResult.INVALID_PASSWORD

    def get_role(self, username):
        if not self._ensure():
            return "student"
        with self._conn.cursor() as cur:
            cur.execute("SELECT role FROM users WHERE username=%s", (username,))
            row = cur.fetchone()
            return row[0] if row else "student"

    def user_exists(self, username):
        if not self._ensure():
            return False
        with self._conn.cursor() as cur:
            cur.execute("SELECT 1 FROM users WHERE username=%s", (username,))
            return cur.fetchone() is not None

    def update_password(self, username, new_password):
        if not self._ensure():
            return False
        h = self.hash_password(new_password)
        with self._conn.cursor() as cur:
            cur.execute('UPDATE users SET "passwordHash"=%s WHERE username=%s', (h, username))
            ok = cur.rowcount > 0
        self._conn.commit()
        return ok

    def update_username(self, old_username, new_username):
        if not self._ensure():
            return False
        with self._conn.cursor() as cur:
            cur.execute("UPDATE users SET username=%s WHERE username=%s", (new_username, old_username))
            ok = cur.rowcount > 0
        self._conn.commit()
        return ok

    def list_users(self):
        if not self._ensure():
            return []
        with self._conn.cursor() as cur:
            cur.execute("SELECT username, role FROM users ORDER BY username")
            return [{"username": r[0], "role": r[1]} for r in cur.fetchall()]

    def create_user(self, username, password, role="student"):
        if not self._ensure():
            return False
        h = self.hash_password(password)
        try:
            with self._conn.cursor() as cur:
                cur.execute('INSERT INTO users (username, "passwordHash", role) VALUES (%s, %s, %s)',
                            (username, h, role))
            self._conn.commit()
            return True
        except Exception:
            self._conn.rollback()
            return False

    def update_user(self, old_username, new_username, new_password, new_role):
        if not self._ensure():
            return False
        h = self.hash_password(new_password) if new_password else None
        try:
            with self._conn.cursor() as cur:
                if h:
                    cur.execute('UPDATE users SET username=%s, "passwordHash"=%s, role=%s WHERE username=%s',
                                (new_username, h, new_role, old_username))
                else:
                    cur.execute('UPDATE users SET username=%s, role=%s WHERE username=%s',
                                (new_username, new_role, old_username))
                ok = cur.rowcount > 0
            self._conn.commit()
            return ok
        except Exception:
            self._conn.rollback()
            return False

    def update_role(self, username, new_role):
        if not self._ensure():
            return False
        try:
            with self._conn.cursor() as cur:
                cur.execute("UPDATE users SET role=%s WHERE username=%s", (new_role, username))
                ok = cur.rowcount > 0
            self._conn.commit()
            return ok
        except Exception:
            self._conn.rollback()
            return False
