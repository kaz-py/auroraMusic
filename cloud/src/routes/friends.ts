import type { RequestContext } from "../context";
import {
  asObject,
  idParam,
  rejectUnknownKeys,
  usernameField,
} from "../validation";
import { json, readJson } from "../http";
import { BODY_LIMIT_BYTES, PRESENCE_TTL_MS } from "../limits";
import type { RouteDef } from "../router";
import type { FriendRow } from "../db/types";

interface PresenceView {
  status: string;
  track: unknown;
  updated_at: number;
}

function presenceOf(row: FriendRow): PresenceView | null {
  if (row.presence_status === null) return null;
  let track: unknown = null;
  if (row.presence_track !== null) {
    try {
      track = JSON.parse(row.presence_track) as unknown;
    } catch {
      track = null;
    }
  }
  return {
    status: row.presence_status,
    track,
    updated_at: row.presence_updated_at ?? 0,
  };
}

async function listFriends(context: RequestContext): Promise<Response> {
  const now = Date.now();
  const rows = await context.db.friends.list(now - PRESENCE_TTL_MS);
  return json({
    friends: rows.map((row) => ({
      id: row.id,
      username: row.username,
      avatar_url: row.avatar_url,
      presence: presenceOf(row),
    })),
  });
}

async function createRequest(context: RequestContext): Promise<Response> {
  const body = asObject(await readJson(context.request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["username"]);
  const username = usernameField(body.username);
  const request = await context.db.friends.request(username, Date.now());
  return json({ id: request.id, status: "pending" }, { status: 201 });
}

async function respond(
  context: RequestContext,
  status: "accepted" | "declined",
): Promise<Response> {
  const requestId = idParam(context.params.id);
  await context.db.friends.respond(requestId, status, Date.now());
  return json({ ok: true, status });
}

async function acceptRequest(context: RequestContext): Promise<Response> {
  return await respond(context, "accepted");
}

async function declineRequest(context: RequestContext): Promise<Response> {
  return await respond(context, "declined");
}

async function deleteRequest(context: RequestContext): Promise<Response> {
  await context.db.friends.removeRequest(
    idParam(context.params.id),
    Date.now(),
  );
  return json({ ok: true });
}

async function deleteFriend(context: RequestContext): Promise<Response> {
  await context.db.friends.removeFriend(
    idParam(context.params.userId),
    Date.now(),
  );
  return json({ ok: true });
}

export const friendRoutes: RouteDef[] = [
  { method: "GET", path: "/friends", handler: listFriends },
  { method: "POST", path: "/friends/requests", handler: createRequest },
  {
    method: "POST",
    path: "/friends/requests/:id/accept",
    handler: acceptRequest,
  },
  {
    method: "POST",
    path: "/friends/requests/:id/decline",
    handler: declineRequest,
  },
  {
    method: "DELETE",
    path: "/friends/requests/:id",
    handler: deleteRequest,
  },
  { method: "DELETE", path: "/friends/:userId", handler: deleteFriend },
];
