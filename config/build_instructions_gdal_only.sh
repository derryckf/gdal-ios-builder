#!/bin/zsh

# create framework from gdal3plus atrifacts
# this just builds the xcf frameworks for the GDAl project for IOS

# Build the librarys for the xcf

LIBNAME="libgdal"
cp $HOME/Documents/esk/gdal3pLus/build/iphoneos_arm64/include/* $HOME/Documents/esk/gdal3pLus/build/include_gdal/
lipo -create -output $HOME/Documents/esk/gdal3pLus/build/iphoneos/lib/${LIBNAME}.a $HOME/Documents/esk/gdal3pLus/build/iphoneos_arm64/lib/${LIBNAME}.a
lipo -create -output $HOME/Documents/esk/gdal3pLus/build/iphonesimulator/lib/${LIBNAME}.a $HOME/Documents/esk/gdal3pLus/build/iphonesimulator_arm64/lib/${LIBNAME}.a $HOME/Documents/esk/gdal3pLus/build/iphonesimulator_x86_64/lib/${LIBNAME}.a

# Setup Framework directory structure
FRAMENAME=gdal
LIBNAME=libgdal
PLATFORM=iphoneos
FRAMEPATH="$HOME/Documents/esk/gdal3pLus/build/${PLATFORM}/${FRAMENAME}.framework"

cp -a "${HOME}/Documents/esk/gdal3pLus/build/include_${FRAMENAME}/" "${FRAMEPATH}/Versions/A/Headers"
cp -a "${HOME}/Documents/esk/gdal3pLus/build/${PLATFORM}/lib/${LIBNAME}.a" "${FRAMEPATH}/Versions/A/${FRAMENAME}"

FRAMENAME=gdal
LIBNAME=libgdal
PLATFORM=iphonesimulator
FRAMEPATH="$HOME/Documents/esk/gdal3pLus/build/${PLATFORM}/${FRAMENAME}.framework"

cp -a "${HOME}/Documents/esk/gdal3pLus/build/include_${FRAMENAME}/" "${FRAMEPATH}/Versions/A/Headers"
cp -a "${HOME}/Documents/esk/gdal3pLus/build/${PLATFORM}/lib/${LIBNAME}.a" "${FRAMEPATH}/Versions/A/${FRAMENAME}"


# build the framework
FRAMENAME=gdal
HOME1=/Volumes/WD2TB
rm -r  ${HOME1}/Documents/EskMapping/gdal3pLus/build/xcf/gdal.xcframework
xcodebuild -create-xcframework \
-library "${HOME1}/Documents/EskMapping/gdal3pLus/build/iphoneos/lib/lib${FRAMENAME}.a" -headers "${HOME1}/Documents/EskMapping/gdal3pLus/build/iphoneos/${FRAMENAME}.framework/Versions/Current/Headers" \
-library "${HOME1}/Documents/EskMapping/gdal3pLus/build/iphonesimulator/lib/lib${FRAMENAME}.a" -headers "${HOME1}/Documents/EskMapping/gdal3pLus/build/iphonesimulator/${FRAMENAME}.framework/Versions/Current/Headers" \
-output "${HOME1}/Documents/EskMapping/gdal3pLus/build/xcf/${FRAMENAME}.xcframework"

# remove duplicated h files
rm  "${HOME1}/Documents/EskMapping/gdal3pLus/build/xcf/gdal.xcframework/ios-arm64/Headers/proj*"
rm  "${HOME1}/Documents/EskMapping/gdal3pLus/build/xcf/gdal.xcframework/ios-arm64/Headers/sqlite*"

