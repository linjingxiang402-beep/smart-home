#!/usr/bin/env bash
# 把仓库根目录的 shared/devices.json 复制到 App 里（编译前运行；GitHub Actions 会自动做）
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p assets
cp ../shared/devices.json assets/devices.json
echo "已复制 shared/devices.json → app/assets/devices.json"
