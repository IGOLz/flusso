#!/usr/bin/env bash
# Archives Flusso for iOS and uploads it to App Store Connect, signed with the
# distribution identity in Flusso's build keychain (scripts/ios-signing-setup.sh,
# which also writes the profile UUIDs to build/ios-profiles.json).
#
# The archive itself uses Xcode's automatic development signing: Xcode needs a
# signed-in account (or an Apple Development identity and profiles) for team
# 884UZN5CH3. The export then re-signs for the App Store.
#
# The build keychain is unlocked and appended to the user's keychain search list
# only for the export; afterwards it is removed from the list (other entries,
# e.g. Shiny's keychain, are left as they are) and locked, also on failure.
# Usage: . ~/.store-publishing/env.sh && scripts/ios-upload.sh
set -euo pipefail
set +x # never trace: the keychain password passes through this shell

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEYCHAIN="$HOME/Library/Keychains/flusso-build.keychain-db"
LOGIN="$HOME/Library/Keychains/login.keychain-db"
ARCHIVE="$ROOT/build/Flusso.xcarchive"
OUT="$ROOT/build/ios-export"
PROFILES="$ROOT/build/ios-profiles.json"

[[ -f "$KEYCHAIN" && -f "$PROFILES" ]] || { echo "Run scripts/ios-signing-setup.sh first." >&2; exit 1; }
[[ -d "$ROOT/build/ios-engine/CTranscribe.xcframework" ]] || { echo "Run scripts/build-ios-engine.sh first." >&2; exit 1; }
IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | awk '/Apple Distribution/ {print $2; exit}')"
[[ -n "$IDENTITY" ]] || { echo "No valid Apple Distribution identity in $KEYCHAIN" >&2; exit 1; }

cd "$ROOT/iOS"
xcodegen generate --quiet
xcodebuild archive -project Flusso.xcodeproj -scheme Flusso -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -allowProvisioningUpdates -quiet

# Current user search list, one path per line (indentation and quotes removed).
search_list() { security list-keychains -d user | sed -E 's/^[[:space:]]*"(.*)"[[:space:]]*$/\1/'; }
LIST="$(search_list)" || { echo "Couldn't read the keychain search list." >&2; exit 1; }
ADDED=0
restore() {
  if [[ $ADDED == 1 ]]; then
    local current=() line
    while IFS= read -r line; do [[ -n "$line" && "$line" != "$KEYCHAIN" ]] && current+=("$line"); done < <(search_list)
    security list-keychains -d user -s "${current[@]}" || echo "Warning: remove $KEYCHAIN from the keychain search list by hand." >&2
  fi
  security lock-keychain "$KEYCHAIN" 2>/dev/null || true
}
trap restore EXIT

pass="$(security find-generic-password -a goshinyapp -s "Flusso – build keychain password" -w "$LOGIN")"
printf 'unlock-keychain -p %s "%s"\n' "$pass" "$KEYCHAIN" | security -i >/dev/null
unset pass
if ! grep -qxF "$KEYCHAIN" <<< "$LIST"; then
  entries=()
  while IFS= read -r line; do [[ -n "$line" ]] && entries+=("$line"); done <<< "$LIST"
  security list-keychains -d user -s "${entries[@]}" "$KEYCHAIN"
  ADDED=1
fi

profile() { python3 -c "import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])" "$PROFILES" "$1"; }
cat > "$OUT.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>app-store-connect</string>
    <key>destination</key><string>upload</string>
    <key>teamID</key><string>884UZN5CH3</string>
    <key>signingStyle</key><string>manual</string>
    <key>signingCertificate</key><string>$IDENTITY</string>
    <key>provisioningProfiles</key>
    <dict>
        <key>dev.igol.flusso</key><string>$(profile dev.igol.flusso)</string>
        <key>dev.igol.flusso.keyboard</key><string>$(profile dev.igol.flusso.keyboard)</string>
        <key>dev.igol.flusso.widgets</key><string>$(profile dev.igol.flusso.widgets)</string>
    </dict>
    <key>uploadSymbols</key><true/>
    <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF

rm -rf "$OUT"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT.plist" -exportPath "$OUT" \
  -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
