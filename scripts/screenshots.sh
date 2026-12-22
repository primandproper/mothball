#!/usr/bin/env bash
# Captures the App Store screenshots with made-up contacts, on a simulator per display size App
# Store Connect takes. Builds once, then runs every size at the same time.
# Usage: screenshots.sh <out_dir>
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/simulator.sh
source "$root/scripts/simulator.sh"

out_dir="${1:?output directory}"

# Medium (1206x2622) is required; large (1320x2868) is optional.
sizes=(medium large)
simulators=("iPhone 18 Pro" "iPhone 18 Pro Max")

work_dir="$(mktemp -d)"
udids=()
# shellcheck disable=SC2329 # the trap calls it
cleanup() {
  local udid
  for udid in ${udids[@]+"${udids[@]}"}; do
    xcrun simctl status_bar "$udid" clear || true
  done
  rm -rf "$work_dir"
}
trap cleanup EXIT

for simulator in "${simulators[@]}"; do
  udids+=("$(IOS_SIM="$simulator" resolve_simulator)")
done

xcodebuild \
  -project "$root/Mothball.xcodeproj" \
  -scheme MothballScreenshots \
  -destination "generic/platform=iOS Simulator" \
  -derivedDataPath "$work_dir/derived" \
  -quiet \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing
xctestrun="$(find "$work_dir/derived/Build/Products" -maxdepth 1 -name '*.xctestrun')"

capture() {
  local size="$1" udid="$2"
  local result="$work_dir/$size.xcresult" attachments="$work_dir/$size" exported name

  boot_simulator "$udid"
  xcrun simctl ui "$udid" appearance light
  xcrun simctl status_bar "$udid" override \
    --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName "" \
    --batteryState discharging --batteryLevel 100

  if ! xcodebuild \
    -xctestrun "$xctestrun" \
    -destination "id=$udid" \
    -resultBundlePath "$result" \
    -quiet \
    test-without-building; then
    xcrun xcresulttool get test-results summary --path "$result" |
      jq -r '.testFailures[] | "\(.testName): \(.failureText)"' >&2
    return 1
  fi

  mkdir -p "$out_dir/$size"
  xcrun xcresulttool export attachments --path "$result" --output-path "$attachments"
  # Attachments export under UUIDs; the test named each one, plus a suffix xcresulttool adds.
  jq -r '.[].attachments[]
    | [.exportedFileName, (.suggestedHumanReadableName | sub("_[0-9]+_[0-9A-F-]+\\.png$"; ".png"))]
    | @tsv' "$attachments/manifest.json" |
    while IFS=$'\t' read -r exported name; do
      cp "$attachments/$exported" "$out_dir/$size/$name"
      echo "$out_dir/$size/$name"
    done
}

pids=()
for i in "${!sizes[@]}"; do
  capture "${sizes[$i]}" "${udids[$i]}" &
  pids+=("$!")
done
failed=0
for pid in "${pids[@]}"; do
  wait "$pid" || failed=1
done
exit "$failed"
