#!/bin/bash
set -eu

################################################################################
# Build Script for GDAL3 XCFramework and additional libraries (sqlite, proj,
# gdal, libtiff, libgeotiff, geos, libjpeg, pdfium, dummy)
#
# This script builds:
#   - sqlite-amalgamation (SQLite with RTREE support)
#   - PROJ
#   - GDAL
#   - libtiff (dependency for libgeotiff)
#   - libgeotiff
#   - GEOS
#   - libjpeg (libjpeg-turbo)
#   - PDFium
#   - A dummy library (for stubs)
#
# The build uses the ios-cmake toolchain and is configured for:
#   - iOS device, iOS simulator (x86_64 & arm64)
#   - macOS (Mac Catalyst, x86_64 & arm64)
#
# The script supports three modes:
#   1. build_only (default) – just build the project(s)
#   2. build_with_clean – clean then build (e.g. ./build_xcframework.sh gdal clean)
#   3. clean_only – clean without building (e.g. ./build_xcframework.sh clean gdal)
#
# Usage:
#   To build a single project:
#       ./build_xcframework.sh {dummy|sqlite|proj|gdal|libtiff|libgeotiff|geos|libjpeg|pdfium|all} [clean]
#   To clean only:
#       ./build_xcframework.sh clean {dummy|sqlite|proj|gdal|libtiff|libgeotiff|geos|libjpeg|pdfium|all}
#
# Adjust paths, version numbers and any extra cmake flags as needed.
################################################################################

# Paths – modify these as needed
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"
BASE_DIR="$HOME/Documents/esk/gdal3pLus"
BUILD_DIR="$BASE_DIR/build"
SRC_DIR="$BASE_DIR"

# Version variables (for reference)
PROJ_VERSION="9.3.0"
GDAL_VERSION="3.10.0"
GEOS_VERSION="3.12.0"
LIBGEOTIFF_VERSION="1.7.4"
LIBTIFF_VERSION="4.7.0"

# Determine MODE and TARGET based on command-line arguments.
if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <project|all> [clean]"
  exit 1
fi

if [ "$1" = "clean" ]; then
  MODE="clean_only"
  TARGET="${2:-}"
elif [ "${2:-}" = "clean" ]; then
  MODE="build_with_clean"
  TARGET="$1"
else
  MODE="build_only"
  TARGET="$1"
fi

if [ -z "$TARGET" ]; then
  echo "Error: Target project not specified."
  echo "Usage: $0 {dummy|sqlite|proj|gdal|libtiff|libgeotiff|geos|libjpeg|pdfium|all} [clean]"
  exit 1
fi

echo "Mode: $MODE, Target: $TARGET"

# Define a single platform array: each element is in the format "key:OS".
PLATFORMS=(
  "iphoneos_arm64:OS64"
  "iphonesimulator_x86_64:SIMULATOR64"
  "iphonesimulator_arm64:SIMULATORARM64"
  "macos_x86_64:MAC_CATALYST"
  "macos_arm64:MAC_CATALYST_ARM64"
)

################################################################################
# Helper function: configure_build_dir
################################################################################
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
    cmake -G "Unix Makefiles" -DCMAKE_TOOLCHAIN_FILE="$CMTOOLCHAIN" $cmake_args "$src_dir"
  else
    cd "$build_subdir"
    if [ -f "$build_subdir/CMakeCache.txt" ]; then
      echo "Removing old CMakeCache.txt from $build_subdir"
      rm -f "$build_subdir/CMakeCache.txt"
    fi
    echo "Using existing build directory $(pwd). Reconfiguring..."
    cmake -G "Unix Makefiles" $cmake_args "$src_dir"
  fi
}

################################################################################
# Build Functions (dummy, sqlite, proj, gdal, libtiff, libgeotiff, geos, libjpeg, pdfium)
################################################################################

