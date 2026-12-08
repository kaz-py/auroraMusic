-- Aurora Music cloud: one snapshot row per user replaces the per-item sync log.
-- No production sync data exists yet, so the old tables are dropped here.
-- 0001 and 0002 are already applied in production and must stay untouched.

CREATE TABLE sync_snapshots (
  user_id TEXT PRIMARY KEY REFERENCES profiles(user_id) ON DELETE CASCADE,
  version INTEGER NOT NULL CHECK (version > 0),
  data BLOB NOT NULL CHECK (length(data) <= 1048576),
  size INTEGER NOT NULL CHECK (size >= 0 AND size <= 1048576),
  updated_at INTEGER NOT NULL CHECK (updated_at > 0),
  device_id TEXT NOT NULL CHECK (length(device_id) BETWEEN 1 AND 64),
  prev_version INTEGER CHECK (prev_version IS NULL OR prev_version > 0),
  prev_data BLOB CHECK (prev_data IS NULL OR length(prev_data) <= 1048576),
  prev_updated_at INTEGER CHECK (prev_updated_at IS NULL OR prev_updated_at > 0),
  CHECK ((prev_data IS NULL) = (prev_version IS NULL)),
  CHECK ((prev_data IS NULL) = (prev_updated_at IS NULL))
);

DROP TABLE sync_items;
DROP TABLE sync_seq;
