import type { RequestContext } from "../context";
import { json, readJson } from "../http";
import {
  BODY_LIMIT_BYTES,
  enforceRate,
  JAM_INVITE_TTL_MS,
  MAX_MESSAGES_PAGE,
  MESSAGE_TTL_MS,
} from "../limits";
import type { RouteDef } from "../router";
import {
  asObject,
  idParam,
  messageBodyField,
  messageKindField,
  parseBefore,
  parsePageLimit,
  rejectUnknownKeys,
} from "../validation";

async function listMessages(context: RequestContext): Promise<Response> {
  const limit = parsePageLimit(
    context.url.searchParams.get("limit"),
    MAX_MESSAGES_PAGE,
    MAX_MESSAGES_PAGE,
  );
  if (context.params.friendId === undefined) {
    return json({ messages: await context.db.messages.recent(limit, Date.now()) });
  }
  const friendId = idParam(context.params.friendId);
  const cursor = context.url.searchParams.get("beforeId");
  const before = parseBefore(context.url.searchParams.get("before"));
  const messages = await context.db.messages.list(
    friendId,
    before,
    limit,
    Date.now(),
    cursor === null ? null : idParam(cursor),
  );
  return json({ messages });
}

async function sendMessage(context: RequestContext): Promise<Response> {
  await enforceRate(context.env, "write", context.user.id);
  await context.db.profiles.require();
  const friendId = idParam(context.params.friendId);
  const body = asObject(await readJson(context.request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["kind", "body"]);
  const kind = messageKindField(body.kind);
  const text = messageBodyField(body.body, kind);
  const now = Date.now();
  const expiresAt =
    now + (kind === "jam" ? JAM_INVITE_TTL_MS : MESSAGE_TTL_MS);
  const id = await context.db.messages.send(
    friendId,
    kind,
    text,
    now,
    expiresAt,
  );
  return json({ id, created_at: now, expires_at: expiresAt }, { status: 201 });
}

export const messageRoutes: RouteDef[] = [
  { method: "GET", path: "/messages", handler: listMessages },
  { method: "GET", path: "/messages/:friendId", handler: listMessages },
  { method: "POST", path: "/messages/:friendId", handler: sendMessage },
];
