#!/usr/bin/env bash
# One-time setup of Flusso's iOS distribution signing on this Mac, without GUI
# prompts (same pattern as Shiny's build keychain, but separate from it):
#   - ~/Library/Keychains/flusso-build.keychain-db with a random password,
#     stored only in the login Keychain item "Flusso – build keychain password"
#     (account goshinyapp);
#   - a private key imported there and an "Apple Distribution" certificate
#     issued for it through the App Store Connect API, codesign-only access;
#   - App Store provisioning profiles for the app, the keyboard and the widgets,
#     installed for Xcode; their UUIDs go to build/ios-profiles.json.
# Needs: . ~/.store-publishing/env.sh (ASC_* variables), python3 with PyJWT.
# Never prints secrets. Safe to run again: reuses the identity and any valid profile.
set -euo pipefail
set +x # never trace: the keychain password passes through this shell

KEYCHAIN="$HOME/Library/Keychains/flusso-build.keychain-db"
SERVICE="Flusso – build keychain password"
ACCOUNT="goshinyapp"
LOGIN="$HOME/Library/Keychains/login.keychain-db"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
WORK="$(mktemp -d)"

cleanup() {
  rm -rf "$WORK"
  [[ -f "$KEYCHAIN" ]] && security lock-keychain "$KEYCHAIN" 2>/dev/null || true
}
trap cleanup EXIT

# `security -i` reads commands on stdin: passwords never appear in `ps`.
# Arguments are quoted for its parser (paths here have no quotes or backslashes).
sec_stdin() { printf '%s\n' "$1" | security -i >/dev/null; }

if ! security find-generic-password -a "$ACCOUNT" -s "$SERVICE" "$LOGIN" >/dev/null 2>&1; then
  pass="$(openssl rand -hex 24)"
  sec_stdin "add-generic-password -a $ACCOUNT -s \"$SERVICE\" -w $pass \"$LOGIN\""
fi
pass="$(security find-generic-password -a "$ACCOUNT" -s "$SERVICE" -w "$LOGIN")"

[[ -f "$KEYCHAIN" ]] || sec_stdin "create-keychain -p $pass \"$KEYCHAIN\""
sec_stdin "unlock-keychain -p $pass \"$KEYCHAIN\""
security set-keychain-settings -lut 3600 "$KEYCHAIN"

if ! security find-identity -v -p codesigning "$KEYCHAIN" | grep -q "Apple Distribution"; then
  openssl genrsa -traditional -out "$WORK/key.pem" 2048 2>/dev/null || openssl genrsa -out "$WORK/key.pem" 2048 2>/dev/null
  openssl req -new -key "$WORK/key.pem" -subj "/CN=Flusso Distribution/O=GoShinyApp/C=IT" -out "$WORK/csr.pem" 2>/dev/null
  security import "$WORK/key.pem" -k "$KEYCHAIN" -t priv -f openssl -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  python3 "$HERE/ios-signing-asc.py" certificate "$WORK/csr.pem" "$WORK/dist.cer"
  security import "$WORK/dist.cer" -k "$KEYCHAIN" >/dev/null
fi
# Also on reruns: codesign must use the key without a prompt.
sec_stdin "set-key-partition-list -S apple-tool:,apple:,codesign: -s -k $pass \"$KEYCHAIN\""
unset pass

# The one valid distribution identity: its SHA-1 drives profiles and export.
IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | awk '/Apple Distribution/ {print $2; exit}')"
[[ -n "$IDENTITY" ]] || { echo "No valid Apple Distribution identity in $KEYCHAIN" >&2; exit 1; }
security find-certificate -a -Z -p "$KEYCHAIN" > "$WORK/certs.txt"
python3 "$HERE/ios-signing-asc.py" profiles "$IDENTITY" "$WORK/certs.txt" "$ROOT/build/ios-profiles.json"
echo "Flusso iOS signing ready (identity $IDENTITY, keychain locked again)."
