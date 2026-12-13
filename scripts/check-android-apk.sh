#!/usr/bin/env bash
# Checks a release APK before it is published. A rename or a packaging change
# can make an APK that installs and then cannot start the VPN, and nothing in
# a normal build fails when that happens. This script reads the built APK
# itself and stops the build on a mismatch.
#
# It asserts, for every APK it is given:
#   - lib/<abi>/libhev-socks5-tunnel.so names the JNI class the app uses
#     (com/salvia/vpn/Tun2Socks): hev-jni.c finds that class with FindClass at
#     load time, so a wrong name means the tunnel never starts;
#   - the dex keeps Lcom/salvia/vpn/Tun2Socks; and its native method names,
#     which ProGuard must not remove or rename;
#   - lib/<abi>/libaether.so (the WARP engine) is in every ABI folder;
#   - if the engine needs libc++_shared.so (readelf: NEEDED), the same ABI
#     folder ships it: Android loads the engine from nativeLibraryDir, and a
#     missing dependency is a linker error at start.
#
# Usage: scripts/check-android-apk.sh out/Salvia-VPN-Android-*.apk
set -euo pipefail

NATIVE_METHODS=(TProxyStartService TProxyStopService TProxyIsRunning TProxyGetStats)

fail() {
  printf 'APK guard: %s\n' "$*" >&2
  exit 1
}

# The class comes from the Kotlin source, as the Gradle JNI macros do, so a
# rename updates both. TUN2SOCKS_SOURCE names another file; CLASS_PATH
# overrides both (for a test or another layout).
root="$(cd "$(dirname "$0")/.." && pwd)"
source_file="${TUN2SOCKS_SOURCE:-$root/app/android/app/src/main/kotlin/com/salvia/vpn/Tun2Socks.kt}"
if [ -z "${CLASS_PATH:-}" ]; then
  [ -f "$source_file" ] || fail "cannot find $source_file; set TUN2SOCKS_SOURCE or CLASS_PATH"
  pkg="$(sed -n 's/^[[:space:]]*package[[:space:]]\{1,\}\([A-Za-z0-9_.]*\).*/\1/p' "$source_file" | head -1)"
  obj="$(sed -n 's/^[[:space:]]*object[[:space:]]\{1,\}\([A-Za-z0-9_]*\).*/\1/p' "$source_file" | head -1)"
  [ -n "$pkg" ] && [ -n "$obj" ] || fail "cannot read the package and object from $source_file"
  CLASS_PATH="${pkg//./\/}/$obj"
fi
CLASS_DESC="L$CLASS_PATH;"

[ "$#" -gt 0 ] || fail "usage: $0 APK..."

command -v python3 >/dev/null 2>&1 || fail "python3 is required to read the APK"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

for apk in "$@"; do
  [ -f "$apk" ] || fail "$apk does not exist"
  name="$(basename "$apk")"
  dir="$work/$name"
  mkdir -p "$dir"
  python3 - "$apk" "$dir" <<'PY'
import os, sys, zipfile

apk, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(apk) as z:
    wanted = [
        n for n in z.namelist()
        if (n.startswith("lib/") and n.endswith(".so"))
        or (n.startswith("classes") and n.endswith(".dex"))
    ]
    if not wanted:
        sys.exit("APK guard: %s holds no native libraries and no dex" % apk)
    for n in wanted:
        dest = os.path.join(out, n)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with z.open(n) as src, open(dest, "wb") as dst:
            dst.write(src.read())
PY
  [ -d "$dir/lib" ] || fail "$name has no lib/ folder"

  # The dex: the class and its native methods must survive shrinking.
  dex_list=("$dir"/classes*.dex)
  [ -e "${dex_list[0]}" ] || fail "$name has no classes.dex"
  grep -aqF -- "$CLASS_DESC" "${dex_list[@]}" ||
    fail "$name: the dex has no $CLASS_DESC (ProGuard or a rename removed the JNI class)"
  for method in "${NATIVE_METHODS[@]}"; do
    grep -aqF -- "$method" "${dex_list[@]}" ||
      fail "$name: the dex has no native method $method (ProGuard removed or renamed it)"
  done

  abis=0
  for libdir in "$dir"/lib/*/; do
    [ -d "$libdir" ] || continue
    abi="$(basename "$libdir")"
    abis=$((abis + 1))
    hev="$libdir/libhev-socks5-tunnel.so"
    aether="$libdir/libaether.so"

    [ -f "$hev" ] || fail "$name: lib/$abi has no libhev-socks5-tunnel.so"
    grep -aqF -- "$CLASS_PATH" "$hev" ||
      fail "$name: lib/$abi/libhev-socks5-tunnel.so does not name $CLASS_PATH; the JNI registration will fail"

    [ -f "$aether" ] || fail "$name: lib/$abi has no libaether.so (the WARP engine)"

    if command -v readelf >/dev/null 2>&1; then
      needed="$(readelf -d "$aether" 2>/dev/null || true)"
      if printf '%s' "$needed" | grep -qF 'libc++_shared.so'; then
        [ -f "$libdir/libc++_shared.so" ] ||
          fail "$name: lib/$abi/libaether.so needs libc++_shared.so, which the APK does not ship"
      fi
    else
      printf 'APK guard: readelf is not installed; skipped the libaether.so dependency check\n' >&2
    fi
  done
  [ "$abis" -gt 0 ] || fail "$name: lib/ holds no ABI folders"

  printf 'APK guard: %s OK (%d ABI folders, JNI class %s)\n' "$name" "$abis" "$CLASS_PATH"
done
