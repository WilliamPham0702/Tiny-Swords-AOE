#!/usr/bin/env bash
# Chuẩn bị trước khi build iOS: giải nén ảnh Tiny Swords từ Resources/*.zip (dùng script của bản web),
# chép ảnh vào ios/Assets và dữ liệu bản đồ vào gói GameCore. Chạy từ gốc repo.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
[ -d node_modules/adm-zip ] || npm ci --no-audit --no-fund
node scripts/extract-assets.mjs
rm -rf ios/Assets
mkdir -p ios/Assets
cp -R public/assets/free public/assets/update010 ios/Assets/
find ios/Assets -name '*.aseprite' -delete
mkdir -p ios/GameCore/Sources/GameCore/Resources
cp src/data/local-maps.json src/data/europe-grid.json src/data/world-grid.json ios/GameCore/Sources/GameCore/Resources/
echo "[ios] đã chuẩn bị ảnh và dữ liệu bản đồ"
