import {
  env,
  runDurableObjectAlarm,
  runInDurableObject,
  SELF,
} from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";

import { resetDatabase } from "./db";
import type { TestKeys } from "./helpers";
import {
  api,
  installTestSession,
  registerUser,
  resetSessionAuth,
  signSessionToken,
} from "./helpers";

const CODE_PATTERN = /^[A-HJ-NP-Z2-9]{6}$/;

interface Signal {
  type: string;
  from: string;
  to?: string;
  data?: unknown;
}

function waitForType(ws: WebSocket, type: string): Promise<Signal> {
  return new Promise((resolve) => {
    const listener = (event: MessageEvent): void => {
      const text =
        typeof event.data === "string"
          ? event.data
          : new TextDecoder().decode(event.data as ArrayBuffer);
      const parsed = JSON.parse(text) as Signal;
      if (parsed.type !== type) return;
      ws.removeEventListener("message", listener);
      resolve(parsed);
    };
    ws.addEventListener("message", listener);
  });
}

function waitForClose(ws: WebSocket): Promise<{ code: number; reason: string }> {
  return new Promise((resolve) => {
    ws.addEventListener("close", (event) => {
      resolve({ code: event.code, reason: event.reason });
    });
  });
}

async function connect(
  token: string,
  code: string,
): Promise<{ ws: WebSocket; response: Response }> {
  const response = await SELF.fetch(
    `https://aurora.test/jam/rooms/${code}/ws?token=${encodeURIComponent(token)}`,
    { headers: { Upgrade: "websocket" } },
  );
  const ws = response.webSocket;
  if (response.status === 101 && ws) ws.accept();
  return { ws: ws as WebSocket, response };
}

async function createRoom(token: string): Promise<string> {
  const response = await api("/jam/rooms", { method: "POST", token });
  expect(response.status).toBe(201);
  const body = (await response.json()) as { code: string };
  expect(body.code).toMatch(CODE_PATTERN);
  return body.code;
}

