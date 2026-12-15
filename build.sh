#!/bin/zsh
# Run from a checkout with Xcode or its command line tools installed.
set -eu
cd "$(dirname "$0")"
BUILD="$PWD/.build"
mkdir -p "$BUILD"
PARTS=(Sources/{Model,Cards,Editors,Desktop,Menu,Start}.swift)
ARGS=(-target "$(uname -m)-apple-macos14.0" -swift-version 5)
case "${1:-build}" in
    test)
        QA="$(mktemp -d "$BUILD/test.XXXXXXXX")"
        echo "Testing in $QA"
        swiftc "${ARGS[@]}" Sources/Model.swift Sources/Cards.swift Tests/Verify.swift -o "$QA/verify"
        "$QA/verify" "$QA"
        swiftc "${ARGS[@]}" -D INTEGRATION "${PARTS[@]}" Tests/Integration.swift -o "$QA/integrationTest"
        # First run exercises the UI, second run checks persistence.
        "$QA/integrationTest" "$QA"
        "$QA/integrationTest" "$QA"
        ;;
    build) ;;
    *) echo "Usage: ./build.sh [build|test]" >&2; exit 2 ;;
esac
APP="$BUILD/今日进度.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
plutil -lint Info.plist
cp Info.plist "$APP/Contents/Info.plist"
swiftc "${ARGS[@]}" -O -whole-module-optimization "${PARTS[@]}" -o "$APP/Contents/MacOS/Daymark"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
echo "Ready: $APP"
