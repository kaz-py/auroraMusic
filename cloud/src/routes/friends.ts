import type { RequestContext } from "../context";
import {
  asObject,
  idParam,
  rejectUnknownKeys,
  usernameField,
} from "../validation";
import { json, readJson } from "../http";
import { BODY_LIMIT_BYTES } from "../limits";
import type { RouteDef } from "../router";

async function listFriends(context: RequestContext): Promise<Response> {
  const rows = await context.db.friends.list();
  return json({
    friends: rows.map((row) => ({
      id: row.id,
      username: row.username,
      avatar_url: row.avatar_url,
    })),
  });
}

async function listRequests(context: RequestContext): Promise<Response> {
  return json({ requests: await context.db.friends.pending() });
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
  { method: "GET", path: "/friends/requests", handler: listRequests },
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
