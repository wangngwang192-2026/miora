#!/bin/bash

set -euo pipefail

stage=$(mktemp -d)

trap 'rm -rf "$stage"' EXIT

mkdir -p dist

xcodebuild build \
  -project Miora.xcodeproj \
  -scheme Miora \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$stage/build" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

app="$stage/build/Build/Products/Release-iphoneos/Miora.app"

test -d "$app"
test -f "$app/Info.plist"
test -x "$app/Miora"

plutil -lint "$app/Info.plist"

xcrun lipo -verify_arch arm64 "$app/Miora"

mkdir "$stage/Payload"

cp -R "$app" "$stage/Payload/"

ipa="Miora-1.0.2-3-Unsigned.ipa"

(
  cd "$stage"
  zip -qry "$ipa" Payload
)

python3 scripts/verify.py "$stage/$ipa" \
  | tee dist/verification.txt

mkdir -p "$stage/check"

unzip -q "$stage/$ipa" -d "$stage/check"

binary="$stage/check/Payload/Miora.app/Miora"

xcrun lipo -verify_arch arm64 "$binary"

file "$binary" | tee -a dist/verification.txt

xcrun otool -L "$binary" | tee -a dist/verification.txt

xcrun vtool -show-build "$binary" \
  | tee -a dist/verification.txt

if ! xcrun vtool -show-build "$binary" \
  | grep -Eq 'platform[[:space:]]+IOS([[:space:]]|$)'; then

  echo "ERROR: not an iOS device binary"

  exit 1
fi

mv "$stage/$ipa" dist/

(
  cd dist
  shasum -a 256 "$ipa" > "$ipa.sha256"
)

echo "IPA verification passed"
