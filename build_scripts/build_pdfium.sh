#!/bin/bash
set -eu

################################################################################
# build_pdfium.sh
#
# This script builds PDFium for multiple platforms using depot_tools, GN, and Ninja.
# It uses the directory "pdfium_build_gdal_3_10" (which contains GN args files and
# depot_tools) and expects the PDFium checkout to be in:
#    ${BASE_DIR}/pdfium_build_gdal_3_10/pdfium
#
# Platforms built:
#   - ios_device   (for iOS devices)
#   - ios_sim_arm64 (for iOS Simulator, arm64)
#   - ios_sim_x86_64 (for iOS Simulator, x86_64)
#   - macos        (for macOS)
#
# For each platform, the script:
#   1. Creates an output directory (e.g. pdfium/output/Release_ios_device).
#   2. Copies the corresponding GN args file (from pdfium_build_gdal_3_10) into the
#      output directory and patches it if necessary.
#   3. Runs "gn gen" and then "ninja -C <output> pdfium" to build PDFium.
#   4. Installs the static library (libpdfium.a) and copies PDFium’s required public
#      header directories into a dedicated install folder:
#         ${BUILD_DIR}/pdfium_install/<platform>
#
# The header-copy step uses two lists (one for required directories and one for
# Abseil headers) so that only PDFium-specific headers are installed.
#
# Finally, it combines the two iOS Simulator builds into one fat library and creates
# an XCFramework from the ios_device, iOS Simulator, and macos builds.
#
# Usage:
#   ./build_pdfium.sh [clean]
#
# If "clean" is passed, previous build directories are removed.
################################################################################

BASE_DIR="$(pwd)"
PDFIUM_BUILD_ROOT="${BASE_DIR}/pdfium_build_gdal_3_10"
PDFIUM_SRC="${PDFIUM_BUILD_ROOT}/pdfium"
BUILD_DIR="${BASE_DIR}/build"
MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi
echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Setup depot_tools.
DEPOT_TOOLS_DIR="${PDFIUM_BUILD_ROOT}/depot_tools"
if [ ! -d "$DEPOT_TOOLS_DIR" ]; then
  echo "Cloning depot_tools..."
  git clone https://chromium.googlesource.com/chromium/tools/depot_tools.git "$DEPOT_TOOLS_DIR"
else
  echo "Updating depot_tools..."
  (cd "$DEPOT_TOOLS_DIR" && git checkout main && git pull)
fi
export PATH="$DEPOT_TOOLS_DIR:$PATH"
export DEPOT_TOOLS_UPDATE=0

# Ensure PDFium is correctly checked out.
if [ ! -d "$PDFIUM_SRC/.git" ]; then
  echo "Error: PDFium is not checked out correctly in $PDFIUM_SRC"
  exit 1
fi

