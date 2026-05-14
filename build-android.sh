#!/bin/bash

set -e

echo "======================================"
echo "mozjpeg Android Build Script"
echo "======================================"

ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-/opt/android-ndk}"
ANDROID_API_LEVEL=24
OUTPUT_DIR="/output"
SOURCE_DIR="/src/mozjpeg"
ABIS=("arm64-v8a" "armeabi-v7a" "x86" "x86_64")

echo ""
echo "Configuration:"
echo "  NDK: ${ANDROID_NDK_HOME}"
echo "  API Level: ${ANDROID_API_LEVEL}"
echo "  Output: ${OUTPUT_DIR}"
echo "  ABIs: ${ABIS[@]}"
echo ""

# 修复：不删除 /output 目录，只清空内容
echo "Cleaning output directory..."
rm -rf ${OUTPUT_DIR}/* 2>/dev/null || true
mkdir -p ${OUTPUT_DIR}/lib
mkdir -p ${OUTPUT_DIR}/include

build_abi() {
    local ABI=$1
    echo ""
    echo "========================================"
    echo "Building ${ABI}"
    echo "========================================"
    
    local TOOLCHAIN_FILE="${ANDROID_NDK_HOME}/build/cmake/android.toolchain.cmake"
    local BUILD_DIR="/tmp/build-${ABI}"
    
    rm -rf ${BUILD_DIR}
    mkdir -p ${BUILD_DIR}
    cd ${BUILD_DIR}
    
    echo "Configuring CMake..."
    cmake ${SOURCE_DIR} \
        -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE="${TOOLCHAIN_FILE}" \
        -DANDROID_ABI="${ABI}" \
        -DANDROID_PLATFORM=android-${ANDROID_API_LEVEL} \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${BUILD_DIR}/install" \
        -DENABLE_SHARED=ON \
        -DENABLE_STATIC=OFF \
        -DWITH_TURBOJPEG=OFF \
        -DWITH_JAVA=OFF \
        -DPNG_SUPPORTED=OFF \
        -DCMAKE_C_FLAGS="-O3 -fPIC" \
        -DCMAKE_CXX_FLAGS="-O3 -fPIC"
    
    echo "Building..."
    ninja -j$(nproc)
    
    echo "Installing..."
    ninja install
    
    echo "Copying library..."
    mkdir -p ${OUTPUT_DIR}/lib/${ABI}
    cp ${BUILD_DIR}/install/lib/libjpeg.so ${OUTPUT_DIR}/lib/${ABI}/
    
    echo "Stripping debug symbols..."
    ${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip \
        ${OUTPUT_DIR}/lib/${ABI}/libjpeg.so
    
    if [ ! -f "${OUTPUT_DIR}/include/jpeglib.h" ]; then
        echo "Copying headers..."
        cp ${BUILD_DIR}/install/include/*.h ${OUTPUT_DIR}/include/
    fi
    
    echo "${ABI} build complete!"
    
    # 显示生成的文件
    echo "Generated file:"
    ls -lh ${OUTPUT_DIR}/lib/${ABI}/libjpeg.so
}

for ABI in "${ABIS[@]}"; do
    build_abi ${ABI}
done

echo ""
echo "========================================"
echo "Build Complete!"
echo "========================================"
echo ""

# 显示所有生成的文件
echo "All generated files:"
find ${OUTPUT_DIR} -type f -name "*.so" -o -name "*.h" | sort

echo ""
echo "File sizes:"
for ABI in "${ABIS[@]}"; do
    if [ -f "${OUTPUT_DIR}/lib/${ABI}/libjpeg.so" ]; then
        SIZE=$(du -h ${OUTPUT_DIR}/lib/${ABI}/libjpeg.so | cut -f1)
        echo "  ${ABI}: ${SIZE}"
    fi
done

# 创建 README
cat > ${OUTPUT_DIR}/README.txt << 'EOF'
mozjpeg Android Prebuilt Library
=================================

Version: 4.1.1
API Level: 24

Directory Structure:
--------------------
lib/
  - arm64-v8a/libjpeg.so
  - armeabi-v7a/libjpeg.so

include/
  - jpeglib.h
  - jconfig.h
  - jmorecfg.h
  - jerror.h

Usage:
------
1. Copy lib/ to: app/src/main/jniLibs/
2. Copy include/ to: app/src/main/cpp/mozjpeg/include/
3. In CMakeLists.txt, link against libjpeg.so

Example CMakeLists.txt:
-----------------------
add_library(jpeg SHARED IMPORTED)
set_target_properties(jpeg PROPERTIES
    IMPORTED_LOCATION ${CMAKE_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}/libjpeg.so)

target_link_libraries(your_lib jpeg)
EOF

echo ""
echo "Build artifacts ready in: ${OUTPUT_DIR}"
echo "Done!"