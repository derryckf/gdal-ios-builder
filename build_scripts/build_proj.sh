#!/bin/bash
set -eu

################################################################################
# build_proj.sh
#
# This script builds the PROJ library for multiple platforms (iOS device,
# iOS Simulator, and macOS) using CMake with proper SDK/sysroot settings.
#
# It installs each platform’s build into its own dedicated directory:
#    ${BUILD_DIR}/proj_install/<platform>
#
# PROJ depends on SQLite and dummy; this script assumes that SQLite has been
# built and installed in:
#    ${BUILD_DIR}/sqlite_install/<platform>
#
# Usage:
#   ./build_proj.sh [clean]
#
# If "clean" is passed, previous build directories and outputs are removed.
################################################################################

# Set base directory, build directory, and PROJ source directory.
BASE_DIR="$(pwd)"
BUILD_DIR="${BASE_DIR}/build"
PROJ_SRC="${BASE_DIR}/proj"

MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi
echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Define a separate build directory for PROJ.
PROJ_BUILD_DIR="${BUILD_DIR}/proj_build"
rm -rf "$PROJ_BUILD_DIR"
mkdir -p "$PROJ_BUILD_DIR"

# Define a separate install root for PROJ.
PROJ_INSTALL_ROOT="${BUILD_DIR}/proj_install"
if [ "$MODE" = "build_with_clean" ]; then
  rm -rf "$PROJ_INSTALL_ROOT"
fi
mkdir -p "$PROJ_INSTALL_ROOT"

# Define platforms (each element: "platform_key:OS_label").
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# Define the iOS toolchain.
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"

# Loop over each platform.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  # Determine SDK.
  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
  fi

  # Set extra arguments: sysroot, architecture and for macOS, deployment target.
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

  # Define PROJ install directory for this platform.
  PLATFORM_INSTALL_DIR="${PROJ_INSTALL_ROOT}/$key"
  mkdir -p "$PLATFORM_INSTALL_DIR"
  # Define build subdirectory for PROJ.
  BUILD_SUBDIR="${PROJ_BUILD_DIR}/build_${OS}"

  echo "Building PROJ for $key ($OS) in $BUILD_SUBDIR..."
  echo "  SDK: $SDKPATH"
  echo "  Install prefix: $PLATFORM_INSTALL_DIR"
  echo "  Extra args: $EXTRA_ARGS"

  mkdir -p "$BUILD_SUBDIR"
  cd "$BUILD_SUBDIR"
  
  if [ "$MODE" = "build_with_clean" ]; then
    rm -rf *
  fi

  # For dependencies, assume SQLite has been installed into:
  #    ${BUILD_DIR}/sqlite_install/<platform>
  SQLITE_INCLUDE_DIR="${BUILD_DIR}/sqlite_install/$key/include"
  SQLITE_LIBRARY="${BUILD_DIR}/sqlite_install/$key/lib/libsqlite3.a"

  # Build PROJ with CMake.
  cmake -G "Unix Makefiles" \
    $TOOLCHAIN_ARGS \
    -DPLATFORM="$OS" \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX="$PLATFORM_INSTALL_DIR" \
    $EXTRA_ARGS \
    -DCMAKE_IGNORE_PATH=/opt/homebrew \
    -DCMAKE_FIND_ROOT_PATH="$PLATFORM_INSTALL_DIR" \
    -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
    -DBUILD_SHARED_LIBS=OFF \
    -DACCEPT_USE_OF_DEPRECATED_PROJ_API_H=TRUE \
    -DBUILD_TESTING=OFF \
    -DBUILD_APPS=OFF \
    -DENABLE_CURL=OFF \
    -DBUILD_PROJSYNC=OFF \
    -DSQLITE3_INCLUDE_DIR="$SQLITE_INCLUDE_DIR" \
    -DSQLITE3_LIBRARY="$SQLITE_LIBRARY" \
    "$PROJ_SRC"

  cmake --build .
  cmake --build . --target install

  cd "$BASE_DIR"
done

echo "PROJ build complete."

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
SIM_LIB="${SIM_LIB_DIR}/libproj.a"
SIM_LIB_1="${PROJ_INSTALL_ROOT}/iphonesimulator_x86_64/lib/libproj.a"
SIM_LIB_2="${PROJ_INSTALL_ROOT}/iphonesimulator_arm64/lib/libproj.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  create_fat_lib "$SIM_LIB_1" "$SIM_LIB_2" "$SIM_LIB"
else
  echo "Warning: One or both iOS Simulator PROJ libraries not found."
fi

# Create fat library for macOS.
MAC_LIB_DIR="${BUILD_DIR}/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_FAT_LIB="${MAC_LIB_DIR}/libproj.a"

MAC_LIB_1="${PROJ_INSTALL_ROOT}/macos_x86_64/lib/libproj.a"
MAC_LIB_2="${PROJ_INSTALL_ROOT}/macos_arm64/lib/libproj.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS PROJ from:"
  lipo -info "$MAC_LIB_1"
  lipo -info "$MAC_LIB_2"
  lipo -create -output "$MAC_FAT_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS PROJ libraries not found."
fi

# For iOS device, expect a single thin library.
IPHONE_LIB="${PROJ_INSTALL_ROOT}/iphoneos_arm64/lib/libproj.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iOS device PROJ library not found."
  exit 1
fi

# Create the final XCFramework.
XCFRAMEWORK_OUTPUT="${BUILD_DIR}/proj.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for PROJ at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "${PROJ_INSTALL_ROOT}/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "${PROJ_INSTALL_ROOT}/iphonesimulator_x86_64/include" \
  -library "$MAC_FAT_LIB" -headers "${PROJ_INSTALL_ROOT}/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "PROJ XCFramework created at $XCFRAMEWORK_OUTPUT"
