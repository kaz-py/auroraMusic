import { DurableObject } from "cloudflare:workers";

import type { Env } from "../env";
import { constantTimeEqual } from "../http";
import { isRoomMember } from "../db/checks";
import {
  ensureJamMember,
  loadJamRoom,
  removeJamMember,
  renewJamRoom,
} from "../db/room_state";
import {
  JAM_IDLE_SOCKET_MS,
  JAM_MAX_SIGNAL_BYTES,
  JAM_ROOM_RENEW_MS,
  JAM_ROOM_TTL_MS,
} from "../limits";
import { isSafeId } from "../validation";

interface SocketAttachment {
  userId: string;
  code: string;
  seenAt: number;
}

interface RoomMeta {
  code: string;
  hostId: string;
  expiresAt: number;
  maxMembers: number;
}

const SIGNAL_TYPES = [
  "offer",
  "answer",
  "ice",
  "join",
  "leave",
  "kick",
  "connected",
] as const;
type SignalType = (typeof SIGNAL_TYPES)[number];

const MESSAGE_FIELDS = ["type", "to", "from", "data"] as const;
const MESSAGE_TYPE_FIELDS = ["offer", "answer", "ice"] as const;

interface SignalMessage {
  type: SignalType;
  to?: string;
  from: string;
  data?: unknown;
}

function banKey(userId: string): string {
  return `ban:${userId}`;
}

/** A `kick` carries `{ban: true}` when the host blocks instead of expelling. */
function isBan(data: unknown): boolean {
  return (
    typeof data === "object" &&
    data !== null &&
    (data as Record<string, unknown>).ban === true
  );
}

function isSignalType(value: string): value is SignalType {
  return (SIGNAL_TYPES as readonly string[]).includes(value);
}

/**
 * One Durable Object per Jam room code. It relays WebRTC signaling only and
 * never sees audio. The Hibernation API keeps idle sockets cheap.
 */
export class JamRoom extends DurableObject<Env> {
  private async roomMeta(code: string): Promise<RoomMeta | null> {
    const stored = await this.ctx.storage.get<RoomMeta>("room");
    if (stored) return stored;
    const row = await loadJamRoom(this.env.DB, code);
    if (row === null) return null;
    const room: RoomMeta = {
      code: row.code,
      hostId: row.host_id,
      expiresAt: row.expires_at,
      maxMembers: row.max_members,
    };
    await this.ctx.storage.put("room", room);
    return room;
  }

  async fetch(request: Request): Promise<Response> {
    const upgrade = request.headers.get("Upgrade");
    if (upgrade === null || upgrade.toLowerCase() !== "websocket") {
      return new Response("upgrade required", { status: 426 });
    }
    const userId = request.headers.get("X-Aurora-User") ?? "";
    const code = request.headers.get("X-Aurora-Room") ?? "";
    if (!isSafeId(userId) || !isSafeId(code)) {
      return new Response("bad request", { status: 400 });
    }
    const room = await this.roomMeta(code);
    const now = Date.now();
    if (room === null) return new Response("not found", { status: 404 });
    if (room.expiresAt <= now) {
      await this.closeAll(1000, "expired");
      return new Response("expired", { status: 410 });
    }
    if (await this.isBanned(userId)) {
      await removeJamMember(this.env.DB, code, userId);
      return new Response("banned", { status: 403 });
    }
    if (!(await isRoomMember(this.env.DB, code, userId))) {
      const ensured = await ensureJamMember(this.env.DB, code, userId, now);
      if (!ensured) return new Response("forbidden", { status: 403 });
    }

    const sockets = this.ctx.getWebSockets();
    const alreadyConnected = sockets.some(
      (socket) => this.attachmentOf(socket)?.userId === userId,
    );
    if (!alreadyConnected && sockets.length >= room.maxMembers) {
      await removeJamMember(this.env.DB, code, userId);
      return new Response("room full", { status: 409 });
    }

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    const attachment: SocketAttachment = { userId, code, seenAt: now };
    server.serializeAttachment(attachment);
    this.ctx.acceptWebSocket(server, [userId]);
    await this.scheduleAlarm(now, room.expiresAt);

    const headers = new Headers();
    const protocol = request.headers.get("X-Aurora-Protocol");
    if (protocol !== null && protocol.length > 0) {
      headers.set("Sec-WebSocket-Protocol", protocol);
    }
    return new Response(null, { status: 101, webSocket: client, headers });
  }

