// Holds encrypted approval requests and answers until they are collected.
// It cannot read either one: requests are sealed for the owner and answers for the person who asked.
import { createHash, createPublicKey, verify } from "node:crypto";

// The same public key the app uses to check licences. Safe to publish.
const OWNER_PUBLIC_KEY = "XhLBc2JYB08qMvqWNMFbpg7FcQwrsjfgvgI3XVOWIpw=";
const MONTH = 30 * 24 * 3600, MAX_BODY = 6000, MAX_WAITING = 200, MAX_PER_HOUR = 120, MAX_NEW_PER_HOUR = 5;

const ownerKey = createPublicKey({
  key: { kty: "OKP", crv: "Ed25519", x: Buffer.from(process.env.OWNER_PUBLIC_KEY_FOR_TESTS ?? OWNER_PUBLIC_KEY, "base64").toString("base64url") },
  format: "jwk",
});
const reply = (status, body) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
const sha256 = (s) => createHash("sha256").update(s).digest("hex");

async function redis(...commands) {
  const url = process.env.KV_REST_API_URL ?? process.env.UPSTASH_REDIS_REST_URL;
  const token = process.env.KV_REST_API_TOKEN ?? process.env.UPSTASH_REDIS_REST_TOKEN;
  if (!url || !token) throw new Error("storage is not connected");
  const res = await fetch(`${url}/pipeline`, { method: "POST", headers: { authorization: `Bearer ${token}` }, body: JSON.stringify(commands) });
  if (!res.ok) throw new Error(`storage answered ${res.status}`);
  return (await res.json()).map((r) => { if (r.error) throw new Error("storage command failed"); return r.result; });
}

function isOwner(request, body) {
  const time = request.headers.get("x-scurry-time") ?? "", signature = request.headers.get("x-scurry-signature") ?? "";
  if (!/^\d{1,12}$/.test(time) || Math.abs(Date.now() / 1000 - Number(time)) > 300) return false;
  try { return verify(null, Buffer.from(`Scurry-mailbox-v1\n${time}\n${sha256(body)}`), ownerKey, Buffer.from(signature, "base64")); } catch { return false; }
}

const isId = (v) => typeof v === "string" && /^[0-9a-f]{32}$/.test(v);
const isBlob = (v) => typeof v === "string" && v.length <= 4000 && /^[A-Za-z0-9+/]+=*$/.test(v);

export async function POST(request) {
  try {
    const body = await request.text();
    if (body.length > MAX_BODY) return reply(413, { error: "too large" });
    let m;
    try { m = JSON.parse(body); } catch { return reply(400, { error: "bad request" }); }

    if (m?.type === "list" || m?.type === "answer") {
      if (!isOwner(request, body)) return reply(403, { error: "not allowed" });
      if (m.type === "list") {
        const [, ids] = await redis(["ZREMRANGEBYSCORE", "waiting", 0, Date.now() - MONTH * 1000], ["ZRANGE", "waiting", 0, -1]);
        if (!ids.length) return reply(200, { requests: [] });
        const [blobs] = await redis(["MGET", ...ids.map((id) => `request:${id}`)]);
        return reply(200, { requests: ids.map((id, i) => ({ id, blob: blobs[i] })).filter((r) => r.blob) });
      }
      if (!isId(m.id) || !(m.blob === null || isBlob(m.blob))) return reply(400, { error: "bad request" });
      // A null blob removes a request without answering it.
      await redis(...(m.blob ? [["SET", `answer:${m.id}`, m.blob, "EX", MONTH]] : []), ["DEL", `request:${m.id}`], ["ZREM", "waiting", m.id]);
      return reply(200, { ok: true });
    }

    // Limits per network address. Only a hash is kept, for one hour.
    const from = sha256(`scurry:${request.headers.get("x-real-ip") ?? "unknown"}`).slice(0, 24);
    const isNew = m?.type === "request", counter = `rate:${isNew ? "new" : "check"}:${from}`;
    const [count] = await redis(["INCR", counter], ["EXPIRE", counter, 3600]);
    if (count > (isNew ? MAX_NEW_PER_HOUR : MAX_PER_HOUR)) return reply(429, { error: "too many requests" });

    if (isNew) {
      if (!isId(m.id) || !isBlob(m.blob)) return reply(400, { error: "bad request" });
      const [waiting] = await redis(["ZCARD", "waiting"]);
      if (waiting >= MAX_WAITING) return reply(503, { error: "mailbox full" });
      const [stored] = await redis(["SET", `request:${m.id}`, m.blob, "EX", MONTH, "NX"]);
      if (!stored) return reply(409, { error: "already used" });
      await redis(["ZADD", "waiting", Date.now(), m.id]);
      return reply(200, { ok: true });
    }
    if (m?.type === "check") {
      if (!isId(m.id)) return reply(400, { error: "bad request" });
      const [blob] = await redis(["GET", `answer:${m.id}`]);
      return reply(200, { blob: blob ?? null });
    }
    return reply(400, { error: "bad request" });
  } catch (e) {
    console.error("mailbox:", e.message);
    return reply(500, { error: "unavailable" });
  }
}
