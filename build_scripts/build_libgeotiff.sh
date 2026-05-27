#!/bin/bash
set -eu

################################################################################
# build_libgeotiff.sh
#
# This script builds libgeotiff for multiple platforms using CMake.
#
# Dependencies:
#   - libtiff must be built separately as an XCFramework.
#     It is assumed to reside at:
#         ${BUILD_DIR}/libtiff.xcframework
#     with subdirectories:
#         ios-arm64, ios-arm64_x86_64-simulator, macos-arm64_x86_64.
#
#   - A preload file for zlib must exist at ${BASE_DIR}/preload_zlib.cmake.
#
#   - The dummy library must be built as an XCFramework and reside at:
#         ${BUILD_DIR}/dummy.xcframework
#     with subdirectories:
#         ios-arm64, ios-arm64_x86_64-simulator, macos-arm64_x86_64.
#
# For each platform slice (iphoneos_arm64, iphonesimulator_x86_64,
# iphonesimulator_arm64, macos_x86_64, macos_arm64) this script:
#   1. Configures and builds libgeotiff with proper SDK/sysroot, architecture,
#      and (for macos) distinct deployment targets.
#   2. Passes -DBUILD_DIR and -DPLATFORM_DEVICE to CMake.
#   3. Disables documentation/manuals (-DBUILD_DOC=OFF -DBUILD_MAN=OFF) and
#      forces a static build (-DBUILD_SHARED_LIBS=OFF).
#
# Each platform is installed into its own dedicated directory:
#         ${BUILD_DIR}/libgeotiff_install/<platform>
#
# After building thin libraries for each slice, it creates fat libraries for:
#   - iOS Simulator (combining its two thin libraries)
#   - macOS (combining macos_x86_64 and macos_arm64)
#
# Finally, it creates an XCFramework from:
#   - the iOS device thin library,
#   - the iOS Simulator fat library, and
#   - the macOS fat library.
#
# Additionally, it passes the location of the dummy library via -DDUMMY_LIBRARY,
# so that your CMakeLists.txt can set:
#
#   set(DUMMY_LIB "${BUILD_DIR}/dummy.xcframework/${PLATFORM_DEVICE}/libdummy.a")
#   set(DUMMY_INCLUDE "${BASE_DIR}/dummy")
#
# Usage:
#   ./build_libgeotiff.sh [clean]
#
# If "clean" is passed, previous build directories are removed.
################################################################################

# Set base directory and build directory.
BASE_DIR="$(pwd)"
BUILD_DIR="$BASE_DIR/build"
MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi
echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Source directory for libgeotiff.
LIBGEOTIFF_SRC="$BASE_DIR/libgeotiff/libgeotiff"

# Preload file for zlib.
PRELOAD_ZLIB_FILE="$BASE_DIR/preload_zlib.cmake"
if [ ! -f "$PRELOAD_ZLIB_FILE" ]; then
  echo "Preload file not found at $PRELOAD_ZLIB_FILE"
  exit 1
fi

# Empty directory for CMake modules.
EMPTY_DIR="$BASE_DIR/empty"
mkdir -p "$EMPTY_DIR"

# Path to the iOS CMake toolchain.
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"

# --- Helper functions to obtain dependency paths from XCFrameworks ---

# get_libtiff_paths: returns "lib_path;inc_path"
get_libtiff_paths() {
  local platform_key="$1"
  local lib_path=""
  local inc_path=""
  if [[ $platform_key == iphoneos* ]]; then
    lib_path="$BUILD_DIR/libtiff.xcframework/ios-arm64/libtiff.a"
    inc_path="$BUILD_DIR/libtiff.xcframework/ios-arm64/Headers"
  elif [[ $platform_key == iphonesimulator* ]]; then
    lib_path="$BUILD_DIR/libtiff.xcframework/ios-arm64_x86_64-simulator/libtiff.a"
    inc_path="$BUILD_DIR/libtiff.xcframework/ios-arm64_x86_64-simulator/Headers"
  elif [[ $platform_key == macos* ]]; then
    lib_path="$BUILD_DIR/libtiff.xcframework/macos-arm64_x86_64/libtiff.a"
    inc_path="$BUILD_DIR/libtiff.xcframework/macos-arm64_x86_64/Headers"
  else
    echo "Unknown platform key: $platform_key" >&2
    exit 1
  fi
  echo "$lib_path;$inc_path"
}

