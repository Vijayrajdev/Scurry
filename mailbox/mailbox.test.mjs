import assert from "node:assert/strict";
import { createHash, generateKeyPairSync, randomBytes, sign } from "node:crypto";
import { after, before, test } from "node:test";

const { publicKey, privateKey } = generateKeyPairSync("ed25519");
process.env.OWNER_PUBLIC_KEY_FOR_TESTS = Buffer.from(publicKey.export({ format: "jwk" }).x, "base64url").toString("base64");
let server;
before(async () => { server = await (await import("./dev-server.mjs")).start(); });
after(() => server.stop());

const id = () => randomBytes(16).toString("hex");
const post = async (m, headers = {}) => { const r = await fetch(server.url, { method: "POST", headers: { "x-real-ip": id(), ...headers }, body: typeof m === "string" ? m : JSON.stringify(m) }); return [r.status, await r.json()]; };
const signed = (m, time = Math.floor(Date.now() / 1000), over = JSON.stringify(m)) => ({
  "x-scurry-time": String(time),
  "x-scurry-signature": sign(null, Buffer.from(`Scurry-mailbox-v1\n${time}\n${createHash("sha256").update(over).digest("hex")}`), privateKey).toString("base64") });

test("a request is delivered, answered and removed", async () => {
  const a = id();
  assert.equal((await post({ type: "request", id: a, blob: "c2VhbGVk" }))[0], 200);
  assert.equal((await post({ type: "request", id: a, blob: "b3Zlcg==" }))[0], 409);
  assert.deepEqual((await post({ type: "check", id: a }))[1], { blob: null });
  const list = { type: "list" };
  assert.deepEqual((await post(list, signed(list)))[1].requests, [{ id: a, blob: "c2VhbGVk" }]);
  const answer = { type: "answer", id: a, blob: "YW5zd2Vy" };
  assert.equal((await post(answer, signed(answer)))[0], 200);
  assert.deepEqual((await post({ type: "check", id: a }))[1], { blob: "YW5zd2Vy" });
  assert.deepEqual((await post(list, signed(list)))[1].requests, []);
});
test("only the owner can list or answer", async () => {
  const list = { type: "list" }, now = Math.floor(Date.now() / 1000);
  assert.equal((await post(list))[0], 403);
  assert.equal((await post(list, signed(list, now - 900)))[0], 403);
  assert.equal((await post(list, signed(list, now, "other body")))[0], 403);
  assert.equal((await post({ type: "answer", id: id(), blob: "eA==" }))[0], 403);
});
test("bad input and floods are refused", async () => {
  assert.equal((await post("{"))[0], 400);
  assert.equal((await post({ type: "request", id: "../x", blob: "eA==" }))[0], 400);
  assert.equal((await post({ type: "request", id: id(), blob: "<script>" }))[0], 400);
  assert.equal((await post("x".repeat(7000)))[0], 413);
  const ip = { "x-real-ip": "1.2.3.4" }; let last;
  for (let i = 0; i < 6; i++) last = (await post({ type: "request", id: id(), blob: "eA==" }, ip))[0];
  assert.equal(last, 429);
});
