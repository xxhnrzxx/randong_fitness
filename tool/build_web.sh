#!/usr/bin/env bash
# Web 版构建脚本：强制 CanvasKit 本地化，避免运行时去 www.gstatic.com 拉引擎
# （国内网络拉不到 = 白屏）。背景见 README「Web 版构建」一节。
set -euo pipefail
cd "$(dirname "$0")/.."

for f in assets/fonts/NotoSansCJK-Regular.woff2 assets/fonts/NotoSansCJK-Bold.woff2; do
  if [ ! -f "$f" ]; then
    echo "缺少字体文件：$f" >&2
    echo "pubspec.yaml 已声明该字体，缺文件会构建失败。来源见 README「Web 版构建」一节。" >&2
    exit 1
  fi
done

flutter pub get
flutter build web --release --no-web-resources-cdn
echo "构建完成：build/web（CanvasKit 与字体均为本地资源，无外网依赖）"
