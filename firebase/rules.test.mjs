// Tries the database rules against a local emulator, so nothing reaches the real project:
//   npx firebase-tools emulators:exec --only database --project demo-nanuchan "node --test"
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { before, beforeEach, test } from "node:test";

const host = `http://${process.env.FIREBASE_DATABASE_EMULATOR_HOST ?? "127.0.0.1:9000"}`;
const ns = "demo-nanuchan";
const couple = "-CoupleCoupleCouple1", code = "ABCDEFGH", now = { ".sv": "timestamp" };

const part = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
/** The emulator accepts unsigned accounts. */
function token(uid) {
  const iat = Math.floor(Date.now() / 1000);
  return `${part({ alg: "none", typ: "JWT" })}.${part({ sub: uid, user_id: uid, iat, exp: iat + 3600, aud: ns, iss: `https://securetoken.google.com/${ns}` })}.`;
}
async function call(who, method, path, value) {
  const headers = who === "owner" ? { Authorization: "Bearer owner" } : {};
  const auth = who && who !== "owner" ? `&auth=${token(who)}` : "";
  const reply = await fetch(`${host}/${path}.json?ns=${ns}${auth}`, { method, headers, body: value === undefined ? undefined : JSON.stringify(value) });
  const text = await reply.text();
  if (reply.status !== 200 && !/permission.denied/i.test(text)) throw new Error(`${reply.status} ${text}`);
  return { ok: reply.status === 200, value: reply.status === 200 ? JSON.parse(text) : undefined };
}
const put = (who, path, value) => call(who, "PUT", path, value);
const get = (who, path) => call(who, "GET", path);
const remove = (who, path) => call(who, "DELETE", path);
const allowed = async (request) => assert.equal((await request).ok, true, "should be allowed");
const refused = async (request) => assert.equal((await request).ok, false, "should be refused");
const care = (who, more = {}) => ({ kind: "fed", who, at: Date.now(), ...more });
const eventPath = () => `couples/${couple}/events/${randomUUID().toUpperCase()}`;

/** The same steps as SharedHome.swift. */
async function invite() {
  await allowed(put("ann", `couples/${couple}/members/first`, "ann"));
  await allowed(put("ann", "users/ann/couple", couple));
  await allowed(put("ann", `invites/${code}`, { couple, created: now }));
}
async function join(who) {
  await allowed(put(who, `users/${who}/joining`, code));
  return put(who, `couples/${couple}/members/second`, who);
}
async function pair() {
  await invite();
  await allowed(join("ben"));
}

before(async () => {
  const reply = await fetch(`${host}/.settings/rules.json?ns=${ns}`, {
    method: "PUT", headers: { Authorization: "Bearer owner" }, body: readFileSync(new URL("database.rules.json", import.meta.url)),
  });
  assert.equal(reply.status, 200, await reply.text());
});
beforeEach(() => put("owner", "", null));

test("two people pair up and share care", async () => {
  await invite();
  await allowed(put("ben", "users/ben/joining", code));
  assert.equal((await get("ben", `invites/${code}/couple`)).value, couple);
  await allowed(put("ben", `couples/${couple}/members/second`, "ben"));
  await allowed(put("ben", "users/ben/couple", couple));
  await allowed(remove("ben", `invites/${code}`));
  await allowed(remove("ben", "users/ben/joining"));
  await allowed(put("ann", eventPath(), care("ann")));
  await allowed(put("ben", eventPath(), care("ben")));
  assert.equal(Object.keys((await get("ann", `couples/${couple}/events`)).value).length, 2);
  assert.equal((await get("ann", "users/ann/couple")).value, couple);
});

test("strangers see and change nothing", async () => {
  await pair();
  for (const who of [undefined, "eve"]) {
    for (const path of ["", "users", "users/ann", "invites", "couples", `couples/${couple}`, `couples/${couple}/events`]) await refused(get(who, path));
    await refused(put(who, eventPath(), care(who ?? "ann")));
    await refused(put(who, `invites/HGFEDCBA`, { couple, created: now }));
    await refused(remove(who, `invites/${code}`));
    await refused(remove(who, `couples/${couple}/members/first`));
    await refused(put(who, "users/ann/couple", couple));
  }
});

test("joining needs a valid, fresh invite", async () => {
  await invite();
  await refused(put("eve", `couples/${couple}/members/second`, "eve"));
  await allowed(put("eve", "users/eve/joining", "HGFEDCBA"));
  await refused(put("eve", `couples/${couple}/members/second`, "eve"));
  await put("owner", `invites/${code}/created`, Date.now() - 25 * 3600 * 1000);
  await refused(get("eve", `invites/${code}`));
  await refused(join("eve"));
});

