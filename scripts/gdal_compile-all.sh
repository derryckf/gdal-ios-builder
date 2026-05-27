#!/bin/zsh
set -eu

# For iOS builds, specify the iOS toolchain file.
CMTOOLCHAIN=$HOME/Documents/esk/gdal3pLus/ios-cmake/ios.toolchain.cmake

# Define an array of configurations.
# The first three are for iOS targets; the fourth is for a native macOS build.
configurations=(
    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/iphoneos_arm64 SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path) OS=OS64"
    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/iphonesimulator_arm64 SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path) OS=SIMULATORARM64"
#    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/iphonesimulator_x86_64 SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path) OS=SIMULATOR64"
    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/macos SDKPATH=$(xcrun --sdk macosx --show-sdk-path) OS=MACOS"
)

# Change to the GDAL source directory.
cd $HOME/Documents/esk/gdal3pLus/gdal-3.10.0

# Iterate through the configurations.
for config in $configurations; do
    echo "start loop"
    # Evaluate the configuration string to set PREFIX, SDKPATH, and OS.
    eval $config
    echo "config loop: OS=$OS, PREFIX=$PREFIX, SDKPATH=$SDKPATH"

    # Set PDFium library and include paths based on the target OS.
    if [ "$OS" = "OS64" ]; then
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/ios_device/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    elif [ "$OS" = "SIMULATORARM64" ]; then
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/ios_sim_arm64/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    elif [ "$OS" = "SIMULATOR64" ]; then
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/ios_sim_x86_64/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    elif [ "$OS" = "MACOS" ]; then
        # Adjust PDFium paths for a macOS build (modify these paths as needed).
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/macos/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    else
        echo "Unknown OS value: $OS"
        exit 1
    fi

    echo "Using PDFium lib: $PDFIUM_LIB"
    echo "Using PDFium include: $PDFIUM_INCLUDE"

if [ "$OS" = "MACOS" ]; then
    GDAL_CMAKE="/opt/homebrew/bin/cmake \
-DCMAKE_INSTALL_PREFIX=${PREFIX} \
-DCMAKE_CXX_FLAGS=\"-I/opt/homebrew/opt/boost/include/ -I/opt/homebrew/opt/xerces-c/include -I/Volumes/WD2TB/Documents/EskMapping/gdal3pLus/pdfium_build_gdal_3_10/pdfium/third_party/abseil-cpp\" \
-DCMAKE_LIBRARY_PATH=\" /opt/homebrew/opt/boost/lib/; /opt/homebrew/opt/xerces-c/lib \" \
-DBOOST_ROOT=$(brew --prefix boost) \
-DBUILD_SHARED_LIBS=OFF \
-DBUILD_APPS=ON \
-DGDAL_BUILD_OPTIONAL_DRIVERS=OFF \
-DOGR_BUILD_OPTIONAL_DRIVERS=OFF \
-DGDAL_USE_BRUNSLI=OFF\
-DGDAL_USE_GEOTIFF_INTERNAL=ON \
-DGDAL_USE_POPPLER=OFF \
-DGDAL_USE_PDFIUM=ON \
-DPDFIUM_INCLUDE_DIR=\"${PDFIUM_INCLUDE}\" \
-DPDFIUM_LIBRARY=\"${PDFIUM_LIB}\" \
-DGDAL_ENABLE_DRIVER_PDF=ON \
-DOGR_ENABLE_DRIVER_SQLITE=ON \
-DBUILD_PYTHON_BINDINGS=OFF \
-DPROJ_ROOT=${PREFIX} \
-DSQLITE3_INCLUDE_DIR=/opt/homebrew/opt/sqlite/include \
-DSQLITE3_LIBRARY=/opt/homebrew/opt/sqlite/lib/libsqlite3.dylib \
-DACCEPT_MISSING_SQLITE3_MUTEX_ALLOC=ON \
-DIconv_INCLUDE_DIR=${SDKPATH}/usr/include \
-DIconv_LIBRARY=${SDKPATH}/usr/lib/libiconv.tbd \
-DCMAKE_BUILD_TYPE=Release \
-DCMAKE_EXE_LINKER_FLAGS=\"-L/opt/homebrew/opt/xerces-c/lib -framework CoreGraphics -framework CoreFoundation -framework CoreText -framework Security -lxerces-c\" \
.."
else
        # For iOS configurations: use the iOS toolchain and do not build apps.
        GDAL_CMAKE="/opt/homebrew/bin/cmake -DCMAKE_TOOLCHAIN_FILE=${CMTOOLCHAIN} \
-DPLATFORM=${OS} \
-DENABLE_BITCODE=OFF \
-DCMAKE_INSTALL_PREFIX=${PREFIX} \
-DCMAKE_CXX_FLAGS=\"-I/opt/homebrew/opt/boost/include/ -I/Volumes/WD2TB/Documents/EskMapping/gdal3pLus/pdfium_build_gdal_3_10/pdfium/third_party/abseil-cpp\" \
-DCMAKE_LIBRARY_PATH=\"-L/opt/homebrew/opt/boost/lib/\" \
-DBUILD_SHARED_LIBS=OFF \
-DBUILD_APPS=OFF \
-DGDAL_BUILD_OPTIONAL_DRIVERS=OFF \
-DOGR_BUILD_OPTIONAL_DRIVERS=OFF \
-DGDAL_USE_BRUNSLI=OFF\
-DGDAL_USE_GEOTIFF_INTERNAL=ON \
-DGDAL_USE_POPPLER=OFF \
-DGDAL_USE_PDFIUM=ON \
-DPDFIUM_INCLUDE_DIR=\"${PDFIUM_INCLUDE}\" \
-DPDFIUM_LIBRARY=\"${PDFIUM_LIB}\" \
-DGDAL_ENABLE_DRIVER_PDF=ON \
-DOGR_ENABLE_DRIVER_SQLITE=ON \
-DBUILD_PYTHON_BINDINGS=OFF \
-DPROJ_ROOT=${PREFIX} \
-DSQLITE3_INCLUDE_DIR=${PREFIX}/include \
-DSQLITE3_LIBRARY=${PREFIX}/lib/libsqlite3.a \
-DIconv_INCLUDE_DIR=${SDKPATH}/usr \
-DIconv_LIBRARY=${SDKPATH}/usr/lib/libiconv.tbd \
-DCMAKE_BUILD_TYPE=Release \
.."
    fi

    echo "Running CMake with configuration:"
    echo ${GDAL_CMAKE}

    # Create a build directory for this configuration.
    rm -r build_$OS 2>/dev/null || true  # Remove the existing build directory if it exists.
    mkdir build_$OS
    cd build_$OS

    echo "Build directory: $(pwd)"

    # Run the CMake configuration.
    eval $GDAL_CMAKE

    # Build GDAL (and command-line tools if BUILD_APPS=ON).
    cmake --build .

    # Install the build.
    cmake --build . --target install

    # Return to the GDAL source directory.
    cd ..
    echo "end loop for OS: $OS"
done