  async webSocketMessage(
    socket: WebSocket,
    message: string | ArrayBuffer,
  ): Promise<void> {
    const attachment = this.attachmentOf(socket);
    if (attachment === null) {
      this.closeSocket(socket, 1011, "missing_state");
      return;
    }
    const text =
      typeof message === "string" ? message : new TextDecoder().decode(message);
    if (new TextEncoder().encode(text).byteLength > JAM_MAX_SIGNAL_BYTES) {
      this.closeSocket(socket, 1009, "too_large");
      return;
    }
    let parsed: unknown;
    try {
      parsed = JSON.parse(text) as unknown;
    } catch {
      this.closeSocket(socket, 1008, "invalid_json");
      return;
    }
    if (
      typeof parsed !== "object" ||
      parsed === null ||
      Array.isArray(parsed)
    ) {
      this.closeSocket(socket, 1008, "invalid_message");
      return;
    }
    const object = parsed as Record<string, unknown>;
    for (const key of Object.keys(object)) {
      if (!(MESSAGE_FIELDS as readonly string[]).includes(key)) {
        this.closeSocket(socket, 1008, "unknown_field");
        return;
      }
    }
    if (typeof object.type !== "string" || !isSignalType(object.type)) {
      this.closeSocket(socket, 1008, "invalid_type");
      return;
    }
    const type = object.type;
    if (
      object.to !== undefined &&
      (typeof object.to !== "string" || !isSafeId(object.to))
    ) {
      this.closeSocket(socket, 1008, "invalid_to");
      return;
    }
    if (
      object.from !== undefined &&
      (typeof object.from !== "string" || object.from !== attachment.userId)
    ) {
      this.closeSocket(socket, 1008, "invalid_from");
      return;
    }
    if (
      (MESSAGE_TYPE_FIELDS as readonly string[]).includes(type) &&
      !Object.prototype.hasOwnProperty.call(object, "data")
    ) {
      this.closeSocket(socket, 1008, "missing_data");
      return;
    }
    const to = typeof object.to === "string" ? object.to : undefined;

    const room = await this.roomMeta(attachment.code);
    const now = Date.now();
    if (room === null || room.expiresAt <= now) {
      await this.drop(socket, attachment, 1000, "expired");
      return;
    }
    attachment.seenAt = now;
    socket.serializeAttachment(attachment);
    await this.scheduleAlarm(now, room.expiresAt);

    const relay: SignalMessage = {
      type,
      from: attachment.userId,
      ...(to === undefined ? {} : { to }),
      ...(object.data === undefined ? {} : { data: object.data }),
    };

    if (type === "connected") {
      await this.drop(socket, attachment, 1000, "connected");
      return;
    }
    if (type === "leave") {
      this.broadcast(relay, socket);
      await this.drop(socket, attachment, 1000, "left");
      return;
    }
    if (type === "kick") {
      await this.kick(socket, attachment, room, to, isBan(object.data));
      return;
    }
    if (to === undefined) {
      this.broadcast(relay, socket);
    } else {
      this.sendTo(to, relay, socket);
    }
  }

  async webSocketClose(socket: WebSocket): Promise<void> {
    const attachment = this.attachmentOf(socket);
    if (attachment === null) return;
    await removeJamMember(this.env.DB, attachment.code, attachment.userId);
    this.broadcast({ type: "leave", from: attachment.userId }, socket);
  }

  async webSocketError(socket: WebSocket): Promise<void> {
    const attachment = this.attachmentOf(socket);
    if (attachment !== null) {
      await removeJamMember(this.env.DB, attachment.code, attachment.userId);
    }
    this.closeSocket(socket, 1011, "socket_error");
  }

