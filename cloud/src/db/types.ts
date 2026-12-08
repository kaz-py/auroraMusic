export interface ProfileRow {
  user_id: string;
  username: string;
  avatar_url: string | null;
  updated_at: number;
}

export interface PublicProfileRow {
  user_id: string;
  username: string;
  avatar_url: string | null;
}

export interface FriendRow {
  id: string;
  username: string;
  avatar_url: string | null;
  presence_status: string | null;
  presence_track: string | null;
  presence_updated_at: number | null;
}

export interface MessageRow {
  id: string;
  from_id: string;
  to_id: string;
  kind: string;
  body: string;
  created_at: number;
  expires_at: number;
}

export interface SyncItemRow {
  kind: string;
  item_id: string;
  payload: string;
  updated_at: number;
  device_id: string;
  deleted: number;
  seq: number;
}

export interface JamRoomRow {
  code: string;
  host_id: string;
  created_at: number;
  expires_at: number;
  max_members: number;
}

export interface UsageRow {
  requests: number;
  writes: number;
  messages: number;
  rooms: number;
}

export interface SessionRow {
  id: string;
  user_id: string;
  token_hash: string;
  device_label: string;
  created_at: number;
  expires_at: number;
  rotated_from: string | null;
  rotated_at: number | null;
}
