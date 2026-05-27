#!/bin/bash
set -eu

################################################################################
# build_libjpeg.sh
#
# This script builds libjpeg-turbo for multiple platforms, creates fat libraries
# for platforms with multiple architecture slices (iOS Simulator and macOS),
# and packages them into an independent XCFramework.
#
# Each platform is installed into its own dedicated install directory:
#    ${BUILD_DIR}/libjpeg_install/<platform>
#
# Usage:
#   ./build_libjpeg.sh [clean]
#
# If "clean" is passed as an argument, previous build directories and outputs
# are removed before building.
################################################################################

# Set the current working directory as the base directory.
BASE_DIR="$(pwd)"
BUILD_DIR="$BASE_DIR/build"

# Default mode: build only.
MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi

echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Set the path to the iOS CMake toolchain.
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"

# Define platforms (each element: "platform_key:OS").
# These represent individual architecture slices.
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# Source directory for libjpeg-turbo.
LIBJPEG_SRC="$BASE_DIR/libjpeg-turbo"

# Build output directory for libjpeg-turbo.
LIBJPEG_BUILD_DIR="$BUILD_DIR/libjpeg-turbo"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning libjpeg-turbo build directory: $LIBJPEG_BUILD_DIR"
  rm -rf "$LIBJPEG_BUILD_DIR"
fi
mkdir -p "$LIBJPEG_BUILD_DIR"

# Dedicated install root for libjpeg-turbo.
LIBJPEG_INSTALL_ROOT="$BUILD_DIR/libjpeg_install"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning libjpeg-turbo install directory: $LIBJPEG_INSTALL_ROOT"
  rm -rf "$LIBJPEG_INSTALL_ROOT"
fi
mkdir -p "$LIBJPEG_INSTALL_ROOT"

echo "LIBJPEG_SRC: $LIBJPEG_SRC"
echo "LIBJPEG_BUILD_DIR: $LIBJPEG_BUILD_DIR"
echo "LIBJPEG_INSTALL_ROOT: $LIBJPEG_INSTALL_ROOT"

# Loop over each platform and build.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
    IOS_PLATFORM="iphoneos"
    DEPLOYMENT_TARGET="13.0"
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
    IOS_PLATFORM="iphonesimulator"
    DEPLOYMENT_TARGET="13.0"
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
    IOS_PLATFORM=""  # Not used for macOS.
    DEPLOYMENT_TARGET=""
  fi

  # Set the installation prefix for this platform.
  PREFIX="$LIBJPEG_INSTALL_ROOT/$key"
  # Set the build subdirectory.
  BUILD_SUBDIR="$LIBJPEG_BUILD_DIR/$OS"

  echo "Building libjpeg-turbo for $key ($OS) in $BUILD_SUBDIR..."
  echo "  SDK: $SDKPATH"
  echo "  IOS_PLATFORM: $IOS_PLATFORM"
  echo "  DEPLOYMENT_TARGET: $DEPLOYMENT_TARGET"
  echo "  Installation prefix: $PREFIX"

  mkdir -p "$BUILD_SUBDIR"
  cd "$BUILD_SUBDIR"

  if [ "$MODE" = "build_with_clean" ]; then
    echo "Cleaning build directory: $(pwd)"
    rm -rf *
  fi

  # Configure the build with CMake.
  cmake -G "Unix Makefiles" \
    -DPLATFORM="$OS" \
    -DIOS_PLATFORM="$IOS_PLATFORM" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
    -DENABLE_NEON=ON \
    -DCMAKE_TOOLCHAIN_FILE="$CMTOOLCHAIN" \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DENABLE_SHARED=OFF \
    -DENABLE_STATIC=ON \
    -DTEST_LIBTYPES=none \
    "$LIBJPEG_SRC"

  cmake --build .
  cmake --build . --target install

  cd "$BASE_DIR"
done

################################################################################
# Create fat libraries for libjpeg.
################################################################################

# For iOS Simulator: combine iphonesimulator_x86_64 and iphonesimulator_arm64.
SIM_LIB_DIR="$BUILD_DIR/iphonesimulator/lib"
mkdir -p "$SIM_LIB_DIR"
SIM_LIB="$SIM_LIB_DIR/libjpeg.a"
SIM_LIB_1="$LIBJPEG_INSTALL_ROOT/iphonesimulator_x86_64/lib/libjpeg.a"
SIM_LIB_2="$LIBJPEG_INSTALL_ROOT/iphonesimulator_arm64/lib/libjpeg.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  echo "Creating fat library for iOS Simulator..."
  lipo -create -output "$SIM_LIB" "$SIM_LIB_1" "$SIM_LIB_2"
else
  echo "Warning: One or both simulator libraries not found for libjpeg."
fi

# For macOS: combine macos_x86_64 and macos_arm64.
MAC_LIB_DIR="$BUILD_DIR/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_LIB="$MAC_LIB_DIR/libjpeg.a"
MAC_LIB_1="$LIBJPEG_INSTALL_ROOT/macos_x86_64/lib/libjpeg.a"
MAC_LIB_2="$LIBJPEG_INSTALL_ROOT/macos_arm64/lib/libjpeg.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS..."
  lipo -create -output "$MAC_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS libraries not found for libjpeg."
fi

# For iOS device, we expect a single thin library.
IPHONE_LIB="$LIBJPEG_INSTALL_ROOT/iphoneos_arm64/lib/libjpeg.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iPhoneOS libjpeg not found."
  exit 1
fi

################################################################################
# Create the XCFramework for libjpeg.
################################################################################

XCFRAMEWORK_OUTPUT="$BUILD_DIR/libjpeg.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for libjpeg at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "$LIBJPEG_INSTALL_ROOT/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "$LIBJPEG_INSTALL_ROOT/iphonesimulator_x86_64/include" \
  -library "$MAC_LIB" -headers "$LIBJPEG_INSTALL_ROOT/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "libjpeg XCFramework created at $XCFRAMEWORK_OUTPUT"
