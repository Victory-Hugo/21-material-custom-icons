#!/usr/bin/env bash
# 安装/更新 Material Icon Theme 自定义文件夹图标到 Windows Positron（从 WSL2 执行，可重复运行）
# 用法: ./install.sh            # 默认 Windows 用户 Administrator
#       WIN_USER=xxx ./install.sh
#       EXT_ROOT=/mnt/c/Users/xxx/.vscode/extensions SETTINGS=/mnt/c/.../Code/User/settings.json ./install.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WIN_USER="${WIN_USER:-Administrator}"
EXT_ROOT="${EXT_ROOT:-/mnt/c/Users/${WIN_USER}/.positron/extensions}"
SETTINGS="${SETTINGS:-/mnt/c/Users/${WIN_USER}/AppData/Roaming/Positron/User/settings.json}"
ICON_DIR_NAME="material-custom-icons"   # 位于 extensions 目录下，与官方插件同级，不受插件更新影响
TARGET="${EXT_ROOT}/${ICON_DIR_NAME}"

[[ -d "$EXT_ROOT" ]] || { echo "[err] 扩展目录不存在: $EXT_ROOT" >&2; exit 1; }
ls -d "$EXT_ROOT"/pkief.material-icon-theme-* >/dev/null 2>&1 \
  || echo "[warn] 未检测到 pkief.material-icon-theme，请先在 Positron 中安装该插件"

mkdir -p "$TARGET"
# 同步 SVG（删除仓库中已不存在的旧图标）
find "$TARGET" -maxdepth 1 -name '*.svg' -delete
cp "$REPO_DIR"/icons/*.svg "$TARGET"/
echo "[ok] 已同步 $(ls "$TARGET"/*.svg | wc -l) 个 SVG -> $TARGET"

python3 -I "$REPO_DIR/scripts/merge_settings.py" "$SETTINGS" "$REPO_DIR/associations.json" "$ICON_DIR_NAME"
echo "[done] 在 Positron 中执行 'Developer: Reload Window' 使图标生效"
