#!/bin/bash
# A local, persistent demo on one dedicated simulator. Never select "booted".
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p .local
if /usr/sbin/lsof -nP -iTCP:6218 -sTCP:LISTEN >/dev/null 2>&1;then
  echo "Port 6218 is already occupied. Stop the previous local API first." >&2
  exit 1
fi
if [[ ! -d node_modules ]];then npm ci --ignore-scripts;fi
npm run setup
device=""
child=""
finish_field_demo(){
  if [[ -n "$child" ]];then
    kill -TERM "$child" 2>/dev/null || true
    wait "$child" 2>/dev/null || true
  fi
  if [[ -n "$device" ]];then
    xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
  fi
}
trap finish_field_demo EXIT
trap 'exit 0' INT TERM HUP
node scripts/local.mjs dev > .local/demo-worker.log 2>&1 &
child=$!
for i in $(seq 1 60);do
   kill -0 "$child"
   if curl -sSf -o /dev/null --max-time 2 "http://127.0.0.1:6218/api/health" 2>/dev/null;then break;fi
   sleep 1
done
curl -sSf -o /dev/null --max-time 2 "http://127.0.0.1:6218/api/health"
device="$(node scripts/simulator.mjs --demo)"
echo "Starting the dedicated FieldOps simulator…"
xcrun simctl bootstatus "$device" -b >.local/demo-boot.log 2>&1
if [[ "${NO_BROWSER:-0}" != 1 ]];then
  /usr/bin/open -a Simulator --args -CurrentDeviceUDID "$device"
fi
out="$PWD/.local/DemoDerived"
xcrun xcodebuild -project ios/FieldOps.xcodeproj -scheme FieldOps -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$out" \
  -disableAutomaticPackageResolution -skipPackageUpdates build > .local/demo-build.log 2>&1 || {
    echo "See .local/demo-build.log for Xcode diagnostics." >&2
    exit 1
  }
xcrun simctl install "$device" "$out/Build/Products/Debug-iphonesimulator/FieldOps.app"
xcrun simctl launch --terminate-running-process "$device" dev.diegomera.fieldops.lab -AppleLanguages '(en)' -AppleLocale en_US
echo "FieldOps is running on its dedicated simulator. Control+C stops it and the API."
echo "Local changes survive when the same simulator is opened again."
wait "$child"
