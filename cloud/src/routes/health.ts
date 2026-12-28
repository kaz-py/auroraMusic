import { json } from "../http";
import type { RouteDef } from "../router";

export const healthRoutes: RouteDef[] = [
  {
    method: "GET",
    path: "/health",
    auth: false,
    handler: () => json({ ok: true }),
  },
];
