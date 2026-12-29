#!/usr/bin/env bash
#
# check-archive.sh <Pulse.xcarchive> [--live]
# Looks for what Apple needs in an upload, and for logins that must not be in the app.
# --live also checks that the build talks to the real server.
#
set -euo pipefail

archive="$1"
app="$archive/Products/Applications/Pulse.app"
widgets="$app/PlugIns/PulseWidgets.appex"
watch="$app/Watch/PulseWatch.app"
fail() { echo "✖ $1" >&2; exit 1; }
value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist" 2>/dev/null || true; }

for bundle in "$app" "$widgets" "$watch"; do
  [ -d "$bundle" ] || fail "Missing from the archive: $bundle"
  [ "$(value "$bundle" CFBundleVersion)" = "$(value "$app" CFBundleVersion)" ] \
    || fail "$(basename "$bundle") has a different build number from the app"
done

[ "$(ls "$archive/Products/Applications")" = Pulse.app ] || fail "The archive holds more than one app"

id=$(value "$app" CFBundleIdentifier)
[ "$(value "$widgets" CFBundleIdentifier)" = "$id.widgets" ] || fail "The widget's bundle ID doesn't match the app's"
[ "$(value "$watch" CFBundleIdentifier)" = "$id.watchkitapp" ] || fail "The watch app's bundle ID doesn't match the app's"
[ "$(value "$watch" WKCompanionAppBundleIdentifier)" = "$id" ] || fail "The watch app points at another iPhone app"
[ "$(value "$app" PulseAppGroup)" = "group.$id" ] || fail "The app's App Group isn't set"
[ "$(value "$widgets" PulseAppGroup)" = "group.$id" ] || fail "The widget's App Group isn't set"

[ -n "$(value "$app" CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName)" ] || fail "The app has no icon"
[ -n "$(value "$watch" CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName)$(value "$watch" CFBundleIconName)" ] \
  || fail "The watch app has no icon"
for bundle in "$app" "$widgets"; do
  [ -f "$bundle/PrivacyInfo.xcprivacy" ] || fail "$(basename "$bundle") has no privacy manifest"
done

# The development login is only for builds started from Xcode.
found=0
grep -rqa DEV_USER_ "$app" || found=$?
[ "$found" = 1 ] || fail "The build refers to the development login, or couldn't be searched for it"   # 1 is "no match"

# The public key is meant to be in the app. An admin key would open everyone's data.
key=$(value "$app" SUPABASE_ANON_KEY)
role=$(python3 -c '
import base64, json, sys
key = sys.argv[1]
if key.startswith("sb_"):
    print("anon" if key.startswith("sb_publishable_") else "secret")
elif key.count(".") == 2:
    part = key.split(".")[1]
    print(json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4))).get("role"))
else:
    print("example")' "$key")
case "$role" in
  anon) ;;
  example) [ "${2:-}" != --live ] || fail "Secrets.xcconfig has no real Supabase key" ;;
  *) fail "The Supabase key in Secrets.xcconfig is not the public one" ;;
esac
if [ "${2:-}" = --live ]; then
  case "$(value "$app" SUPABASE_URL)" in
    https://YOUR-REF.*|'') fail "Secrets.xcconfig has no real Supabase address" ;;
    https://*) ;;
    *) fail "The Supabase address in Secrets.xcconfig is not https" ;;
  esac
fi

echo "✓ $id $(value "$app" CFBundleShortVersionString) ($(value "$app" CFBundleVersion)), commit $(value "$app" GitCommit)"