build_dummy() {
  echo "=== Building dummy library for XCFramework ==="
  DUMMY_SRC="$BASE_DIR/dummy/dummy.c"
  DUMMY_HDR="$BASE_DIR/dummy/dummy.h"
  DUMMY_BUILD_DIR="$BUILD_DIR/dummy"
  XCFRAMEWORK_OUTPUT="$BUILD_DIR/dummy.xcframework"

  echo "DUMMY_SRC: $DUMMY_SRC"
  echo "DUMMY_HDR: $DUMMY_HDR"
  echo "DUMMY_BUILD_DIR: $DUMMY_BUILD_DIR"
  echo "XCFRAMEWORK_OUTPUT: $XCFRAMEWORK_OUTPUT"

  if [ "$MODE" = "clean_only" ] || [ "$MODE" = "build_with_clean" ]; then
      echo "Cleaning dummy build directory: $DUMMY_BUILD_DIR"
      rm -rf "$DUMMY_BUILD_DIR"
      if [ -d "$XCFRAMEWORK_OUTPUT" ]; then
          echo "Removing existing XCFramework: $XCFRAMEWORK_OUTPUT"
          rm -rf "$XCFRAMEWORK_OUTPUT"
      fi
  fi

  mkdir -p "$DUMMY_BUILD_DIR"

  # Loop over each platform from the single array.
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

    PLATFORM_DIR="$DUMMY_BUILD_DIR/$key"
    mkdir -p "$PLATFORM_DIR"
    echo "Building dummy for platform $key ($OS) in $PLATFORM_DIR..."

    # Build dummy object file and archive for each platform.
    arch="${key#*_}"
    clang -v -c -arch "$arch" -isysroot "$SDKPATH" -o "$PLATFORM_DIR/dummy.o" "$DUMMY_SRC"

    #clang -v -c -arch ${key%%_*} -isysroot "$SDKPATH" -o "$PLATFORM_DIR/dummy.o" "$DUMMY_SRC"
    ar rcs "$PLATFORM_DIR/libdummy_${key}.a" "$PLATFORM_DIR/dummy.o"
  done

  # Create fat libraries or XCFramework as needed.
  # For example, assume you want to create an XCFramework using the iOS device,
  # iOS simulator, and macOS slices.
  # Remove the framework if it already exists.
  if [ -d "$XCFRAMEWORK_OUTPUT" ]; then
    rm -rf "$XCFRAMEWORK_OUTPUT"
  fi
  echo "Creating XCFramework at $XCFRAMEWORK_OUTPUT..."
  xcodebuild -create-xcframework \
    -library "$DUMMY_BUILD_DIR/iphoneos_arm64/libdummy_iphoneos_arm64.a" -headers "$BASE_DIR/dummy" \
    -library "$DUMMY_BUILD_DIR/iphonesimulator_x86_64/libdummy_iphonesimulator_x86_64.a" -headers "$BASE_DIR/dummy" \
    -library "$DUMMY_BUILD_DIR/macos_x86_64/libdummy_macos_x86_64.a" -headers "$BASE_DIR/dummy" \
    -output "$XCFRAMEWORK_OUTPUT"
  echo "Dummy XCFramework created at $XCFRAMEWORK_OUTPUT"
}

