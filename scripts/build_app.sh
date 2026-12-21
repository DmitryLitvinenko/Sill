#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/cli"
APP_BUNDLE="$ROOT_DIR/dist/Sill.app"
MODULE_CACHE="${CLANG_MODULE_CACHE_PATH:-/tmp/sill-clang-cache}"
mkdir -p "$BUILD_DIR" "$MODULE_CACHE"

CLT_SWIFT_INC="/Library/Developer/CommandLineTools/usr/include/swift"
EXTRA_CC_FLAGS=()
if [[ -f "$CLT_SWIFT_INC/module.modulemap" && -f "$CLT_SWIFT_INC/bridging.modulemap" ]]; then
  : > "$BUILD_DIR/empty.modulemap"
  cat << EOF > "$BUILD_DIR/clt-vfs.yaml"
version: 0
use-external-names: false
roots:
  - name: "$CLT_SWIFT_INC"
    type: directory
    contents:
      - name: "module.modulemap"
        type: file
        external-contents: "$BUILD_DIR/empty.modulemap"
EOF
  EXTRA_CC_FLAGS+=(-vfsoverlay "$BUILD_DIR/clt-vfs.yaml" -Xcc -ivfsoverlay -Xcc "$BUILD_DIR/clt-vfs.yaml")
fi

# 1. Build SillCore module & dynamic library
CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swiftc \
  -swift-version 6 \
  -warnings-as-errors \
  -parse-as-library \
  -target arm64-apple-macosx13.0 \
  -emit-module \
  -emit-library \
  -module-name SillCore \
  -emit-module-path "$BUILD_DIR/SillCore.swiftmodule" \
  -o "$BUILD_DIR/libSillCore.dylib" \
  -Xlinker -install_name -Xlinker "@executable_path/../Frameworks/libSillCore.dylib" \
  "${EXTRA_CC_FLAGS[@]}" \
  "$ROOT_DIR"/Sources/SillCore/*.swift

# 2. Build SillApp executable
CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swiftc \
  -swift-version 6 \
  -warnings-as-errors \
  -parse-as-library \
  -target arm64-apple-macosx13.0 \
  -I "$BUILD_DIR" \
  -L "$BUILD_DIR" \
  -lSillCore \
  -framework AppKit \
  -framework SwiftUI \
  -framework Carbon \
  -framework ApplicationServices \
  "${EXTRA_CC_FLAGS[@]}" \
  "$ROOT_DIR"/Sources/SillApp/*.swift \
  -o "$BUILD_DIR/Sill"

# 3. Assemble macOS .app bundle
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Frameworks"
cp "$BUILD_DIR/Sill" "$APP_BUNDLE/Contents/MacOS/Sill"
cp "$BUILD_DIR/libSillCore.dylib" "$APP_BUNDLE/Contents/Frameworks/libSillCore.dylib"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

# Ad-hoc sign with stable bundle identifier so macOS TCC tracks Accessibility trust cleanly
codesign --force --deep --sign - --identifier com.sill.windowmanager "$APP_BUNDLE"

echo "Built and signed bundle: $APP_BUNDLE"
