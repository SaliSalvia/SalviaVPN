# Arman VPN and SalviaVPN: what differs, and what that means

Prepared 13 Dec 2026 against:

- `armanlife/arman-vpn-client` at `dbceb19` (tag `v1.0.24`, its HEAD).
- `SaliSalvia/SalviaVPN` at `ee6439b` (HEAD of `main`).

Method: `tools/brand-diff.sh /path/to/arman-vpn-client` copies the Arman tree,
applies the brand mapping, renames the moved files and folders, and runs
`diff -ruN`. The mapping is `arman-vpn-client` to `SalviaVPN`,
`arman-vpn` to `salvia-vpn`, `armanlife`/`arman-org` to `SaliSalvia`,
`com.arman.firefoxvpn` and `com.arman.vpn` to `com.salvia.vpn`, and
`arman` to `salvia` last.

At this pair of commits the result is 393 files and about 10,700 changed
lines; 254 of those files differ by 6 lines or less. The per-file list is in
[arman-vs-salvia-files.txt](arman-vs-salvia-files.txt). Most of the volume is
branding and translations, not connection logic.

## Fork point

SalviaVPN's `e4f29f1` ("Sync the core and the TUN library with
arman-vpn-client 1.0.24") is the nearest common point; Arman has no newer
tag. Compare against `v1.0.24` first, and against Arman `main` when that
moves.

## What the rename broke (a)

| Item | Evidence | State |
| --- | --- | --- |
| Android JNI class name | Arman's `com/arman/firefoxvpn` folder matches its `-DPKGNAME=com/arman/firefoxvpn`. Salvia renamed the package to `com.salvia.vpn` but kept `com/salvia/firefoxvpn` in Gradle and ProGuard. `hev-jni.c` calls `FindClass(PKGNAME/CLSNAME)`, so the tunnel could not start. | Fixed in `95d92b7`: both macros are derived from `Tun2Socks.kt`, and ProGuard keeps `com.salvia.vpn.Tun2Socks`. `scripts/check-android-apk.sh` now fails a build that regresses. |
| Install path | `install.sh` had `REPO="SaliSalvia/salvia-vpn-client"`, a repository that does not exist. | Fixed in this change: `SaliSalvia/SalviaVPN`. |
| Split-tunneling lists | `core/internal/routing/apps.go` pointed at `salvia-org/android-direct-apps`, which is not publicly reachable (`git ls-remote` asks for credentials). The feature silently downloaded nothing. | Fixed in this change: the lists live in this repository, `direct-apps/dist/<region>.json` (documented in `direct-apps/README.md`). No list is published yet, so the feature is still off, but now by design and visible. |
| Signing secret name | The workflow read `secrets.FIREFOX_VPN_SIGNING_KEY` into `SALVIA_VPN_SIGNING_KEY`, which the core documents. Only the old name existed in the repository settings. | Fixed in this change: the workflow reads `SALVIA_VPN_SIGNING_KEY`. The old value must be copied once (`docs/MAINTAINERS.md`). |
| README attribution | The README named no upstream project. | Fixed in this change: an attribution paragraph in Acknowledgements. |

## Intentional Salvia changes (b)

- Own update manifest inside this repository (`.github/updates.json`) instead
  of `arman-org/update-manifests`, and own direct-app lists.
- Own WARP engine release `SaliSalvia/Aether` `salvia-v2.4.0-1`; Arman pins
  `arman-org/Aether` `arman-v2.4.0-1`. Different archives, different
  digests (verified: the two pin sets do not overlap).
- Relay identity `salvia-vpn` / `X-Salvia-Relay`, in the client, `worker.js`,
  `relay.php` and the tests. The upstream identity would fail these checks,
  and a Salvia relay would fail Arman's. That is intended: no shared
  infrastructure.
- Brand text in 20 localization files, the UI pages, the Windows installer
  script and the platform metadata (roughly 175 changed lines per locale,
  950 in `app/test/widget_test.dart`).
- A build profile that can be a relay key alone
  (`relay_key_enabled`), plus the built-in HMAC profile in
  `core/internal/evasion/relay.go`. Arman's `build-profile` action is the
  same shape but older: `ref v0.6.0` against Salvia's `v0.5.3`, and no
  `relay_key_enabled` output.

## Upstream changes after the fork (c)

| Item | Arman `v1.0.24` | SalviaVPN | Note |
| --- | --- | --- | --- |
| `build-profile` action | `ref v0.6.0` | `ref v0.5.3` | The action's default tag must match the private profile repository, or the checkout fails. |
| Flutter | `3.50.2` | `3.50.1` | Harmless now; a reason to re-sync. |
| Linux packaging in `app_info.dart` | AppImage, `.deb`, `.rpm` in the update keys (`linuxName`, `linuxPackagings`) | tar.gz only | Salvia's apps may not offer the newer Linux packages. This is the largest functional gap found in the diff. It is not part of the connection path. |
| `updates.json` validation | Object of four versions | Four versions plus `relays.nodes` and `warp.sni` | Salvia's manifest is richer because of the shared pool and SNI list. |

## Generated or binary (d)

- `pubspec.lock`, `go.sum`, images, icons, fonts and the vendored
  `app/android/hev-socks5-tunnel` C library are excluded from the diff.
- The eighteen localization files are generated from ARB files; change the
  ARB, not them.

## Findings from the original list, re-checked

| # | Verdict | Evidence |
| --- | --- | --- |
| F1 JNI/ProGuard mismatch | Confirmed as the rename defect, already fixed | See the table above. Release `buildTypes.release` sets no `minifyEnabled`, so R8 shrinking is not active; the ProGuard keep is a safety net. The built APK itself was not available offline, so the guard is the check. |
| F2 no build profile, so `base` | Still true for this repository's own releases | The sources build a working base client, and `PROFILE_RELAY_KEY` alone now enables the shared-relay HMAC profile. `.github/updates.json` has `relays.nodes: []`, so the pool has no endpoint until a maintainer adds one. Whether Arman's releases use a profile is **not public**: its workflow calls the same optional action with `PROFILE_MODULE_REPO`, `PROFILE_MODULE_KEY` and `PROFILE_RELAY_KEY`; whether those secrets are set cannot be seen from outside. |
| F3 brand-coupled relay and external URLs | Confirmed, partly fixed | The client requires `{"relay":"salvia-vpn","ready":true}` and `X-Salvia-Relay: 1`, and its own Worker/PHP produce them. `salvia-org/*` repositories are not publicly reachable; the update manifest moved into this repository, the app lists moved to `direct-apps/` in this change. |
| F4 repository-name drift | Confirmed, fixed in this change | `install.sh`, `README.md`, `docs/DOCKER.md` and the three translated READMEs pointed at `SaliSalvia/salvia-vpn-client`. |
| F5 `libc++_shared.so` on Android | **Refuted** | `readelf -d` on the pinned `aether-android-arm64-v8a.tar.gz` (`498b0f1f…`) lists `NEEDED` only `libdl.so`, `libm.so`, `libc.so`; the archive holds `aether` and the license files, no `libc++_shared.so`. Nothing needs shipping. The stale comment in `warp.go` is corrected, and the APK guard checks `NEEDED` so a future engine cannot break this silently. |
| F7 CI secret-name drift | Confirmed, fixed in this change | Four uses of `secrets.FIREFOX_VPN_SIGNING_KEY` in `build.yml`. |
| F9 Gradle retry too short | Confirmed, fixed in this change | Four attempts with 15/30/60 seconds. Now five attempts with 60/120/180/240 seconds. |
| F8 macOS `continue-on-error` steps | Unchanged, low priority | Not touched. |