build_sqlite() {
  local SQLITE_SRC="$SRC_DIR/sqlite-amalgamation"
  echo "=== Building SQLite ==="
  for entry in "${PLATFORMS[@]}"; do
    key="${entry%%:*}"
    OS="${entry#*:}"
    
    # Select SDK based on key.
    if [[ $key == iphoneos* ]]; then
      SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
    elif [[ $key == iphonesimulator* ]]; then
      SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
    else
      SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
    fi

    # Set the installation prefix.
    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$SQLITE_SRC/build_$OS"

    # Set extra arguments to force the correct architecture.
    local EXTRA_ARGS=""
    if [[ $key == "iphonesimulator_x86_64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
    elif [[ $key == "iphonesimulator_arm64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
    elif [[ $key == "macos_x86_64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
    elif [[ $key == "macos_arm64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
    fi

    echo "SQLite: Building for $key ($OS) in $BUILD_SUBDIR ..."
    echo "Using SDK: $SDKPATH"
    echo "Installation prefix: $PREFIX"
    echo "Extra args: $EXTRA_ARGS"

    configure_build_dir "$SQLITE_SRC" "$BUILD_SUBDIR" \
      "-DPLATFORM=$OS -DENABLE_BITCODE=OFF -DCMAKE_INSTALL_PREFIX=$PREFIX $EXTRA_ARGS -DBUILD_SHARED_LIBS=OFF -DSQLITE_ENABLE_RTREE=ON -DSQLITE_ENABLE_COLUMN_METADATA=ON -DSQLITE_OMIT_DECLTYPE=OFF"

    if [ "$MODE" = "clean_only" ]; then
      echo "SQLite: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "SQLite: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}


build_proj() {
  local PROJ_SRC="$SRC_DIR/proj"
  echo "=== Building PROJ ==="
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

    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$PROJ_SRC/build_$OS"
    
    # Set extra arguments to force the correct architecture.
    local EXTRA_ARGS=""
    if [[ $key == "iphonesimulator_x86_64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
    elif [[ $key == "iphonesimulator_arm64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
    elif [[ $key == "macos_x86_64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
    elif [[ $key == "macos_arm64" ]]; then
      EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
    fi

    echo "PROJ: Building for $key ($OS) in $BUILD_SUBDIR ..."
    echo "Using SDK: $SDKPATH"
    echo "Installation prefix: $PREFIX"
    echo "Extra args: $EXTRA_ARGS"

    configure_build_dir "$PROJ_SRC" "$BUILD_SUBDIR" \
      "-DPLATFORM=$OS \
       -DENABLE_BITCODE=OFF \
       -DCMAKE_INSTALL_PREFIX=$PREFIX \
       -DCMAKE_OSX_SYSROOT=$SDKPATH \
       -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
       $EXTRA_ARGS \
       -DBUILD_SHARED_LIBS=OFF \
       -DENABLE_TIFF=OFF \
       -DBUILD_TESTING=OFF \
       -DBUILD_APPS=OFF \
       -DENABLE_CURL=OFF \
       -DBUILD_PROJSYNC=OFF \
       -DSQLITE3_INCLUDE_DIR=$PREFIX/include \
       -DSQLITE3_LIBRARY=$PREFIX/lib/libsqlite3.a"

    if [ "$MODE" = "clean_only" ]; then
      echo "PROJ: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "PROJ: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}

build_gdal() {
  local GDAL_SRC="$SRC_DIR/gdal"
  echo "=== Building GDAL ==="
  for entry in "${PLATFORMS[@]}"; do
    key="${entry%%:*}"
    OS="${entry#*:}"
    local EXTRA_ARGS=""
    if [[ $key == iphoneos* ]]; then
      SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path)
      # For iOS devices, use the ios-arm64 slice.
      PDFIUM_LIB_FLAG="-DPDFIUM_LIBRARY=$BUILD_DIR/pdfium.xcframework/ios-arm64/libpdfium.a -DPDFIUM_INCLUDE_DIR=$BUILD_DIR/pdfium.xcframework/ios-arm64/Headers/pdfium"
    elif [[ $key == iphonesimulator* ]]; then
      SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
      # For simulators, explicitly set the architecture.
      if [[ $key == "iphonesimulator_x86_64" ]]; then
        EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
      elif [[ $key == "iphonesimulator_arm64" ]]; then
        EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
      fi
      PDFIUM_LIB_FLAG="-DPDFIUM_LIBRARY=$BUILD_DIR/pdfium.xcframework/ios-arm64_x86_64-simulator/libpdfium.a -DPDFIUM_INCLUDE_DIR=$BUILD_DIR/pdfium.xcframework/ios-arm64_x86_64-simulator/Headers/pdfium"
    else
      SDKPATH=$(xcrun --sdk macosx --show-sdk-path)
      # For macOS, force the architecture if needed.
      if [[ $key == "macos_x86_64" ]]; then
        EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=x86_64"
      elif [[ $key == "macos_arm64" ]]; then
        EXTRA_ARGS="-DCMAKE_OSX_ARCHITECTURES=arm64"
      fi
      PDFIUM_LIB_FLAG="-DPDFIUM_LIBRARY=$BUILD_DIR/pdfium.xcframework/macos-arm64/libpdfium.a -DPDFIUM_INCLUDE_DIR=$BUILD_DIR/pdfium.xcframework/macos-arm64/Headers/pdfium"
    fi

    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$GDAL_SRC/build_$OS"
    echo "GDAL: Building for $key ($OS) in $BUILD_SUBDIR ..."
    echo "Using SDK: $SDKPATH"
    echo "Installation prefix: $PREFIX"
    echo "Extra args: $EXTRA_ARGS"

    configure_build_dir "$GDAL_SRC" "$BUILD_SUBDIR" \
      "-DPLATFORM=$OS \
       -DENABLE_BITCODE=OFF \
       -DCMAKE_INSTALL_PREFIX=$PREFIX \
       -DCMAKE_OSX_SYSROOT=$SDKPATH \
       -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
       $EXTRA_ARGS \
       -DCMAKE_IGNORE_PATH=/opt/homebrew \
       -DCMAKE_FIND_ROOT_PATH=$PREFIX \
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
       $PDFIUM_LIB_FLAG \
       -DOGR_ENABLE_DRIVER_SQLITE=ON \
       -DBUILD_PYTHON_BINDINGS=OFF \
       -DPROJ_ROOT=$PREFIX"

    if [ "$MODE" = "clean_only" ]; then
      echo "GDAL: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "GDAL: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}

build_libtiff() {
  local LIBTIFF_SRC="$SRC_DIR/libtiff"
  echo "=== Building libtiff ==="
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
    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$BUILD_DIR/libtiff/$OS"
    echo "libtiff: Building for $key ($OS) in $BUILD_SUBDIR ..."
    configure_build_dir "$LIBTIFF_SRC" "$BUILD_SUBDIR" \
      "-DPLATFORM=$OS \
       -DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN \
       -DENABLE_BITCODE=OFF \
       -DCMAKE_MACOSX_BUNDLE=OFF \
       -DCMAKE_OSX_SYSROOT=${SDKPATH} \
       -DCMAKE_INSTALL_PREFIX=$PREFIX \
       -DBUILD_SHARED_LIBS=OFF \
       -Dtiff-tools=NO \
       -Dtiff-tests=NO \
       -Dtiff-contrib=NO \
       -Dtiff-docs=NO"
    if [ "$MODE" = "clean_only" ]; then
      echo "libtiff: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "libtiff: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}

build_libgeotiff() {
  local LIBGEOTIFF_SRC="$SRC_DIR/libgeotiff/libgeotiff"
  echo "=== Building libgeotiff ==="
  local EMPTY_DIR="$BASE_DIR/empty"
  mkdir -p "$EMPTY_DIR"
  local PRELOAD_ZLIB_FILE="$BASE_DIR/preload_zlib.cmake"
  if [ ! -f "$PRELOAD_ZLIB_FILE" ]; then
    echo "Preload file not found at $PRELOAD_ZLIB_FILE"
    exit 1
  fi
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
    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$BUILD_DIR/libgeotiff/$OS"
    echo "libgeotiff: Building for $key ($OS) in $BUILD_SUBDIR ..."
    echo "Source directory: $LIBGEOTIFF_SRC"
    echo "Build subdirectory: $BUILD_SUBDIR"
    EXTRA_ARGS="-DCMAKE_PREFIX_PATH=$PREFIX \
                -DCMAKE_SYSTEM_PREFIX_PATH=$PREFIX \
                -DCMAKE_FIND_ROOT_PATH=$PREFIX \
                -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
                -DCMAKE_MODULE_PATH=$EMPTY_DIR \
                -DCMAKE_PROJECT_INCLUDE_FILE=$PRELOAD_ZLIB_FILE \
                -DWITH_UTILITIES=OFF \
                -DZLIB_FOUND=TRUE \
                -DZLIB_INCLUDE_DIR=/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.2.sdk/usr/include \
                -DZLIB_LIBRARY=/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.2.sdk/usr/lib/libz.tbd \
                -DZLIB_LIBRARIES=/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.2.sdk/usr/lib/libz.tbd"
    echo "CMake arguments:"
    echo "-DPLATFORM=$OS -DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN -DENABLE_BITCODE=OFF -DCMAKE_INSTALL_PREFIX=$PREFIX -DBUILD_SHARED_LIBS=OFF -DTIFF_LIBRARY=$PREFIX/lib/libtiff.a -DTIFF_INCLUDE_DIR=$PREFIX/include $EXTRA_ARGS"
    if [ ! -d "$BUILD_SUBDIR" ]; then
      mkdir -p "$BUILD_SUBDIR"
      cd "$BUILD_SUBDIR"
      echo "Configuring new build in $(pwd)..."
      cmake -G "Unix Makefiles" -DCMAKE_TOOLCHAIN_FILE="$CMTOOLCHAIN" \
            -DPLATFORM=$OS \
            -DBUILD_DIR="$BUILD_DIR" \
            -DENABLE_BITCODE=OFF \
            -DCMAKE_INSTALL_PREFIX=$PREFIX \
            -DBUILD_SHARED_LIBS=OFF \
            -DTIFF_LIBRARY=$PREFIX/lib/libtiff.a \
            -DTIFF_INCLUDE_DIR=$PREFIX/include \
            $EXTRA_ARGS \
            "$LIBGEOTIFF_SRC"
    else
      cd "$BUILD_SUBDIR"
      echo "Using existing build directory $(pwd). Reconfiguring..."
      cmake -G "Unix Makefiles" -DPLATFORM=$OS \
            -DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN \
            -DENABLE_BITCODE=OFF \
            -DBUILD_DIR="$BUILD_DIR" \
            -DCMAKE_INSTALL_PREFIX=$PREFIX \
            -DBUILD_SHARED_LIBS=OFF \
            -DTIFF_LIBRARY=$PREFIX/lib/libtiff.a \
            -DTIFF_INCLUDE_DIR=$PREFIX/include \
            $EXTRA_ARGS \
            "$LIBGEOTIFF_SRC"
    fi
    if [ "$MODE" = "clean_only" ]; then
      echo "libgeotiff: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "libgeotiff: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}

build_geos() {
  local GEOS_SRC="$SRC_DIR/geos"
  echo "=== Building GEOS ==="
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
    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$GEOS_SRC/build_$OS"
    echo "GEOS: Building for $key ($OS) in $BUILD_SUBDIR ..."
    configure_build_dir "$GEOS_SRC" "$BUILD_SUBDIR" \
      "-DPLATFORM=$OS -DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN -DCMAKE_OSX_SYSROOT=${SDKPATH} -DENABLE_BITCODE=OFF -DCMAKE_INSTALL_PREFIX=$PREFIX -DBUILD_SHARED_LIBS=OFF"
    if [ "$MODE" = "clean_only" ]; then
      echo "GEOS: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "GEOS: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}

build_libjpeg() {
  local LIBJPEG_SRC="$SRC_DIR/libjpeg-turbo"  # Adjust this path to your libjpeg-turbo source
  echo "=== Building libjpeg-turbo ==="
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
    fi
    PREFIX="$BUILD_DIR/$key"
    BUILD_SUBDIR="$BUILD_DIR/libjpeg-turbo/$OS"
    echo "libjpeg-turbo: Building for $key ($OS) in $BUILD_SUBDIR ..."
    echo "Source directory: $LIBJPEG_SRC"
    echo "Build subdirectory: $BUILD_SUBDIR"
    configure_build_dir "$LIBJPEG_SRC" "$BUILD_SUBDIR" \
      "-DPLATFORM=$OS \
       -DIOS_PLATFORM=$IOS_PLATFORM \
       -DCMAKE_OSX_DEPLOYMENT_TARGET=$DEPLOYMENT_TARGET \
       -DENABLE_NEON=ON \
       -DCMAKE_TOOLCHAIN_FILE=$CMTOOLCHAIN \
       -DENABLE_BITCODE=OFF \
       -DCMAKE_INSTALL_PREFIX=$PREFIX \
       -DENABLE_SHARED=OFF -DENABLE_STATIC=ON \
       -DTEST_LIBTYPES=none"
    if [ "$MODE" = "clean_only" ]; then
      echo "libjpeg-turbo: Cleaning build artifacts in $(pwd)..."
      cmake --build . --target clean
    else
      [ "$MODE" = "build_with_clean" ] && echo "libjpeg-turbo: Cleaning build artifacts in $(pwd)..." && cmake --build . --target clean
      cmake --build .
      cmake --build . --target install
    fi
    cd "$BASE_DIR"
  done
}

build_pdfium() {
  echo "=== Building PDFium ==="

  DEPOT_TOOLS_URL="https://chromium.googlesource.com/chromium/tools/depot_tools.git"
  DEPOT_TOOLS_DIR="$BASE_DIR/pdfium_build_gdal_3_10/depot_tools"
  PDFIUM_DIR="$BASE_DIR/pdfium_build_gdal_3_10/pdfium"
  INSTALL_DIR="$BUILD_DIR/pdfium_install"

  # Clone or update depot_tools.
  if [ ! -d "$DEPOT_TOOLS_DIR" ]; then
    echo "Cloning depot_tools..."
    git clone "$DEPOT_TOOLS_URL" "$DEPOT_TOOLS_DIR"
  else
    echo "Updating depot_tools..."
    (cd "$DEPOT_TOOLS_DIR" && git checkout main && git pull)
  fi
  export PATH="$DEPOT_TOOLS_DIR:$PATH"
  export DEPOT_TOOLS_UPDATE=0

  # Ensure PDFium is properly checked out.
  if [ ! -d "$PDFIUM_DIR/.git" ]; then
    echo "Error: PDFium is not checked out correctly in $PDFIUM_DIR"
    exit 1
  fi

  # Configure gclient if necessary.
  if [ ! -f "$PDFIUM_DIR/.gclient" ]; then
    echo "Configuring gclient for PDFium..."
    (cd "$PDFIUM_DIR" && gclient config --unmanaged https://pdfium.googlesource.com/pdfium.git) || { echo "gclient config failed"; exit 1; }
  fi

  (cd "$PDFIUM_DIR" && gclient sync) || { echo "gclient sync failed"; exit 1; }

  mkdir -p "$INSTALL_DIR"

  # Define a simple array of platforms as colon-separated strings.
  pdfium_platforms=(
    "ios_device:$BASE_DIR/pdfium_build_gdal_3_10/args_release_ios_device.gn"
    "ios_sim_arm64:$BASE_DIR/pdfium_build_gdal_3_10/args_release_ios_sim_arm64.gn"
    "ios_sim_x64:$BASE_DIR/pdfium_build_gdal_3_10/args_release_ios_sim_x64.gn"
    "macos:$BASE_DIR/pdfium_build_gdal_3_10/args_release_mac.gn"
  )

  for entry in "${pdfium_platforms[@]}"; do
    platform="${entry%%:*}"
    ARGS_FILE="${entry#*:}"
    PLATFORM_BUILD_DIR="$PDFIUM_DIR/output/Release_$platform"
    echo "Building PDFium for $platform..."
    mkdir -p "$PLATFORM_BUILD_DIR"
    cp "$ARGS_FILE" "$PLATFORM_BUILD_DIR/args.gn"

    if [[ $platform == ios_device ]]; then
      # Prepend variable definition so GN sees it first.
      sed -i.bak '1i\
ios_automatically_manage_certs = false
' "$PLATFORM_BUILD_DIR/args.gn"
    fi

    if [[ $platform == ios* ]]; then
      echo 'if (!defined(cflags_cc)) { cflags_cc = [] }' >> "$PLATFORM_BUILD_DIR/args.gn"
      echo 'cflags_cc += [ "-include", "'"$PDFIUM_DIR/no_wordexp.h"'" ]' >> "$PLATFORM_BUILD_DIR/args.gn"
    fi

    echo "DEBUG: Contents of args.gn for $platform:"
    cat "$PLATFORM_BUILD_DIR/args.gn"

    # Run gn gen from inside the PDFium checkout so that GN finds the checkout.
    (cd "$PDFIUM_DIR" && gn gen "$PLATFORM_BUILD_DIR" --verbosity=2) || { echo "gn gen failed for $platform"; exit 1; }

    ninja -C "$PLATFORM_BUILD_DIR" pdfium || { echo "ninja build failed for $platform"; exit 1; }

    # Create install directories.
    mkdir -p "$INSTALL_DIR/$platform/lib" "$INSTALL_DIR/$platform/include/pdfium"

    # Copy the built PDFium library.
    cp "$PLATFORM_BUILD_DIR/obj/libpdfium.a" "$INSTALL_DIR/$platform/lib/"

    # Define an array of required subdirectories relative to PDFIUM_DIR.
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

    # Define an array for Abseil directories.
    abseil_dirs=(
      "third_party/abseil-cpp/absl/types"
      "third_party/abseil-cpp/absl/base"
      "third_party/abseil-cpp/absl/base/internal"
      "third_party/abseil-cpp/absl/meta"
      "third_party/abseil-cpp/absl/memory"
      "third_party/abseil-cpp/absl/types/internal"
      "third_party/abseil-cpp/absl/utility"
    )

    # Create the destination base directory for PDFium headers.
    dest_base="$INSTALL_DIR/$platform/include/pdfium"
    mkdir -p "$dest_base"

    # Loop over the required directories.
    for subdir in "${required_dirs[@]}"; do
      if [ -d "$PDFIUM_DIR/$subdir" ]; then
        echo "Copying headers from $PDFIUM_DIR/$subdir to $dest_base/$subdir..."
        mkdir -p "$dest_base/$subdir"
        rsync -av --include='*/' --include='*.h' --exclude='*' "$PDFIUM_DIR/$subdir/" "$dest_base/$subdir/"
      else
        echo "Directory $PDFIUM_DIR/$subdir does not exist; skipping."
      fi
    done

    # Loop over the Abseil directories.
    for subdir in "${abseil_dirs[@]}"; do
      if [ -d "$PDFIUM_DIR/$subdir" ]; then
        echo "Copying Abseil headers from $PDFIUM_DIR/$subdir to $dest_base/$subdir..."
        mkdir -p "$dest_base/$subdir"
        rsync -av --include='*/' --include='*.h' --exclude='*' "$PDFIUM_DIR/$subdir/" "$dest_base/$subdir/"
      else
        echo "Directory $PDFIUM_DIR/$subdir does not exist; skipping."
      fi
    done

    echo "PDFium for $platform built and installed."
  done
  
  # Combine the two simulator builds into one fat library.
  SIM_COMBINED_DIR="$INSTALL_DIR/ios_sim"
  mkdir -p "$SIM_COMBINED_DIR/lib" "$SIM_COMBINED_DIR/include/pdfium"
  echo "Combining ios_sim_arm64 and ios_sim_x64 into a fat library for the iOS Simulator..."
  lipo -create -output "$SIM_COMBINED_DIR/lib/libpdfium.a" \
    "$INSTALL_DIR/ios_sim_arm64/lib/libpdfium.a" \
    "$INSTALL_DIR/ios_sim_x64/lib/libpdfium.a"
  # Assume the headers are identical; copy from one of them.
  cp -r "$INSTALL_DIR/ios_sim_arm64/include/pdfium" "$SIM_COMBINED_DIR/include/"

  XCFRAMEWORK_OUTPUT="$BUILD_DIR/pdfium.xcframework"
  echo "Creating PDFium XCFramework at $XCFRAMEWORK_OUTPUT..."
  # Remove any existing file or directory at the output path.
  if [ -e "$XCFRAMEWORK_OUTPUT" ]; then
    echo "Removing existing XCFramework at $XCFRAMEWORK_OUTPUT..."
    rm -rf "$XCFRAMEWORK_OUTPUT" || { echo "Failed to remove existing XCFramework"; exit 1; }
  fi
  xcodebuild -create-xcframework \
    -library "$INSTALL_DIR/ios_device/lib/libpdfium.a" -headers "$INSTALL_DIR/ios_device/include/pdfium" \
    -library "$SIM_COMBINED_DIR/lib/libpdfium.a" -headers "$SIM_COMBINED_DIR/include/pdfium" \
    -library "$INSTALL_DIR/macos/lib/libpdfium.a" -headers "$INSTALL_DIR/macos/include/pdfium" \
    -output "$XCFRAMEWORK_OUTPUT"

  if [ $? -eq 0 ]; then
      echo "PDFium XCFramework created successfully at $XCFRAMEWORK_OUTPUT"
  else
      echo "Failed to create PDFium XCFramework"
      exit 1
  fi

}

################################################################################
# Function: create_fat_lib
################################################################################
create_fat_lib() {
  local lib="$1"
  local LIBNAME=""
  case "$lib" in
    sqlite3) LIBNAME="libsqlite3.a" ;;
    proj)    LIBNAME="libproj.a" ;;
    gdal)    LIBNAME="libgdal.a" ;;
    libtiff)    LIBNAME="libtiff.a" ;;
    libgeotiff) LIBNAME="libgeotiff.a" ;;
    geos)    LIBNAME="libgeos.a" ;;
    libjpeg)    LIBNAME="libjpeg.a" ;;
    pdfium)  LIBNAME="libpdfium.a" ;;
    *) echo "Unknown library: $lib"; exit 1 ;;
  esac

  echo "Creating FAT $LIBNAME for $lib..."

  # Define source paths.
  local src_iphoneos="$BUILD_DIR/iphoneos_arm64/lib/$LIBNAME"
  local src_iphonesim_arm64="$BUILD_DIR/iphonesimulator_arm64/lib/$LIBNAME"
  local src_iphonesim_x86_64="$BUILD_DIR/iphonesimulator_x86_64/lib/$LIBNAME"
  local src_macos_arm64="$BUILD_DIR/macos_arm64/lib/$LIBNAME"
  local src_macos_x86_64="$BUILD_DIR/macos_x86_64/lib/$LIBNAME"

  # Ensure destination directories exist.
  mkdir -p "$BUILD_DIR/iphoneos/lib" "$BUILD_DIR/iphonesimulator/lib" "$BUILD_DIR/macos/lib"

  # Remove any existing FAT libraries.
  rm -f "$BUILD_DIR/iphoneos/lib/$LIBNAME"
  rm -f "$BUILD_DIR/iphonesimulator/lib/$LIBNAME"
  rm -f "$BUILD_DIR/macos/lib/$LIBNAME"

  # Create FAT library for iOS devices.
  if [ -f "$src_iphoneos" ]; then
    lipo -create -output "$BUILD_DIR/iphoneos/lib/$LIBNAME" "$src_iphoneos"
  else
    echo "Warning: $src_iphoneos not found. Skipping FAT library for $lib on iphoneos."
  fi

  # Create FAT library for iOS Simulator.
  if [ -f "$src_iphonesim_arm64" ] && [ -f "$src_iphonesim_x86_64" ]; then
    lipo -create -output "$BUILD_DIR/iphonesimulator/lib/$LIBNAME" "$src_iphonesim_arm64" "$src_iphonesim_x86_64"
  else
    echo "Warning: Simulator libraries for $lib not found. Skipping FAT library for $lib on iphonesimulator."
  fi

  # Create FAT library for macOS.
  if [ -f "$src_macos_arm64" ] && [ -f "$src_macos_x86_64" ]; then
    lipo -create -output "$BUILD_DIR/macos/lib/$LIBNAME" "$src_macos_arm64" "$src_macos_x86_64"
  else
    echo "Warning: macOS libraries for $lib not found. Skipping FAT library for $lib on macos."
  fi
}

################################################################################
# Function: create_fat_libs
################################################################################
create_fat_libs() {
  echo "=== Creating FAT Libraries ==="
  mkdir -p "$BUILD_DIR/iphoneos/lib" "$BUILD_DIR/iphonesimulator/lib" "$BUILD_DIR/macos/lib"
  for lib in libtiff libgeotiff geos sqlite3 proj pdfium gdal; do
    case "$lib" in
      sqlite3) LIBNAME="libsqlite3.a" ;;
      proj)    LIBNAME="libproj.a" ;;
      gdal)    LIBNAME="libgdal.a" ;;
      libtiff) LIBNAME="libtiff.a" ;;
      libjpeg) LIBNAME="libjpeg.a" ;;
      libgeotiff) LIBNAME="libgeotiff.a" ;;
      geos)    LIBNAME="libgeos.a" ;;
    esac
    echo "Creating FAT $LIBNAME for $lib..."

    src_iphoneos="$BUILD_DIR/iphoneos_arm64/lib/$LIBNAME"
    src_iphonesim_arm64="$BUILD_DIR/iphonesimulator_arm64/lib/$LIBNAME"
    src_iphonesim_x86_64="$BUILD_DIR/iphonesimulator_x86_64/lib/$LIBNAME"
    src_macos_arm64="$BUILD_DIR/macos_arm64/lib/$LIBNAME"
    src_macos_x86_64="$BUILD_DIR/macos_x86_64/lib/$LIBNAME"

    # Check that the source files exist before creating the FAT library.
    if [ ! -f "$src_iphoneos" ]; then
      echo "Warning: $src_iphoneos not found. Skipping FAT library for $lib on iphoneos."
      continue
    fi
    if [ ! -f "$src_iphonesim_arm64" ] || [ ! -f "$src_iphonesim_x86_64" ]; then
      echo "Warning: Simulator libraries for $lib not found. Skipping FAT library for $lib on iphonesimulator."
      continue
    fi
    if [ ! -f "$src_macos_arm64" ] || [ ! -f "$src_macos_x86_64" ]; then
      echo "Warning: macOS libraries for $lib not found. Skipping FAT library for $lib on macos."
      continue
    fi

    # Remove any existing FAT libraries.
    rm -f "$BUILD_DIR/iphoneos/lib/$LIBNAME"
    rm -f "$BUILD_DIR/iphonesimulator/lib/$LIBNAME"
    rm -f "$BUILD_DIR/macos/lib/$LIBNAME"

    lipo -create -output "$BUILD_DIR/iphoneos/lib/$LIBNAME" "$src_iphoneos"
    lipo -create -output "$BUILD_DIR/iphonesimulator/lib/$LIBNAME" "$src_iphonesim_arm64" "$src_iphonesim_x86_64"
    lipo -create -output "$BUILD_DIR/macos/lib/$LIBNAME" "$src_macos_arm64" "$src_macos_x86_64"
  done
}

