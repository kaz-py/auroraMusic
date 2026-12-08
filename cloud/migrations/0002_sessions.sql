-- Aurora Music cloud: rotating refresh sessions.
-- 0001 is already applied in production, so the table is added here.

CREATE TABLE sessions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE CHECK (length(token_hash) = 64),
  device_label TEXT NOT NULL CHECK (length(device_label) BETWEEN 1 AND 64),
  created_at INTEGER NOT NULL CHECK (created_at > 0),
  expires_at INTEGER NOT NULL CHECK (expires_at > created_at),
  rotated_from TEXT,
  -- Set when the refresh token was exchanged. A second use is a replay and
  -- revokes every session of the user.
  rotated_at INTEGER
);
CREATE INDEX sessions_user_idx ON sessions (user_id, created_at DESC);
CREATE INDEX sessions_expiry_idx ON sessions (expires_at);
