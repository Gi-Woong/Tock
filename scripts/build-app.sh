#!/bin/bash
# Tock.app 만들기: 릴리스 빌드 → 앱 번들 조립 → 애드혹 서명 → zip · dmg
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.5.1}"
# .noindex: 개발용 앱이 Spotlight와 앱 목록에 설치된 앱과 함께 두 개로 보이지 않게
APP="build/app.noindex/Tock.app"

# Apple Silicon + Intel 유니버설 바이너리
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Tock"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Tock"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
cp -R Resources/Licenses "$APP/Contents/Resources/Licenses"

# 앱 아이콘
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/Icon/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d Resources/Icon/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Tock</string>
  <key>CFBundleDisplayName</key><string>Tock</string>
  <key>CFBundleIdentifier</key><string>dev.tock.floatingclock</string>
  <key>CFBundleExecutable</key><string>Tock</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>ko</string>
  <key>CFBundleLocalizations</key>
  <array>
    <string>ko</string><string>en</string><string>ja</string><string>zh-Hans</string><string>zh-Hant</string>
    <string>es</string><string>fr</string><string>de</string><string>it</string><string>pt-BR</string>
    <string>ru</string><string>hi</string><string>th</string>
  </array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>다음 일정을 시계에 표시하려고 캘린더를 읽습니다. Tock reads your calendar to show the next event on the clock.</string>
  <key>ATSApplicationFontsPath</key><string>Fonts</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
# 배포용 zip (ditto 는 확장 속성·서명을 보존)
ditto -c -k --keepParent "$APP" "build/Tock-${VERSION}.zip"
# 배포용 dmg: 앱과 응용 프로그램 폴더 바로가기
DMG="build/Tock-${VERSION}.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Tock.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Tock" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null 2>&1
echo "만들었음: $(pwd)/$APP"
echo "배포 파일: $(pwd)/$DMG"
echo "배포 파일: $(pwd)/build/Tock-${VERSION}.zip"
