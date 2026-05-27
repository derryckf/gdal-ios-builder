cd ~/Documents/esk/gdal3pLus

# Initialize Git repository if not already done
git init

# Create a .gitignore file to ignore generated files, e.g.:
cat > .gitignore <<EOF
build/
*.o
*.a
*.so
*.dylib
*.log
*.tmp
EOF
git add .gitignore
git commit -m "Add .gitignore"

# Add GDAL submodule (version gdal-3.10.0)
git submodule add https://github.com/OSGeo/gdal.git gdal
cd gdal
git checkout gdal-3.10.0
cd ..

# Add GEOS submodule (version 3.12.0)
git submodule add https://github.com/libgeos/geos.git geos
cd geos
git checkout 3.12.0
cd ..

# Add libgeotiff submodule (version 1.7.4)
git submodule add https://github.com/OSGeo/libgeotiff.git libgeotiff
cd libgeotiff
git checkout 1.7.4
cd ..

# Add libtiff submodule (version 4.7.0)
git submodule add https://gitlab.com/libtiff/libtiff.git libtiff
cd libtiff
git checkout libtiff-4.7.0
cd ..

# Add proj submodule (version 9.3.0)
git submodule add https://github.com/OSGeo/proj.git proj
cd proj
git checkout 9.3.0
cd ..

# Add sqlite-amalgamation submodule (adjust URL and tag as needed)
git submodule add https://github.com/sqlite/sqlite.git sqlite-amalgamation
cd sqlite-amalgamation
# For example, check out a stable version tag (adjust the tag name accordingly)
git checkout version-3.42.0
cd ..

# Add pdfium_build_gdal_3_10 submodule (adjust URL and tag as needed)
git submodule add https://github.com/rouault/pdfium_build_gdal_3_10.git pdfium_build_gdal_3_10
cd pdfium_build_gdal_3_10
git checkout <desired-tag-or-commit>
cd ..

# Add ios-cmake submodule (for example, using the master branch or a specific tag)
git submodule add https://github.com/leetal/ios-cmake.git ios-cmake
cd ios-cmake
# Optionally, checkout a specific commit or tag
git checkout master
cd ..

# Commit all submodule additions
git add .
git commit -m "Add submodules for GDAL (3.10.0), GEOS (3.12.0), libgeotiff (1.7.4), libtiff (4.7.0), proj (9.3.0), sqlite-amalgamation, pdfium_build_gdal_3_10 and ios-cmake"
