#!/usr/bin/env bash
# CI-style build: LiftCore tests everywhere; app builds + tests when Xcode is present.
# Independent parts run side by side; each keeps its own log in build/ci.
set -uo pipefail
cd "$(dirname "$0")/.."
LOGS=build/ci; mkdir -p "$LOGS"
FAILED=0

# start <name> <command...>   then   finish <name...>
start() { local name=$1; shift; echo "==> $name"; "$@" >"$LOGS/$name.log" 2>&1 & eval "PID_${name//-/_}=$!"; }
finish() {
  for name in "$@"; do
    local var="PID_${name//-/_}"
    if wait "${!var}"; then echo "    ok    $name"; else
      echo "    FAIL  $name (see $LOGS/$name.log)"; FAILED=1
      grep -E "error:|✘|failed|Failing" "$LOGS/$name.log" | grep -v IDELaunch | sort -u | head -20
    fi
  done
}

start liftcore swift test --package-path Packages/LiftCore

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "==> xcodebuild not found: skipping app builds (Linux/CI-lite)."
  finish liftcore; exit $FAILED
fi

command -v xcodegen >/dev/null 2>&1 || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }
echo "==> xcodegen generate"
xcodegen generate --quiet || exit 1

COMMON=(-project Overload.xcodeproj -quiet CODE_SIGNING_ALLOWED=NO)
IOS=(-scheme Overload -derivedDataPath build/DerivedData)

# Newest runtime first, so the app's minimum OS is met. Two at once,
# not more: a third swamps an 8-core Mac and UI tests start timing out.
SIMS=($(xcodebuild -project Overload.xcodeproj -scheme Overload -showdestinations 2>/dev/null \
  | grep 'platform:iOS Simulator' | grep 'name:iPhone' | grep -oE 'id:[0-9A-F-]{36}' | sed 's/id://' | head -2))
[[ ${#SIMS[@]} -gt 0 ]] || { echo "No iPhone simulator available"; exit 1; }

WATCH=()
if xcrun simctl list runtimes | grep -qi 'watchOS'; then
  # Own DerivedData: two builds cannot share one.
  start watch-build xcodebuild "${COMMON[@]}" -scheme OverloadWatch -derivedDataPath build/DerivedDataWatch \
    -destination 'generic/platform=watchOS Simulator' build
  WATCH=(watch-build)
else
  echo "  watchOS simulator not installed; skipping watchOS build (install it via Xcode > Settings > Platforms)"
fi
# Booting takes as long as building, so do both at once.
BOOTED=()
for sim in "${SIMS[@]}"; do xcrun simctl boot "$sim" 2>/dev/null && BOOTED+=("$sim"); done
trap 'for sim in ${BOOTED[@]+"${BOOTED[@]}"}; do xcrun simctl shutdown "$sim" 2>/dev/null; done' EXIT
start ios-build xcodebuild "${COMMON[@]}" "${IOS[@]}" -destination "id=${SIMS[0]}" build-for-testing
finish liftcore ios-build ${WATCH[@]+"${WATCH[@]}"}
[[ $FAILED -eq 0 ]] || exit 1

# A simulator still starting up is busy enough to time out its first UI test.
for sim in "${SIMS[@]}"; do xcrun simctl bootstatus "$sim" >/dev/null 2>&1; done

# run_tests <name> <simulator> <args...>. Named result bundles, because runs
# started in the same second would otherwise overwrite each other's.
run_tests() {
  local name=$1 sim=$2; shift 2
  rm -rf "$LOGS/$name.xcresult"
  xcodebuild "${COMMON[@]}" "${IOS[@]}" -destination "id=$sim" -resultBundlePath "$LOGS/$name.xcresult" \
    -parallel-testing-enabled NO "$@" test-without-building
}
# Named once: one half runs these beside the unit tests, the other runs every
# UI test but these, so a new test can never fall between the two.
UI_A=(ScreenshotFixtures NavigationUITests/testAllTabsReachable)
if [[ ${#SIMS[@]} -gt 1 ]]; then
  start tests-a run_tests tests-a "${SIMS[0]}" -only-testing:OverloadTests "${UI_A[@]/#/-only-testing:OverloadUITests/}"
  start tests-b run_tests tests-b "${SIMS[1]}" -only-testing:OverloadUITests "${UI_A[@]/#/-skip-testing:OverloadUITests/}"
  finish tests-a tests-b
else
  start tests run_tests tests "${SIMS[0]}"
  finish tests
fi
[[ $FAILED -eq 0 ]] || exit 1
echo "==> OK"
