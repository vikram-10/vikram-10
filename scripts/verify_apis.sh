#!/usr/bin/env bash
# Checks watchOS/iOS SDK availability of APIs the plan depends on. Run on a Mac with Xcode.
set -uo pipefail
WSDK=$(xcrun --sdk watchos --show-sdk-path)
ISDK=$(xcrun --sdk iphoneos --show-sdk-path)
echo "watchOS SDK: $WSDK"

fw() { # sdk framework
  if [[ -d "$1/System/Library/Frameworks/$2.framework" ]]; then echo "  [yes] $2.framework"; else echo "  [NO ] $2.framework"; fi
}
sym() { # sdk framework symbol
  local dir="$1/System/Library/Frameworks/$2.framework"
  local hits
  hits=$(grep -rhE "$3" "$dir" --include='*.swiftinterface' --include='*.h' 2>/dev/null | head -3)
  if [[ -n "$hits" ]]; then echo "  [yes] $2: $3"; echo "$hits" | sed 's/^/        /' | cut -c1-200
  else echo "  [NO ] $2: $3"; fi
}

echo "-- watchOS frameworks"
for f in Speech FoundationModels CoreMotion HealthKit WatchConnectivity AppIntents SwiftData AVFAudio Compression; do fw "$WSDK" "$f"; done
echo "-- watchOS symbols"
sym "$WSDK" Speech "SFSpeechRecognizer"
sym "$WSDK" Speech "SpeechAnalyzer"
sym "$WSDK" CoreMotion "CMBatchedSensorManager"
sym "$WSDK" SwiftUI "handGestureShortcut"
sym "$WSDK" AppIntents "StartWorkoutIntent"
sym "$WSDK" HealthKit "startMirroringToCompanionDevice"
sym "$WSDK" HealthKit "sendToRemoteWorkoutSession"
sym "$WSDK" WatchKit "presentTextInputController"
echo "-- iOS symbols"
sym "$ISDK" FoundationModels "SystemLanguageModel"
sym "$ISDK" Speech "SpeechAnalyzer"
sym "$ISDK" Speech "contextualStrings"
sym "$ISDK" CoreLocation "CLMonitor"
sym "$ISDK" HealthKit "startWatchApp"