################################################################################
# Function: create_framework
################################################################################
create_framework() {
  local FRAMENAME="$1"
  local LIBNAME="$2"
  local PLATFORM_TYPE="$3"  # e.g. "iphoneos" or "iphonesimulator"
  
  # Framework output will be in a common directory for the platform type.
  FRAMEPATH="$BUILD_DIR/${PLATFORM_TYPE}/${FRAMENAME}.framework"
  echo "Creating framework for $FRAMENAME on $PLATFORM_TYPE at $FRAMEPATH..."

  # Remove the framework if it already exists.
  if [ -d "$FRAMEPATH" ]; then
    rm -rf "$FRAMEPATH"
  fi

  mkdir -p "${FRAMEPATH}/Versions/A/Headers"
  ln -sfh "A" "${FRAMEPATH}/Versions/Current"
  ln -shf "Versions/Current/Headers" "${FRAMEPATH}/Headers"
  ln -sfh "Versions/Current/${FRAMENAME}" "${FRAMEPATH}/${FRAMENAME}"

  # Determine the header directory.
  # For proj and geos, we assume the headers are in BUILD_DIR/<platform_type>_arm64/include/<component>
  local headerDir=""
  if [[ "$FRAMENAME" == "proj" ]] || [[ "$FRAMENAME" == "geos" ]]; then
    # For these components, the headers are in a common include folder.
    headerDir="$BUILD_DIR/${PLATFORM_TYPE}_arm64/include/$FRAMENAME"
  else
    # For others, first try include_<component>, then fallback to include/<component>
    if [ -d "$BUILD_DIR/${PLATFORM_TYPE}_arm64/include_${FRAMENAME}" ]; then
      headerDir="$BUILD_DIR/${PLATFORM_TYPE}_arm64/include_${FRAMENAME}"
    else
      headerDir="$BUILD_DIR/${PLATFORM_TYPE}_arm64/include/$FRAMENAME"
    fi
  fi

  if [ ! -d "$headerDir" ]; then
    echo "Error: Header directory for $FRAMENAME not found at expected locations."
    exit 1
  fi

  echo "Using header directory: $headerDir"
  cp -a "$headerDir/" "${FRAMEPATH}/Versions/A/Headers"

  # Copy the library from the reference build (we assume the reference is the _arm64 build for that platform type).
  cp -a "$BUILD_DIR/${PLATFORM_TYPE}_arm64/lib/$LIBNAME" "${FRAMEPATH}/Versions/A/${FRAMENAME}"
}

