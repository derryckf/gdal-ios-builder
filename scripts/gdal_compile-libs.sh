#!/bin/zsh
set -eu

# for ALL platforms
CMTOOLCHAIN=$HOME/Documents/esk/gdal3pLus/ios-cmake/ios.toolchain.cmake

# Define an array of different configurations
configurations=(
    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/iphoneos_arm64 SDKPATH=$(xcrun --sdk iphoneos --show-sdk-path) OS=OS64"
    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/iphonesimulator_arm64 SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path) OS=SIMULATORARM64"
    "PREFIX=$HOME/Documents/esk/gdal3pLus/build/iphonesimulator_x86_64 SDKPATH=$(xcrun --sdk iphonesimulator --show-sdk-path) OS=SIMULATOR64"
)

# Change to the gdal-3.10.0 directory
cd $HOME/Documents/esk/gdal3pLus/gdal-3.10.0

# Iterate through the configurations
for config in $configurations; do
    echo "start loop"
    # Split the configuration string into variables
    eval $config
    echo "config loop: OS=$OS, PREFIX=$PREFIX, SDKPATH=$SDKPATH"
    
    # Set PDFium library and include paths based on the target OS
    if [ "$OS" = "OS64" ]; then
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/ios_device/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    elif [ "$OS" = "SIMULATORARM64" ]; then
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/ios_sim_arm64/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    elif [ "$OS" = "SIMULATOR64" ]; then
        PDFIUM_LIB="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/ios_sim_x86_64/lib/libpdfium.a"
        PDFIUM_INCLUDE="/Users/simon/Documents/esk/gdal3pLus/pdfium_build_gdal_3_10/install/include/pdfium/"
    else
        echo "Unknown OS value: $OS"
        exit 1
    fi

    echo "Using PDFium lib: $PDFIUM_LIB"
    echo "Using PDFium include: $PDFIUM_INCLUDE"

    # Define GDAL_CMAKE using the current configuration and the appropriate PDFium paths
    GDAL_CMAKE="/opt/homebrew/bin/cmake -DCMAKE_TOOLCHAIN_FILE=${CMTOOLCHAIN} \
-DPLATFORM=${OS} \
-DENABLE_BITCODE=OFF \
-DCMAKE_INSTALL_PREFIX=${PREFIX} \
-DCMAKE_CXX_FLAGS=\"-I/opt/homebrew/Cellar/boost/1.86.0_2/include/ -I/Volumes/WD2TB/Documents/EskMapping/gdal3pLus/pdfium_build_gdal_3_10/pdfium/third_party/abseil-cpp\" \
-DCMAKE_LIBRARY_PATH=\"-L/opt/homebrew/Cellar/boost/1.86.0_2/lib/\" \
-DBUILD_SHARED_LIBS=OFF \
-DBUILD_APPS=OFF \
-DGDAL_USE_HDF5=OFF \
-DGDAL_USE_HDF4=OFF \
-DGDAL_USE_GEOS=OFF \
-DGDAL_USE_GIF=OFF \
-DGDAL_USE_TIFF=OFF \
-DGDAL_USE_JXL=OFF \
-DGDAL_USE_WEBP=OFF \
-DGDAL_USE_POPPLER=OFF \
-DGDAL_USE_CURL=OFF \
-DGDAL_USE_OPENSSL=OFF \
-DGDAL_USE_LIBDEFLATE=OFF \
-DGDAL_USE_ZSTD=OFF \
-DGDAL_USE_GEOTIFF_INTERNAL=ON \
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

    echo ${GDAL_CMAKE}

    # Create a build directory for this configuration
    rm -r build_$OS 2>/dev/null || true  # Remove the existing build directory if it exists
    mkdir build_$OS
    cd build_$OS

    echo $(pwd)

    # Run the CMake configuration using GDAL_CMAKE
    eval $GDAL_CMAKE

    # Build the GDAL library
    cmake --build .

    # Install the GDAL library
    cmake --build . --target install

    # Return to the parent directory
    cd ..
    echo "end loop"
done
