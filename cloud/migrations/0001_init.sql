-- Aurora Music cloud schema (Cloudflare D1 / SQLite).
-- All timestamps are Unix epoch milliseconds stored as INTEGER.
-- Migrations must stay idempotent per file only: Wrangler tracks the number.

CREATE TABLE profiles (
  user_id TEXT PRIMARY KEY,
  username TEXT NOT NULL UNIQUE
    CHECK (username NOT GLOB '*[^a-z0-9_.]*' AND length(username) BETWEEN 3 AND 24),
  avatar_url TEXT CHECK (avatar_url IS NULL OR length(avatar_url) <= 512),
  updated_at INTEGER NOT NULL CHECK (updated_at > 0)
);

CREATE TABLE friend_requests (
  id TEXT PRIMARY KEY,
  from_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  to_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined')),
  created_at INTEGER NOT NULL CHECK (created_at > 0),
  CHECK (from_id <> to_id)
);
-- One row per unordered pair, no matter who sent the request.
CREATE UNIQUE INDEX friend_requests_pair_idx
  ON friend_requests (min(from_id, to_id), max(from_id, to_id));
CREATE INDEX friend_requests_from_idx ON friend_requests (from_id, status);
CREATE INDEX friend_requests_to_idx ON friend_requests (to_id, status);

-- A friendship is an accepted friend_requests row; there is no second table.
CREATE TRIGGER friend_requests_guard
BEFORE UPDATE ON friend_requests
WHEN NEW.from_id <> OLD.from_id
  OR NEW.to_id <> OLD.to_id
  OR NEW.created_at <> OLD.created_at
BEGIN
  SELECT RAISE(ABORT, 'friend_requests_guard');
END;

CREATE TABLE friend_messages (
  id TEXT PRIMARY KEY,
  from_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  to_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('text', 'track', 'playlist', 'jam')),
  body TEXT NOT NULL CHECK (length(body) <= 65536),
  created_at INTEGER NOT NULL CHECK (created_at > 0),
  expires_at INTEGER NOT NULL CHECK (expires_at > created_at),
  CHECK (from_id <> to_id)
);
CREATE INDEX friend_messages_pair_idx
  ON friend_messages (from_id, to_id, created_at DESC);
CREATE INDEX friend_messages_expiry_idx ON friend_messages (expires_at);

CREATE TABLE presence (
  user_id TEXT PRIMARY KEY REFERENCES profiles(user_id) ON DELETE CASCADE,
  status TEXT NOT NULL CHECK (status IN ('online', 'away', 'busy', 'offline')),
  track TEXT CHECK (track IS NULL OR length(CAST(track AS BLOB)) <= 4096),
  updated_at INTEGER NOT NULL CHECK (updated_at > 0)
);
CREATE INDEX presence_updated_idx ON presence (updated_at);

CREATE TABLE sync_seq (
  user_id TEXT PRIMARY KEY REFERENCES profiles(user_id) ON DELETE CASCADE,
  seq INTEGER NOT NULL DEFAULT 0 CHECK (seq >= 0)
);

CREATE TABLE sync_items (
  user_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  kind TEXT NOT NULL
    CHECK (kind IN ('favorites', 'playlists', 'history', 'taste', 'vetoes', 'settings')),
  item_id TEXT NOT NULL CHECK (length(item_id) BETWEEN 1 AND 64),
  payload TEXT NOT NULL
    CHECK (length(CAST(payload AS BLOB)) <=
      CASE kind
        WHEN 'favorites' THEN 4096
        WHEN 'playlists' THEN 524288
        ELSE 16384
      END),
  updated_at INTEGER NOT NULL CHECK (updated_at > 0),
  device_id TEXT NOT NULL CHECK (length(device_id) BETWEEN 1 AND 64),
  deleted INTEGER NOT NULL CHECK (deleted IN (0, 1)),
  seq INTEGER NOT NULL CHECK (seq > 0),
  PRIMARY KEY (user_id, kind, item_id)
);
CREATE INDEX sync_items_seq_idx ON sync_items (user_id, seq);
CREATE INDEX sync_items_trim_idx ON sync_items (user_id, kind, updated_at DESC);
CREATE INDEX sync_items_tombstone_idx ON sync_items (deleted, updated_at);

CREATE TABLE jam_rooms (
  code TEXT PRIMARY KEY
    CHECK (length(code) = 6 AND code NOT GLOB '*[^A-HJ-NP-Z2-9]*'),
  host_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL CHECK (created_at > 0),
  expires_at INTEGER NOT NULL CHECK (expires_at > created_at),
  max_members INTEGER NOT NULL DEFAULT 15 CHECK (max_members BETWEEN 1 AND 15)
);
CREATE INDEX jam_rooms_host_idx ON jam_rooms (host_id, created_at);
CREATE INDEX jam_rooms_expiry_idx ON jam_rooms (expires_at);

CREATE TABLE jam_members (
  code TEXT NOT NULL REFERENCES jam_rooms(code) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  joined_at INTEGER NOT NULL CHECK (joined_at > 0),
  PRIMARY KEY (code, user_id)
);
CREATE INDEX jam_members_user_idx ON jam_members (user_id);

-- One row per user per UTC day. `requests` counts write operations,
-- `writes` counts sync POSTs, `messages` counts sent friend messages and
-- `rooms` counts created Jam rooms.
CREATE TABLE usage_daily (
  user_id TEXT NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
  day TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  requests INTEGER NOT NULL DEFAULT 0 CHECK (requests >= 0),
  writes INTEGER NOT NULL DEFAULT 0 CHECK (writes >= 0),
  messages INTEGER NOT NULL DEFAULT 0 CHECK (messages >= 0),
  rooms INTEGER NOT NULL DEFAULT 0 CHECK (rooms >= 0),
  PRIMARY KEY (user_id, day)
);
