#!/bin/bash
# Monta o BetterTrackPad.app em build/.
# Uso: scripts/build-app.sh [versão]
#   ARCHS="arm64"            compila só para uma arquitetura (padrão: arm64 e x86_64)
#   SIGN_IDENTITY="nome"     assina com um certificado (padrão: assinatura local, sem certificado)
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:-$(git describe --tags --abbrev=0 2>/dev/null || echo 0.1.0)}"
version="${version#v}"
app="build/BetterTrackPad.app"

flags=(-c release)
for arch in ${ARCHS:-arm64 x86_64}; do flags+=(--arch "$arch"); done
swift build "${flags[@]}" --product BetterTrackPad
binary="$(swift build "${flags[@]}" --show-bin-path)/BetterTrackPad"

rm -rf "build/BetterTrackPad.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/*.lproj "$app/Contents/Resources/"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$(git rev-list --count HEAD)" "$app/Contents/Info.plist"

codesign --force --options runtime --entitlements Resources/BetterTrackPad.entitlements --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "$app ($version)"
