import type { RequestContext } from "../context";
import { badRequest, json } from "../http";
import { MAX_SEARCH_RESULTS } from "../limits";
import type { RouteDef } from "../router";
import { isUsername } from "../validation";

async function searchUsers(context: RequestContext): Promise<Response> {
  const query = context.url.searchParams.get("q")?.toLowerCase() ?? null;
  if (query === null || !isUsername(query)) {
    throw badRequest("invalid_query");
  }
  const users = await context.db.profiles.search(query, MAX_SEARCH_RESULTS);
  return json({ users });
}

export const userRoutes: RouteDef[] = [
  { method: "GET", path: "/users/search", handler: searchUsers },
];