################################################################################
# Function: create_xcframework
################################################################################
create_xcframework() {
  local FRAMENAME="$1"
  # Remove the "lib" prefix if present
  local compName="${FRAMENAME#lib}"
  local LIBFILE="lib${compName}.a"

  local XCFRAMEWORK_DIR="$BUILD_DIR/xcf"
  mkdir -p "$XCFRAMEWORK_DIR"
  local XCFRAMEWORK_OUTPUT="$XCFRAMEWORK_DIR/${compName}.xcframework"
  echo "Creating XCFramework for $compName at $XCFRAMEWORK_OUTPUT..."

  # Remove any existing file or directory at the output path.
  if [ -e "$XCFRAMEWORK_OUTPUT" ]; then
    echo "Removing existing XCFramework at $XCFRAMEWORK_OUTPUT..."
    rm -rf "$XCFRAMEWORK_OUTPUT" || { echo "Failed to remove existing XCFramework"; exit 1; }
  fi

  xcodebuild -create-xcframework \
    -library "$BUILD_DIR/iphoneos/lib/$LIBFILE" -headers "$BUILD_DIR/iphoneos/${compName}.framework/Versions/Current/Headers" \
    -library "$BUILD_DIR/iphonesimulator/lib/$LIBFILE" -headers "$BUILD_DIR/iphonesimulator/${compName}.framework/Versions/Current/Headers" \
    -output "$XCFRAMEWORK_OUTPUT"

  if [ $? -eq 0 ]; then
      echo "XCFramework for $compName created successfully at $XCFRAMEWORK_OUTPUT"
  else
      echo "Failed to create XCFramework for $compName"
      exit 1
  fi
}

