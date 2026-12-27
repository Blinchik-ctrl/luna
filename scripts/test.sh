#!/bin/bash
# Тесты логики без симулятора: SwiftPM-пакет на macOS из ссылок на Models, Engine, Sync, Store.
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); P=${1:-/tmp/luna-build/spm}
mkdir -p "$P/Sources/Luna" "$P/Tests/LunaTests"
for d in Models Engine Sync Store; do ln -sfn "$R/Luna/$d" "$P/Sources/Luna/$d"; done
for f in "$R"/LunaTests/*.swift; do ln -sf "$f" "$P/Tests/LunaTests/"; done
cat > "$P/Package.swift" <<'S'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Luna", platforms: [.macOS(.v14)], targets: [
    .target(name: "Luna", exclude: ["Models/Articles.swift"]), .testTarget(name: "LunaTests", dependencies: ["Luna"])])
S
# временные файлы не на системном диске: на заблокированном Mac защищённый файл там записать можно, а прочитать нельзя
mkdir -p "$P/tmp"; export LUNA_TEST_TMP="$P/tmp"
cd "$P" && swift test 2>&1 | grep -vE "passed|started|^\[" 
