import type { RequestContext } from "../context";
import {
  asObject,
  avatarUrlField,
  rejectUnknownKeys,
  usernameField,
} from "../validation";
import { json, notFound, readJson } from "../http";
import { BODY_LIMIT_BYTES } from "../limits";
import type { RouteDef } from "../router";

async function getMe(context: RequestContext): Promise<Response> {
  const profile = await context.db.profiles.get();
  if (profile === null) throw notFound("profile_required");
  return json(profile);
}

async function putMe(context: RequestContext): Promise<Response> {
  const body = asObject(await readJson(context.request, BODY_LIMIT_BYTES));
  rejectUnknownKeys(body, ["username", "avatar_url"]);
  const username = usernameField(body.username);
  const avatarUrl = Object.prototype.hasOwnProperty.call(body, "avatar_url")
    ? avatarUrlField(body.avatar_url)
    : null;
  const profile = await context.db.profiles.upsert(
    username,
    avatarUrl,
    Date.now(),
  );
  return json(profile);
}

export const meRoutes: RouteDef[] = [
  { method: "GET", path: "/me", handler: getMe },
  { method: "PUT", path: "/me", handler: putMe },
];