################################################################################
# Function: create_all_xcframeworks
################################################################################
create_all_xcframeworks() {
  echo "Creating fat libs for all components..."
  create_fat_libs
  echo "Creating XCFrameworks for all components..."
  #create_xcframework dummy
  create_xcframework sqlite3
  create_xcframework proj
  create_xcframework libjpeg
  create_xcframework libtiff
  create_xcframework libgeotiff
  create_xcframework geos
  create_xcframework pdfium
  create_xcframework gdal
}

################################################################################
# Main entry point: select which components to process.
################################################################################
case "$TARGET" in
  dummy)
     build_dummy
#     create_fat_lib dummy
#     create_xcframework dummy
     ;;
  sqlite)
     build_sqlite
     create_fat_lib sqlite3
     create_xcframework sqlite3
     ;;
  proj)
     build_proj
     create_fat_lib proj
     create_xcframework proj
     ;;
  libjpeg)
     build_libjpeg
     create_fat_lib libjpeg
     create_framework libjpeg libjpeg.a iphoneos
     create_framework libjpeg libjpeg.a iphonesimulator
     create_xcframework libjpeg
     ;;
  libtiff)
     build_libtiff
     create_fat_lib libtiff
     create_xcframework libtiff
     ;;
  libgeotiff)
     build_libgeotiff
     create_fat_lib libgeotiff
     create_xcframework libgeotiff
     ;;
  geos)
     build_geos
     create_fat_lib geos
     create_framework geos libgeos.a iphoneos
     create_framework geos libgeos.a iphonesimulator
     create_xcframework geos
     ;;
  pdfium)
     build_pdfium
#     create_fat_lib pdfium
#     create_xcframework pdfium
     ;;
  gdal)
     build_gdal
     create_fat_lib gdal
     create_xcframework gdal
     ;;
  all)
     build_dummy
     build_sqlite
     build_proj
     build_libjpeg
     build_libtiff
     build_libgeotiff
     build_geos
     build_pdfium
     build_gdal
     [ "$MODE" != "clean_only" ] && create_fat_libs  # or call each create_fat_lib individually
     if [ "$MODE" != "clean_only" ]; then
       create_all_xcframeworks
     fi
     ;;
  framework)
     create_all_xcframeworks
     ;;
  *)
     echo "Usage: $0 {dummy|sqlite|proj|libjpeg|libtiff|libgeotiff|geos|pdfium|gdal|all|framework} [clean]"
     exit 1
     ;;
esac

echo "Process complete."

