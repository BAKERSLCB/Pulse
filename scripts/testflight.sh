#!/usr/bin/env bash
#
# testflight.sh [--no-upload]
# Builds the current commit and uploads it to TestFlight, for internal testers only.
# Run it on the Mac where Xcode is signed in to the paid developer account.
# --no-upload stops after building, signing and checking. See docs/testflight.md.
#
set -euo pipefail
cd "$(dirname "$0")/.."

case "$#:${1:-}" in
  0: | 1:--no-upload) ;;
  *) echo "Usage: scripts/testflight.sh [--no-upload]" >&2; exit 2 ;;
esac

[ -f Secrets.xcconfig ] || { echo "Secrets.xcconfig is missing. Copy it from your usual Pulse folder." >&2; exit 1; }
if [ -n "$(git status --porcelain)" ]; then
  echo "This folder has changes that aren't committed, so the build couldn't be traced to a commit." >&2
  exit 1
fi

build=$(date -u +%Y%m%d%H%M)   # Apple wants a higher number every time
out="build/testflight/$build"
mkdir -p "$out"

xcodegen generate
xcodebuild archive -project Pulse.xcodeproj -scheme Pulse -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$out/Pulse.xcarchive" \
  -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$build"
scripts/check-archive.sh "$out/Pulse.xcarchive" --live

if [ "${1:-}" = --no-upload ]; then
  echo "Built and checked, not uploaded: $PWD/$out/Pulse.xcarchive"
  exit 0
fi

cat > "$out/ExportOptions.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>signingStyle</key><string>automatic</string>
	<key>testFlightInternalTestingOnly</key><true/>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$out/Pulse.xcarchive" -exportPath "$out/export" \
  -exportOptionsPlist "$out/ExportOptions.plist" -allowProvisioningUpdates
echo "Uploaded build $build. It appears in TestFlight once Apple has processed it."