# get_dummy_paths: returns dummy library path.
get_dummy_paths() {
  local platform_key="$1"
  local dummy_lib=""
  if [[ $platform_key == iphoneos* ]]; then
    dummy_lib="$BUILD_DIR/dummy.xcframework/ios-arm64/libdummy.a"
  elif [[ $platform_key == iphonesimulator* ]]; then
    dummy_lib="$BUILD_DIR/dummy.xcframework/ios-arm64_x86_64-simulator/libdummy.a"
  elif [[ $platform_key == macos* ]]; then
    dummy_lib="$BUILD_DIR/dummy.xcframework/macos-arm64_x86_64/libdummy.a"
  else
    dummy_lib="$BUILD_DIR/dummy.xcframework/ios-arm64/libdummy.a"
  fi
  echo "$dummy_lib"
}

# Define platforms as colon-separated pairs: "platform_key:OS_label"
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# Use a dedicated install directory for libgeotiff.
LIBGEOTIFF_INSTALL_ROOT="$BUILD_DIR/libgeotiff_install"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning libgeotiff install directory: $LIBGEOTIFF_INSTALL_ROOT"
  rm -rf "$LIBGEOTIFF_INSTALL_ROOT"
fi
mkdir -p "$LIBGEOTIFF_INSTALL_ROOT"

# libgeotiff build output base directory.
LIBGEOTIFF_BUILD_DIR="$BUILD_DIR/libgeotiff"
if [ "$MODE" = "build_with_clean" ]; then
  echo "Cleaning libgeotiff build directory: $LIBGEOTIFF_BUILD_DIR"
  rm -rf "$LIBGEOTIFF_BUILD_DIR"
fi
mkdir -p "$LIBGEOTIFF_BUILD_DIR"

# Loop over each platform and build libgeotiff.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
  fi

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

  # Set installation prefix to the dedicated install directory.
  PREFIX="$LIBGEOTIFF_INSTALL_ROOT/$key"
  BUILD_SUBDIR="$LIBGEOTIFF_BUILD_DIR/build_$OS"

  echo "Building libgeotiff for $key ($OS) in $BUILD_SUBDIR..."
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

  IFS=";" read -r LIBTIFF_LIBRARY_PATH LIBTIFF_INCLUDE_PATH <<< "$(get_libtiff_paths "$key")"
  echo "-- LIBTIFF_LIBRARY for $key is set to: $LIBTIFF_LIBRARY_PATH"
  echo "-- LIBTIFF_INCLUDE for $key is set to: $LIBTIFF_INCLUDE_PATH"

  LIBTIFF_ARGS="-DTIFF_LIBRARY=$LIBTIFF_LIBRARY_PATH -DTIFF_INCLUDE_DIR=$LIBTIFF_INCLUDE_PATH -DCMAKE_EXE_LINKER_FLAGS=-lz"

  DUMMY_LIBRARY_PATH_PLATFORM=$(get_dummy_paths "$key")
  echo "-- DUMMY_LIBRARY for $key is set to: $DUMMY_LIBRARY_PATH_PLATFORM"

  if [[ $key == macos* ]]; then
    ZLIB_ARGS="-DZLIB_INCLUDE_DIR=$(xcrun --sdk macosx --show-sdk-path)/usr/include -DZLIB_LIBRARY=$(xcrun --sdk macosx --show-sdk-path)/usr/lib/libz.tbd -DZLIB_LIBRARIES=$(xcrun --sdk macosx --show-sdk-path)/usr/lib/libz.tbd"
  else
    ZLIB_ARGS="-DZLIB_INCLUDE_DIR=$(xcrun --sdk iphoneos --show-sdk-path)/usr/include -DZLIB_LIBRARY=$(xcrun --sdk iphoneos --show-sdk-path)/usr/lib/libz.tbd -DZLIB_LIBRARIES=$(xcrun --sdk iphoneos --show-sdk-path)/usr/lib/libz.tbd"
  fi

  GEO_ARGS="-DCMAKE_PREFIX_PATH=$PREFIX \
-DCMAKE_SYSTEM_PREFIX_PATH=$PREFIX \
-DCMAKE_FIND_ROOT_PATH=$PREFIX \
-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
-DCMAKE_MODULE_PATH=$EMPTY_DIR \
-DCMAKE_PROJECT_INCLUDE_FILE=$PRELOAD_ZLIB_FILE \
-DWITH_UTILITIES=OFF \
-DZLIB_FOUND=TRUE \
$ZLIB_ARGS"

  GEO_ARGS="$GEO_ARGS -DDUMMY_LIBRARY=$DUMMY_LIBRARY_PATH_PLATFORM"
  GEO_ARGS="$GEO_ARGS -DBUILD_DOC=OFF -DBUILD_MAN=OFF"
  GEO_ARGS="$GEO_ARGS -DBUILD_SHARED_LIBS=OFF"
  GEO_ARGS="$GEO_ARGS -DBUILD_DIR=${BUILD_DIR} -DPLATFORM_DEVICE=${PLATFORM_DEVICE}"

  cmake -G "Unix Makefiles" \
    $TOOLCHAIN_ARGS \
    -DPLATFORM="$OS" \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    $EXTRA_ARGS \
    $LIBTIFF_ARGS \
    $GEO_ARGS \
    "$LIBGEOTIFF_SRC"

  cmake --build .
  cmake --build . --target install

  cd "$BASE_DIR"
