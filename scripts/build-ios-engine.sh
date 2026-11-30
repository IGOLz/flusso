#!/usr/bin/env bash
# Builds transcribe.cpp (Vendor/transcribe.cpp, MIT) for the iOS app as a
# DYNAMIC xcframework: build/ios-engine/CTranscribe.xcframework
#
#   ios-device  arm64, Metal (shaders embedded in the dylib), CPU kernels
#               with dotprod/fp16 (every iPhone that runs iOS 26 has A13+)
#   ios-sim     arm64 CPU only (set IOS_ENGINE_SIM_ARCHS="arm64 x86_64" for
#               Intel Macs)
#
# Adapted from Vendor/transcribe.cpp/scripts/ci/build_xcframework.sh; read its
# header for why the framework is dynamic (ggml-metal's Objective-C and
# libdispatch metadata must be realized inside one dylib image). Everything is
# built under build/, nothing is written inside the submodule.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/Vendor/transcribe.cpp"
WORK="$ROOT/build/ios-engine-cmake"
OUT="$ROOT/build/ios-engine"
XCFRAMEWORK="$OUT/CTranscribe.xcframework"
NAME="CTranscribe"
IOS_MIN="${IOS_MIN:-26.0}"
SIM_ARCHS="${IOS_ENGINE_SIM_ARCHS:-arm64}"
ARM_ARCH="armv8.4-a+dotprod+fp16"

if [[ ! -f "$SRC/CMakeLists.txt" ]]; then
  git -C "$ROOT" submodule update --init --recursive
fi

log() { printf '\n=== %s ===\n' "$*" >&2; }

# build_arch <dir> <sdk> <arch> <metal ON|OFF>
build_arch() {
  local dir="$1" sdk="$2" arch="$3" metal="$4"
  local extra=()
  if [[ "$metal" == ON ]]; then
    extra+=(-DTRANSCRIBE_METAL=ON -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON)
  else
    extra+=(-DTRANSCRIBE_METAL=OFF -DGGML_METAL=OFF)
  fi
  if [[ "$arch" == arm64 ]]; then
    extra+=(-DGGML_CPU_ARM_ARCH="$ARM_ARCH")
  fi
  log "configure $sdk/$arch (metal=$metal)"
  cmake -S "$SRC" -B "$dir" -G Ninja \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_SYSROOT="$sdk" \
    -DCMAKE_OSX_ARCHITECTURES="$arch" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$IOS_MIN" \
    -DTRANSCRIBE_BUILD_SHARED=OFF \
    -DTRANSCRIBE_BUILD_TESTS=OFF \
    -DTRANSCRIBE_BUILD_EXAMPLES=OFF \
    -DTRANSCRIBE_BUILD_TOOLS=OFF \
    -DTRANSCRIBE_INSTALL=OFF \
    -DTRANSCRIBE_USE_OPENMP=OFF \
    -DGGML_OPENMP=OFF \
    -DGGML_NATIVE=OFF \
    "${extra[@]}" >/dev/null
  log "build $sdk/$arch"
  cmake --build "$dir" --target transcribe --config Release --parallel
}

# link_dylib <dir> <sdk> <arch> <min flag> <out>
# force_load every archive so same-basename objects and the embedded metallib
# all land in the image.
link_dylib() {
  local dir="$1" sdk="$2" arch="$3" min_flag="$4" out="$5"
  local force=() a
  while IFS= read -r a; do
    [[ -n "$a" ]] && force+=(-Wl,-force_load,"$a")
  done < <(find "$dir" \( -name 'libtranscribe.a' -o -name 'libggml*.a' \) | sort)
  log "link $sdk/$arch"
  xcrun -sdk "$sdk" clang++ -dynamiclib \
    -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" \
    -arch "$arch" "$min_flag" \
    "${force[@]}" \
    -framework Foundation -framework Metal -framework MetalKit -framework Accelerate \
    -install_name "@rpath/$NAME.framework/$NAME" \
    -Wl,-dead_strip \
    -o "$out"
  # Strip local symbols: smaller binary, nothing public lost.
  xcrun strip -x "$out"
}

