#!/bin/bash
set -eu

################################################################################
# build_geos.sh
#
# This script builds the GEOS library for multiple platforms using CMake,
# installs each platform’s build into a dedicated directory, creates fat
# libraries for iOS Simulator and macOS by combining their thin builds, and
# packages an XCFramework from the resulting libraries.
#
# Each platform is installed into:
#    ${BUILD_DIR}/geos_install/<platform>
#
# Platforms built:
#   - iOS device:       iphoneos_arm64
#   - iOS Simulator:    iphonesimulator_x86_64 and iphonesimulator_arm64
#   - macOS:            macos_x86_64 and macos_arm64
#
# Usage:
#   ./build_geos.sh [clean]
#
# If "clean" is passed, previous build directories are removed.
################################################################################

# Set base, build, and GEOS source directories.
BASE_DIR="$(pwd)"
BUILD_DIR="${BASE_DIR}/build"
GEOS_SRC="${BASE_DIR}/geos"

MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi
echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Define the iOS toolchain.
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"

# Define platforms as colon-separated pairs: "platform_key:OS_label"
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# Define a dedicated build directory for GEOS and a dedicated install root.
GEOS_BUILD_DIR="${BUILD_DIR}/geos_build"
rm -rf "$GEOS_BUILD_DIR"
mkdir -p "$GEOS_BUILD_DIR"

GEOS_INSTALL_ROOT="${BUILD_DIR}/geos_install"
if [ "$MODE" = "build_with_clean" ]; then
  rm -rf "$GEOS_INSTALL_ROOT"
fi
mkdir -p "$GEOS_INSTALL_ROOT"

# Loop over each platform and build GEOS.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  # Determine the SDK.
  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
  fi

  # Set extra arguments: sysroot, architecture, and for macOS, deployment target.
  EXTRA_ARGS="-DCMAKE_OSX_SYSROOT=$SDKPATH"
  if [ "$key" = "iphonesimulator_x86_64" ]; then
    EXTRA_ARGS="$EXTRA_ARGS -DCMAKE_OSX_ARCHITECTURES=x86_64"
  elif [ "$key" = "iphonesimulator_arm64" ]; then
    EXTRA_ARGS="$EXTRA_ARGS -DCMAKE_OSX_ARCHITECTURES=arm64"
  elif [ "$key" = "macos_x86_64" ]; then
    EXTRA_ARGS="$EXTRA_ARGS -DCMAKE_OSX_ARCHITECTURES=x86_64 -DCMAKE_OSX_DEPLOYMENT_TARGET=10.15"
  elif [ "$key" = "macos_arm64" ]; then
    EXTRA_ARGS="$EXTRA_ARGS -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0"
  elif [ "$key" = "iphoneos_arm64" ]; then
    EXTRA_ARGS="$EXTRA_ARGS -DCMAKE_OSX_ARCHITECTURES=arm64"
  fi

  # For iOS targets, add the toolchain.
  TOOLCHAIN_ARGS=""
  if [[ $key == iphoneos* ]] || [[ $key == iphonesimulator* ]]; then
    TOOLCHAIN_ARGS="-DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN"
  fi

  # Determine PLATFORM_DEVICE.
  if [[ $key == iphoneos* ]]; then
    PLATFORM_DEVICE="ios-arm64"
  elif [[ $key == iphonesimulator* ]]; then
    PLATFORM_DEVICE="ios-arm64_x86_64-simulator"
  elif [[ $key == macos* ]]; then
    PLATFORM_DEVICE="macos-arm64_x86_64"
  else
    PLATFORM_DEVICE="unknown"
  fi
  echo "-- PLATFORM_DEVICE for $key is set to: $PLATFORM_DEVICE"

  # Set installation prefix for this platform.
  PLATFORM_INSTALL_DIR="${GEOS_INSTALL_ROOT}/$key"
  mkdir -p "$PLATFORM_INSTALL_DIR"

  # Set build subdirectory.
  BUILD_SUBDIR="${GEOS_BUILD_DIR}/build_${OS}"
  echo "Building GEOS for $key ($OS) in $BUILD_SUBDIR..."
  echo "  SDK: $SDKPATH"
  echo "  Installation prefix: $PLATFORM_INSTALL_DIR"
  echo "  Extra args: $EXTRA_ARGS"
  echo "  Toolchain args: $TOOLCHAIN_ARGS"

  mkdir -p "$BUILD_SUBDIR"
  cd "$BUILD_SUBDIR"

  if [ "$MODE" = "build_with_clean" ]; then
    rm -rf *
  fi

  # GEOS-specific configuration arguments.
  GEO_ARGS="-DBUILD_SHARED_LIBS=OFF -DBUILD_DOC=OFF -DBUILD_MAN=OFF"
  GEO_ARGS="$GEO_ARGS -DBUILD_DIR=${BUILD_DIR} -DPLATFORM_DEVICE=${PLATFORM_DEVICE}"

  cmake -G "Unix Makefiles" \
    $TOOLCHAIN_ARGS \
    -DPLATFORM="$OS" \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX="$PLATFORM_INSTALL_DIR" \
    $EXTRA_ARGS \
    $GEO_ARGS \
    "$GEOS_SRC"

  cmake --build .
  cmake --build . --target install

  cd "$BASE_DIR"
done

echo "GEOS build complete."

# =======================================================================
# Create fat libraries for iOS Simulator and macOS, then package XCFramework.
# =======================================================================

# Function to create a fat library.
create_fat_lib() {
  local lib1="$1"
  local lib2="$2"
  local fat_lib="$3"
  echo "Creating fat library $fat_lib from $lib1 and $lib2..."
  lipo -create -output "$fat_lib" "$lib1" "$lib2"
}

# Create fat library for iOS Simulator.
SIM_LIB_DIR="${BUILD_DIR}/iphonesimulator/lib"
mkdir -p "$SIM_LIB_DIR"
SIM_LIB="${SIM_LIB_DIR}/libgeos.a"
SIM_LIB_1="${GEOS_INSTALL_ROOT}/iphonesimulator_x86_64/lib/libgeos.a"
SIM_LIB_2="${GEOS_INSTALL_ROOT}/iphonesimulator_arm64/lib/libgeos.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  create_fat_lib "$SIM_LIB_1" "$SIM_LIB_2" "$SIM_LIB"
else
  echo "Warning: One or both iOS Simulator GEOS libraries not found."
fi

# Create fat library for macOS.
MAC_LIB_DIR="${BUILD_DIR}/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_FAT_LIB="${MAC_LIB_DIR}/libgeos.a"
MAC_LIB_1="${GEOS_INSTALL_ROOT}/macos_x86_64/lib/libgeos.a"
MAC_LIB_2="${GEOS_INSTALL_ROOT}/macos_arm64/lib/libgeos.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS GEOS from:"
  lipo -info "$MAC_LIB_1"
  lipo -info "$MAC_LIB_2"
  lipo -create -output "$MAC_FAT_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS GEOS libraries not found."
fi

# For iOS device, expect a single thin library.
IPHONE_LIB="${GEOS_INSTALL_ROOT}/iphoneos_arm64/lib/libgeos.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iOS device GEOS library not found."
  exit 1
fi

# Create the final XCFramework.
XCFRAMEWORK_OUTPUT="${BUILD_DIR}/geos.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for GEOS at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "${GEOS_INSTALL_ROOT}/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "${GEOS_INSTALL_ROOT}/iphonesimulator_x86_64/include" \
  -library "$MAC_FAT_LIB" -headers "${GEOS_INSTALL_ROOT}/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "GEOS XCFramework created at $XCFRAMEWORK_OUTPUT"
