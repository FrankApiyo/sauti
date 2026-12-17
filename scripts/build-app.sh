#!/bin/zsh
# Builds Sauti and installs it at ~/Applications/Sauti.app, signed with the local identity.
# The new bundle is signed and checked at Sauti.app.new while the installed app keeps running;
# only a bundle that passes replaces it. The replaced app is kept at Sauti.app.old.
# SAUTI_APP is the full path of the .app to install instead (for example ~/Apps/Sauti.app).
# An existing app or .old that is not a Sauti bundle (identifier local.sauti) is never replaced.
set -euo pipefail
APP="${${SAUTI_APP:-$HOME/Applications/Sauti.app}:a}"
cd "$(dirname "$0")/.."
NAME="Sauti Local Signing"
SIGN_OPTIONS=(--force --options runtime --entitlements Resources/Sauti.entitlements --identifier local.sauti)
NEW="$APP.new"
OLD="$APP.old"

fail() {
  echo "Not installed: $*. $APP was not changed." >&2
  exit 1
}

sauti_running() {
  [[ "$(osascript -e 'application id "local.sauti" is running' 2>/dev/null)" == true ]]
}

is_sauti_bundle() {
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null)" \
    == local.sauti ]]
}

[[ "$APP" == *.app ]] || fail "SAUTI_APP must be the path of a .app bundle"
[[ -z "${SAUTI_APP:-}" || -d "${APP:h}" ]] \
  || fail "the folder ${APP:h} does not exist (a quoted ~ is not expanded)"
for existing in "$APP" "$OLD"; do
  if [[ -e "$existing" || -L "$existing" ]] && ! is_sauti_bundle "$existing"; then
    fail "$existing is not a Sauti bundle (identifier local.sauti); move it away first"
  fi
done

swift build -c release --product Sauti
BINARY=.build/release/Sauti

rm -rf "$NEW"
mkdir -p "$NEW/Contents/MacOS" "$NEW/Contents/Resources"
cp "$BINARY" "$NEW/Contents/MacOS/Sauti"
cp Resources/Info.plist "$NEW/Contents/Info.plist"

IDENTITIES=$(security find-identity -p codesigning)
if [[ "$IDENTITIES" == *"\"$NAME\""* ]]; then
  codesign "${SIGN_OPTIONS[@]}" --sign "$NAME" "$NEW" || fail "signing with '$NAME' failed"
  EXPECTED_REQUIREMENT="certificate leaf"
else
  echo "No '$NAME' identity: signing ad hoc. Permissions will reset on every rebuild."
  echo "If Sauti is already listed under Accessibility, remove it with − and add it again."
  echo "Run scripts/make-signing-cert.sh once to fix that."
  codesign "${SIGN_OPTIONS[@]}" --sign - "$NEW" || fail "ad-hoc signing failed"
  EXPECTED_REQUIREMENT="cdhash"
fi

codesign --verify --strict "$NEW" || fail "$NEW does not verify"
DETAILS=$(codesign -dv "$NEW" 2>&1)
ENTITLEMENTS=$(codesign -d --entitlements - "$NEW" 2>&1)
REQUIREMENT=$(codesign -d -r- "$NEW" 2>&1)
[[ "$DETAILS" == *"flags="*"runtime"* ]] || fail "$NEW is not signed with the hardened runtime"
[[ "$ENTITLEMENTS" == *com.apple.security.device.audio-input* ]] \
  || fail "$NEW lacks the audio-input entitlement"
[[ "$REQUIREMENT" == *"$EXPECTED_REQUIREMENT"* ]] \
  || fail "the designated requirement of $NEW has no '$EXPECTED_REQUIREMENT'"

osascript -e 'tell application id "local.sauti" to quit' >/dev/null 2>&1 || true
for _ in {1..50}; do
  sauti_running || break
  sleep 0.1
done
if sauti_running; then
  fail "Sauti did not quit; quit it from the menu bar and run this again"
fi

rm -rf "$OLD"
if [[ -e "$APP" ]]; then
  mv "$APP" "$OLD"
fi
mv "$NEW" "$APP"
print -r -- "$REQUIREMENT" | grep designated

open "$APP"
echo "Installed and opened $APP."
if [[ -e "$OLD" ]]; then
  echo "The previous app is kept at $OLD."
fi
