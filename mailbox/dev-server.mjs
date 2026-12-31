// Local stand-in for Vercel and its Redis storage. For tests only.
import { createServer } from "node:http";

export function fakeRedis() {
  const kv = new Map(), z = new Map();
  const run = ([c, ...a]) => {
    switch (c) {
      case "SET": if (a.includes("NX") && kv.has(a[0])) return null; kv.set(a[0], String(a[1])); return "OK";
      case "GET": return kv.get(a[0]) ?? null;
      case "MGET": return a.map((k) => kv.get(k) ?? null);
      case "DEL": return kv.delete(a[0]) ? 1 : 0;
      case "INCR": { const n = Number(kv.get(a[0]) ?? 0) + 1; kv.set(a[0], String(n)); return n; }
      case "EXPIRE": return 1;
      case "ZADD": z.set(a[1], Number(a[0])); return 1;
      case "ZCARD": return z.size;
      case "ZREM": return z.delete(a[1]) ? 1 : 0;
      case "ZRANGE": return [...z.keys()];
      case "ZREMRANGEBYSCORE": return 0;
      default: throw new Error(c);
    }
  };
  return { kv, z, run };
}
const read = async (req) => { let s = ""; for await (const c of req) s += c; return s; };

export async function start(port = 0) {
  const store = fakeRedis();
  const db = createServer(async (req, res) => res.end(JSON.stringify(JSON.parse(await read(req)).map(([c, k, ...r]) => ({ result: store.run(c === "ZADD" ? [c, r[0], r[1]] : [c, k, ...r]) })))));
  await new Promise((r) => db.listen(0, "127.0.0.1", r));
  process.env.KV_REST_API_URL = `http://127.0.0.1:${db.address().port}`; process.env.KV_REST_API_TOKEN = "test";
  const { POST } = await import("./api/mailbox.js");
  const web = createServer(async (req, res) => {
    const r = await POST(new Request("http://local/api/mailbox", { method: "POST", headers: req.headers, body: await read(req) }));
    res.statusCode = r.status; res.end(await r.text());
  });
  await new Promise((r) => web.listen(port, "127.0.0.1", r));
  return { url: `http://127.0.0.1:${web.address().port}`, store, stop: () => { web.close(); db.close(); } };
}
if (process.argv[2]) start(Number(process.argv[2])).then((s) => console.log(s.url));
