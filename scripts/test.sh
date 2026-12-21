#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/cli"
MODULE_CACHE="${CLANG_MODULE_CACHE_PATH:-/tmp/sill-clang-cache}"
mkdir -p "$BUILD_DIR" "$MODULE_CACHE"

FRAMEWORKS_DIR="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
TESTING_PLUGIN="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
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

# 1. Build SillCore library module
CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swiftc \
  -swift-version 6 \
  -warnings-as-errors \
  -enable-testing \
  -parse-as-library \
  -emit-module \
  -emit-library \
  -module-name SillCore \
  -emit-module-path "$BUILD_DIR/SillCore.swiftmodule" \
  -o "$BUILD_DIR/libSillCore.dylib" \
  -Xlinker -install_name -Xlinker "@rpath/libSillCore.dylib" \
  "${EXTRA_CC_FLAGS[@]}" \
  "$ROOT_DIR"/Sources/SillCore/*.swift

# 2. Generate lightweight Swift Testing entry point
cat << 'EOF' > "$BUILD_DIR/TestMain.swift"
import Darwin
import Testing

@main
struct SillTestRunner {
    static func main() async {
        let exitCode: CInt = await Testing.__swiftPMEntryPoint()
        exit(exitCode)
    }
}
EOF

# 3. Compile and run SillCoreTests
CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swiftc \
  -swift-version 6 \
  -warnings-as-errors \
  -parse-as-library \
  -I "$BUILD_DIR" \
  -L "$BUILD_DIR" \
  -lSillCore \
  -F "$FRAMEWORKS_DIR" \
  -framework Testing \
  -plugin-path "$TESTING_PLUGIN" \
  -Xlinker -rpath -Xlinker "$BUILD_DIR" \
  -Xlinker -rpath -Xlinker "$FRAMEWORKS_DIR" \
  "${EXTRA_CC_FLAGS[@]}" \
  "$ROOT_DIR"/Tests/SillCoreTests/*.swift \
  "$BUILD_DIR/TestMain.swift" \
  -o "$BUILD_DIR/SillCoreTests"

"$BUILD_DIR/SillCoreTests"
