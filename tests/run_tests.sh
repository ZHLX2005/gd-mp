#!/usr/bin/env bash
# 运行数据层与完整目标链自动测试；可用环境变量 GODOT_BIN 指定 Godot 4.8 可执行文件
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT_BIN="${GODOT_BIN:-godot}"
# 源码包首次解压没有 .godot 缓存，需要先导入一次以注册 class_name（例如 WorldModel）
if [ ! -f ".godot/global_script_class_cache.cfg" ]; then
  echo "[run_tests] 首次运行，先导入工程资源……"
  "$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true
fi
"$GODOT_BIN" --headless --path . -s tests/test_model.gd
