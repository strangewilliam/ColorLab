#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/build/ColorLab.app"
BIN="$APP/Contents/MacOS/ColorLab"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -D COLORLAB_APPKIT -O -target arm64-apple-macosx13.0 \
  "$ROOT/Sources/ColorLab/ColorConverter.swift" \
  "$ROOT/Sources/ColorLab/ColorModel.swift" \
  "$ROOT/Sources/ColorLab/ColorScience.swift" \
  "$ROOT/Sources/ColorLab/GradientEngine.swift" \
  "$ROOT/Sources/ColorLab/ColorHarmony.swift" \
  "$ROOT/AppKit/Renderers.swift" \
  "$ROOT/AppKit/Controls.swift" \
  "$ROOT/AppKit/AppKitMain.swift" \
  -framework AppKit -framework CoreGraphics \
  -o "$BIN"

cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"

# 图标：二进制 icns 不入库，缺失时现场由矢量脚本生成
ICON="$ROOT/Assets/ColorLab.icns"
if [ ! -f "$ICON" ]; then
  echo "生成应用图标..."
  TMPBIN="$(mktemp -d)"
  swiftc "$ROOT/Assets/make_icon.swift" -o "$TMPBIN/make_icon"
  "$TMPBIN/make_icon" "$TMPBIN/ColorLab.iconset" >/dev/null
  iconutil -c icns "$TMPBIN/ColorLab.iconset" -o "$ICON"
  rm -rf "$TMPBIN"
fi
cp "$ICON" "$APP/Contents/Resources/ColorLab.icns"

touch "$APP"
echo "已生成: $APP"
