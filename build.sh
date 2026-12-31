#!/bin/bash
# Builds Spokey.app next to this script. Anything you add after ./build.sh is passed on to `swift build`.
#
#   ./build.sh                    for yourself
#   SIGN_AS=- ./build.sh          for others: signed without a certificate, because a certificate carries your name and email address
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --product Spokey "$@"
built="$(swift build -c release --product Spokey --show-bin-path "$@")"

app=Spokey.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$built/Spokey" "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
cp Icon/AppIcon.icns LICENSE THIRD-PARTY-NOTICES.md "$app/Contents/Resources/"

# Signing with the same certificate each time lets the app keep its permissions after a rebuild.
# Without a certificate it still works, but macOS asks for the permissions again after every rebuild.
certificate="${SIGN_AS:-$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID Application/ { print $2; exit }')}"
codesign --force --options runtime --entitlements Spokey.entitlements --sign "${certificate:--}" "$app"
echo "Built $PWD/$app"
