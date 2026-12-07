import type { RequestContext } from "../context";
import { badRequest, json, readJson } from "../http";
import {
  enforceRate,
  MAX_SYNC_BATCH,
  MAX_SYNC_PAGE,
  SYNC_BODY_LIMIT_BYTES,
} from "../limits";
import type { RouteDef } from "../router";
import {
  asObject,
  parsePageLimit,
  parseSince,
  rejectUnknownKeys,
  syncItemField,
  type SyncItemInput,
} from "../validation";

interface SyncItemView {
  kind: string;
  item_id: string;
  payload: unknown;
  updated_at: number;
  device_id: string;
  deleted: boolean;
  seq: number;
}

function parsePayload(value: string): unknown {
  try {
    return JSON.parse(value) as unknown;
  } catch {
    return null;
  }
}

async function pullSync(context: RequestContext): Promise<Response> {
  await context.db.profiles.require();
  const since = parseSince(context.url.searchParams.get("since"));
  const limit = parsePageLimit(
    context.url.searchParams.get("limit"),
    MAX_SYNC_PAGE,
    MAX_SYNC_PAGE,
  );
  const rows = await context.db.sync.pull(since, limit);
  const items: SyncItemView[] = rows.map((row) => ({
    kind: row.kind,
    item_id: row.item_id,
    payload: parsePayload(row.payload),
    updated_at: row.updated_at,
    device_id: row.device_id,
    deleted: row.deleted === 1,
    seq: row.seq,
  }));
  const next = items.length > 0 ? (items[items.length - 1]?.seq as number) : since;
  const seq = await context.db.sync.peekSeq();
  return json({ items, next, seq });
}

async function pushSync(context: RequestContext): Promise<Response> {
  await enforceRate(context.env, "write", context.user.id);
  const body = asObject(
    await readJson(context.request, SYNC_BODY_LIMIT_BYTES),
  );
  rejectUnknownKeys(body, ["items"]);
  if (!Array.isArray(body.items)) {
    throw badRequest("invalid_items");
  }
  const rawItems = body.items as unknown[];
  if (rawItems.length === 0 || rawItems.length > MAX_SYNC_BATCH) {
    throw badRequest("invalid_items");
  }
  const items: SyncItemInput[] = rawItems.map(syncItemField);
  const result = await context.db.sync.push(items, Date.now());
  return json(result);
}

export const syncRoutes: RouteDef[] = [
  { method: "GET", path: "/sync", handler: pullSync },
  { method: "POST", path: "/sync", handler: pushSync },
];
