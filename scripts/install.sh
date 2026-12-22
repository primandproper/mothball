#!/usr/bin/env bash
# Builds a signed Debug app and installs it on a paired iPhone. IOS_DEVICE picks a device by name or
# identifier; otherwise it's the first paired iPhone.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

devices_json="$(mktemp)"
trap 'rm -f "$devices_json"' EXIT
xcrun devicectl list devices --quiet --json-output "$devices_json"

device="$(jq -r --arg want "${IOS_DEVICE:-}" '
  [.result.devices[]
    | select(.hardwareProperties.reality == "physical" and .hardwareProperties.deviceType == "iPhone")
    | select(.connectionProperties.pairingState == "paired")
    | select($want == "" or .deviceProperties.name == $want or .identifier == $want
        or .hardwareProperties.udid == $want)]
  | first | .hardwareProperties.udid // empty' "$devices_json")"
if [[ -z "$device" ]]; then
  echo "no paired iPhone found${IOS_DEVICE:+ named $IOS_DEVICE}; is it connected and unlocked?" >&2
  exit 1
fi
echo "installing on $device"

xcodebuild \
  -project "$root/Mothball.xcodeproj" \
  -scheme Mothball \
  -configuration Debug \
  -destination "id=$device" \
  -derivedDataPath "$root/build" \
  -allowProvisioningUpdates \
  -quiet \
  build

xcrun devicectl device install app --device "$device" \
  "$root/build/Build/Products/Debug-iphoneos/Mothball.app"