# Configure gclient if necessary.
if [ ! -f "$PDFIUM_SRC/.gclient" ]; then
  echo "Configuring gclient for PDFium..."
  (cd "$PDFIUM_SRC" && gclient config --unmanaged https://pdfium.googlesource.com/pdfium.git) || { echo "gclient config failed"; exit 1; }
fi

(cd "$PDFIUM_SRC" && gclient sync) || { echo "gclient sync failed"; exit 1; }

# Define platform entries as colon-separated pairs: "platform:GN_args_file"
pdfium_platforms=(
  "ios_device:${PDFIUM_BUILD_ROOT}/args_release_ios_device.gn"
  "ios_sim_arm64:${PDFIUM_BUILD_ROOT}/args_release_ios_sim_arm64.gn"
  "ios_sim_x86_64:${PDFIUM_BUILD_ROOT}/args_release_ios_sim_x86_64.gn"
  "macos:${PDFIUM_BUILD_ROOT}/args_release_mac.gn"
)

# Define a dedicated install root for PDFium.
PDFIUM_INSTALL_ROOT="${BUILD_DIR}/pdfium_install"
rm -rf "$PDFIUM_INSTALL_ROOT"
mkdir -p "$PDFIUM_INSTALL_ROOT"

# Loop over each platform.
for entry in "${pdfium_platforms[@]}"; do
  platform="${entry%%:*}"
  ARGS_FILE="${entry#*:}"
  PLATFORM_BUILD_DIR="${PDFIUM_SRC}/output/Release_$platform"
  echo "Building PDFium for $platform..."
  rm -rf "$PLATFORM_BUILD_DIR"
  mkdir -p "$PLATFORM_BUILD_DIR"
  
  # Copy the GN args file.
  cp "$ARGS_FILE" "$PLATFORM_BUILD_DIR/args.gn"
  
  if [[ $platform == "ios_device" ]]; then
    sed -i.bak '1i\
ios_automatically_manage_certs = false
' "$PLATFORM_BUILD_DIR/args.gn"
  fi
  
  if [[ $platform == ios_* ]]; then
    echo 'if (!defined(cflags_cc)) { cflags_cc = [] }' >> "$PLATFORM_BUILD_DIR/args.gn"
    echo 'cflags_cc += [ "-include", "'"$PDFIUM_SRC/no_wordexp.h"'" ]' >> "$PLATFORM_BUILD_DIR/args.gn"
  fi
  
  echo "DEBUG: Contents of args.gn for $platform:"
  cat "$PLATFORM_BUILD_DIR/args.gn"
  
  (cd "$PDFIUM_SRC" && gn gen "$PLATFORM_BUILD_DIR" --verbosity=2) || { echo "gn gen failed for $platform"; exit 1; }
  ninja -C "$PLATFORM_BUILD_DIR" pdfium || { echo "ninja build failed for $platform"; exit 1; }
  
  # Install into a dedicated directory for this platform.
  PLATFORM_INSTALL_DIR="${PDFIUM_INSTALL_ROOT}/$platform"
  mkdir -p "$PLATFORM_INSTALL_DIR/lib" "$PLATFORM_INSTALL_DIR/include"
  cp "$PLATFORM_BUILD_DIR/obj/libpdfium.a" "$PLATFORM_INSTALL_DIR/lib/"
  
  # Additionally, copy extra header directories that are part of PDFium.
  required_dirs=(
    "public"
    "build"
    "constants"
    "fpdfsdk"
    "core/fxge"
    "core/fxge/agg"
    "core/fxge/dib"
    "core/fpdfdoc"
    "core/fpdfapi/parser"
    "core/fpdfapi/page"
    "core/fpdfapi/render"
    "core/fxcrt"
    "third_party/agg23"
    "core/fxcrt/numerics"
  )
  abseil_dirs=(
    "third_party/abseil-cpp/absl/types"
    "third_party/abseil-cpp/absl/base"
    "third_party/abseil-cpp/absl/base/internal"
    "third_party/abseil-cpp/absl/meta"
    "third_party/abseil-cpp/absl/memory"
    "third_party/abseil-cpp/absl/types/internal"
    "third_party/abseil-cpp/absl/utility"
  )
  
  dest_base="${PLATFORM_INSTALL_DIR}/include"
  mkdir -p "$dest_base"
  
  for subdir in "${required_dirs[@]}"; do
    if [ -d "$PDFIUM_SRC/$subdir" ]; then
      echo "Copying headers from $PDFIUM_SRC/$subdir to $dest_base/$subdir..."
      mkdir -p "$dest_base/$subdir"
      rsync -av --include='*/' --include='*.h' --exclude='*' "$PDFIUM_SRC/$subdir/" "$dest_base/$subdir/"
    else
      echo "Directory $PDFIUM_SRC/$subdir does not exist; skipping."
    fi
  done
  
  for subdir in "${abseil_dirs[@]}"; do
    if [ -d "$PDFIUM_SRC/$subdir" ]; then
      echo "Copying Abseil headers from $PDFIUM_SRC/$subdir to $dest_base/$subdir..."
      mkdir -p "$dest_base/$subdir"
      rsync -av --include='*/' --include='*.h' --exclude='*' "$PDFIUM_SRC/$subdir/" "$dest_base/$subdir/"
    else
      echo "Directory $PDFIUM_SRC/$subdir does not exist; skipping."
    fi
  done
  
  echo "PDFium for $platform built and installed."
done

# Combine iOS Simulator builds into a fat library.
SIM_COMBINED_DIR="${PDFIUM_INSTALL_ROOT}/ios_sim"
mkdir -p "$SIM_COMBINED_DIR/lib" "$SIM_COMBINED_DIR/include"
if [ -f "${PDFIUM_INSTALL_ROOT}/ios_sim_arm64/lib/libpdfium.a" ] && [ -f "${PDFIUM_INSTALL_ROOT}/ios_sim_x86_64/lib/libpdfium.a" ]; then
  lipo -create -output "${SIM_COMBINED_DIR}/lib/libpdfium.a" "${PDFIUM_INSTALL_ROOT}/ios_sim_arm64/lib/libpdfium.a" "${PDFIUM_INSTALL_ROOT}/ios_sim_x86_64/lib/libpdfium.a"
  cp -R "${PDFIUM_INSTALL_ROOT}/ios_sim_arm64/include/" "${SIM_COMBINED_DIR}/include/"
else
  echo "Warning: One or both iOS Simulator builds not found."
fi

# Create the final XCFramework.
XCFRAMEWORK_OUTPUT="${BUILD_DIR}/pdfium.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for PDFium at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "${PDFIUM_INSTALL_ROOT}/ios_device/lib/libpdfium.a" -headers "${PDFIUM_INSTALL_ROOT}/ios_device/include" \
  -library "${SIM_COMBINED_DIR}/lib/libpdfium.a" -headers "${SIM_COMBINED_DIR}/include" \
  -library "${PDFIUM_INSTALL_ROOT}/macos/lib/libpdfium.a" -headers "${PDFIUM_INSTALL_ROOT}/macos/include" \
  -output "$XCFRAMEWORK_OUTPUT"

if [ $? -eq 0 ]; then
  echo "PDFium XCFramework created successfully at $XCFRAMEWORK_OUTPUT"
else
  echo "Failed to create PDFium XCFramework"
  exit 1
fi
