import { HttpError, badRequest } from "./http";

/**
 * Strict request validation. Every route validates each field it reads, rejects
 * unknown keys and enforces the payload caps documented in docs/cloud.md.
 */

export const USERNAME_PATTERN = /^[a-z0-9_.]{3,24}$/;
export const MESSAGE_KINDS = ["text", "track", "playlist", "jam"] as const;
export type MessageKind = (typeof MESSAGE_KINDS)[number];
export const SYNC_KINDS = [
  "favorites",
  "playlists",
  "history",
  "taste",
  "vetoes",
  "settings",
] as const;
export type SyncKind = (typeof SYNC_KINDS)[number];
export const PRESENCE_STATUSES = ["online", "away", "busy", "offline"] as const;
export type PresenceStatus = (typeof PRESENCE_STATUSES)[number];
export const JAM_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

export const MAX_USERNAME_LENGTH = 24;
export const MIN_USERNAME_LENGTH = 3;
export const MAX_AVATAR_URL_LENGTH = 512;
export const MAX_MESSAGE_BODY_LENGTH = 65536;
export const MAX_MESSAGE_BYTES = 65536;
export const MAX_TRACK_BYTES = 4096;
export const MAX_PLAYLIST_BYTES = 524288;
export const MAX_OTHER_PAYLOAD_BYTES = 16384;
export const MAX_DEVICE_ID_LENGTH = 64;
export const MAX_ITEM_ID_LENGTH = 64;
export const MAX_ID_LENGTH = 128;

const SAFE_ID = /^[A-Za-z0-9_.:@|-]+$/;
const ITEM_ID = /^[A-Za-z0-9_.:-]+$/;

export function asObject(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw badRequest("expected_object");
  }
  return value as Record<string, unknown>;
}

export function rejectUnknownKeys(
  object: Record<string, unknown>,
  allowed: readonly string[],
): void {
  for (const key of Object.keys(object)) {
    if (!allowed.includes(key)) {
      throw new HttpError(400, "unknown_field", { details: { field: key } });
    }
  }
}

function readField(
  object: Record<string, unknown>,
  key: string,
  required: boolean,
): unknown {
  if (!Object.prototype.hasOwnProperty.call(object, key)) {
    if (required) throw new HttpError(400, "missing_field", { details: { field: key } });
    return undefined;
  }
  return object[key];
}

