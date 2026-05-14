# mozjpeg Android Build Setup Script
# Usage: .\setup-en.ps1

Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "mozjpeg Android Build Setup" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ""

# Create Dockerfile
Write-Host "Creating Dockerfile..." -ForegroundColor Yellow
$dockerfileContent = @'
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV ANDROID_NDK_VERSION=r25c
ENV ANDROID_NDK_HOME=/opt/android-ndk
ENV MOZJPEG_VERSION=4.1.5

RUN apt update && apt install -y \
    git cmake ninja-build nasm wget unzip curl \
    build-essential autoconf automake libtool pkg-config tree \
    && rm -rf /var/lib/apt/lists/*

RUN echo "Downloading Android NDK..." && \
    wget -q https://dl.google.com/android/repository/android-ndk-${ANDROID_NDK_VERSION}-linux.zip && \
    unzip -q android-ndk-${ANDROID_NDK_VERSION}-linux.zip && \
    mv android-ndk-${ANDROID_NDK_VERSION} ${ANDROID_NDK_HOME} && \
    rm android-ndk-${ANDROID_NDK_VERSION}-linux.zip

RUN echo "Downloading mozjpeg..." && \
    git clone --depth 1 --branch v${MOZJPEG_VERSION} https://github.com/mozilla/mozjpeg.git /src/mozjpeg

WORKDIR /src

COPY build-android.sh /src/
RUN chmod +x /src/build-android.sh

CMD ["/src/build-android.sh"]
'@
[System.IO.File]::WriteAllText("$PWD\Dockerfile", $dockerfileContent, [System.Text.Encoding]::ASCII)

# Create build-android.sh
Write-Host "Creating build-android.sh..." -ForegroundColor Yellow
$buildScriptContent = @'
#!/bin/bash

set -e

echo "======================================"
echo "mozjpeg Android Build Script"
echo "======================================"

ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-/opt/android-ndk}"
ANDROID_API_LEVEL=24
OUTPUT_DIR="/output"
SOURCE_DIR="/src/mozjpeg"
ABIS=("arm64-v8a" "armeabi-v7a")

echo ""
echo "Configuration:"
echo "  NDK: ${ANDROID_NDK_HOME}"
echo "  API Level: ${ANDROID_API_LEVEL}"
echo "  Output: ${OUTPUT_DIR}"
echo "  ABIs: ${ABIS[@]}"
echo ""

rm -rf ${OUTPUT_DIR}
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
    
    mkdir -p ${OUTPUT_DIR}/lib/${ABI}
    cp ${BUILD_DIR}/install/lib/libjpeg.so ${OUTPUT_DIR}/lib/${ABI}/
    
    echo "Stripping debug symbols..."
    ${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip \
        ${OUTPUT_DIR}/lib/${ABI}/libjpeg.so
    
    if [ ! -f "${OUTPUT_DIR}/include/jpeglib.h" ]; then
        echo "Copying headers..."
        cp ${BUILD_DIR}/install/include/*.h ${OUTPUT_DIR}/include/
    fi
    
    rm -rf ${BUILD_DIR}
    
    echo "${ABI} build complete!"
}

for ABI in "${ABIS[@]}"; do
    build_abi ${ABI}
done

echo ""
echo "========================================"
echo "Build Complete!"
echo "========================================"
echo ""
echo "Output directory structure:"
tree -L 3 ${OUTPUT_DIR} || ls -R ${OUTPUT_DIR}

echo ""
echo "File sizes:"
for ABI in "${ABIS[@]}"; do
    if [ -f "${OUTPUT_DIR}/lib/${ABI}/libjpeg.so" ]; then
        SIZE=$(du -h ${OUTPUT_DIR}/lib/${ABI}/libjpeg.so | cut -f1)
        echo "  ${ABI}: ${SIZE}"
    fi
done

cat > ${OUTPUT_DIR}/README.txt << EOF
mozjpeg Android Prebuilt Library
=================================

Version: 4.1.5
API Level: 24
Build Date: $(date)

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

EOF

echo ""
echo "Done!"
'@
$buildScriptContent = $buildScriptContent -replace "`r`n", "`n"
[System.IO.File]::WriteAllText("$PWD\build-android.sh", $buildScriptContent, [System.Text.Encoding]::ASCII)

# Create docker-compose.yml
Write-Host "Creating docker-compose.yml..." -ForegroundColor Yellow
$composeContent = @'
services:
  mozjpeg-builder:
    build:
      context: .
      dockerfile: Dockerfile
    container_name: mozjpeg-android-builder
    volumes:
      - ./output:/output
    command: /src/build-android.sh
'@
[System.IO.File]::WriteAllText("$PWD\docker-compose.yml", $composeContent, [System.Text.Encoding]::ASCII)

# Create build.ps1
Write-Host "Creating build.ps1..." -ForegroundColor Yellow
$buildPs1Content = @'
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "mozjpeg Android Build Tool" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Checking Docker..." -ForegroundColor Yellow
try {
    $dockerVersion = docker --version
    Write-Host "OK: $dockerVersion" -ForegroundColor Green
} catch {
    Write-Host "ERROR: Docker not running. Please start Docker Desktop" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Cleaning old files..." -ForegroundColor Yellow
if (Test-Path "output") {
    Remove-Item -Recurse -Force output
}
New-Item -ItemType Directory -Force -Path output | Out-Null

Write-Host ""
Write-Host "Building Docker image (5-10 minutes for first time)..." -ForegroundColor Yellow
docker-compose build

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Image build failed" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Starting mozjpeg build" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ""

$startTime = Get-Date
docker-compose up

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "ERROR: Build failed" -ForegroundColor Red
    docker-compose down
    exit 1
}

$endTime = Get-Date
$duration = $endTime - $startTime

Write-Host ""
Write-Host "=====================================" -ForegroundColor Green
Write-Host "Build Success!" -ForegroundColor Green
Write-Host "=====================================" -ForegroundColor Green
Write-Host ""
Write-Host "Time: $($duration.ToString('mm\:ss'))" -ForegroundColor Cyan
Write-Host "Output: $(Get-Location)\output" -ForegroundColor Cyan
Write-Host ""

if (Test-Path "output\lib") {
    Write-Host "Build artifacts:" -ForegroundColor Yellow
    Get-ChildItem -Path "output\lib" -Recurse -Filter "*.so" | ForEach-Object {
        $size = [math]::Round($_.Length / 1KB, 2)
        Write-Host "  $($_.Name) - $size KB" -ForegroundColor White
    }
}

Write-Host ""
Write-Host "Done!" -ForegroundColor Green

docker-compose down
'@
[System.IO.File]::WriteAllText("$PWD\build.ps1", $buildPs1Content, [System.Text.Encoding]::UTF8)

Write-Host ""
Write-Host "=====================================" -ForegroundColor Green
Write-Host "Setup Complete!" -ForegroundColor Green
Write-Host "=====================================" -ForegroundColor Green
Write-Host ""
Write-Host "Created files:" -ForegroundColor Yellow
Write-Host "  - Dockerfile" -ForegroundColor White
Write-Host "  - build-android.sh" -ForegroundColor White
Write-Host "  - docker-compose.yml" -ForegroundColor White
Write-Host "  - build.ps1" -ForegroundColor White
Write-Host ""
Write-Host "Next step:" -ForegroundColor Cyan
Write-Host "  Run: .\build.ps1" -ForegroundColor White
Write-Host ""