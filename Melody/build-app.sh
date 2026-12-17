#!/bin/bash
# Build Melody.app — chạy: ./build-app.sh
# Chi tiết (nếu có lỗi) được ghi vào build.log
set -uo pipefail
cd "$(dirname "$0")"

APP_NAME="Melody"
APP_DIR="${APP_NAME}.app"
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
WORK="$(mktemp -d /tmp/melody-build.XXXXXX)"
CACHE_BIN="${HOME}/Library/Caches/Melody-build/${APP_NAME}"
mkdir -p "$(dirname "$CACHE_BIN")"

# Tắt Melody đang chạy để lần mở sau là bản mới
osascript -e "quit app \"${APP_NAME}\"" >/dev/null 2>&1 || true

# Chỉ dùng lại bản build cũ khi nội dung code y hệt lần trước.
# (Trước đây so theo giờ sửa file, nên có lúc sửa code rồi mà vẫn dùng bản cũ.)
SRC_HASH="$(cat Sources/Melody/*.swift | shasum | cut -d' ' -f1)"
if [ -f "$CACHE_BIN" ] && [ "$(cat "${CACHE_BIN}.hash" 2>/dev/null)" = "$SRC_HASH" ]; then
  cp "$CACHE_BIN" "${WORK}/${APP_NAME}"
else
  printf "🔨 Đang build Melody"
  xcrun swiftc -O -parse-as-library \
      -sdk "$SDK" -target "${ARCH}-apple-macos13.0" \
      -module-name Melody \
      Sources/Melody/*.swift \
      -o "${WORK}/${APP_NAME}" >> "$LOG" 2>&1 &
  PID=$!
  while kill -0 $PID 2>/dev/null; do sleep 3; printf "."; done
  echo ""
  wait $PID || fail "Build thất bại"
  cp "${WORK}/${APP_NAME}" "$CACHE_BIN"
  echo "$SRC_HASH" > "${CACHE_BIN}.hash"
fi

BUNDLE="${WORK}/${APP_DIR}"
mkdir -p "${BUNDLE}/Contents/MacOS" "${BUNDLE}/Contents/Resources"
cp "${WORK}/${APP_NAME}" "${BUNDLE}/Contents/MacOS/${APP_NAME}"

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
  <key>CFBundleName</key><string>${APP_NAME}</string>
  <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
  <key>CFBundleExecutable</key><string>${APP_NAME}</string>
  <key>CFBundleIdentifier</key><string>com.melody.musicplayer</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>HVN</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSFileProviderDomainUsageDescription</key><string>Melody cần đọc nhạc trong Google Drive của bạn để phát. Melody không sửa hay xoá file nào.</string>
</dict>
</plist>
PLIST

# Bản địa hoá tiếng Việt cho menu hệ thống
mkdir -p "${BUNDLE}/Contents/Resources/vi.lproj"
printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$APP_NAME" "$APP_NAME" \
  > "${BUNDLE}/Contents/Resources/vi.lproj/InfoPlist.strings"

codesign --force --deep -s - "$BUNDLE" >> "$LOG" 2>&1 || true
rm -rf "$APP_DIR"
ditto "$BUNDLE" "$APP_DIR" || fail "Không đóng gói được"
rm -rf "$WORK"

echo "✅ Xong! Đang mở Melody…"
open "$APP_DIR"
