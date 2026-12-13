// Relay for Salvia VPN's shared relay pool, as a Cloudflare Worker.
//
// This is not the personal relay (worker.js, which takes ?secret=...). This
// one serves the client's automatic relay pool: the client only asks it for
// Guardian (vpn.mozilla.org/api/v1/fpn/...) after a direct request failed
// with HTTP 451 or did not arrive, and the pool only uses nodes listed in
// .github/updates.json (relays.nodes). The signing scheme is the one the
// client's evasion.Authorize produces:
//
//   ts  unix seconds
//   t   hex(HMAC-SHA256(key = the 64 hex characters of the key itself,
//                       message = ts + "\n" + METHOD + "\n" + target))
//
// target is the request's target URL exactly as the client put it in ?url=
// (or the literal "health" for the health probe). The key never appears in
// the query, so a copied URL is not a copied key.
//
// Deploy: Workers & Pages > Create > Worker, paste this file, then add a
// secret binding RELAY_KEY with the same 64 hex characters the build got in
// PROFILE_RELAY_KEY (Settings > Variables and Secrets > Add > Secret), and
// Deploy. The client's build must carry the same key (the profile/relay key
// in CI); a build without it never uses the pool.
//
// A key inside a public APK can be extracted: the host and path allowlist
// below, the narrow purpose (Guardian only), and Cloudflare's rate limiting
// (Security > WAF > Rate limiting rules) are what limit the damage. Rotate
// the key by changing this binding and rebuild/release the client with the
// new PROFILE_RELAY_KEY; old builds then stop authorizing (see
// docs/MAINTAINERS.md).

const KEY_PATTERN = /^[0-9a-fA-F]{64}$/;
const MAX_SKEW_SECONDS = 120;
const RELAY_NAME = "salvia-vpn";
const ALLOWED_HOST = "vpn.mozilla.org";
const ALLOWED_PATH = "/api/v1/fpn/";
const DROP = [
  "host", "connection", "content-length", "keep-alive", "proxy-authenticate",
  "proxy-authorization", "te", "trailer", "transfer-encoding", "upgrade",
  "forwarded", "x-forwarded-for", "x-forwarded-proto", "x-forwarded-host",
  "x-real-ip", "true-client-ip",
];

function refuse(status, why) {
  return new Response(why, {
    status,
    headers: { "X-Relay-Error": why, "Content-Type": "text/plain", "Cache-Control": "no-store" },
  });
}

function health() {
  return new Response(
    JSON.stringify({ relay: RELAY_NAME, version: 1, ready: true }),
    { status: 200, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } },
  );
}

function hex(bytes) {
  let out = "";
  for (const b of new Uint8Array(bytes)) out += b.toString(16).padStart(2, "0");
  return out;
}

// Compares two hex strings without an early exit, so the time taken does not
// say how much of a guessed token was right.
function sameToken(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function sign(key, message) {
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(key), // the hex text, as the client and PHP use it
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return hex(await crypto.subtle.sign("HMAC", cryptoKey, new TextEncoder().encode(message)));
}

// authorized checks ts and t for one method and target.
async function authorized(here, method, target, key) {
  const ts = here.searchParams.get("ts") || "";
  const t = here.searchParams.get("t") || "";
  if (!/^\d{1,12}$/.test(ts) || !/^[0-9a-fA-F]{64}$/.test(t)) return false;
  const stamp = Number(ts);
  const now = Math.floor(Date.now() / 1000);
  if (Math.abs(now - stamp) > MAX_SKEW_SECONDS) return false;
  return sameToken(t.toLowerCase(), await sign(key, `${ts}\n${method.toUpperCase()}\n${target}`));
}

function guardianTarget(raw) {
  let target;
  try {
    target = new URL(raw);
  } catch {
    return null;
  }
  if (target.protocol !== "https:") return null;
  if (target.username || target.password || target.hash) return null;
  if (target.port && target.port !== "443") return null;
  if (target.hostname.toLowerCase() !== ALLOWED_HOST) return null;
  if (!target.pathname.startsWith(ALLOWED_PATH)) return null;
  return target;
}

export default {
  async fetch(request, env = {}) {
    const here = new URL(request.url);
    const key = env.RELAY_KEY || "";
    if (!KEY_PATTERN.test(key)) return refuse(503, "the relay has no usable RELAY_KEY");

    if (here.searchParams.get("health") === "1") {
      if (request.method !== "GET" && request.method !== "HEAD") return refuse(405, "health requires GET");
      if (!(await authorized(here, "GET", "health", key))) return refuse(403, "bad or missing authorization");
      return health();
    }

    const raw = here.searchParams.get("url");
    if (!raw) return refuse(400, "url is required");
    // The token covers the exact string the client signed, before parsing.
    if (!(await authorized(here, request.method, raw, key))) return refuse(403, "bad or missing authorization");

    const target = guardianTarget(raw);
    if (!target) {
      return refuse(403, `only https://${ALLOWED_HOST}${ALLOWED_PATH} is relayed`);
    }

    const headers = new Headers();
    for (const [name, value] of request.headers) {
      const lower = name.toLowerCase();
      if (DROP.includes(lower) || lower.startsWith("cf-")) continue;
      headers.set(name, value);
    }
    // The client's requests are small (tokens, quota checks): read whole.
    const hasBody = request.method !== "GET" && request.method !== "HEAD";
    const body = hasBody ? await request.arrayBuffer() : undefined;
    try {
      // A redirect goes back to the client, which follows it through the relay.
      const upstream = await fetch(target, {
        method: request.method,
        headers,
        body,
        redirect: "manual",
      });
      const out = new Headers(upstream.headers);
      // Proof that this answer passed through the relay: the client requires
      // it on a pooled response, so a Cloudflare error page cannot pass as
      // Guardian's own answer.
      out.set("X-Salvia-Relay", "1");
      out.set("Cache-Control", "no-store");
      return new Response(upstream.body, {
        status: upstream.status,
        statusText: upstream.statusText,
        headers: out,
      });
    } catch {
      return refuse(502, "upstream request failed");
    }
  },
};
