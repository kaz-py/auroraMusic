import { DurableObject } from "cloudflare:workers";
import { JamDb } from "../db/queries/jam";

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
  connected?: boolean;
  retired?: boolean;
}

interface RoomMeta {
  code: string;
  hostId: string;
  expiresAt: number;
  maxMembers: number;
  open: boolean;
  maxGuests: number;
  revision: number;
  coHosts: string[];
  muted: string[];
  absentAt?: number;
}

const SIGNAL_TYPES = [
  "offer",
  "answer",
  "ice",
  "join",
  "leave",
  "kick",
  "connected", "moderate", "access", "transfer", "claim",
] as const;
type SignalType = (typeof SIGNAL_TYPES)[number];

const MESSAGE_FIELDS = ["type", "to", "from", "data"] as const;
const MESSAGE_TYPE_FIELDS = ["offer", "answer", "ice"] as const;

interface SignalMessage {
  type: SignalType | "roomState";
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
    if (stored) {
      stored.revision ??= 0;
      stored.open ??= true;
      stored.maxGuests ??= stored.maxMembers - 1;
      stored.coHosts ??= [];
      stored.muted ??= [];
      return stored;
    }
    const row = await loadJamRoom(this.env.DB, code);
    if (row === null) return null;
    const room: RoomMeta = {
      code: row.code,
      hostId: row.host_id,
      expiresAt: row.expires_at,
      maxMembers: row.max_members,
      maxGuests: row.max_members - 1, open: true, revision: 0, muted: [], coHosts: [],
    };
    await this.ctx.storage.put("room", room);
    return room;
  }

  async fetch(request: Request): Promise<Response> {
    return this.ctx.blockConcurrencyWhile(() => this.attachSocket(request));
  }

  private async attachSocket(request: Request): Promise<Response> {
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

    const sockets = this.sockets();
    const prior = sockets.find(s => this.attachmentOf(s)?.userId === userId);
    if (!prior && userId !== room.hostId) {
      const guests = this.members().filter(id => id !== room.hostId).length;
      if (!room.open || guests >= room.maxGuests) {
        await removeJamMember(this.env.DB, code, userId);
        return new Response(room.open ? 'full' : 'closed', {status:room.open ? 409 : 403});
      }
    }
    if (prior) {
      prior.serializeAttachment({...this.attachmentOf(prior),retired:true});
      this.closeSocket(prior,4003,'replaced');
    }
    if (userId === room.hostId) delete room.absentAt;

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    const attachment: SocketAttachment = { userId, code, seenAt: now };
    server.serializeAttachment(attachment);
    this.ctx.acceptWebSocket(server, [userId]);
    await this.publish(room);
    await this.scheduleAlarm(now, room.expiresAt);

    const headers = new Headers();
    const protocol = request.headers.get("X-Aurora-Protocol");
    if (protocol !== null && protocol.length > 0) {
      headers.set("Sec-WebSocket-Protocol", protocol);
    }
    return new Response(null, { status: 101, webSocket: client, headers });
  }

  async webSocketMessage(socket:WebSocket, message:string | ArrayBuffer): Promise<void> {
    return this.ctx.blockConcurrencyWhile(() => this.receive(socket,message));
  }

  private async receive(
    socket: WebSocket,
    message: string | ArrayBuffer,
  ): Promise<void> {
    const attachment = this.attachmentOf(socket);
    if (attachment?.retired) return;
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
      socket.serializeAttachment({...attachment,connected:true});
      return;
    }
    if (type === "leave") {
      await this.drop(socket, attachment, 1000, "left");
      return;
    }
    if (type === "kick") {
      await this.kick(socket, attachment, room, to, isBan(object.data));
      return;
    }
    if (['moderate','transfer','claim','access'].includes(type)) {
      return this.control(socket,room,attachment.userId,type,to,object.data);
    }
    const host = attachment.userId === room.hostId;
    if (type === 'join') {
      if (!host) this.sendTo(room.hostId,relay,socket);
      return;
    }
    if (!to || to === attachment.userId || !this.members().includes(to)) return;
    if (host ? type === 'answer' : type === 'offer' || to !== room.hostId) return;
    this.sendTo(to,relay,socket);
  }

  private sockets(): WebSocket[] {
    return this.ctx.getWebSockets().filter(s => s.readyState === WebSocket.OPEN && !this.attachmentOf(s)?.retired);
  }

  private members(): string[] {
    return this.sockets().flatMap(s => this.attachmentOf(s)?.userId ?? []);
  }

  private async publish(room: RoomMeta): Promise<void> {
    room.revision++;
    try {
      await this.ctx.storage.put("room", room);
    } catch (error) {
      const row = await loadJamRoom(this.env.DB, room.code);
      if (!row) throw error;
      room.hostId = row.host_id;
      await this.ctx.storage.put("room", room);
    }
    const members = this.members().map(uid => ({uid, coHost: room.coHosts.includes(uid), muted: room.muted.includes(uid)}));
    this.broadcast({ type: "roomState", from: "server", data: {
      hostId: room.hostId, revision: room.revision, open: room.open, maxGuests: room.maxGuests, members,
    }});
  }

  private async control(socket: WebSocket, room: RoomMeta, uid: string, type: string, to: string | undefined, raw: unknown): Promise<void> {
    const data = raw && typeof raw === 'object' && !Array.isArray(raw) ? raw as Record<string,unknown> : {};
    const requestId = data.requestId;
    const ack = (error?: string) => socket.send(JSON.stringify({type:'ack',from:'server',data:{requestId,ok:!error,error}}));
    if (typeof requestId !== 'string' || !isSafeId(requestId)) return ack('invalid');
    const allowed = type === 'moderate' ? ['muted','coHost'] : type === 'access' ? ['open','maxGuests'] : [];
    if (Object.keys(data).some(k => k !== 'requestId' && !allowed.includes(k))) return ack('invalid');
    const members = this.members();
    if (!members.includes(uid)) return ack('forbidden');
    if (type !== 'claim' && uid !== room.hostId) return ack('forbidden');
    if (type === 'claim' || type === 'access') {
      if (to !== undefined) return ack('invalid');
    } else if (!to || to === room.hostId || !members.includes(to)) return ack('invalid');
    if (type === 'access') {
      const {open,maxGuests} = data;
      if (typeof open !== 'boolean' || typeof maxGuests !== 'number' || !Number.isInteger(maxGuests) || maxGuests < 1 || maxGuests >= room.maxMembers) return ack('invalid');
      if (maxGuests < members.length - 1) return ack('full');
      room.open = open;
      room.maxGuests = maxGuests;
    } else if (type === 'moderate' && to) {
      if (data.coHost === undefined && data.muted === undefined) return ack('invalid');
      if ([data.coHost,data.muted].some(v => v !== undefined && typeof v !== 'boolean')) return ack('invalid');
      for (const [list,flag] of [['coHosts',data.coHost],['muted',data.muted]] as const) {
        if (flag === undefined) continue;
        room[list] = room[list].filter(id => id !== to);
        if (flag) room[list].push(to);
      }
    } else {
      const now = Date.now();
      if (type === 'claim') {
        if (uid === room.hostId) return ack();
        if (members.includes(room.hostId) || !room.absentAt || now - room.absentAt < 60000) return ack('conflict');
      }
      const next = to ?? uid;
      if (!(await JamDb.transfer(this.env.DB,room.code,room.hostId,next,now))) return ack('conflict');
      room.coHosts = room.coHosts.filter(id => id !== next && id !== room.hostId);
      if (type === 'transfer') room.coHosts.push(room.hostId);
      room.muted = room.muted.filter(id => id !== next);
      room.hostId = next;
      delete room.absentAt;
    }
    await this.publish(room);
    ack();
  }

  private async disconnected(socket: WebSocket): Promise<void> {
    const a = this.attachmentOf(socket);
    if (!a || a.retired) return;
    socket.serializeAttachment({...a, retired:true});
    if (this.members().includes(a.userId)) return;
    await removeJamMember(this.env.DB,a.code,a.userId);
    const room = await this.roomMeta(a.code);
    if (!room) return;
    if (a.userId === room.hostId) room.absentAt = Date.now();
    this.broadcast({type:'leave',from:a.userId},socket);
    await this.publish(room);
  }

  async webSocketClose(socket:WebSocket): Promise<void> {
    return this.ctx.blockConcurrencyWhile(() => this.disconnected(socket));
  }

  async webSocketError(socket:WebSocket): Promise<void> {
    await this.webSocketClose(socket);
    this.closeSocket(socket,1011,'socket_error');
  }

  async alarm(): Promise<void> {
    return this.ctx.blockConcurrencyWhile(() => this.sweep());
  }

  private async sweep(): Promise<void> {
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
      if (attachment.userId === room.hostId || attachment.connected || attachment.retired) continue;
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
      to === undefined || to === room.hostId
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
      target.serializeAttachment({...this.attachmentOf(target),retired:true});
      this.closeSocket(target, 4003, "kicked");
    }
    await removeJamMember(this.env.DB, attachment.code, to);
    room.coHosts = room.coHosts.filter(id => id !== to);
    await this.publish(room);
  }

  private async drop(
    socket: WebSocket,
    attachment: SocketAttachment,
    code: number,
    reason: string,
  ): Promise<void> {
    await this.disconnected(socket);
    this.closeSocket(socket, code, reason);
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