test("a home has two places, one per person", async () => {
  await pair();
  await refused(join("eve"));
  await refused(put("eve", `couples/${couple}/members/third`, "eve"));
  await refused(put("ann", `couples/${couple}/members/second`, "ann"));
  await allowed(remove("ben", `couples/${couple}/members/second`));
  await allowed(put("ann", "users/ann/joining", code));
  await refused(put("ann", `couples/${couple}/members/second`, "ann"));
});

test("somebody who left cannot come back without a new invite", async () => {
  await pair();
  await allowed(remove("ann", `invites/${code}`));
  await allowed(remove("ben", `couples/${couple}/members/second`));
  await refused(get("ben", `couples/${couple}`));
  await refused(put("ben", `couples/${couple}/members/second`, "ben"));
  await refused(put("ben", eventPath(), care("ben")));
});

test("a home that both people left stays closed", async () => {
  await pair();
  await allowed(put("ann", eventPath(), care("ann")));
  await allowed(remove("ann", `invites/${code}`));
  await allowed(remove("ann", `couples/${couple}/members/first`));
  await allowed(remove("ben", `couples/${couple}/members/second`));
  await refused(put("eve", `couples/${couple}/members/first`, "eve"));
});

test("history cannot be edited, deleted or forged", async () => {
  await pair();
  const path = eventPath();
  await allowed(put("ann", path, care("ann")));
  await refused(put("ann", path, care("ann", { kind: "played" })));
  await refused(put("ann", `${path}/kind`, "played"));
  await refused(remove("ann", path));
  await refused(remove("ann", `couples/${couple}/events`));
  await refused(remove("ann", `couples/${couple}`));
  await refused(put("ann", eventPath(), care("ben")));
});

test("malformed care is refused", async () => {
  await pair();
  await refused(put("ann", eventPath(), care("ann", { kind: "flown" })));
  for (const kind of ["paired", "warmed", "hatched"]) await allowed(put("ann", eventPath(), care("ann", { kind })));
  await refused(put("ann", eventPath(), care("ann", { at: Date.now() + 3600 * 1000 })));
  await refused(put("ann", eventPath(), care("ann", { at: "now" })));
  await refused(put("ann", eventPath(), care("ann", { extra: "x" })));
  await refused(put("ann", eventPath(), { kind: "fed", who: "ann" }));
  await refused(put("ann", `couples/${couple}/events/short`, care("ann")));
});

test("invites cannot be aimed at someone else's home or backdated", async () => {
  await invite();
  await refused(put("eve", "invites/HGFEDCBA", { couple, created: now }));
  await refused(put("ann", "invites/HGFEDCBA", { couple, created: Date.now() + 9e9 }));
  await refused(put("ann", "invites/bad", { couple, created: now }));
  await refused(put("ann", `invites/${code}`, { couple, created: now }));
});

test("notes stay between two people and cannot be changed", async () => {
  await pair();
  const path = `couples/${couple}/notes/${randomUUID().toUpperCase()}`, note = { text: "Back by eight", who: "ann", at: Date.now() };
  await refused(put("eve", path, { ...note, who: "eve" }));
  await refused(put("ann", path, { ...note, who: "ben" }));
  await refused(put("ann", path, { ...note, text: "" }));
  await refused(put("ann", path, { ...note, text: "x".repeat(2001) }));
  await allowed(put("ann", path, note));
  assert.equal((await get("ben", path)).value.text, note.text);
  await refused(get("eve", path));
  await refused(put("ann", `${path}/text`, "Changed"));
  await refused(remove("ben", path));
});

test("each person shows only their own presence and touch", async () => {
  await pair();
  await allowed(put("ann", `couples/${couple}/here/ann`, true));
  await allowed(put("ann", `couples/${couple}/touch/ann`, { x: 400, y: 200 }));
  assert.equal((await get("ben", `couples/${couple}/here/ann`)).value, true);
  await refused(put("ann", `couples/${couple}/here/ben`, true));
  await refused(put("ann", `couples/${couple}/here/ann`, "hello"));
  await refused(put("ann", `couples/${couple}/touch/ann`, { x: 1, y: "a" }));
  await refused(put("eve", `couples/${couple}/here/eve`, true));
  await refused(remove("ben", `couples/${couple}/here/ann`));
  await allowed(remove("ann", `couples/${couple}/here/ann`));
  await allowed(remove("ann", `couples/${couple}/touch/ann`));
});

