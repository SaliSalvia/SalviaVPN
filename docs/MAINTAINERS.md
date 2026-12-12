# Maintainer notes

What a release needs, how the shared relay works, and how to change the WARP
engine. Everything here is done in the GitHub repository settings or with the
repository's own files; no secret is ever committed.

## Required secrets (Settings > Secrets and variables > Actions > Secrets)

| Secret | Used by | What it is |
| --- | --- | --- |
| `SALVIA_VPN_SIGNING_KEY` | Windows, Linux, macOS, release | Ed25519 seed, base64, that signs `SHA256SUMS.txt` and the TUN service (`core/tools/sign`). Without it a build installs no updates, and the release job fails. |
| `ANDROID_KEYSTORE_BASE64` | Android, release | The release `.jks`, base64-encoded. Required for a tag. |
| `ANDROID_KEYSTORE_PASSWORD` | Android, release | Its password (for a PKCS12 file, also the key's). |

The old signing secret name `FIREFOX_VPN_SIGNING_KEY` is not read any more.
Copy its value once to `SALVIA_VPN_SIGNING_KEY`, then delete the old name.

## Optional secrets and variables

| Name | Kind | Effect |
| --- | --- | --- |
| `PROFILE_RELAY_KEY` | secret | 64 hex characters. The client's built-in profile signs shared-relay requests with it (`core/internal/evasion/relay.go`). The same value goes into the relay Worker as the `RELAY_KEY` binding. |
| `PROFILE_MODULE_REPO` | secret | `owner/name` of the private build profile. |
| `PROFILE_MODULE_KEY` | secret | Read-only deploy key for that repository. |
| `PLATFORMS` | variable | Leave empty for every platform, or list some (`android linux`). |
| `ALLOW_ORDINARY_RELEASE` | variable | `true` lets a tag publish a build with no shared relay key. Without it the release gate stops such a tag. |

All three `PROFILE_*` values are needed for the private profile module. The
relay key alone is enough for the built-in profile: it enables the shared
relay pool in the ordinary sources.

## Release gate

The `test` job stops a `v*` tag when `PROFILE_RELAY_KEY` is empty and
`ALLOW_ORDINARY_RELEASE` is not `true`. An ordinary build cannot reach
Guardian where Mozilla answers HTTP 451 (Iran, for example), so it needs a
personal relay. When a release is ordinary on purpose, the release notes say
so.

## The shared relay

The pool sends only Guardian requests (`https://vpn.mozilla.org/api/v1/fpn/`)
through a relay after a direct request failed with HTTP 451 or did not
arrive. The pool is lazy and is off in a build without a key.

1. Deploy `docs/relay/cloudflare/shared-worker.js` as a Worker and add a
   secret binding `RELAY_KEY` with the 64 hex characters of
   `PROFILE_RELAY_KEY`. The scheme is documented at the top of that file:
   `ts` plus `t = HMAC-SHA256(key text, ts + "\n" + METHOD + "\n" + target)`.
2. Add the node to `.github/updates.json`:

   ```json
   {"relays": {"nodes": [{"id": "fra-1", "kind": "worker", "url": "https://relay.example.workers.dev", "weight": 1}]}}
   ```

   `kind` is `worker` or `appsscript`. The URL must be HTTPS and must not
   carry `url`, `health`, `ts`, `t`, `e` or `m`: those belong to the client.
   The `test` job validates this file on every push.
3. Restrict abuse at Cloudflare: a WAF rate-limiting rule on the Worker's
   route. The allowlist in the Worker (one host, one path prefix) already
   keeps it from being a general proxy.

### Rotating the relay key

1. Generate 64 hex characters: `openssl rand -hex 32`.
2. Add the new value to the Worker as `RELAY_KEY`, keep the old Worker
   deployment's URL in the manifest during the changeover if you run two.
3. Replace the `PROFILE_RELAY_KEY` secret and publish a client release, so
   the app carries the new key.
4. Old builds stop authorizing; they fall back to the ordinary path, which
   needs a personal relay in restricted regions. Announce the release.

A key compiled into a public APK can be extracted. The narrow allowlist,
the short timestamp window (120 seconds) and rate limiting are what keep that
from being an open proxy; do not widen the allowlist.

## Direct-app lists

`direct-apps/README.md` documents the split-tunneling lists. The client
downloads `direct-apps/dist/<region>.json` from `main`, then from jsDelivr.
No list is shipped and no list is in the repository yet.

## WARP engine (Aether)

`.github/actions/warp-engine/action.yml` pins one release of
`SaliSalvia/Aether` (`salvia-v2.4.0-1`) and the SHA-256 of each archive.
The engine is the Go build without Tor, Psiphon or pluggable transports.

To update it:

1. Publish a new `salvia-v*` release in `SaliSalvia/Aether`.
2. Run `sha256sum` on the eight archives of that release.
3. Update `RELEASE` and all eight digests in the action, one commit.
4. Watch `build.yml` and the engine smoke test. The Android APK guard checks
   that `lib/<abi>/libaether.so` exists and that any shared library it needs
   (`readelf -d`: `NEEDED`) ships beside it. The pinned 2.4.0 engine needs
   only `libc`, `libm` and `libdl`, so nothing else is packaged today.
5. If the engine's log lines change (the client reads them), update
   `core/internal/warp` and its tests in the same change.

## Android APK guard

`scripts/check-android-apk.sh` runs on every Android build, after
`flutter build apk`. It fails the build when:

- `lib/<abi>/libhev-socks5-tunnel.so` does not name `com/salvia/vpn/Tun2Socks`
  (the string `hev-jni.c` passes to `FindClass`);
- the dex lost `Lcom/salvia/vpn/Tun2Socks;` or a native method name;
- `lib/<abi>/libaether.so` is missing from an ABI folder;
- the engine needs `libc++_shared.so` and the APK does not ship it.

## Checking a change

```bash
cd core && go vet ./... && go test ./...
cd app && flutter analyze && flutter test
node --check docs/relay/cloudflare/worker.js
node --check docs/relay/cloudflare/shared-worker.js
node --test docs/relay/cloudflare/shared-worker.test.mjs
bash -n scripts/check-android-apk.sh tools/brand-diff.sh
tools/brand-diff.sh /path/to/arman-vpn-client > /tmp/arman.diff
```

`TestALinuxSocketIsBoundToTheNetwork` in `core/internal/egress` needs
kernel features a container may not have ("protocol not available"); it is a
known local failure, not a code failure.
