#!/bin/bash
set -eu

################################################################################
# build_gdal.sh
#
# This script builds GDAL for multiple platforms using CMake, creates fat
# libraries for iOS Simulator and macOS by combining thin builds, and packages
# everything into an XCFramework.
#
# Prerequisites:
#   - GDAL source is assumed to reside at ${BASE_DIR}/gdal.
#   - PDFium has been built as an XCFramework in ${BUILD_DIR}/pdfium.xcframework,
#     with slices for iOS device (ios-arm64), iOS Simulator (ios-arm64_x86_64-simulator),
#     and macOS (macos-arm64).
#   - The iOS CMake toolchain is available.
#
# Platforms built:
#   - iOS device:       iphoneos_arm64
#   - iOS Simulator:    iphonesimulator_x86_64 and iphonesimulator_arm64
#   - macOS:            macos_x86_64 and macos_arm64
#
# For each platform, the script:
#   - Determines the proper SDK, sysroot, and architecture flags.
#   - Uses a dedicated build directory (e.g. ${BUILD_DIR}/gdal_build/build_<OS>)
#     and installs into a dedicated install directory:
#         ${BUILD_DIR}/gdal_install/<platform>
#   - Configures GDAL with various flags (disabling shared libs, docs, Python,
#     and enabling the PDF driver using PDFium) and passes -DBUILD_DIR and 
#     -DPLATFORM_DEVICE to CMake.
#
# After building and installing GDAL for each platform, the script:
#   - Creates a fat library for iOS Simulator by combining the thin installs.
#   - Creates a fat library for macOS by combining the macos_x86_64 and macos_arm64
#     installs.
#   - Packages an XCFramework from the iOS device, iOS Simulator (fat), and macOS
#     (fat) libraries and their headers.
#
# Usage:
#   ./build_gdal.sh [clean]
#
# If "clean" is passed as an argument, previous build and install directories are removed.
################################################################################

# Set base, build, and source directories.
BASE_DIR="$(pwd)"
BUILD_DIR="${BASE_DIR}/build"
GDAL_SRC="${BASE_DIR}/gdal"

# Mode: "build_only" or "build_with_clean"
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

# Define dedicated build and install directories for GDAL.
GDAL_BUILD_DIR="${BUILD_DIR}/gdal_build"
rm -rf "$GDAL_BUILD_DIR"
mkdir -p "$GDAL_BUILD_DIR"

GDAL_INSTALL_ROOT="${BUILD_DIR}/gdal_install"
if [ "$MODE" = "build_with_clean" ]; then
  rm -rf "$GDAL_INSTALL_ROOT"
fi
mkdir -p "$GDAL_INSTALL_ROOT"

# Helper function to configure the build directory.
configure_build_dir() {
  local src_dir="$1"
  local build_subdir="$2"
  local cmake_args="$3"
  echo "=========================================="
  echo "Source directory: $src_dir"
  echo "Build subdirectory: $build_subdir"
  echo "CMake arguments: $cmake_args"
  echo "=========================================="
  if [ ! -d "$build_subdir" ]; then
    mkdir -p "$build_subdir"
    cd "$build_subdir"
    echo "Configuring new build in $(pwd)..."
    cmake -G "Unix Makefiles" $cmake_args "$src_dir"
  else
    cd "$build_subdir"
    [ -f "CMakeCache.txt" ] && rm -f "CMakeCache.txt"
    echo "Reconfiguring build in $(pwd)..."
    cmake -G "Unix Makefiles" $cmake_args "$src_dir"
  fi
}

