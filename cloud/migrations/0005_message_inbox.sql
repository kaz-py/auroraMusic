CREATE INDEX IF NOT EXISTS message_inbox_received ON friend_messages(to_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS message_inbox_sent ON friend_messages(from_id, created_at DESC, id DESC);
