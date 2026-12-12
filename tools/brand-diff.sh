#!/usr/bin/env bash
# Compares this repository with a checkout of armanlife/arman-vpn-client, with
# the brand tokens mapped first, so that the remaining diff is real code and
# configuration drift, not the rename.
#
# Usage:
#   tools/brand-diff.sh /path/to/arman-vpn-client [salvia-dir]
#
# It prints a unified diff (diff -ruN) to standard output. Write it to a file:
#   tools/brand-diff.sh /tmp/arman > /tmp/arman-vs-salvia.diff
#
# arman is inside URL and path names of the upstream tree and the brand is
# salvia, so the mapping runs from the longest token to the shortest. Only
# text files change; binaries, Go module sums and the vendored
# hev-socks5-tunnel C library are left out of the comparison.
set -euo pipefail

arman="${1:?usage: tools/brand-diff.sh /path/to/arman-vpn-client [salvia-dir]}"
salvia="${2:-$(cd "$(dirname "$0")/.." && pwd)}"

[ -d "$arman/app" ] || { echo "$arman does not look like arman-vpn-client" >&2; exit 2; }
[ -d "$salvia/app" ] || { echo "$salvia does not look like SalviaVPN" >&2; exit 2; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cp -a "$arman/." "$tmp/brand/"
rm -rf "$tmp/brand/.git" "$tmp/brand/app/android/hev-socks5-tunnel" "$tmp/salvia"
mkdir -p "$tmp/salvia"
tar -C "$salvia" -c \
  --exclude=.git \
  --exclude=app/android/hev-socks5-tunnel \
  . | tar -C "$tmp/salvia" -x

python3 - "$tmp/brand" <<'PY'
import os, sys

root = sys.argv[1]
# Longest first: "arman-vpn-client" must not become "salvia-vpn-client".
tokens = [
    ("arman-vpn-client", "SalviaVPN"),
    ("arman-vpn", "salvia-vpn"),
    ("armanlife", "SaliSalvia"),
    ("arman-org", "SaliSalvia"),
    ("com.arman.vpn", "com.salvia.vpn"),
    ("com/arman/vpn", "com/salvia/vpn"),
    ("com.arman.firefoxvpn", "com.salvia.vpn"),
    ("com/arman/firefoxvpn", "com/salvia/vpn"),
    ("Arman VPN", "Salvia VPN"),
    ("ARMAN_PROFILE_KEY", "SALVIA_PROFILE_KEY"),
    ("ARMAN", "SALVIA"),
    ("Arman", "Salvia"),
    ("arman", "salvia"),
]
binary = {
    ".png", ".jpg", ".jpeg", ".ico", ".ttf", ".otf", ".jar", ".so", ".dll",
    ".zip", ".gz", ".aar", ".keystore", ".jks", ".webp", ".gif", ".bin", ".dat",
}
for base, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if d not in (".git", "node_modules")]
    for name in files:
        if os.path.splitext(name)[1].lower() in binary:
            continue
        path = os.path.join(base, name)
        try:
            with open(path, encoding="utf-8") as f:
                before = f.read()
        except (UnicodeDecodeError, OSError):
            continue
        after = before
        for old, new in tokens:
            after = after.replace(old, new)
        if after != before:
            with open(path, "w", encoding="utf-8") as f:
                f.write(after)

# The rename moved files and folders too (the Android package folder, the
# command's folder, the Windows installer script). Rename them so that a
# moved file is not reported as a deleted and an added one.
for base, dirs, files in os.walk(root, topdown=False):
    for name in files + dirs:
        new = name
        for old, rep in tokens:
            new = new.replace(old, rep)
        # The Android sources keep package folders, which are dot-separated
        # names here.
        new = new.replace("com.salvia.firefoxvpn", "com.salvia.vpn")
        if new != name:
            src = os.path.join(base, name)
            dst = os.path.join(base, new)
            if not os.path.exists(dst):
                os.rename(src, dst)
PY
# The Kotlin tree uses one folder per package level.
mkdir -p "$tmp/brand/app/android/app/src/main/kotlin/com/salvia"
if [ -d "$tmp/brand/app/android/app/src/main/kotlin/com/salvia/firefoxvpn" ] &&
  [ ! -d "$tmp/brand/app/android/app/src/main/kotlin/com/salvia/vpn" ]; then
  mv "$tmp/brand/app/android/app/src/main/kotlin/com/salvia/firefoxvpn" \
    "$tmp/brand/app/android/app/src/main/kotlin/com/salvia/vpn"
fi

cd "$tmp"
diff -ruN \
  -x '*.png' -x '*.jpg' -x '*.ico' -x '*.ttf' -x '*.jar' -x '*.so' \
  -x 'pubspec.lock' -x 'go.sum' -x 'aether' -x '*.exe' \
  brand salvia || true
