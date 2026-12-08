import { handleAuthRequest } from "./routes/auth";
import { handleRequest, type RouteDef } from "./router";
import { friendRoutes } from "./routes/friends";
import { healthRoutes } from "./routes/health";
import { jamRoutes } from "./routes/jam";
import { meRoutes } from "./routes/me";
import { messageRoutes } from "./routes/messages";
import { presenceRoutes } from "./routes/presence";
import { syncRoutes } from "./routes/sync";
import { userRoutes } from "./routes/users";
import { runScheduled } from "./cron";
import type { Env } from "./env";

export { JamRoom } from "./jam/room";

const ROUTES: readonly RouteDef[] = [
  ...healthRoutes,
  ...meRoutes,
  ...userRoutes,
  ...friendRoutes,
  ...messageRoutes,
  ...presenceRoutes,
  ...syncRoutes,
  ...jamRoutes,
];

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const auth = await handleAuthRequest(request, env);
    if (auth !== null) return auth;
    return await handleRequest(request, env, ROUTES);
  },
  async scheduled(
    _controller: ScheduledController,
    env: Env,
    context: ExecutionContext,
  ): Promise<void> {
    context.waitUntil(runScheduled(env));
  },
} satisfies ExportedHandler<Env>;
