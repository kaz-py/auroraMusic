import type { RequestContext } from "../context";
import {
  badRequest,
  HttpError,
  json,
  noContent,
  readBinary,
} from "../http";
import {
  enforceRate,
  SNAPSHOT_BODY_LIMIT_BYTES,
} from "../limits";
import type { RouteDef } from "../router";
import type { SnapshotDataRow, SnapshotMetaRow } from "../db/types";
import { MAX_DEVICE_ID_LENGTH } from "../validation";

const SNAPSHOT_PATH = "/sync/snapshot";
const RESTORE_PATH = "/sync/snapshot/restore-previous";

function metadataHeaders(row: SnapshotMetaRow): Record<string, string> {
  return {
    ETag: `"${row.version}"`,
    "X-Snapshot-Version": String(row.version),
    "X-Snapshot-Updated-At": String(row.updated_at),
    "X-Snapshot-Device-Id": row.device_id,
  };
}

function snapshotBody(value: SnapshotDataRow["data"]): Uint8Array {
  if (value instanceof ArrayBuffer) return new Uint8Array(value);
  if (ArrayBuffer.isView(value)) {
    return new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
  }
  return new Uint8Array(value);
}

function etagVersion(value: string | null): number | null {
  if (value === null) return null;
  if (value.trim() === "*") return -1;
  for (const part of value.split(",")) {
    const cleaned = part.trim().replace(/^W\//, "").replace(/^"|"$/g, "");
    if (/^[0-9]{1,15}$/.test(cleaned)) return Number(cleaned);
  }
  return null;
}

function ifMatchVersion(value: string | null): number {
  if (value === null) throw badRequest("missing_if_match");
  const cleaned = value.trim().replace(/^W\//, "").replace(/^"|"$/g, "");
  if (!/^[0-9]{1,15}$/.test(cleaned)) throw badRequest("invalid_if_match");
  return Number(cleaned);
}

function deviceId(context: RequestContext): string {
  const raw = context.request.headers.get("X-Device-Id")?.trim();
  if (raw === undefined || raw.length === 0) return "device";
  if (raw.length > MAX_DEVICE_ID_LENGTH) throw badRequest("invalid_device_id");
  return raw;
}

function isGzip(request: Request): boolean {
  const raw = request.headers.get("Content-Type");
  if (raw === null) return false;
  const type = raw.split(";", 1)[0]?.trim().toLowerCase();
  return type === "application/gzip" || type === "application/x-gzip";
}

async function readSnapshot(context: RequestContext): Promise<Response> {
  await context.db.profiles.require();
  const ifNoneMatch = etagVersion(
    context.request.headers.get("If-None-Match"),
  );
  if (ifNoneMatch !== null) {
    const meta = await context.db.sync.meta();
    if (meta === null) return noContent();
    if (ifNoneMatch === -1 || ifNoneMatch === meta.version) {
      return new Response(null, { status: 304, headers: metadataHeaders(meta) });
    }
  }
  const row = await context.db.sync.get();
  if (row === null) return noContent();
  return new Response(snapshotBody(row.data), {
    status: 200,
    headers: {
      ...metadataHeaders(row),
      "Content-Type": "application/gzip",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

async function writeSnapshot(context: RequestContext): Promise<Response> {
  await enforceRate(context.env, "write", context.user.id);
  await context.db.profiles.require();
  const expected = ifMatchVersion(context.request.headers.get("If-Match"));
  if (!isGzip(context.request)) {
    throw new HttpError(415, "unsupported_media_type");
  }
  const data = await readBinary(
    context.request,
    SNAPSHOT_BODY_LIMIT_BYTES,
  );
  const buffer = data.buffer.slice(
    data.byteOffset,
    data.byteOffset + data.byteLength,
  ) as ArrayBuffer;
  const now = Date.now();
  const result = await context.db.sync.put(
    expected,
    buffer,
    data.byteLength,
    deviceId(context),
    now,
  );
  return json({
    version: result.version,
    updatedAt: now,
    deviceId: deviceId(context),
  });
}

async function restorePrevious(context: RequestContext): Promise<Response> {
  await enforceRate(context.env, "write", context.user.id);
  await context.db.profiles.require();
  const now = Date.now();
  const result = await context.db.sync.restorePrevious(
    deviceId(context),
    now,
  );
  return json({
    version: result.version,
    updatedAt: now,
    deviceId: deviceId(context),
  });
}

export const syncRoutes: RouteDef[] = [
  { method: "GET", path: SNAPSHOT_PATH, handler: readSnapshot },
  { method: "PUT", path: SNAPSHOT_PATH, handler: writeSnapshot },
  { method: "POST", path: RESTORE_PATH, handler: restorePrevious },
];