test("both people turn the eggs, and each likes only for themselves", async () => {
  await pair();
  const choosing = `couples/${couple}/choosing`;
  await allowed(put("ann", `${choosing}/turn`, { egg: 3, who: "ann" }));
  await allowed(put("ben", `${choosing}/turn`, { egg: 4, who: "ben" }));
  await allowed(put("ann", `${choosing}/likes/ann`, 4));
  await allowed(put("ben", `${choosing}/likes/ben`, 4));
  assert.deepEqual((await get("ann", choosing)).value, { turn: { egg: 4, who: "ben" }, likes: { ann: 4, ben: 4 } });
  await allowed(remove("ann", `${choosing}/likes/ann`));
  await refused(put("ann", `${choosing}/likes/ben`, 1));
  await refused(put("ann", `${choosing}/turn`, { egg: 1, who: "ben" }));
  for (const egg of [-1, 1.5, 100, "1"]) {
    await refused(put("ann", `${choosing}/turn`, { egg, who: "ann" }));
    await refused(put("ann", `${choosing}/likes/ann`, egg));
  }
  await refused(put("ann", `${choosing}/extra`, true));
  for (const who of [undefined, "eve"]) {
    await refused(get(who, choosing));
    await refused(put(who, `${choosing}/turn`, { egg: 1, who: who ?? "ann" }));
  }
});

test("only a chosen egg names an egg", async () => {
  await pair();
  await allowed(put("ann", eventPath(), care("ann", { kind: "chosen", egg: 2 })));
  await refused(put("ann", eventPath(), care("ann", { kind: "chosen" })));
  await refused(put("ann", eventPath(), care("ann", { egg: 2 })));
  for (const egg of [-1, 2.5, "2"]) await refused(put("ann", eventPath(), care("ann", { kind: "chosen", egg })));
});

test("the child's history takes only known things, from the person who did them", async () => {
  await pair();
  const path = () => `couples/${couple}/child/events/${randomUUID().toUpperCase()}`;
  await allowed(put("ann", path(), care("ann", { detail: "spoon" })));
  await allowed(put("ben", path(), care("ben", { kind: "outside", detail: "park" })));
  await allowed(put("ann", path(), care("ann", { kind: "left", detail: "panda:30" })));
  await allowed(put("ben", path(), care("ben", { kind: "called" })));
  await allowed(put("ann", path(), care("ann", { kind: "told", detail: "spoon:paint" })));
  await refused(put("eve", path(), care("eve", { kind: "called" })));
  await allowed(put("ben", path(), care("ben", { kind: "bathed" })));
  await allowed(put("ann", path(), care("ann", { kind: "chosen", egg: 3 })));
  await allowed(put("ann", path(), care("ann", { kind: "named", detail: "Mochi" })));
  await refused(put("ann", path(), care("ann", { kind: "named" })));
  await refused(put("ann", path(), care("ann", { kind: "chosen" })));
  await refused(put("ann", path(), care("ann", { egg: 3 })));
  await refused(put("ann", path(), care("ann", { kind: "stroked" })));
  await refused(put("ann", path(), care("ann", { detail: "x".repeat(61) })));
  await refused(put("ann", path(), care("ben")));
  await refused(put("eve", path(), care("eve")));
  const once = path();
  await allowed(put("ann", once, care("ann")));
  await refused(put("ann", once, care("ann")));
  await refused(remove("ann", once));
});

test("both people choose the child's egg and show where they are", async () => {
  await pair();
  const child = `couples/${couple}/child`;
  await allowed(put("ann", `${child}/choosing/turn`, { egg: 2, who: "ann" }));
  await allowed(put("ben", `${child}/choosing/likes/ben`, 2));
  await refused(put("ben", `${child}/choosing/likes/ann`, 2));
  await allowed(put("ann", `${child}/scene`, { room: "kitchen", act: "spoon", who: "ann" }));
  await allowed(put("ben", `${child}/scene`, { room: "study", act: "lesson:letters", who: "ben" }));
  await allowed(put("ben", `${child}/scene`, { room: "hall", act: "", who: "ben" }));
  await refused(put("ben", `${child}/scene`, { room: "hall", act: "", who: "ann" }));
  await refused(put("ben", `${child}/scene`, { room: "Hall 1", act: "", who: "ben" }));
  await refused(put("eve", `${child}/scene`, { room: "hall", act: "", who: "eve" }));
  assert.equal((await get("ben", `${child}/scene`)).value.room, "hall");
  await refused(get("eve", child));
});