# assemble <framework dir> <platform: iPhoneOS|iPhoneSimulator> <dylib>
assemble() {
  local fw="$1" platform="$2" dylib="$3"
  local lower; lower="$(echo "$platform" | tr '[:upper:]' '[:lower:]')"
  rm -rf "$fw"
  mkdir -p "$fw/Headers" "$fw/Modules"
  cp "$dylib" "$fw/$NAME"
  # Flatten the public headers (a framework's Headers dir has no
  # subdirectory include path) and fix their cross-includes in the copies.
  cp "$SRC/include/transcribe.h" "$fw/Headers/"
  cp "$SRC/include/transcribe/"*.h "$fw/Headers/"
  /usr/bin/sed -i '' 's|#include "transcribe/|#include "|g' "$fw/Headers/"*.h
  {
    echo "framework module $NAME {"
    for h in "$fw/Headers/"*.h; do echo "    header \"$(basename "$h")\""; done
    cat <<EOF

    link "c++"
    link framework "Accelerate"
    link framework "Metal"
    link framework "Foundation"

    export *
}
EOF
  } > "$fw/Modules/module.modulemap"
  cat > "$fw/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$NAME</string>
    <key>CFBundleIdentifier</key>
    <string>dev.igol.flusso.ctranscribe</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$NAME</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>$IOS_MIN</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>$platform</string>
    </array>
    <key>UIDeviceFamily</key>
    <array>
        <integer>1</integer>
    </array>
    <key>DTPlatformName</key>
    <string>$lower</string>
</dict>
</plist>
EOF
  write_privacy_manifest "$fw/PrivacyInfo.xcprivacy"
  # The app re-signs it on Embed & Sign.
  codesign --force --sign - --timestamp=none "$fw" >/dev/null 2>&1 || true
}

# The engine calls fstat() (and std::filesystem status) on the model file
# the app gives it, inside the app container: a "file timestamp" required-
# reason API (C617.1). No tracking, no collected data.
write_privacy_manifest() {
  cat > "$1" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>NSPrivacyTracking</key>
    <false/>
    <key>NSPrivacyTrackingDomains</key>
    <array/>
    <key>NSPrivacyCollectedDataTypes</key>
    <array/>
    <key>NSPrivacyAccessedAPITypes</key>
    <array>
        <dict>
            <key>NSPrivacyAccessedAPIType</key>
            <string>NSPrivacyAccessedAPICategoryFileTimestamp</string>
            <key>NSPrivacyAccessedAPITypeReasons</key>
            <array>
                <string>C617.1</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST
}

rm -rf "$WORK" "$XCFRAMEWORK"
mkdir -p "$WORK" "$OUT"

# Device: arm64 with Metal.
build_arch "$WORK/device-arm64" iphoneos arm64 ON
link_dylib "$WORK/device-arm64" iphoneos arm64 "-mios-version-min=$IOS_MIN" "$WORK/device.dylib"
assemble "$WORK/fw-device/$NAME.framework" iPhoneOS "$WORK/device.dylib"

# Simulator: CPU only.
sim_dylibs=()
for arch in $SIM_ARCHS; do
  build_arch "$WORK/sim-$arch" iphonesimulator "$arch" OFF
  link_dylib "$WORK/sim-$arch" iphonesimulator "$arch" "-mios-simulator-version-min=$IOS_MIN" "$WORK/sim-$arch.dylib"
  sim_dylibs+=("$WORK/sim-$arch.dylib")
done
lipo -create "${sim_dylibs[@]}" -output "$WORK/sim.dylib"
assemble "$WORK/fw-sim/$NAME.framework" iPhoneSimulator "$WORK/sim.dylib"

log "create xcframework"
xcodebuild -create-xcframework \
  -framework "$WORK/fw-device/$NAME.framework" \
  -framework "$WORK/fw-sim/$NAME.framework" \
  -output "$XCFRAMEWORK" >/dev/null

if [[ -n "$(git -C "$SRC" status --porcelain)" ]]; then
  echo "warning: the transcribe.cpp submodule has local changes" >&2
fi
echo "Built $XCFRAMEWORK"
for f in "$XCFRAMEWORK"/*/"$NAME.framework/$NAME"; do
  echo "  ${f#"$XCFRAMEWORK"/}: $(lipo -archs "$f"), $(du -h "$f" | cut -f1)"
done