done

echo "libgeotiff build complete."

# =======================================================================
# Create fat libraries for iOS Simulator and macOS, then package XCFramework.
# =======================================================================

create_fat_lib() {
  local lib1="$1"
  local lib2="$2"
  local fat_lib="$3"
  echo "Creating fat library $fat_lib from $lib1 and $lib2..."
  lipo -create -output "$fat_lib" "$lib1" "$lib2"
}

SIM_LIB_DIR="$BUILD_DIR/iphonesimulator/lib"
mkdir -p "$SIM_LIB_DIR"
SIM_LIB="$SIM_LIB_DIR/libgeotiff.a"
SIM_LIB_1="$LIBGEOTIFF_INSTALL_ROOT/iphonesimulator_x86_64/lib/libgeotiff.a"
SIM_LIB_2="$LIBGEOTIFF_INSTALL_ROOT/iphonesimulator_arm64/lib/libgeotiff.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  create_fat_lib "$SIM_LIB_1" "$SIM_LIB_2" "$SIM_LIB"
else
  echo "Warning: One or both iOS Simulator libgeotiff libraries not found."
fi

MAC_LIB_DIR="$BUILD_DIR/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_FAT_LIB="$MAC_LIB_DIR/libgeotiff.a"

MAC_LIB_1="$LIBGEOTIFF_INSTALL_ROOT/macos_x86_64/lib/libgeotiff.a"
MAC_LIB_2="$LIBGEOTIFF_INSTALL_ROOT/macos_arm64/lib/libgeotiff.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS libgeotiff from:"
  lipo -info "$MAC_LIB_1"
  lipo -info "$MAC_LIB_2"
  lipo -create -output "$MAC_FAT_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS libgeotiff libraries not found."
fi

IPHONE_LIB="$LIBGEOTIFF_INSTALL_ROOT/iphoneos_arm64/lib/libgeotiff.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iOS device libgeotiff library not found."
  exit 1
fi

XCFRAMEWORK_OUTPUT="$BUILD_DIR/libgeotiff.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for libgeotiff at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "$LIBGEOTIFF_INSTALL_ROOT/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "$LIBGEOTIFF_INSTALL_ROOT/iphonesimulator_x86_64/include" \
  -library "$MAC_FAT_LIB" -headers "$LIBGEOTIFF_INSTALL_ROOT/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "libgeotiff XCFramework created at $XCFRAMEWORK_OUTPUT"
