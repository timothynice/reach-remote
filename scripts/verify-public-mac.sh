#!/usr/bin/env bash
# Verify the actual public customer download without launching or installing Reach.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# -le 1 ]] || { echo 'usage: scripts/verify-public-mac.sh [vVERSION]' >&2; exit 2; }
tag="${1:-v0.1.1}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || { echo 'Expected a release tag such as v1.0 or v0.1.1' >&2; exit 2; }
output="$PWD/build/mac-download-verification/$(date -u +%Y%m%dT%H%M%SZ)-$tag"
mkdir -p "$output"
mount_dir="$(mktemp -d "${TMPDIR:-/tmp}/reach-download-check.XXXXXX")"
mounted=0
cleanup() {
  if [[ "$mounted" == 1 ]]; then
    if ! hdiutil detach "$mount_dir" >> "$output/detach.log" 2>&1; then
      echo "Could not detach verification volume: $mount_dir. Inspect $output/detach.log" >&2
      return 1
    fi
  fi
  rmdir "$mount_dir"
}
trap cleanup EXIT
base="https://github.com/timothynice/reach-remote/releases/download/$tag"
curl --fail --location --proto '=https' --proto-redir '=https' --silent --show-error "$base/Reach.dmg" --output "$output/Reach.dmg"
curl --fail --location --proto '=https' --proto-redir '=https' --silent --show-error "$base/SHA256SUMS" --output "$output/SHA256SUMS"
python3 - "$output" <<'PY'
import hashlib, pathlib, re, sys
root = pathlib.Path(sys.argv[1])
manifest = root.joinpath('SHA256SUMS').read_text().splitlines()
entries = [re.fullmatch(r'([a-f0-9]{64})  \*?Reach\.dmg', line) for line in manifest]
entries = [entry for entry in entries if entry]
assert len(entries) == 1, 'Expected exactly one Reach.dmg checksum in public manifest'
actual = hashlib.sha256(root.joinpath('Reach.dmg').read_bytes()).hexdigest()
assert actual == entries[0][1], 'Public DMG checksum mismatch'
print('Public download matches its SHA-256 manifest: ' + actual)
PY
codesign --verify --strict "$output/Reach.dmg" > "$output/dmg-signature.log" 2>&1
xcrun stapler validate "$output/Reach.dmg" > "$output/dmg-ticket.log" 2>&1
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount_dir" "$output/Reach.dmg" > "$output/mount.log" 2>&1
mounted=1
app="$mount_dir/Reach.app"
[[ -d "$app" && -L "$mount_dir/Applications" && "$(readlink "$mount_dir/Applications")" == /Applications ]] || {
  echo 'DMG must contain Reach.app and an Applications shortcut.' >&2; exit 1;
}
codesign --verify --deep --strict "$app" > "$output/app-signature.log" 2>&1
xcrun stapler validate "$app" > "$output/app-ticket.log" 2>&1
spctl --assess --type execute --verbose=2 "$app" > "$output/gatekeeper.log" 2>&1
python3 - "$app" "$tag" "$output" <<'PY'
import hashlib, json, pathlib, plistlib, subprocess, sys
app, tag, output = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3])
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
assert info['CFBundleIdentifier'] == 'design.timothynice.reach.mac'
assert info['CFBundleShortVersionString'] == tag[1:], 'Release tag and app version differ'
signature = subprocess.run(['codesign', '-dv', '--verbose=4', str(app)], check=True, capture_output=True, text=True).stderr
assert 'Authority=Developer ID Application: Timothy Nice (B7VLZJMQAL)' in signature
assert 'TeamIdentifier=B7VLZJMQAL' in signature
assert 'runtime' in signature and 'Timestamp=' in signature
raw = subprocess.run(['codesign', '-d', '--entitlements', '-', '--xml', str(app)], check=True, capture_output=True).stdout
entitlements = plistlib.loads(raw) if raw.strip() else {}
assert not entitlements.get('com.apple.security.get-task-allow', False)
assert not entitlements.get('com.apple.security.cs.disable-library-validation', False)
binary = app / 'Contents/MacOS' / info['CFBundleExecutable']
architectures = subprocess.check_output(['lipo', '-archs', str(binary)], text=True).strip().split()
assert {'arm64', 'x86_64'}.issubset(architectures), 'Expected Apple silicon and Intel support'
for marker in [b'--capture-smoke', b'--capture-quality-smoke', b'--scroll-target-smoke', b'REACH_TEST_HOOKS']:
    assert marker not in binary.read_bytes(), 'Debug hook in public download'
result = dict(tag=tag, version=info['CFBundleShortVersionString'], build=info['CFBundleVersion'],
              minimumMacOS=info.get('LSMinimumSystemVersion'), architectures=architectures,
              sha256=hashlib.sha256((output / 'Reach.dmg').read_bytes()).hexdigest(),
              signatureVerified=True, notarizationTicketsVerified=True, gatekeeperAccepted=True,
              launched=False, installed=False)
(output / 'verification.json').write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps(result, indent=2))
PY
printf 'Download evidence: %s\n' "$output"
echo 'This does not verify first-launch permissions, pairing or manual updates on a fresh Mac.'
