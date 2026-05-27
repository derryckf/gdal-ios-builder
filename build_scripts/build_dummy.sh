#!/bin/bash
set -eu

################################################################################
# build_dummy.sh
#
# This script builds a minimal dummy static library for multiple platforms,
# ensuring that for each platform slice the installation contains only:
#   - a static library (libdummy.a)
#   - a Headers folder containing only the header file (dummy.h)
#
# The resulting XCFramework will have the following structure:
#
#   dummy.xcframework/
#     Info.plist
#     ios-arm64/
#       Headers/dummy.h
#       libdummy.a
#     ios-arm64_x86_64-simulator/
#       Headers/dummy.h
#       libdummy.a
#     macos-arm64_x86_64/
#       Headers/dummy.h
#       libdummy.a
#
# Usage:
#   ./build_dummy.sh [clean]
#
# If "clean" is passed as an argument, previous build directories are removed.
################################################################################

# Set base and build directories.
BASE_DIR="$(pwd)"
BUILD_DIR="${BASE_DIR}/build"
MODE="build_only"
if [ "$#" -gt 0 ] && [ "$1" = "clean" ]; then
  MODE="build_with_clean"
fi
echo "Mode: $MODE"
echo "Base directory: $BASE_DIR"

# Source files for dummy library.
DUMMY_SRC="$BASE_DIR/dummy/dummy.c"
DUMMY_HDR="$BASE_DIR/dummy/dummy.h"

if [ ! -f "$DUMMY_SRC" ] || [ ! -f "$DUMMY_HDR" ]; then
  echo "Error: dummy.c or dummy.h not found in $BASE_DIR/dummy"
  exit 1
fi

# Define platforms (each element: "platform_key:OS")
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

# For iOS builds, set the toolchain.
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"

# Create a temporary build folder for dummy.
DUMMY_BUILD_DIR="${BUILD_DIR}/dummy"
if [ "$MODE" = "build_with_clean" ]; then
  rm -rf "$DUMMY_BUILD_DIR"
fi
mkdir -p "$DUMMY_BUILD_DIR"

# We'll store each platform's final install in BUILD_DIR/<platform>
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"
  
  # Determine SDK and extra flags.
  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
    ARCH_FLAG="-arch arm64"
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
    # For simulator, the build flag will be determined by the key.
    if [ "$key" = "iphonesimulator_x86_64" ]; then
      ARCH_FLAG="-arch x86_64"
    else
      ARCH_FLAG="-arch arm64"
    fi
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
    if [ "$key" = "macos_x86_64" ]; then
      ARCH_FLAG="-arch x86_64 -mmacosx-version-min=10.15"
    else
      ARCH_FLAG="-arch arm64 -mmacosx-version-min=11.0"
    fi
  fi
  
  echo "Building dummy for $key ($OS)..."
  echo "  SDK: $SDKPATH"
  echo "  Flags: $ARCH_FLAG"
  
  # Create a working directory for this platform.
  PLATFORM_BUILD_DIR="${DUMMY_BUILD_DIR}/${key}"
  rm -rf "$PLATFORM_BUILD_DIR"
  mkdir -p "$PLATFORM_BUILD_DIR"
  
  # Compile dummy.c.
  clang $ARCH_FLAG -isysroot "$SDKPATH" -c "$DUMMY_SRC" -o "$PLATFORM_BUILD_DIR/dummy.o"
  
  # Create a static library.
  ar rcs "$PLATFORM_BUILD_DIR/libdummy.a" "$PLATFORM_BUILD_DIR/dummy.o"
  
  # Create an "install" directory for this platform.
  PLATFORM_INSTALL_DIR="${BUILD_DIR}/${key}"
  mkdir -p "${PLATFORM_INSTALL_DIR}/lib"
  mkdir -p "${PLATFORM_INSTALL_DIR}/Headers"
  
  # Move the static library.
  cp "$PLATFORM_BUILD_DIR/libdummy.a" "${PLATFORM_INSTALL_DIR}/lib/libdummy.a"
  
  # Copy only the header.
  cp "$DUMMY_HDR" "${PLATFORM_INSTALL_DIR}/Headers/dummy.h"
done

# Now create fat libraries where needed.
# For iOS Simulator, combine iphonesimulator_x86_64 and iphonesimulator_arm64.
SIM_INSTALL_DIR="${BUILD_DIR}/iphonesimulator"
mkdir -p "${SIM_INSTALL_DIR}/lib"
SIM_LIB="${SIM_INSTALL_DIR}/lib/libdummy.a"
if [ -f "${BUILD_DIR}/iphonesimulator_x86_64/lib/libdummy.a" ] && [ -f "${BUILD_DIR}/iphonesimulator_arm64/lib/libdummy.a" ]; then
  lipo -create -output "$SIM_LIB" "${BUILD_DIR}/iphonesimulator_x86_64/lib/libdummy.a" "${BUILD_DIR}/iphonesimulator_arm64/lib/libdummy.a"
else
  echo "Warning: Simulator libraries not found for dummy."
fi

# For macOS, combine macos_x86_64 and macos_arm64.
MAC_INSTALL_DIR="${BUILD_DIR}/macos"
mkdir -p "${MAC_INSTALL_DIR}/lib"
MAC_LIB="${MAC_INSTALL_DIR}/lib/libdummy.a"
if [ -f "${BUILD_DIR}/macos_x86_64/lib/libdummy.a" ] && [ -f "${BUILD_DIR}/macos_arm64/lib/libdummy.a" ]; then
  lipo -create -output "$MAC_LIB" "${BUILD_DIR}/macos_x86_64/lib/libdummy.a" "${BUILD_DIR}/macos_arm64/lib/libdummy.a"
else
  echo "Warning: macOS libraries not found for dummy."
fi

# For iOS device, the install is already built in BUILD_DIR/iphoneos_arm64.
# Now create the final XCFramework.
XCFRAMEWORK_OUTPUT="${BUILD_DIR}/dummy.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating dummy XCFramework at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "${BUILD_DIR}/iphoneos_arm64/lib/libdummy.a" -headers "${BUILD_DIR}/iphoneos_arm64/Headers" \
  -library "$SIM_LIB" -headers "${BUILD_DIR}/iphonesimulator_x86_64/Headers" \
  -library "$MAC_LIB" -headers "${BUILD_DIR}/macos_x86_64/Headers" \
  -output "$XCFRAMEWORK_OUTPUT"
echo "dummy XCFramework created at $XCFRAMEWORK_OUTPUT"
