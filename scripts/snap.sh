#!/bin/bash
# Снимок экрана приложения без симулятора: snap.sh имя вкладка [КЛЮЧ=значение ...]. Сборка: scripts/mac-run.sh build
set -euo pipefail
APP=/tmp/luna-build/mac/Luna.app
DIR=${SNAPDIR:-/tmp/luna-build/snaps}; mkdir -p "$DIR"
N=$1; T=$2; shift 2
rm -f "$DIR/$N.png"; D=$(mktemp -d)   # своя папка данных: снимки можно запускать параллельно
env LUNA_DATA="$D" LUNA_DEMO=1 LUNA_TAB="$T" LUNA_SNAP="$DIR/$N.png" "$@" "$APP/Contents/MacOS/Luna" >"$DIR/$N.log" 2>&1 &
P=$!
for _ in $(seq 1 60); do kill -0 $P 2>/dev/null || break; sleep 0.5; done
kill $P 2>/dev/null || true
ls "$DIR/$N.png"
