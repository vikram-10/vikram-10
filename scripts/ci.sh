#!/usr/bin/env bash
# CI-style build: LiftCore tests everywhere; app builds + tests when Xcode is present.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> LiftCore: swift test"
swift test --package-path Packages/LiftCore

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "==> xcodebuild not found: skipping app builds (Linux/CI-lite)."
  exit 0
fi

command -v xcodegen >/dev/null 2>&1 || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }
echo "==> xcodegen generate"
xcodegen generate --quiet

COMMON=(-project Overload.xcodeproj -quiet CODE_SIGNING_ALLOWED=NO -derivedDataPath build/DerivedData)

echo "==> Build watchOS app"
xcodebuild "${COMMON[@]}" -scheme OverloadWatch -destination 'generic/platform=watchOS Simulator' build

echo "==> Build + test iOS app"
SIM_ID=$(xcrun simctl list devices available | grep -m1 -E '^\s+iPhone' | grep -oE '[0-9A-F-]{36}' || true)
if [[ -z "$SIM_ID" ]]; then echo "No iPhone simulator available"; exit 1; fi
xcodebuild "${COMMON[@]}" -scheme Overload -destination "id=$SIM_ID" test

echo "==> OK"
