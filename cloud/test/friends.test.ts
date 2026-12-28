import { beforeEach, describe, expect, it } from "vitest";

import { resetDatabase } from "./db";
import {
  api,
  installTestSession,
  registerUser,
  resetSessionAuth,
  signSessionToken,
  type TestKeys,
} from "./helpers";

interface FriendView {
  id: string;
  username: string;
}

interface FriendList {
  friends: FriendView[];
}

async function requestFriend(
  token: string,
  username: string,
): Promise<string> {
  const response = await api("/friends/requests", {
    method: "POST",
    token,
    body: { username },
  });
  expect(response.status).toBe(201);
  return ((await response.json()) as { id: string }).id;
}

describe("friends", () => {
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

  it("runs the request, accept and list flow", async () => {
    const id = await requestFriend(alice, "bob");
    const accepted = await api(`/friends/requests/${id}/accept`, {
      method: "POST",
      token: bob,
    });
    expect(accepted.status).toBe(200);
    expect(await accepted.json()).toEqual({ ok: true, status: "accepted" });

    const fromAlice = (await (
      await api("/friends", { token: alice })
    ).json()) as FriendList;
    expect(fromAlice.friends.map((friend) => friend.username)).toEqual(["bob"]);
    const fromBob = (await (
      await api("/friends", { token: bob })
    ).json()) as FriendList;
    expect(fromBob.friends.map((friend) => friend.username)).toEqual(["alice"]);
  });

  it("lists pending requests in both directions with the other profile", async () => {
    const sent = await requestFriend(alice, "bob");
    const received = await requestFriend(carol, "alice");
    const read = async (token: string) =>
      ((await (await api("/friends/requests", { token })).json()) as {
        requests: { id: string; other_username: string; status: string }[];
      }).requests;

    const forAlice = await read(alice);
    expect(forAlice.map((row) => [row.id, row.other_username])).toEqual(
      expect.arrayContaining([
        [sent, "bob"],
        [received, "carol"],
      ]),
    );
    expect(forAlice.every((row) => row.status === "pending")).toBe(true);
    expect((await read(bob)).map((row) => row.other_username)).toEqual(["alice"]);

    await api(`/friends/requests/${sent}/accept`, { method: "POST", token: bob });
    expect((await read(bob)).length).toBe(0);
  });

  it("lets whoever declined ask again, but not the one declined", async () => {
    const id = await requestFriend(alice, "bob");
    await api(`/friends/requests/${id}/decline`, { method: "POST", token: bob });

    const again = await api("/friends/requests", {
      method: "POST",
      token: alice,
      body: { username: "bob" },
    });
    expect(again.status).toBe(409);

    const fromBob = await api("/friends/requests", {
      method: "POST",
      token: bob,
      body: { username: "alice" },
    });
    expect(fromBob.status).toBe(201);
  });

  it("only the recipient can accept or decline", async () => {
    const id = await requestFriend(alice, "bob");
    const bySender = await api(`/friends/requests/${id}/accept`, {
      method: "POST",
      token: alice,
    });
    expect(bySender.status).toBe(404);
    const byOther = await api(`/friends/requests/${id}/decline`, {
      method: "POST",
      token: carol,
    });
    expect(byOther.status).toBe(404);

    const accepted = await api(`/friends/requests/${id}/accept`, {
      method: "POST",
      token: bob,
    });
    expect(accepted.status).toBe(200);
  });

  it("supports decline and cancellation by either side", async () => {
    const declinedId = await requestFriend(alice, "bob");
    const declined = await api(`/friends/requests/${declinedId}/decline`, {
      method: "POST",
      token: bob,
    });
    expect(declined.status).toBe(200);
    expect((await (await api("/friends", { token: alice })).json()) as FriendList)
      .toEqual({ friends: [] });

    const cancelledId = await requestFriend(carol, "bob");
    const cancelled = await api(`/friends/requests/${cancelledId}`, {
      method: "DELETE",
      token: carol,
    });
    expect(cancelled.status).toBe(200);
    const removedByRecipient = await api(
      `/friends/requests/${cancelledId}`,
      { method: "DELETE", token: bob },
    );
    expect(removedByRecipient.status).toBe(404);
  });

  it("rejects self, duplicate and unknown requests", async () => {
    const self = await api("/friends/requests", {
      method: "POST",
      token: alice,
      body: { username: "alice" },
    });
    expect(self.status).toBe(400);
    const unknown = await api("/friends/requests", {
      method: "POST",
      token: alice,
      body: { username: "nobody_here" },
    });
    expect(unknown.status).toBe(404);
    await requestFriend(alice, "bob");
    const duplicate = await api("/friends/requests", {
      method: "POST",
      token: bob,
      body: { username: "alice" },
    });
    expect(duplicate.status).toBe(409);
  });

  it("removes a friendship from either side only for participants", async () => {
    const id = await requestFriend(alice, "bob");
    await api(`/friends/requests/${id}/accept`, { method: "POST", token: bob });

    const outsider = await api("/friends/user_alice", {
      method: "DELETE",
      token: carol,
    });
    expect(outsider.status).toBe(404);
    const stillFriends = (await (
      await api("/friends", { token: alice })
    ).json()) as FriendList;
    expect(stillFriends.friends).toHaveLength(1);

    const removed = await api("/friends/user_bob", {
      method: "DELETE",
      token: alice,
    });
    expect(removed.status).toBe(200);
    const after = (await (
      await api("/friends", { token: bob })
    ).json()) as FriendList;
    expect(after.friends).toEqual([]);
  });

  it("lists friends with public profile fields only", async () => {
    const id = await requestFriend(alice, "bob");
    await api(`/friends/requests/${id}/accept`, { method: "POST", token: bob });

    const list = (await (
      await api("/friends", { token: alice })
    ).json()) as FriendList;
    expect(Object.keys(list.friends[0] ?? {}).sort()).toEqual([
      "avatar_url",
      "id",
      "username",
    ]);
  });

  it("does not let a third user delete someone else's request", async () => {
    const id = await requestFriend(alice, "bob");
    const byOutsider = await api(`/friends/requests/${id}`, {
      method: "DELETE",
      token: carol,
    });
    expect(byOutsider.status).toBe(404);
    const accepted = await api(`/friends/requests/${id}/accept`, {
      method: "POST",
      token: bob,
    });
    expect(accepted.status).toBe(200);
  });

  it("does not reveal friends of another user", async () => {
    const id = await requestFriend(alice, "bob");
    await api(`/friends/requests/${id}/accept`, { method: "POST", token: bob });
    const carolList = (await (
      await api("/friends", { token: carol })
    ).json()) as FriendList;
    expect(carolList.friends).toEqual([]);
  });
});
