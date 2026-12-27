#!/bin/bash
# Сборка unsigned .ipa без xcodebuild (в Xcode нет iOS-платформы, симулятор ~8 ГБ не ставим).
# shortcut: собираем swiftc+actool вручную; если поставить iOS-платформу, заменить на xcodebuild archive.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=${OUT:-/tmp/luna-build/manual}
TARGET=${TARGET:-arm64-apple-ios17.0}      # для Mac-проверки: arm64-apple-ios17.0-macabi
SDKNAME=${SDKNAME:-iphoneos}               # для Mac-проверки: macosx
VERSION=$(grep MARKETING_VERSION project.yml | head -1 | tr -dc '0-9.'); BUILD=$(grep CURRENT_PROJECT_VERSION project.yml | head -1 | tr -dc '0-9')
rm -rf "$OUT" && mkdir -p "$OUT"
if [ "$SDKNAME" = macosx ]; then APP="$OUT/Luna.app"; BIN="$APP/Contents/MacOS"; RES="$APP/Contents/Resources"; PL="$APP/Contents/Info.plist";
else APP="$OUT/Payload/Luna.app"; BIN="$APP"; RES="$APP"; PL="$APP/Info.plist"; fi
mkdir -p "$BIN" "$RES"
SDK=$(xcrun --sdk "$SDKNAME" --show-sdk-path)
CFG=${CFG:-release}
FLAGS=(-O); [ "$CFG" = debug ] && FLAGS=(-Onone -DDEBUG)
EXTRA=(); [ "$SDKNAME" = macosx ] && EXTRA=(-Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift")
xcrun swiftc -target "$TARGET" -sdk "$SDK" "${FLAGS[@]}" ${EXTRA[@]+"${EXTRA[@]}"} -swift-version 5 -wmo -parse-as-library \
  -module-name Luna $(find Luna -name '*.swift') -o "$BIN/Luna" -Xlinker -rpath -Xlinker /usr/lib/swift
PLATFORM=iphoneos; [ "$SDKNAME" = macosx ] && PLATFORM=macosx
cp Luna/Resources/* "$RES"/   # текстуры луны NASA
xcrun actool Luna/Assets.xcassets --compile "$RES" --platform "$PLATFORM" --minimum-deployment-target 17.0 \
  --app-icon AppIcon --accent-color AccentColor --target-device iphone \
  ${CATALYST:+--ui-framework-family uikit} --output-partial-info-plist "$OUT/partial.plist" >/dev/null || true  # без симулятора actool не делает Assets.car, но иконки PNG и plist выдаёт
cat > "$PL" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.example.luna</string>
<key>CFBundleName</key><string>Luna</string>
<key>CFBundleDisplayName</key><string>Луна</string>
<key>CFBundleExecutable</key><string>Luna</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleDevelopmentRegion</key><string>ru</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>MinimumOSVersion</key><string>17.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UIRequiredDeviceCapabilities</key><array><string>arm64</string></array>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
<key>NSFaceIDUsageDescription</key><string>Face ID защищает ваши записи от посторонних.</string>
<key>LSApplicationCategoryType</key><string>public.app-category.healthcare-fitness</string>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
<key>DTPlatformName</key><string>iphoneos</string>
<key>DTSDKName</key><string>iphoneos$(xcrun --sdk iphoneos --show-sdk-version)</string>
<key>UIStatusBarStyle</key><string>UIStatusBarStyleDefault</string>
</dict></plist>
PL
/usr/libexec/PlistBuddy -c "Merge $OUT/partial.plist" "$PL" >/dev/null
# без симулятора actool даёт только @2x; на iPhone с @3x-экраном иконка была бы размытой
[ "$SDKNAME" = macosx ] || sips -z 180 180 Luna/Assets.xcassets/AppIcon.appiconset/icon.png --out "$RES/AppIcon60x60@3x.png" >/dev/null
if [ "$SDKNAME" = macosx ]; then
  /usr/libexec/PlistBuddy -c "Delete :LSRequiresIPhoneOS" -c "Delete :CFBundleSupportedPlatforms" -c "Delete :DTPlatformName" -c "Delete :MinimumOSVersion" -c "Add :LSMinimumSystemVersion string 14.0" "$PL"
  codesign -s - --force "$APP"; echo "$APP"
else
  (cd "$OUT" && rm -f Luna.ipa && zip -qry Luna.ipa Payload)
  echo "$OUT/Luna.ipa"
fi
