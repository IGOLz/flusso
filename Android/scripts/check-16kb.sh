#!/usr/bin/env bash
# Checks that an APK or AAB is ready for 16 KB memory pages (a Google Play
# requirement for apps with native code): every arm64 .so has LOAD segments
# aligned to at least 16 KB, and (APK) uncompressed libraries are 16 KB
# aligned in the zip.
# Usage: scripts/check-16kb.sh app/build/outputs/bundle/release/app-release.aab
set -euo pipefail

FILE="${1:?usage: check-16kb.sh <apk|aab>}"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
READELF="$(ls -d "$SDK"/ndk/*/toolchains/llvm/prebuilt/*/bin/llvm-readelf | tail -1)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

unzip -q "$FILE" '*.so' -d "$TMP"
status=0
while IFS= read -r so; do
  # Smallest alignment among the LOAD segments, e.g. 0x4000.
  min=$("$READELF" -lW "$so" | awk '$1=="LOAD" {print $NF}' | sort -u | head -1)
  if (( min >= 16384 )); then
    echo "ok    $(basename "$so")  align $min"
  else
    echo "FAIL  $(basename "$so")  align $min"
    status=1
  fi
done < <(find "$TMP" -path '*arm64-v8a*' -name '*.so')

if [[ "$FILE" == *.apk ]]; then
  ZIPALIGN="$(ls -d "$SDK"/build-tools/*/zipalign | tail -1)"
  if "$ZIPALIGN" -c -P 16 -v 4 "$FILE" > /dev/null; then
    echo "ok    zip alignment (16 KB)"
  else
    echo "FAIL  zip alignment"
    status=1
  fi
fi
exit $status
