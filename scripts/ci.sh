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
if xcrun simctl list runtimes | grep -qi 'watchOS'; then
  xcodebuild "${COMMON[@]}" -scheme OverloadWatch -destination 'generic/platform=watchOS Simulator' build
else
  echo "  watchOS simulator not installed; skipping watchOS build (run scripts/ci.sh after installing it via Xcode > Settings > Platforms)"
fi

echo "==> Build + test iOS app"
SIM_ID=$(xcodebuild -project Overload.xcodeproj -scheme Overload -showdestinations 2>/dev/null \
  | grep 'platform:iOS Simulator' | grep 'name:iPhone' | head -1 \
  | grep -oE 'id:[0-9A-F-]{36}' | sed 's/id://' || true)
if [[ -z "$SIM_ID" ]]; then echo "No iPhone simulator available"; exit 1; fi
xcodebuild "${COMMON[@]}" -scheme Overload -destination "id=$SIM_ID" test

echo "==> OK"
