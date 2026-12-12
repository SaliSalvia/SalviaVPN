# Android: finding out why the connection stops

SalviaVPN does not connect on the phone where the original Arman VPN does.
Nothing can prove the cause from a computer: it needs one log from the phone
on the same network. This page is that procedure. Follow it in order and
paste the output of step 4 and step 5 into the issue.

## 1. Build and install

```powershell
# From the repository root. A release build has the same connection path as
# the published APK; a debug build shows more in logcat.
./scripts/build-android.ps1
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
```

If the release APK is already installed from GitHub, use it; uninstall it
first if `adb install` refuses the signature.

## 2. Start the log first

```bash
adb logcat -c
adb logcat -v time > salvia-logcat.txt
```

Keep that terminal open. In the app: open the log page, clear it, then try
to connect once. Wait 60 seconds after the first error, then stop logcat
(Ctrl+C).

## 3. Export the app's own log

The app's log page has Copy/Export (Settings > Log). Save it as
`salvia-app-log.txt`. It is the clearest record: each stage writes one line.

## 4. Grep for the stages

```bash
grep -iE 'salvia|aether|hev|guardian|451|406|relay|warp|UnsatisfiedLinkError|JNI_OnLoad|FindClass' salvia-logcat.txt | tail -200
```

## 5. The decision table

| What the log shows | Stage | Meaning | Where to look |
| --- | --- | --- | --- |
| `UnsatisfiedLinkError`, `JNI_OnLoad`, `FindClass`, "cannot load libhev-socks5-tunnel" | JNI / VPN start | The C tunnel bound itself to a class name the APK does not have. | JNI macros, ProGuard, the APK guard (`scripts/check-android-apk.sh`). |
| `HTTP 406`, `challenge` | Sign-in (`fxa`) | Fastly's bot check refused the sign-in request. | `core/internal/fxa`; try the browser sign-in path. |
| `HTTP 451`, `unavailable_in_region`, `no healthy Guardian relay is available`, `automatic Guardian relay list loaded candidates=0` | Guardian | Mozilla refuses the connection pass for this region. The shared relay pool either has no nodes or none is healthy. | `core/internal/service/auto_relay.go`, `.github/updates.json`, `docs/relay/README.md`. |
| Failures dialing the MASQUE or Fastly servers; HTTP/3, HTTP/2, HTTP/1.1 failover lines | Mozilla edge | The tunnel servers themselves are unreachable. | `core/internal/proxy`; try another server and another network. |
| `no usable MASQUE gateway found`, `WARP: the engine did not get a tunnel in time`, `libc++_shared.so not found` | WARP (Aether) | The engine did not come up, or a library it needs is missing. | `core/internal/warp`; `scripts/check-android-apk.sh`; `drivers`. |
| No stage line at all | startup | The core did not start. | `adb logcat` around `CoreService`, `MainActivity`. |

## 6. What to send

- `salvia-app-log.txt` (from the app) and `salvia-logcat.txt` (from logcat).
- The APK version (Settings > About), the Android version, the phone model,
  the network (mobile operator or Wi-Fi ISP), and whether the original Arman
  VPN connects on the same phone and network at that moment.
- The stage line where it stops, from step 5.

Logs must not contain tokens, relay `secret=` values, or account passwords.
The app already hides relay URLs with a secret; check before you paste.
