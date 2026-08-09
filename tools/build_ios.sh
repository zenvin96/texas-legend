#!/usr/bin/env bash
# 重新导出 iOS 资源包（只更新 pck，不动 Xcode 工程）。
#
# 为什么只导 pck：build/ios/PocketHoldem.xcodeproj 里的签名配置
# （DEVELOPMENT_TEAM 等）是在 Xcode 里手动设的，Godot 的“完整导出”
# 会重写整个工程目录并冲掉它们。日常改代码只需要更新 pck。
#
# 用法：tools/build_ios.sh
# 之后在 Xcode 里 Clean Build Folder（⇧⌘K）再 Run，否则会装到缓存的旧包。

set -euo pipefail

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PCK="$PROJECT_ROOT/build/ios/PocketHoldem.pck"

if [[ ! -x "$GODOT" ]]; then
  echo "找不到 Godot：$GODOT（可用 GODOT=/path/to/Godot 覆盖）" >&2
  exit 1
fi

echo "==> 导入资源"
"$GODOT" --headless --path "$PROJECT_ROOT" --import >/dev/null

echo "==> 导出 pck"
"$GODOT" --headless --path "$PROJECT_ROOT" --export-pack "iOS" "$PCK"

echo "==> 完成：$(ls -lh "$PCK" | awk '{print $5, $9}')"
echo "    下一步：Xcode → Product → Clean Build Folder（⇧⌘K）→ Run"
