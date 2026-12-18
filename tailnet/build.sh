#!/bin/sh
# Builds libs/SunwardTailnet.xcframework, Tailscale inside the app. Needs Go and Xcode.
set -e
cd "$(dirname "$0")"
MIN=17.0
OUT=$PWD/build
rm -rf "$OUT" ../libs/SunwardTailnet.xcframework
mkdir -p "$OUT" ../libs

build() { # name, SDK, Go architecture, clang target
    SDKROOT=$(xcrun --sdk "$2" --show-sdk-path)
    CLANG=$(xcrun --sdk "$2" --find clang)
    mkdir -p "$OUT/$1"
    CGO_ENABLED=1 GOOS=ios GOARCH=$3 SDKROOT=$SDKROOT \
        CC="$CLANG -target $4 -isysroot $SDKROOT" \
        go build -trimpath -tags ios -ldflags "-s -w" -buildmode=c-archive -o "$OUT/$1/libSunwardTailnet.a" .
}

build device iphoneos arm64 arm64-apple-ios$MIN
build sim-arm64 iphonesimulator arm64 arm64-apple-ios$MIN-simulator
build sim-x86_64 iphonesimulator amd64 x86_64-apple-ios$MIN-simulator

mkdir -p "$OUT/sim" "$OUT/include"
lipo -create "$OUT/sim-arm64/libSunwardTailnet.a" "$OUT/sim-x86_64/libSunwardTailnet.a" -output "$OUT/sim/libSunwardTailnet.a"
cp "$OUT/device/libSunwardTailnet.h" "$OUT/include/SunwardTailnet.h"
xcodebuild -create-xcframework \
    -library "$OUT/device/libSunwardTailnet.a" -headers "$OUT/include" \
    -library "$OUT/sim/libSunwardTailnet.a" -headers "$OUT/include" \
    -output ../libs/SunwardTailnet.xcframework
rm -rf "$OUT"
du -sh ../libs/SunwardTailnet.xcframework
