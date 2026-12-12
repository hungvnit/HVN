#!/bin/bash
# Build MayTinh.app — chạy: ./build-app.sh
# Dùng swiftc trực tiếp (không qua SwiftPM): trên máy này SwiftPM báo lỗi
# "Invalid manifest / Undefined symbols PackageDescription" do Command Line Tools cài lẫn bản cũ.
# Chi tiết (nếu có lỗi) được ghi vào build.log
set -uo pipefail
cd "$(dirname "$0")"

EXE="MayTinh"
DISPLAY_NAME="Máy Tính"
APP_DIR="${EXE}.app"
LOG="build.log"
: > "$LOG"

fail() { echo "❌ ${1}. Xem chi tiết trong build.log"; exit 1; }

if ! xcode-select -p >/dev/null 2>&1; then
  echo "❌ Chưa có Xcode Command Line Tools. Chạy: xcode-select --install"
  exit 1
fi

{
  echo "macOS $(sw_vers -productVersion) · $(uname -m)"
  xcrun swiftc --version 2>&1 | head -1
} >> "$LOG"

SDK="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"
WORK="$(mktemp -d /tmp/maytinh-build.XXXXXX)"
CACHE_BIN="${HOME}/Library/Caches/MayTinh-build/${EXE}"
mkdir -p "$(dirname "$CACHE_BIN")"

# Tắt Máy Tính đang chạy để lần mở sau là bản mới
pkill -f "${APP_DIR}/Contents/MacOS/${EXE}" >/dev/null 2>&1 || true

# Chỉ dùng lại bản build cũ khi nội dung code y hệt lần trước
SRC_HASH="$(cat Sources/MayTinh/*.swift | shasum | cut -d' ' -f1)"
if [ -f "$CACHE_BIN" ] && [ "$(cat "${CACHE_BIN}.hash" 2>/dev/null)" = "$SRC_HASH" ]; then
  cp "$CACHE_BIN" "${WORK}/${EXE}"
else
  printf "🔨 Đang build Máy Tính (vài phút)"
  xcrun swiftc -O -parse-as-library \
      -sdk "$SDK" -target "${ARCH}-apple-macos13.0" \
      -module-name MayTinh \
      Sources/MayTinh/*.swift \
      -o "${WORK}/${EXE}" >> "$LOG" 2>&1 &
  PID=$!
  while kill -0 $PID 2>/dev/null; do sleep 3; printf "."; done
  echo ""
  wait $PID || fail "Build thất bại"
  cp "${WORK}/${EXE}" "$CACHE_BIN"
  echo "$SRC_HASH" > "${CACHE_BIN}.hash"
fi

BUNDLE="${WORK}/${APP_DIR}"
mkdir -p "${BUNDLE}/Contents/MacOS" "${BUNDLE}/Contents/Resources"
cp "${WORK}/${EXE}" "${BUNDLE}/Contents/MacOS/${EXE}"

if [ -f Resources/AppIcon.png ]; then
  ICONSET="${WORK}/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z $s $s Resources/AppIcon.png --out "${ICONSET}/icon_${s}x${s}.png" >> "$LOG" 2>&1
    d=$((s * 2))
    sips -z $d $d Resources/AppIcon.png --out "${ICONSET}/icon_${s}x${s}@2x.png" >> "$LOG" 2>&1
  done
  iconutil -c icns "$ICONSET" -o "${BUNDLE}/Contents/Resources/AppIcon.icns" >> "$LOG" 2>&1 || true
fi

cat > "${BUNDLE}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>vi</string>
  <key>CFBundleLocalizations</key><array><string>vi</string></array>
  <key>CFBundleAllowMixedLocalizations</key><true/>
  <key>CFBundleName</key><string>${DISPLAY_NAME}</string>
  <key>CFBundleDisplayName</key><string>${DISPLAY_NAME}</string>
  <key>CFBundleExecutable</key><string>${EXE}</string>
  <key>CFBundleIdentifier</key><string>local.maytinh.app</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>HVN</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Bản địa hoá tiếng Việt cho menu hệ thống
mkdir -p "${BUNDLE}/Contents/Resources/vi.lproj"
printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$DISPLAY_NAME" "$DISPLAY_NAME" \
  > "${BUNDLE}/Contents/Resources/vi.lproj/InfoPlist.strings"

codesign --force --deep -s - "$BUNDLE" >> "$LOG" 2>&1 || true
rm -rf "$APP_DIR"
ditto "$BUNDLE" "$APP_DIR" || fail "Không đóng gói được"
rm -rf "$WORK"

echo "✅ Xong! Đang mở Máy Tính…"
open "$APP_DIR"
