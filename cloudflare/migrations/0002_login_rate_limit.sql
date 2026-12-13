CREATE TABLE login_attempts (
  rate_key TEXT NOT NULL,
  attempted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX login_attempts_key_time_idx
  ON login_attempts(rate_key, attempted_at);
