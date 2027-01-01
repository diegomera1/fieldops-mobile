#!/bin/bash
# Tests use a new simulator, new SQLite state and an isolated Worker.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .local
work="$(mktemp -d "$PWD/.local/run-ios.XXXXXXXX")"
device=""
bridge=""
finish_field_tests(){
  if [[ -n "$bridge" ]];then
    kill -TERM "$bridge" 2>/dev/null || true
    wait "$bridge" 2>/dev/null || true
  fi
  if [[ -n "$device" ]];then
    xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
    xcrun simctl delete "$device"
  fi
}
trap finish_field_tests EXIT
trap 'exit 1' INT TERM HUP
node scripts/bridge.mjs >"$work/bridge.log" 2>&1 &
bridge=$!
for i in $(seq 1 100);do
  kill -0 "$bridge"
  if grep -q '"kind":"ready"' "$work/bridge.log"; then break;fi
  sleep 1
done
grep -q '"kind":"ready"' "$work/bridge.log"
device="$(node scripts/simulator.mjs)"
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" >/dev/null
xcrun xcodebuild -project ios/FieldOps.xcodeproj -scheme FieldOps -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" -parallel-testing-enabled NO \
  -derivedDataPath "$PWD/.local/TestDerived" -resultBundlePath "$work/Tests.xcresult" \
  -disableAutomaticPackageResolution -skipPackageUpdates test