  async alarm(): Promise<void> {
    const room = await this.ctx.storage.get<RoomMeta>("room");
    if (!room) return;
    const now = Date.now();
    const hostOnline = this.ctx
      .getWebSockets()
      .some((socket) => this.attachmentOf(socket)?.userId === room.hostId);
    // No maximum length: a connected host keeps the room alive.
    if (hostOnline) {
      const renewed = now + JAM_ROOM_TTL_MS;
      if (
        await renewJamRoom(this.env.DB, room.code, room.hostId, renewed, now)
      ) {
        room.expiresAt = renewed;
        await this.ctx.storage.put("room", room);
      }
    }
    if (now >= room.expiresAt) {
      await this.closeAll(1000, "expired");
      await this.ctx.storage.delete("room");
      return;
    }
    let next = hostOnline
      ? Math.min(room.expiresAt, now + JAM_ROOM_RENEW_MS)
      : room.expiresAt;
    for (const socket of this.ctx.getWebSockets()) {
      const attachment = this.attachmentOf(socket);
      if (attachment === null) {
        this.closeSocket(socket, 1011, "missing_state");
        continue;
      }
      // The host stays silent until a guest joins; it is never timed out.
      if (attachment.userId === room.hostId) continue;
      const deadline = attachment.seenAt + JAM_IDLE_SOCKET_MS;
      if (now >= deadline) {
        this.closeSocket(socket, 4001, "idle");
        await removeJamMember(this.env.DB, attachment.code, attachment.userId);
        this.broadcast({ type: "leave", from: attachment.userId }, socket);
        continue;
      }
      next = Math.min(next, deadline);
    }
    if (this.ctx.getWebSockets().length > 0) {
      await this.ctx.storage.setAlarm(next);
    }
  }

  private async isBanned(userId: string): Promise<boolean> {
    return (await this.ctx.storage.get(banKey(userId))) === true;
  }

  private attachmentOf(socket: WebSocket): SocketAttachment | null {
    const value = socket.deserializeAttachment() as unknown;
    if (typeof value !== "object" || value === null) return null;
    const attachment = value as Partial<SocketAttachment>;
    if (
      typeof attachment.userId !== "string" ||
      typeof attachment.code !== "string" ||
      typeof attachment.seenAt !== "number"
    ) {
      return null;
    }
    return attachment as SocketAttachment;
  }

  private async kick(
    socket: WebSocket,
    attachment: SocketAttachment,
    room: RoomMeta,
    to: string | undefined,
    ban: boolean,
  ): Promise<void> {
    if (
      !constantTimeEqual(attachment.userId, room.hostId) ||
      to === undefined
    ) {
      this.closeSocket(socket, 1008, "forbidden");
      return;
    }
    // A ban outlives the connection: the person cannot come back with the code.
    if (ban && to !== room.hostId) {
      await this.ctx.storage.put(banKey(to), true);
    }
    for (const target of this.ctx.getWebSockets()) {
      if (this.attachmentOf(target)?.userId !== to) continue;
      this.closeSocket(target, 4003, "kicked");
    }
    await removeJamMember(this.env.DB, attachment.code, to);
    this.broadcast({ type: "kick", from: attachment.userId, to }, socket);
  }

  private async drop(
    socket: WebSocket,
    attachment: SocketAttachment,
    code: number,
    reason: string,
  ): Promise<void> {
    await removeJamMember(this.env.DB, attachment.code, attachment.userId);
    this.closeSocket(socket, code, reason);
    this.broadcast({ type: "leave", from: attachment.userId }, socket);
  }

  private broadcast(message: SignalMessage, except?: WebSocket): void {
    const text = JSON.stringify(message);
    for (const socket of this.ctx.getWebSockets()) {
      if (socket === except) continue;
      try {
        socket.send(text);
      } catch {
        this.closeSocket(socket, 1011, "send_failed");
      }
    }
  }

  private sendTo(
    userId: string,
    message: SignalMessage,
    except: WebSocket,
  ): void {
    const text = JSON.stringify(message);
    for (const socket of this.ctx.getWebSockets()) {
      if (socket === except) continue;
      if (this.attachmentOf(socket)?.userId !== userId) continue;
      try {
        socket.send(text);
      } catch {
        this.closeSocket(socket, 1011, "send_failed");
      }
    }
  }

  private async scheduleAlarm(now: number, expiresAt: number): Promise<void> {
    const target = Math.min(now + JAM_IDLE_SOCKET_MS, expiresAt);
    const current = await this.ctx.storage.getAlarm();
    if (current === null || target < current) {
      await this.ctx.storage.setAlarm(target);
    }
  }

  private async closeAll(code: number, reason: string): Promise<void> {
    for (const socket of this.ctx.getWebSockets()) {
      const attachment = this.attachmentOf(socket);
      if (attachment !== null) {
        await removeJamMember(this.env.DB, attachment.code, attachment.userId);
      }
      this.closeSocket(socket, code, reason);
    }
  }

  private closeSocket(socket: WebSocket, code: number, reason: string): void {
    try {
      socket.close(code, reason);
    } catch {
      // The socket may already be closed; hibernation cleanup is idempotent.
    }
  }
}
