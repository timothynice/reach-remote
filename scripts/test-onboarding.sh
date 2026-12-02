#!/usr/bin/env bash
# Real-app setup navigation on task-owned simulators; never pairs with a Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# -eq 0 ]] || { echo 'usage: scripts/test-onboarding.sh' >&2; exit 2; }
runtime="${REACH_UI_TEST_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-26-5}"
phone_type="${REACH_UI_TEST_PHONE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation}"
ipad_type="${REACH_UI_TEST_IPAD_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPad-A16}"
output="$PWD/build/onboarding-qa/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$output"
devices=""
cleanup() {
  # Values are task-created simulator UUIDs, with no user-provided shell content.
  for device in $devices; do
    # Shutdown can report already stopped after Xcode finishes testing.
    xcrun simctl shutdown "$device" >> "$output/cleanup.log" 2>&1 || true
    xcrun simctl delete "$device" >> "$output/cleanup.log" 2>&1 || {
      echo "Could not remove task-owned simulator $device; inspect $output/cleanup.log" >&2
    }
  done
}
trap cleanup EXIT
phone="$(xcrun simctl create 'Reach setup test — phone' "$phone_type" "$runtime")"; devices="$devices $phone"
large="$(xcrun simctl create 'Reach setup test — large text' "$phone_type" "$runtime")"; devices="$devices $large"
ipad="$(xcrun simctl create 'Reach setup test — iPad' "$ipad_type" "$runtime")"; devices="$devices $ipad"
xcrun simctl boot "$large"
xcrun simctl bootstatus "$large" -b > "$output/boot.log" 2>&1
xcrun simctl ui "$large" content_size accessibility-extra-extra-extra-large
xcrun simctl ui "$large" appearance dark
xcodegen generate --quiet --spec project.yml
test_status=0
xcodebuild -project Reach.xcodeproj -scheme ReachOnboarding -configuration Debug \
  -destination "platform=iOS Simulator,id=$phone" \
  -destination "platform=iOS Simulator,id=$large" \
  -destination "platform=iOS Simulator,id=$ipad" \
  -maximum-concurrent-test-simulator-destinations 2 -parallel-testing-enabled NO \
  -derivedDataPath build/OnboardingTests -resultBundlePath "$output/interaction.xcresult" \
  CODE_SIGNING_ALLOWED=NO test > "$output/test.log" 2>&1 || test_status=$?
# Retain actionable evidence on failure too, while preserving the test exit status.
if [[ -d "$output/interaction.xcresult" ]]; then
  xcrun xcresulttool get test-results summary --path "$output/interaction.xcresult" --format json > "$output/summary.json" || true
  xcrun xcresulttool export attachments --path "$output/interaction.xcresult" --output-path "$output/screenshots" > "$output/attachments.log" 2>&1 || true
  cat "$output/summary.json"
fi
echo "Evidence: $output"
echo 'These checks do not validate Mac permissions, actual pairing, VoiceOver or physical-device use.'
exit "$test_status"
