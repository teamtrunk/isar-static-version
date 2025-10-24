#!/usr/bin/env bash
set -euo pipefail

export IPHONEOS_DEPLOYMENT_TARGET=12.0

# Ensure iOS targets are installed
rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios

# Prepare Clang/SDK flags so bindgen can find headers for the simulator (fixes missing assert.h)
IOS_SDKROOT=$(xcrun --sdk iphoneos --show-sdk-path)
SIM_SDKROOT=$(xcrun --sdk iphonesimulator --show-sdk-path)

# Pass extra clang args for bindgen for the arm64 simulator target specifically
# Note: bindgen reads this env var with dashes replaced by underscores
export BINDGEN_EXTRA_CLANG_ARGS_aarch64_apple_ios_sim="-isysroot ${SIM_SDKROOT} -target arm64-apple-ios -fembed-bitcode -mios-simulator-version-min=${IPHONEOS_DEPLOYMENT_TARGET}"
# Also set a generic var as fallback
export BINDGEN_EXTRA_CLANG_ARGS="-isysroot ${SIM_SDKROOT} -fembed-bitcode"

# Build device (arm64)
cargo build --target aarch64-apple-ios --release

# Build simulators: x86_64 and arm64
cargo build --target x86_64-apple-ios --release
cargo build --target aarch64-apple-ios-sim --release

# Create a universal simulator static library combining x86_64 and arm64 (sim)
SIM_UNIVERSAL_DIR=target/universal-iphonesimulator/release
mkdir -p "${SIM_UNIVERSAL_DIR}"
SIM_UNIVERSAL_LIB="${SIM_UNIVERSAL_DIR}/libisar.a"
rm -f "${SIM_UNIVERSAL_LIB}"
lipo -create \
  target/x86_64-apple-ios/release/libisar.a \
  target/aarch64-apple-ios-sim/release/libisar.a \
  -output "${SIM_UNIVERSAL_LIB}"

# Build XCFramework with device arm64 and fat simulator lib (will produce ios-arm64_x86_64-simulator slice)
rm -rf isar.xcframework
xcodebuild \
  -create-xcframework \
  -library target/aarch64-apple-ios/release/libisar.a \
  -library "${SIM_UNIVERSAL_LIB}" \
  -output isar.xcframework

# Copy to CocoaPods location
mkdir -p packages/isar_flutter_libs/ios
rm -rf packages/isar_flutter_libs/ios/isar.xcframework
cp -R isar.xcframework packages/isar_flutter_libs/ios/

# Zip artifact for distribution
rm -f isar_ios.xcframework.zip
zip -r isar_ios.xcframework.zip isar.xcframework