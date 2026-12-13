// Tests shared-worker.js the way the Go client talks to it. Run with:
//   node --test docs/relay/cloudflare/shared-worker.test.mjs
// The client's side of the scheme is core/internal/evasion/relay.go
// (evasion.Authorize); this file recomputes the same HMAC with node:crypto.
import test from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import worker from "./shared-worker.js";

const KEY = "0123456789abcdef".repeat(4);
const GUARDIAN = "https://vpn.mozilla.org/api/v1/fpn/token";

function token(method, target, ts, key = KEY) {
  return createHmac("sha256", key).update(`${ts}\n${method}\n${target}`).digest("hex");
}

function now() {
  return Math.floor(Date.now() / 1000);
}

// request builds what the client sends: the target in url, and the proof in
// ts and t. The client upper-cases the method in the signature.
function request(target, { method = "GET", ts = now(), key = KEY, url = target, headers = {} } = {}) {
  const q = new URLSearchParams();
  if (url !== "health") q.set("url", url);
  else q.set("health", "1");
  q.set("ts", String(ts));
  q.set("t", token(method, target, ts, key));
  return new Request(`https://relay.example.workers.dev/?${q}`, { method, headers });
}

async function withFetch(stub, run) {
  const original = globalThis.fetch;
  globalThis.fetch = stub;
  try {
    return await run();
  } finally {
    globalThis.fetch = original;
  }
}

test("a health probe signed for health is ready", async () => {
  const res = await worker.fetch(request("health", { url: "health" }), { RELAY_KEY: KEY });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { relay: "salvia-vpn", version: 1, ready: true });
});

test("a health probe signed for another target is refused", async () => {
  const ts = now();
  const q = new URLSearchParams({
    health: "1",
    ts: String(ts),
    t: token("GET", GUARDIAN, ts),
  });
  const res = await worker.fetch(new Request(`https://relay.example/?${q}`), { RELAY_KEY: KEY });
  assert.equal(res.status, 403);
  assert.match(res.headers.get("X-Relay-Error"), /authorization/);
});

test("a stale timestamp is refused, a fresh one is not", async () => {
  const fresh = await worker.fetch(request("health", { url: "health" }), { RELAY_KEY: KEY });
  assert.equal(fresh.status, 200);
  const stale = await worker.fetch(request("health", { url: "health", ts: now() - 600 }), { RELAY_KEY: KEY });
  assert.equal(stale.status, 403);
});

test("a token from another key is refused", async () => {
  const res = await worker.fetch(request("health", { url: "health", key: "f".repeat(64) }), { RELAY_KEY: KEY });
  assert.equal(res.status, 403);
});

test("only Guardian under /api/v1/fpn/ is relayed", async () => {
  for (const target of [
    "https://api.accounts.firefox.com/v1/oauth/token",
    "https://vpn.mozilla.org/other",
    "https://vpn.mozilla.org.evil.test/api/v1/fpn/token",
    "http://vpn.mozilla.org/api/v1/fpn/token",
  ]) {
    const res = await worker.fetch(request(target), { RELAY_KEY: KEY });
    assert.equal(res.status, 403, target);
  }
});

test("an allowed request is forwarded and marked as relayed", async () => {
  let seen;
  const res = await withFetch(
    async (target, init) => {
      seen = { target: String(target), init };
      return new Response('{"token":"fixture"}', {
        status: 200,
        headers: { "Content-Type": "application/json", "X-Quota-Remaining": "4000" },
      });
    },
    () => worker.fetch(request(GUARDIAN, { headers: { Authorization: "Bearer fixture" } }), { RELAY_KEY: KEY }),
  );
  assert.equal(seen.target, GUARDIAN);
  assert.equal(seen.init.method, "GET");
  assert.equal(seen.init.headers.get("authorization"), "Bearer fixture");
  assert.equal(seen.init.redirect, "manual");
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("X-Salvia-Relay"), "1");
  assert.equal(res.headers.get("X-Quota-Remaining"), "4000");
  assert.equal(await res.text(), '{"token":"fixture"}');
});

test("a POST body reaches Guardian and the method is the signed one", async () => {
  let seen;
  const body = '{"mode":"limited"}';
  const res = await withFetch(
    async (target, init) => {
      seen = init;
      return new Response("{}", { status: 200, headers: { "Content-Type": "application/json" } });
    },
    () => {
      const ts = now();
      const q = new URLSearchParams({
        url: GUARDIAN,
        ts: String(ts),
        t: token("POST", GUARDIAN, ts),
      });
      return worker.fetch(
        new Request(`https://relay.example/?${q}`, {
          method: "POST",
          body,
          headers: { "Content-Type": "application/json" },
        }),
        { RELAY_KEY: KEY },
      );
    },
  );
  assert.equal(res.status, 200);
  assert.equal(seen.method, "POST");
  assert.equal(Buffer.from(await new Response(seen.body).arrayBuffer()).toString(), body);
});

test("a worker without a usable key refuses everything", async () => {
  for (const env of [{}, { RELAY_KEY: "short" }]) {
    const res = await worker.fetch(request("health", { url: "health" }), env);
    assert.equal(res.status, 503);
  }
});
