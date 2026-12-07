import type { RequestContext } from "../context";
import {
  asObject,
  enumField,
  presenceTrackField,
  PRESENCE_STATUSES,
  rejectUnknownKeys,
} from "../validation";
import { json, readJson } from "../http";
import { BODY_LIMIT_BYTES, PRESENCE_TTL_MS } from "../limits";
import type { RouteDef } from "../router";

async function updatePresence(context: RequestContext): Promise<Response> {
  await context.db.profiles.require();
  const body = asObject(await readJson(context.request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["status", "track"]);
  const status = enumField(body, "status", PRESENCE_STATUSES, {
    required: true,
  }) as string;
  const track = presenceTrackField(body.track);
  const now = Date.now();
  await context.db.presence.upsert(status, track, now);
  return json({
    ok: true,
    updated_at: now,
    expires_at: now + PRESENCE_TTL_MS,
  });
}

export const presenceRoutes: RouteDef[] = [
  { method: "PUT", path: "/presence", handler: updatePresence },
];