# Loop over each platform.
for entry in "${PLATFORMS[@]}"; do
  key="${entry%%:*}"
  OS="${entry#*:}"

  # Determine SDK and set extra arguments.
  if [[ $key == iphoneos* ]]; then
    SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
    EXTRA_ARGS=""
    # Use PDFium from the XCFramework (for PDF driver support).
    PDFIUM_LIB_FLAG="-DPDFIUM_LIBRARY=${BUILD_DIR}/pdfium.xcframework/ios-arm64/libpdfium.a -DPDFIUM_INCLUDE_DIR=${BUILD_DIR}/pdfium_install/ios_device/include"
  elif [[ $key == iphonesimulator* ]]; then
    SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
    if [ "$key" = "iphonesimulator_x86_64" ]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
    else
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
    fi
    PDFIUM_LIB_FLAG="-DPDFIUM_LIBRARY=${BUILD_DIR}/pdfium.xcframework/ios-arm64_x86_64-simulator/libpdfium.a -DPDFIUM_INCLUDE_DIR=${BUILD_DIR}/pdfium_install/ios_device/include"
  else
    SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
    if [ "$key" = "macos_x86_64" ]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
    else
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
    fi
    PDFIUM_LIB_FLAG="-DPDFIUM_LIBRARY=${BUILD_DIR}/pdfium.xcframework/macos-arm64/libpdfium.a -DPDFIUM_INCLUDE_DIR=${BUILD_DIR}/pdfium_install/macos/include"
  fi

  # For iOS targets, add the toolchain.
  TOOLCHAIN_ARGS=""
  if [[ $key == iphoneos* ]] || [[ $key == iphonesimulator* ]]; then
    TOOLCHAIN_ARGS="-DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN"
  fi

  # Determine a platform-specific installation prefix.
  PLATFORM_INSTALL_DIR="${GDAL_INSTALL_ROOT}/$key"
  mkdir -p "$PLATFORM_INSTALL_DIR"

  # Set the build subdirectory for this platform.
  BUILD_SUBDIR="${GDAL_BUILD_DIR}/build_${OS}"
  echo "Building GDAL for $key ($OS) in $BUILD_SUBDIR..."
  echo "  SDK: $SDKPATH"
  echo "  Install prefix: $PLATFORM_INSTALL_DIR"
  echo "  Extra args: ${EXTRA_ARGS:-}"
  echo "  Toolchain args: ${TOOLCHAIN_ARGS:-}"

  mkdir -p "$BUILD_SUBDIR"
  cd "$BUILD_SUBDIR"

  if [ "$MODE" = "build_with_clean" ]; then
    rm -rf *
  fi

  # Configure GDAL with CMake.
  # (Adjust dependency paths if needed – here we assume PROJ_ROOT, etc., are provided separately.)
  CMAKE_ARGS="-DPLATFORM=${OS} \
    -DENABLE_BITCODE=OFF \
    -DCMAKE_INSTALL_PREFIX=${PLATFORM_INSTALL_DIR} \
    -DCMAKE_OSX_SYSROOT=${SDKPATH} \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    ${EXTRA_ARGS:-} \
    -DCMAKE_IGNORE_PATH=/opt/homebrew \
    -DCMAKE_FIND_ROOT_PATH=${PLATFORM_INSTALL_DIR} \
    -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
    -DACCEPT_MISSING_SQLITE3_MUTEX_ALLOC=ON \
    -DACCEPT_MISSING_SQLITE3_RTREE=ON \
    -DBUILD_TESTING=OFF \
    -DGDAL_USE_EXTERNAL_LIBS=OFF \
    -DGDAL_USE_INTERNAL_LIBS=ON \
    -DUSE_EXTERNAL_GTEST=OFF \
    -DBUILD_SHARED_LIBS=OFF \
    -DBUILD_APPS=OFF \
    -DGDAL_ENABLE_DRIVER_PDF=ON \
    -DGDAL_USE_PDFIUM=ON \
    ${PDFIUM_LIB_FLAG} \
    -DOGR_ENABLE_DRIVER_SQLITE=ON \
    -DBUILD_PYTHON_BINDINGS=OFF \
    -DPROJ_ROOT=${PLATFORM_INSTALL_DIR}"
  
  # Optionally, you may also pass additional variables if needed.
  CMAKE_ARGS="${TOOLCHAIN_ARGS} ${CMAKE_ARGS} -DBUILD_DIR=${BUILD_DIR} -DPLATFORM_DEVICE=${key}"

  configure_build_dir "${GDAL_SRC}" "${BUILD_SUBDIR}" "${CMAKE_ARGS}"

  if [ "$MODE" = "build_with_clean" ]; then
    cmake --build . --target clean
  fi
  cmake --build .
  cmake --build . --target install

  cd "${BUILD_DIR}"
done

echo "GDAL build complete."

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
SIM_LIB="$SIM_LIB_DIR/libgdal.a"
SIM_LIB_1="${GDAL_INSTALL_ROOT}/iphonesimulator_x86_64/lib/libgdal.a"
SIM_LIB_2="${GDAL_INSTALL_ROOT}/iphonesimulator_arm64/lib/libgdal.a"
if [ -f "$SIM_LIB_1" ] && [ -f "$SIM_LIB_2" ]; then
  create_fat_lib "$SIM_LIB_1" "$SIM_LIB_2" "$SIM_LIB"
else
  echo "Warning: One or both iOS Simulator GDAL libraries not found."
fi

# Create fat library for macOS.
MAC_LIB_DIR="${BUILD_DIR}/macos/lib"
mkdir -p "$MAC_LIB_DIR"
MAC_FAT_LIB="$MAC_LIB_DIR/libgdal.a"
MAC_LIB_1="${GDAL_INSTALL_ROOT}/macos_x86_64/lib/libgdal.a"
MAC_LIB_2="${GDAL_INSTALL_ROOT}/macos_arm64/lib/libgdal.a"
if [ -f "$MAC_LIB_1" ] && [ -f "$MAC_LIB_2" ]; then
  echo "Creating fat library for macOS GDAL from:"
  lipo -info "$MAC_LIB_1"
  lipo -info "$MAC_LIB_2"
  lipo -create -output "$MAC_FAT_LIB" "$MAC_LIB_1" "$MAC_LIB_2"
else
  echo "Warning: One or both macOS GDAL libraries not found."
fi

# For iOS device, expect a single thin library.
IPHONE_LIB="${GDAL_INSTALL_ROOT}/iphoneos_arm64/lib/libgdal.a"
if [ ! -f "$IPHONE_LIB" ]; then
  echo "Error: iOS device GDAL library not found."
  exit 1
fi

# Create the final XCFramework.
XCFRAMEWORK_OUTPUT="${BUILD_DIR}/gdal.xcframework"
rm -rf "$XCFRAMEWORK_OUTPUT"
echo "Creating XCFramework for GDAL at $XCFRAMEWORK_OUTPUT..."
xcodebuild -create-xcframework \
  -library "$IPHONE_LIB" -headers "${GDAL_INSTALL_ROOT}/iphoneos_arm64/include" \
  -library "$SIM_LIB" -headers "${GDAL_INSTALL_ROOT}/iphonesimulator_x86_64/include" \
  -library "$MAC_FAT_LIB" -headers "${GDAL_INSTALL_ROOT}/macos_x86_64/include" \
  -output "$XCFRAMEWORK_OUTPUT"

echo "GDAL XCFramework created at $XCFRAMEWORK_OUTPUT"
