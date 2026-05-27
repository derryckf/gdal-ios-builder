#!/bin/bash
set -eu

################################################################################
# build_libtiff.sh
#
# This script builds libtiff for multiple platforms using CMake.
# It disables tools, tests, contrib, and docs.
#
# It builds libtiff for each architecture:
#   - iOS device (iphoneos_arm64)
#   - iOS Simulator (iphonesimulator_x86_64 and iphonesimulator_arm64)
#   - macOS (macos_x86_64 and macos_arm64)
#
# For iOS targets, it uses the iOS toolchain.
# For macOS targets, it sets different deployment targets to generate distinct
# LC_BUILD_VERSION data.
#
# Each platform is installed into its own subdirectory:
#   ${BUILD_DIR}/libtiff_install/<platform>
#
# After building the thin libraries, it creates:
#   - A fat library for iOS Simulator by combining the thin libraries.
#   - A fat library for macOS by combining macos_x86_64 and macos_arm64 builds.
#
# Finally, it creates an XCFramework from:
#   - the iOS device thin library,
#   - the iOS Simulator fat library, and
#   - the macOS fat library.
#
# Usage:
#   ./build_libtiff.sh [clean]
#
# If "clean" is passed as an argument, previous build directories and outputs
# are removed.
################################################################################

# Use current working directory as the base.
BASE_DIR="$(pwd)"
BUILD_DIR="$BASE_DIR/build"

# Default mode is build only.
MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi

echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Source directory for libtiff.
LIBTIFF_SRC="$BASE_DIR/libtiff"

# iOS CMake toolchain file (for iOS builds).
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"

# Define platforms (each element: "platform_key:OS").
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# Define the base install directory for libtiff.
INSTALL_ROOT="$BUILD_DIR/libtiff_install"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning libtiff install directory: $INSTALL_ROOT"
  rm -rf "$INSTALL_ROOT"
fi
mkdir -p "$INSTALL_ROOT"

# libtiff build output base directory.
LIBTIFF_BUILD_DIR="$BUILD_DIR/libtiff"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning libtiff build directory: $LIBTIFF_BUILD_DIR"
  rm -rf "$LIBTIFF_BUILD_DIR"
fi
mkdir -p "$LIBTIFF_BUILD_DIR"

# Build libtiff for each platform slice.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  # Select SDK and set sysroot.
  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
  fi

  # Set extra arguments: architecture, sysroot, and deployment target for macOS.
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

  # For iOS targets, add the toolchain file.
  TOOLCHAIN_ARGS=""
  if [[ $key == iphoneos* ]] || [[ $key == iphonesimulator* ]]; then
    TOOLCHAIN_ARGS="-DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN"
  fi

  # Set a unique installation prefix for this platform.
  PREFIX="$INSTALL_ROOT/$key"
  # Also set a unique build subdirectory.
  BUILD_SUBDIR="$LIBTIFF_BUILD_DIR/build_${OS}"
  
  echo "Building libtiff for $key ($OS) in $BUILD_SUBDIR..."
  echo "  SDK: $SDKPATH"
  echo "  Installation prefix: $PREFIX"
  echo "  Extra args: $EXTRA_ARGS"
  echo "  Toolchain args: $TOOLCHAIN_ARGS"

  mkdir -p "$BUILD_SUBDIR"
  cd "$BUILD_SUBDIR"
  
  if [ "$MODE" = "build_with_clean" ]; then
    echo "Cleaning build directory: $(pwd)"
    rm -rf *
  fi
  
  # Configure libtiff using CMake.
  cmake -G "Unix Makefiles" \
    $TOOLCHAIN_ARGS \
    -DPLATFORM="$OS" \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    $EXTRA_ARGS \
    -DBUILD_SHARED_LIBS=OFF \
    -Dzlib=FALSE\
    -Dlibdeflate=FALSE\
    -Djpeg=FALSE\
    -Djbig=FALSE\
    -Dlzma=FALSE\
    -Dlerc=FALSE\
    -Dwebp=FALSE\
    -Dzstd=FALSE\
    -Dtiff-tools=NO \
    -Dtiff-tests=NO \
    -Dtiff-contrib=NO \
    -Dtiff-docs=NO \
    "$LIBTIFF_SRC"
  
  cmake --build .
  cmake --build . --target install
  
  cd "$BASE_DIR"
done

################################################################################
# Create fat library for iOS Simulator by combining its two thin libraries.
################################################################################

create_fat_lib() {
  local lib1="$1"
  local lib2="$2"
  local fat_lib="$3"
  echo "Creating fat library $fat_lib from $lib1 and $lib2..."
  lipo -create -output "$fat_lib" "$lib1" "$lib2"
}

SIM_LIB_DIR="$BUILD_DIR/iphonesimulator/lib"
mkdir -p "$SIM_LIB_DIR"
SIM_LIB="$SIM_LIB_DIR/libtiff.a"
SIM_LIB_1="$INSTALL_ROOT/iphonesimulator_x86_64/lib/libtiff.a"
SIM_LIB_2="$INSTALL_ROOT/iphonesimulator_arm64/lib/libtiff.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  create_fat_lib "$SIM_LIB_1" "$SIM_LIB_2" "$SIM_LIB"
else
  echo "Warning: One or both iOS Simulator libtiff libraries not found."
fi

################################################################################
# Create fat library for macOS by combining macos_x86_64 and macos_arm64.
# (We assume the distinct deployment targets cause different LC_BUILD_VERSION info.)
################################################################################

MAC_LIB_DIR="$BUILD_DIR/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_FAT_LIB="$MAC_LIB_DIR/libtiff.a"

MAC_LIB_1="$INSTALL_ROOT/macos_x86_64/lib/libtiff.a"
MAC_LIB_2="$INSTALL_ROOT/macos_arm64/lib/libtiff.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS libtiff from:"
  lipo -info "$MAC_LIB_1"
  lipo -info "$MAC_LIB_2"
  lipo -create -output "$MAC_FAT_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS libtiff libraries not found."
fi

################################################################################
# For iOS device, expect a single thin library.
################################################################################

IPHONE_LIB="$INSTALL_ROOT/iphoneos_arm64/lib/libtiff.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iOS device libtiff library not found."
  exit 1
fi

################################################################################
# Create the XCFramework.
################################################################################

XCFRAMEWORK_OUTPUT="${BUILD_DIR}/libtiff.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for libtiff at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "${INSTALL_ROOT}/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "${INSTALL_ROOT}/iphonesimulator_x86_64/include" \
  -library "$MAC_FAT_LIB" -headers "${INSTALL_ROOT}/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "libtiff XCFramework created at $XCFRAMEWORK_OUTPUT"