describe("Jam rooms and signaling", () => {
  let keys: TestKeys;
  let alice: string;
  let bob: string;
  let carol: string;

  beforeEach(async () => {
    await resetDatabase();
    resetSessionAuth();
    keys = (await installTestSession()).keys;
    alice = await registerUser(keys, "user_alice", "alice");
    bob = await registerUser(keys, "user_bob", "bob");
    carol = await registerUser(keys, "user_carol", "carol");
  });

  it("creates a six-character room with the host as first member", async () => {
    const code = await createRoom(alice);
    const room = await env.DB.prepare(
      "SELECT host_id, expires_at, created_at FROM jam_rooms WHERE code = ?",
    )
      .bind(code)
      .first<{ host_id: string; expires_at: number; created_at: number }>();
    expect(room?.host_id).toBe("user_alice");
    expect((room?.expires_at ?? 0) - (room?.created_at ?? 0)).toBe(
      2 * 60 * 60_000,
    );
    const members = await env.DB.prepare(
      "SELECT user_id FROM jam_members WHERE code = ?",
    )
      .bind(code)
      .all<{ user_id: string }>();
    expect(members.results).toEqual([{ user_id: "user_alice" }]);
  });

  it("creates a room from an empty body without a content type", async () => {
    const empty = await api("/jam/rooms", {
      method: "POST",
      token: alice,
      rawBytes: new Uint8Array(),
    });
    expect(empty.status).toBe(201);
    const untyped = await api("/jam/rooms", {
      method: "POST",
      token: alice,
      rawBytes: new TextEncoder().encode("{}"),
    });
    expect(untyped.status).toBe(415);
  });

  it("relays offers and answers between host and guest", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice, code);
    expect(host.response.status).toBe(101);
    const guest = await connect(bob, code);
    expect(guest.response.status).toBe(101);

    const joined = waitForType(host.ws, "join");
    guest.ws.send(JSON.stringify({ type: "join", from: "user_bob" }));
    expect((await joined).from).toBe("user_bob");

    const offer = waitForType(guest.ws, "offer");
    host.ws.send(
      JSON.stringify({
        type: "offer",
        to: "user_bob",
        from: "user_alice",
        data: { sdp: "v=0" },
      }),
    );
    const delivered = await offer;
    expect(delivered.from).toBe("user_alice");
    expect(delivered.to).toBe("user_bob");
    expect(delivered.data).toEqual({ sdp: "v=0" });

    const answer = waitForType(host.ws, "answer");
    guest.ws.send(
      JSON.stringify({
        type: "answer",
        to: "user_alice",
        from: "user_bob",
        data: { sdp: "v=1" },
      }),
    );
    expect((await answer).from).toBe("user_bob");

    host.ws.close();
    guest.ws.close();
  });

  it("only lets the host kick and enforces from", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice, code);
    const guest = await connect(bob, code);
    const other = await connect(carol, code);

    const guestClosed = waitForClose(guest.ws);
    guest.ws.send(JSON.stringify({ type: "kick", to: "user_carol" }));
    expect((await guestClosed).code).toBe(1008);

    const spoofed = waitForClose(other.ws);
    other.ws.send(
      JSON.stringify({ type: "join", from: "user_alice" }),
    );
    expect((await spoofed).code).toBe(1008);

    const kicked = await connect(carol, code);
    const hostClosed = waitForClose(kicked.ws);
    host.ws.send(JSON.stringify({ type: "kick", to: "user_carol" }));
    expect((await hostClosed).code).toBe(4003);
    const members = await env.DB.prepare(
      "SELECT user_id FROM jam_members WHERE code = ? ORDER BY user_id",
    )
      .bind(code)
      .all<{ user_id: string }>();
    expect(members.results).toEqual([{ user_id: "user_alice" }]);

    host.ws.close();
  });

  it("keeps a blocked guest out but lets an expelled one return", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice, code);
    const blocked = await connect(bob, code);
    const expelled = await connect(carol, code);
    const closed = [waitForClose(blocked.ws), waitForClose(expelled.ws)];

    host.ws.send(
      JSON.stringify({ type: "kick", to: "user_bob", data: { ban: true } }),
    );
    host.ws.send(JSON.stringify({ type: "kick", to: "user_carol" }));
    expect((await closed[0]).code).toBe(4003);
    expect((await closed[1]).code).toBe(4003);

    const status = async (token: string): Promise<number> =>
      (
        await SELF.fetch(
          `https://aurora.test/jam/rooms/${code}/ws?token=${encodeURIComponent(token)}`,
          { headers: { Upgrade: "websocket" } },
        )
      ).status;
    expect(await status(bob)).toBe(403);
    expect(await status(carol)).toBe(101);
    host.ws.close();
  });

  it("keeps a room alive for as long as its host stays connected", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice, code);
    const stub = env.JAM_ROOM.get(env.JAM_ROOM.idFromName(code));
    const nearEnd = Date.now() + 60_000;
    await env.DB.prepare("UPDATE jam_rooms SET expires_at = ? WHERE code = ?")
      .bind(nearEnd, code)
      .run();
    await runInDurableObject(stub, async (_room, state) => {
      const meta = (await state.storage.get("room")) as object;
      await state.storage.put("room", { ...meta, expiresAt: nearEnd });
    });

    await runDurableObjectAlarm(stub);

    const row = await env.DB.prepare(
      "SELECT expires_at FROM jam_rooms WHERE code = ?",
    )
      .bind(code)
      .first<{ expires_at: number }>();
    expect(row?.expires_at).toBeGreaterThan(Date.now() + 90 * 60_000);
    expect(host.ws.readyState).toBe(WebSocket.OPEN);
    host.ws.close(1000, "done");
  });

  it("keeps the silent host connected and drops an idle guest", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice, code);
    const guest = await connect(bob, code);
    const guestClosed = waitForClose(guest.ws);

    const stub = env.JAM_ROOM.get(env.JAM_ROOM.idFromName(code));
    await runInDurableObject(stub, async (_room, state) => {
      for (const socket of state.getWebSockets()) {
        const attachment = socket.deserializeAttachment() as object;
        socket.serializeAttachment({ ...attachment, seenAt: 0 });
      }
    });
    await runDurableObjectAlarm(stub);

    expect(await guestClosed).toEqual({ code: 4001, reason: "idle" });
    await runInDurableObject(stub, async (_room, state) => {
      const open = state
        .getWebSockets()
        .filter((socket) => socket.readyState === WebSocket.OPEN)
        .map((socket) => socket.deserializeAttachment() as { userId: string });
      expect(open.map((entry) => entry.userId)).toEqual(["user_alice"]);
    });
    host.ws.close(1000, "done");
  });

  it("keeps signaling connected and authorizes only the elected host", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice,code);
    const guest = await connect(bob,code);
    const other = await connect(carol,code);
    guest.ws.send(JSON.stringify({type:'connected'}));
    async function request(ws:WebSocket,type:string,to?:string,fields:Record<string,unknown>={}) {
      const result=waitForType(ws,'ack');
      ws.send(JSON.stringify({type,to,data:{requestId:'req1',...fields}}));
      return (await result).data;
    }
    expect(await request(guest.ws,'moderate','user_carol',{muted:true})).toMatchObject({ok:false,error:'forbidden'});
    expect(await request(host.ws,'access',undefined,{open:false,maxGuests:1})).toMatchObject({error:'full'});
    expect(await request(host.ws,'access',undefined,{open:true,maxGuests:15})).toMatchObject({error:'invalid'});
    expect(await request(host.ws,'moderate','user_bob',{muted:true,coHost:true})).toMatchObject({ok:true});
    expect(await request(host.ws,'transfer','user_bob')).toMatchObject({ok:true});
    expect(await request(guest.ws,'claim')).toMatchObject({ok:true});
    expect(await request(host.ws,'moderate','user_carol',{muted:true})).toMatchObject({error:'forbidden'});
    expect(await request(guest.ws,'moderate','user_carol',{muted:true})).toMatchObject({ok:true});
    const row=await env.DB.prepare('SELECT host_id FROM jam_rooms WHERE code=?').bind(code).first();
    expect(row).toEqual({host_id:'user_bob'});
    expect(guest.ws.readyState).toBe(WebSocket.OPEN);
    guest.ws.close();host.ws.close();other.ws.close();
  });

  it("rejects oversized and malformed signaling messages", async () => {
    const code = await createRoom(alice);
    const host = await connect(alice, code);
    const oversized = waitForClose(host.ws);
    host.ws.send(
      JSON.stringify({ type: "ice", data: { candidate: "x".repeat(20_000) } }),
    );
    expect((await oversized).code).toBe(1009);

    const second = await connect(alice, code);
    const malformed = waitForClose(second.ws);
    second.ws.send(JSON.stringify({ type: "offer", unexpected: true }));
    expect((await malformed).code).toBe(1008);
  });

  it("enforces the hourly room budget", async () => {
    for (let index = 0; index < 5; index += 1) {
      await createRoom(alice);
    }
    const sixth = await api("/jam/rooms", { method: "POST", token: alice });
    expect(sixth.status).toBe(429);
    expect(await sixth.json()).toEqual({
      error: "limit",
      limit: "rooms_hourly",
    });
  });

  it("creates the first room of a day that has no usage row yet", async () => {
    await env.DB.prepare("DELETE FROM usage_daily").run();
    const response = await api("/jam/rooms", { method: "POST", token: alice });
    expect(response.status).toBe(201);
  });

  it("enforces the daily room budget", async () => {
    const day = new Date().toISOString().slice(0, 10);
    await env.DB.prepare(
      `INSERT INTO usage_daily (user_id, day, requests, writes, messages, rooms)
       VALUES (?, ?, 0, 0, 0, 20)
       ON CONFLICT(user_id, day) DO UPDATE SET rooms = 20`,
    )
      .bind("user_alice", day)
      .run();
    const response = await api("/jam/rooms", { method: "POST", token: alice });
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({ error: "limit", limit: "rooms" });
  });

  it("authenticates the WebSocket with a subprotocol token", async () => {
    const code = await createRoom(alice);
    const response = await SELF.fetch(
      `https://aurora.test/jam/rooms/${code}/ws`,
      {
        headers: {
          Upgrade: "websocket",
          "Sec-WebSocket-Protocol": `aurora, ${alice}`,
        },
      },
    );
    expect(response.status).toBe(101);
    expect(response.headers.get("Sec-WebSocket-Protocol")).toBe("aurora");
    response.webSocket?.accept();
    response.webSocket?.close();
  });

  it("rejects unauthenticated, expired and full rooms", async () => {
    const code = await createRoom(alice);
    const anonymous = await SELF.fetch(
      `https://aurora.test/jam/rooms/${code}/ws`,
      { headers: { Upgrade: "websocket" } },
    );
    expect(anonymous.status).toBe(401);

    await env.DB.prepare("UPDATE jam_rooms SET expires_at = ? WHERE code = ?")
      .bind(Date.now() - 1, code)
      .run();
    const expired = await connect(alice, code);
    expect(expired.response.status).toBe(409);

    const fullCode = await createRoom(alice);
    const now = Date.now();
    const inserts: D1PreparedStatement[] = [];
    for (let index = 0; index < 15; index += 1) {
      const id = `bulk_${index}`;
      inserts.push(
        env.DB.prepare(
          `INSERT INTO profiles (user_id, username, avatar_url, updated_at)
           VALUES (?, ?, NULL, ?)`,
        ).bind(id, id, now),
      );
      inserts.push(
        env.DB.prepare(
          "INSERT INTO jam_members (code, user_id, joined_at) VALUES (?, ?, ?)",
        ).bind(fullCode, id, now),
      );
    }
    await env.DB.batch(inserts);
    const lateToken = await registerUser(keys, "user_late", "late");
    const late = await connect(lateToken, fullCode);
    expect(late.response.status).toBe(409);
  });
});
