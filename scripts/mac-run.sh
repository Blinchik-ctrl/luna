#!/bin/bash
# Проверка без симулятора: Mac Catalyst сборка + запуск на вкладке. Использование: mac-run.sh [build] TAB|only
set -euo pipefail
cd "$(dirname "$0")/.."
APP=/tmp/luna-build/mac/Luna.app
if [ "${1:-}" = build ]; then
  shift
  OUT=/tmp/luna-build/mac TARGET=arm64-apple-ios17.0-macabi SDKNAME=macosx CFG=debug scripts/build-ipa.sh 2>&1 | grep -E "error:" || true
  P=$APP/Contents/Info.plist
  /usr/libexec/PlistBuddy -c "Delete :UIDeviceFamily" -c "Add :UIDeviceFamily array" -c "Add :UIDeviceFamily:0 integer 2" -c "Delete :UIRequiredDeviceCapabilities" "$P"
  codesign -s - --force "$APP" 2>/dev/null
fi
[ "${1:-}" = only ] && exit 0   # mac-run.sh build only: собрать без запуска
pkill -x Luna || true; sleep 0.5
L=/tmp/luna-stderr.log; : > $L; open -n --stdout $L --stderr $L --env LUNA_DEMO=1 --env LUNA_TAB="${1:-0}" --env LUNA_SHEET="${2:-}" "$APP"; sleep 3
