#!/bin/bash
set -eu

################################################################################
# build_sqlite.sh
#
# This script builds SQLite (sqlite-amalgamation) for multiple platforms,
# creates a fat library for iOS Simulator by combining its two thin libraries,
# and creates a fat library for macOS by combining the macos_x86_64 and
# macos_arm64 builds.
#
# Finally, it packages:
#   - the iOS device thin library,
#   - the iOS Simulator fat library, and
#   - the macOS fat library
# into an XCFramework.
#
# Each platform is installed into its own directory under:
#   ${BUILD_DIR}/sqlite_install/<platform>
#
# Usage:
#   ./build_sqlite.sh [clean]
#
# If "clean" is passed as an argument, previous build directories and outputs
# are removed before building.
################################################################################

# Use the current working directory as the base directory.
BASE_DIR="$(pwd)"
BUILD_DIR="$BASE_DIR/build"

# Default mode: build only.
MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
    MODE="build_with_clean"
fi

echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Source directory for SQLite amalgamation.
SQLITE_SRC="$BASE_DIR/sqlite-amalgamation"

# Define platforms (each element: "platform_key:OS").
# These represent individual architecture slices.
# We include both macos_x86_64 and macos_arm64.
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# SQLite build output base directory.
SQLITE_BUILD_DIR="$BUILD_DIR/sqlite"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning SQLite build directory: $SQLITE_BUILD_DIR"
  rm -rf "$SQLITE_BUILD_DIR"
fi
mkdir -p "$SQLITE_BUILD_DIR"

# Define a dedicated install root for SQLite.
SQLITE_INSTALL_ROOT="$BUILD_DIR/sqlite_install"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning SQLite install directory: $SQLITE_INSTALL_ROOT"
  rm -rf "$SQLITE_INSTALL_ROOT"
fi
mkdir -p "$SQLITE_INSTALL_ROOT"

# Build SQLite for each platform slice.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  # Select the appropriate SDK.
  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
  fi

  # Set extra arguments: force the architecture, set the sysroot,
  # and (for macOS targets) set a distinct deployment target.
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

  # Set installation prefix to the dedicated install directory for this platform.
  PREFIX="$SQLITE_INSTALL_ROOT/$key"
  BUILD_SUBDIR="$SQLITE_BUILD_DIR/build_$OS"

  echo "Building SQLite for $key ($OS) in $BUILD_SUBDIR..."
  echo "  SDK: $SDKPATH"
  echo "  Installation prefix: $PREFIX"
  echo "  Extra args: $EXTRA_ARGS"

  mkdir -p "$BUILD_SUBDIR"
  cd "$BUILD_SUBDIR"

  if [ "$MODE" = "build_with_clean" ]; then
    echo "Cleaning build directory: $(pwd)"
    rm -rf *
  fi

  # Configure the build using CMake.
  cmake -G "Unix Makefiles" \
    -DPLATFORM="$OS" \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    $EXTRA_ARGS \
    -DBUILD_SHARED_LIBS=OFF \
    -DSQLITE_ENABLE_RTREE=ON \
    -DSQLITE_ENABLE_COLUMN_METADATA=ON \
    -DSQLITE_OMIT_DECLTYPE=OFF \
    "$SQLITE_SRC"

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
SIM_LIB="$SIM_LIB_DIR/libsqlite3.a"
SIM_LIB_1="$SQLITE_INSTALL_ROOT/iphonesimulator_x86_64/lib/libsqlite3.a"
SIM_LIB_2="$SQLITE_INSTALL_ROOT/iphonesimulator_arm64/lib/libsqlite3.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  create_fat_lib "$SIM_LIB_1" "$SIM_LIB_2" "$SIM_LIB"
else
  echo "Warning: One or both iOS Simulator SQLite libraries not found."
fi

################################################################################
# Create fat library for macOS by combining macos_x86_64 and macos_arm64 builds.
################################################################################

MAC_LIB_DIR="$BUILD_DIR/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_FAT_LIB="$MAC_LIB_DIR/libsqlite3.a"

MAC_LIB_1="$SQLITE_INSTALL_ROOT/macos_x86_64/lib/libsqlite3.a"
MAC_LIB_2="$SQLITE_INSTALL_ROOT/macos_arm64/lib/libsqlite3.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS SQLite from:"
  lipo -info "$MAC_LIB_1"
  lipo -info "$MAC_LIB_2"
  lipo -create -output "$MAC_FAT_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS SQLite libraries not found."
fi

################################################################################
# For iOS device, we expect a single thin library.
################################################################################

IPHONE_LIB="$SQLITE_INSTALL_ROOT/iphoneos_arm64/lib/libsqlite3.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iOS device SQLite library not found."
  exit 1
fi

################################################################################
# Create the final XCFramework.
################################################################################

XCFRAMEWORK_OUTPUT="$BUILD_DIR/sqlite.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for SQLite at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "${SQLITE_INSTALL_ROOT}/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "${SQLITE_INSTALL_ROOT}/iphonesimulator_x86_64/include" \
  -library "$MAC_FAT_LIB" -headers "${SQLITE_INSTALL_ROOT}/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "SQLite XCFramework created at $XCFRAMEWORK_OUTPUT"
