# GDAL iOS Builder

Build GDAL 3.10+, PROJ 9.3+, PDFium, and supporting libraries as XCFrameworks for iOS and macOS.

## What This Builds

| Library | Version | XCFramework Output |
|---------|---------|-------------------|
| SQLite | amalgamation | `sqlite.xcframework` |
| PROJ | 9.3.0 | `proj.xcframework` |
| GDAL | 3.10.0 (with PDFium PDF driver) | `gdal.xcframework` |
| PDFium | (Google PDFium, via depot_tools) | `pdfium.xcframework` |
| libtiff | 4.7.0 | `libtiff.xcframework` |
| libjpeg-turbo | latest | `libjpeg.xcframework` |
| libgeotiff | 1.7.4 | `libgeotiff.xcframework` |
| GEOS | 3.12.0 | `geos.xcframework` |

Each XCFramework contains slices for:
- **iOS device** (arm64)
- **iOS Simulator** (arm64 + x86_64 fat)
- **macOS** (arm64 + x86_64 fat)

## Prerequisites

- macOS with Xcode 15+
- [CMake](https://cmake.org/) (`brew install cmake`)
- [Ninja](https://ninja-build.org/) (`brew install ninja`) — for PDFium builds
- Homebrew-installed Boost (`brew install boost`)
- [ios-cmake toolchain](https://github.com/leetal/ios-cmake) — clone to a known path and set `CMTOOLCHAIN` in each script
- ~10GB disk space for full build

## Source Dependencies (Git Submodules)

Clone the following into the project root before building:

```
git submodule add https://github.com/OSGeo/gdal.git                   gdal
git submodule add https://github.com/OSGeo/proj.git                    proj
git submodule add https://github.com/azadkuh/sqlite-amalgamation.git   sqlite-amalgamation
git submodule add https://github.com/libjpeg-turbo/libjpeg-turbo.git   libjpeg-turbo
git submodule add https://gitlab.com/libtiff/libtiff.git               libtiff
git submodule add https://github.com/OSGeo/libgeotiff.git              libgeotiff
git submodule add https://github.com/libgeos/geos.git                  geos
git submodule add https://github.com/rouault/pdfium_build_gdal_3_10.git pdfium_build_gdal_3_10
```

See `config/submodules.reference` for the exact `.gitmodules` used.

## Build Order

Libraries have dependencies. Build in this order:

```
1. dummy        → build_scripts/build_dummy.sh
2. sqlite       → build_scripts/build_sqlite.sh
3. proj         → build_scripts/build_proj.sh          (depends: sqlite)
4. libjpeg      → build_scripts/build_libjpeg.sh
5. libtiff      → build_scripts/build_libtiff.sh
6. libgeotiff   → build_scripts/build_libgeotiff.sh    (depends: libtiff, proj)
7. geos         → build_scripts/build_geos.sh
8. pdfium       → build_scripts/build_pdfium.sh         (uses depot_tools)
9. gdal         → build_scripts/build_gdal.sh           (depends: proj, sqlite, pdfium)
```

Or use the master script to build everything:

```bash
./scripts/build_xcframework.sh all
```

To build a single library:

```bash
./scripts/build_xcframework.sh gdal
./scripts/build_xcframework.sh proj clean    # clean + rebuild
```

## Configuration

### Toolchain Path

Each build script has a `CMTOOLCHAIN` variable pointing to the ios-cmake toolchain. Update it to match your setup:

```bash
# In each script, find and update:
CMTOOLCHAIN="$HOME/dev/3rdParty/ios-cmake-master/ios.toolchain.cmake"
```

### GDAL CMake Options

See `config/gdal_cmake_options.txt` for the base CMake flags. Key options:

- `GDAL_ENABLE_DRIVER_PDF=ON` — enables the PDF geospatial driver
- `GDAL_USE_PDFIUM=ON` — uses Google's PDFium for PDF rendering
- `GDAL_USE_POPPLER=OFF` — Poppler disabled in favour of PDFium
- `OGR_ENABLE_DRIVER_SQLITE=ON` — SQLite vector driver
- `GDAL_USE_EXTERNAL_LIBS=OFF` — minimise system dependencies

### ZLib Shim

`config/preload_zlib.cmake` provides a CMake shim for ZLib on iOS. Update the SDK path if your Xcode version differs.

## Output

Built XCFrameworks are placed in `./build/`:

```
build/
  gdal.xcframework/
  proj.xcframework/
  pdfium.xcframework/
  libtiff.xcframework/
  ...
```

## Using in an Xcode Project

1. Drag the `.xcframework` files into your Xcode project.
2. Under **Frameworks, Libraries, and Embedded Content**, set them to **Do Not Embed** (they're static libraries).
3. Add linker flags if needed: `-lc++ -liconv -lz -lsqlite3`

### PROJ Database

PROJ requires `proj.db` at runtime. Include it in your app bundle's resources:

```objc
NSString *projPath = [[NSBundle mainBundle] resourcePath];
setenv("PROJ_DATA", [projPath UTF8String], 1);
```

## Versions Tested

| Component | Version |
|-----------|---------|
| GDAL | 3.10.0 / 3.10.2 headers |
| PROJ | 9.3.0 |
| PDFium | latest (via depot_tools) |
| Xcode | 16.x |
| iOS deployment target | 15.6+ |
| macOS deployment target | 10.15+ |

## License

The build scripts in this repository are provided under the MIT License.

The built libraries each have their own licenses:
- **GDAL**: MIT/X license
- **PROJ**: MIT license
- **PDFium**: BSD 3-clause (Chromium)
- **libtiff**: libtiff license (BSD-like)
- **libjpeg-turbo**: BSD / IJG license
- **libgeotiff**: MIT license
- **GEOS**: LGPL 2.1+