export function stringField(
  object: Record<string, unknown>,
  key: string,
  options: {
    required?: boolean;
    min?: number;
    max?: number;
    pattern?: RegExp;
    trim?: boolean;
  } = {},
): string | undefined {
  const value = readField(object, key, options.required ?? false);
  if (value === undefined) return undefined;
  if (typeof value !== "string") {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  const text = options.trim === false ? value : value.trim();
  const min = options.min ?? 0;
  const max = options.max ?? Number.MAX_SAFE_INTEGER;
  if (text.length < min || text.length > max) {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  if (options.pattern && !options.pattern.test(text)) {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  return text;
}

export function integerField(
  object: Record<string, unknown>,
  key: string,
  options: { required?: boolean; min?: number; max?: number } = {},
): number | undefined {
  const value = readField(object, key, options.required ?? false);
  if (value === undefined) return undefined;
  if (typeof value !== "number" || !Number.isSafeInteger(value)) {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  if (value < (options.min ?? Number.MIN_SAFE_INTEGER)) {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  if (value > (options.max ?? Number.MAX_SAFE_INTEGER)) {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  return value;
}

export function booleanField(
  object: Record<string, unknown>,
  key: string,
  options: { required?: boolean } = {},
): boolean | undefined {
  const value = readField(object, key, options.required ?? false);
  if (value === undefined) return undefined;
  if (typeof value !== "boolean") {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  return value;
}

export function enumField<T extends string>(
  object: Record<string, unknown>,
  key: string,
  allowed: readonly T[],
  options: { required?: boolean } = {},
): T | undefined {
  const value = stringField(object, key, { required: options.required ?? false });
  if (value === undefined) return undefined;
  if (!allowed.includes(value as T)) {
    throw new HttpError(400, "invalid_field", { details: { field: key } });
  }
  return value as T;
}

export function isJamCode(value: string): boolean {
  if (value.length !== 6) return false;
  for (const character of value) {
    if (!JAM_ALPHABET.includes(character)) return false;
  }
  return true;
}

export function jamCodeParam(value: string | undefined): string {
  if (value === undefined || !isJamCode(value)) {
    throw badRequest("invalid_code");
  }
  return value;
}

export function isSafeId(value: string): boolean {
  return (
    value.length >= 1 &&
    value.length <= MAX_ID_LENGTH &&
    SAFE_ID.test(value)
  );
}

export function idParam(value: string | undefined): string {
  if (value === undefined || !isSafeId(value)) {
    throw badRequest("invalid_id");
  }
  return value;
}

export function isUsername(value: string): boolean {
  return USERNAME_PATTERN.test(value);
}

export function usernameField(value: unknown): string {
  if (typeof value !== "string" || !isUsername(value)) {
    throw new HttpError(400, "invalid_username");
  }
  return value;
}

export function isHttpsUrl(value: string, maxLength: number): boolean {
  if (value.length > maxLength) return false;
  try {
    const url = new URL(value);
    return (
      url.protocol === "https:" &&
      url.username === "" &&
      url.password === "" &&
      url.hostname.length > 0
    );
  } catch {
    return false;
  }
}

export function avatarUrlField(value: unknown): string | null {
  if (value === null) return null;
  if (typeof value !== "string") {
    throw new HttpError(400, "invalid_field", { details: { field: "avatar_url" } });
  }
  const text = value.trim();
  if (text === "") return null;
  if (!isHttpsUrl(text, MAX_AVATAR_URL_LENGTH)) {
    throw new HttpError(400, "invalid_field", { details: { field: "avatar_url" } });
  }
  return text;
}

export function parsePageLimit(
  raw: string | null,
  fallback: number,
  max: number,
): number {
  if (raw === null) return fallback;
  if (!/^[0-9]{1,4}$/.test(raw)) throw badRequest("invalid_limit");
  const value = Number(raw);
  if (value < 1) throw badRequest("invalid_limit");
  return Math.min(value, max);
}

export function parseSince(raw: string | null): number {
  if (raw === null || raw === "") return 0;
  if (!/^[0-9]{1,15}$/.test(raw)) throw badRequest("invalid_since");
  return Number(raw);
}

export function parseBefore(raw: string | null): number {
  if (raw === null || raw === "") return 0;
  if (!/^[0-9]{1,15}$/.test(raw)) throw badRequest("invalid_before");
  return Number(raw);
}

export function messageKindField(value: unknown): MessageKind {
  if (typeof value !== "string" || !MESSAGE_KINDS.includes(value as MessageKind)) {
    throw new HttpError(400, "invalid_field", { details: { field: "kind" } });
  }
  return value as MessageKind;
}

export function messageBodyField(value: unknown, kind: MessageKind): string {
  if (typeof value !== "string") {
    throw new HttpError(400, "invalid_field", { details: { field: "body" } });
  }
  if (value.length === 0) {
    throw new HttpError(400, "invalid_field", { details: { field: "body" } });
  }
  if (nameByteLength(value) > MAX_MESSAGE_BYTES) {
    throw new HttpError(413, "body_too_large");
  }
  if (kind === "jam") {
    if (value.length !== 6) {
      throw new HttpError(400, "invalid_field", { details: { field: "body" } });
    }
    for (const character of value) {
      if (!JAM_ALPHABET.includes(character)) {
        throw new HttpError(400, "invalid_field", { details: { field: "body" } });
      }
    }
  } else if (value.length > MAX_MESSAGE_BODY_LENGTH) {
    throw new HttpError(413, "body_too_large");
  }
  return value;
}

export function payloadByteCap(kind: SyncKind): number {
  switch (kind) {
    case "favorites":
      return MAX_TRACK_BYTES;
    case "playlists":
      return MAX_PLAYLIST_BYTES;
    default:
      return MAX_OTHER_PAYLOAD_BYTES;
  }
}

export interface SyncItemInput {
  kind: SyncKind;
  itemId: string;
  payloadText: string;
  updatedAt: number;
  deviceId: string;
  deleted: boolean;
}

export function syncItemField(value: unknown): SyncItemInput {
  const object = asObject(value);
  rejectUnknownKeys(object, [
    "kind",
    "item_id",
    "payload",
    "updated_at",
    "device_id",
    "deleted",
  ]);
  const kind = enumField(object, "kind", SYNC_KINDS, { required: true }) as SyncKind;
  const itemId = stringField(object, "item_id", {
    required: true,
    min: 1,
    max: MAX_ITEM_ID_LENGTH,
    pattern: ITEM_ID,
  }) as string;
  const updatedAt = integerField(object, "updated_at", {
    required: true,
    min: 1,
  }) as number;
  const deviceId = stringField(object, "device_id", {
    required: true,
    min: 1,
    max: MAX_DEVICE_ID_LENGTH,
    pattern: ITEM_ID,
  }) as string;
  const deleted = booleanField(object, "deleted", { required: true }) as boolean;
  const hasPayload = Object.prototype.hasOwnProperty.call(object, "payload");
  const rawPayload = hasPayload ? object.payload : undefined;
  let payloadText: string;
  if (rawPayload === undefined || rawPayload === null) {
    if (!deleted) {
      throw new HttpError(400, "missing_field", { details: { field: "payload" } });
    }
    payloadText = "{}";
  } else {
    payloadText = JSON.stringify(rawPayload);
  }
  if (nameByteLength(payloadText) > payloadByteCap(kind)) {
    throw new HttpError(400, "payload_too_large", { details: { kind } });
  }
  return { kind, itemId, payloadText, updatedAt, deviceId, deleted };
}

export function presenceTrackField(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  const object = asObject(value);
  rejectUnknownKeys(object, ["title", "artist", "artworkUrl"]);
  const title = stringField(object, "title", { min: 1, max: 256 });
  const artist = stringField(object, "artist", { min: 1, max: 256 });
  const artworkUrl = stringField(object, "artworkUrl", {
    min: 1,
    max: MAX_AVATAR_URL_LENGTH,
  });
  if (artworkUrl !== undefined && !isHttpsUrl(artworkUrl, MAX_AVATAR_URL_LENGTH)) {
    throw new HttpError(400, "invalid_field", { details: { field: "artworkUrl" } });
  }
  if (title === undefined && artist === undefined && artworkUrl === undefined) {
    throw badRequest("empty_track");
  }
  const payload: Record<string, string> = {};
  if (title !== undefined) payload.title = title;
  if (artist !== undefined) payload.artist = artist;
  if (artworkUrl !== undefined) payload.artworkUrl = artworkUrl;
  const text = JSON.stringify(payload);
  if (nameByteLength(text) > MAX_TRACK_BYTES) {
    throw new HttpError(400, "payload_too_large");
  }
  return text;
}

export function nameByteLength(value: string): number {
  return new TextEncoder().encode(value).byteLength;
}
