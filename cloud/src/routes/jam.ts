import type { RequestContext } from "../context";
import { json, readOptionalJson } from "../http";
import {
  BODY_LIMIT_BYTES,
  enforceRate,
  MAX_JAM_MEMBERS,
} from "../limits";
import type { RouteDef } from "../router";
import {
  asObject,
  jamCodeParam,
  rejectUnknownKeys,
} from "../validation";

async function createRoom(context: RequestContext): Promise<Response> {
  await enforceRate(context.env, "rooms", context.user.id);
  const body = asObject(
    await readOptionalJson(context.request, BODY_LIMIT_BYTES),
  );
  rejectUnknownKeys(body, []);
  const room = await context.db.jam.create(Date.now());
  return json(
    {
      code: room.code,
      expires_at: room.expiresAt,
      max_members: MAX_JAM_MEMBERS,
    },
    { status: 201 },
  );
}

function selectedProtocol(value: string | null): string | null {
  if (value === null) return null;
  for (const candidate of value.split(",")) {
    const trimmed = candidate.trim();
    if (trimmed.length === 0) continue;
    if (trimmed.split(".").length === 3) continue;
    return trimmed;
  }
  return null;
}

async function connectRoom(context: RequestContext): Promise<Response> {
  const code = jamCodeParam(context.params.code);
  const now = Date.now();
  const room = await context.db.jam.join(code, now);

  const headers = new Headers(context.request.headers);
  headers.delete("Authorization");
  headers.set("X-Aurora-User", context.user.id);
  headers.set("X-Aurora-Room", code);
  headers.set("X-Aurora-Host", room.host_id);
  headers.set("X-Aurora-Expires", String(room.expires_at));
  headers.set("X-Aurora-Max", String(room.max_members));
  const protocol = selectedProtocol(
    context.request.headers.get("Sec-WebSocket-Protocol"),
  );
  if (protocol !== null) headers.set("X-Aurora-Protocol", protocol);

  const stub = context.env.JAM_ROOM.get(
    context.env.JAM_ROOM.idFromName(code),
  );
  return await stub.fetch(
    new Request(`https://jam.internal/rooms/${code}/ws`, {
      method: "GET",
      headers,
    }),
  );
}

export const jamRoutes: RouteDef[] = [
  { method: "POST", path: "/jam/rooms", handler: createRoom },
  {
    method: "GET",
    path: "/jam/rooms/:code/ws",
    handler: connectRoom,
    allowQueryToken: true,
  },
];
