#!/usr/bin/env bash
# =============================================================================
# Material Icon Theme 自定义文件夹/文件图标 —— WSL2 / Linux 安装脚本
#
# 无需提前 clone 仓库，一行安装：
#   curl -fsSL https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.sh | bash
#
# 在 WSL2 中会同时搜索 Windows 侧（/mnt/c/Users/...）和 Linux 侧的编辑器。
# 支持 Positron / VS Code / VS Code Insiders / Cursor / Windsurf / VSCodium / Trae 等。
#
# 选项：
#   -y, --yes               跳过所有确认，安装到全部检测到的位置
#   -s, --source DIR        使用本地仓库目录作为图标来源（默认：脚本所在目录，否则从 GitHub 下载）
#   -r, --ref REF           从 GitHub 下载的分支/标签（默认 main）
#   -e, --extensions DIR    手动指定扩展目录（含 pkief.material-icon-theme-*），可重复
#   -c, --settings FILE     与 -e 配对使用，手动指定 settings.json
#   -h, --help              显示帮助
# =============================================================================
set -euo pipefail

REPO="Victory-Hugo/21-material-custom-icons"
REF="main"
EXT_ID="pkief.material-icon-theme"
ICON_DIR_NAME="material-custom-icons"
ASSUME_YES=0
SOURCE=""
MANUAL_EXT=()
MANUAL_SET=()

c_red=$'\e[31m'; c_grn=$'\e[32m'; c_ylw=$'\e[33m'; c_cyn=$'\e[36m'; c_rst=$'\e[0m'
[[ -t 1 ]] || { c_red=""; c_grn=""; c_ylw=""; c_cyn=""; c_rst=""; }
info() { echo "${c_cyn}[信息]${c_rst} $*"; }
ok()   { echo "${c_grn}[成功]${c_rst} $*"; }
warn() { echo "${c_ylw}[警告]${c_rst} $*"; }
die()  { echo "${c_red}[错误]${c_rst} $*" >&2; exit 1; }

usage() { sed -n '2,20p' "${BASH_SOURCE[0]:-/dev/null}" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes) ASSUME_YES=1 ;;
    -s|--source) SOURCE="${2:?缺少参数}"; shift ;;
    -r|--ref) REF="${2:?缺少参数}"; shift ;;
    -e|--extensions) MANUAL_EXT+=("${2:?缺少参数}"); shift ;;
    -c|--settings) MANUAL_SET+=("${2:?缺少参数}"); shift ;;
    -h|--help) usage ;;
    *) die "未知参数：$1（使用 -h 查看帮助）" ;;
  esac
  shift
done

# ---- 交互输入（兼容 curl | bash：从 /dev/tty 读取）---------------------------
ask() {  # ask "提示" 变量名
  local __ans=""
  if [[ -r /dev/tty ]]; then
    read -r -p "$1" __ans </dev/tty || true
  else
    die "当前没有可交互的终端。请加 -y 参数以非交互方式安装。"
  fi
  printf -v "$2" '%s' "$__ans"
}

confirm() {  # confirm "提示"  -> 0=是
  [[ $ASSUME_YES -eq 1 ]] && return 0
  local a; ask "$1 [y/N] " a
  [[ "$a" =~ ^([yY]|[yY][eE][sS]|是)$ ]]
}

# ---- 已知编辑器：显示名 | 扩展目录（相对 HOME） | settings 目录名 ------------
EDITORS=(
  "Positron|.positron/extensions|Positron"
  "VS Code|.vscode/extensions|Code"
  "VS Code Insiders|.vscode-insiders/extensions|Code - Insiders"
  "Cursor|.cursor/extensions|Cursor"
  "Windsurf|.windsurf/extensions|Windsurf"
  "VSCodium|.vscode-oss/extensions|VSCodium"
  "Trae|.trae/extensions|Trae"
  "Kiro|.kiro/extensions|Kiro"
)

is_wsl() { grep -qi microsoft /proc/version 2>/dev/null; }

# 列出所有候选“主目录|平台”
list_homes() {
  local seen=""
  if is_wsl; then
    local wp=""
    if command -v cmd.exe >/dev/null 2>&1; then
      wp="$(cd /mnt/c 2>/dev/null && cmd.exe /c 'echo %USERPROFILE%' </dev/null 2>/dev/null | tr -d '\r' || true)"
    fi
    if [[ -n "$wp" && "$wp" != *%* ]] && command -v wslpath >/dev/null 2>&1; then
      local up; up="$(wslpath -u "$wp" 2>/dev/null || true)"
      [[ -d "$up" ]] && { echo "$up|win"; seen="$up"; }
    fi
    local d
    for d in /mnt/*/Users/*/; do
      d="${d%/}"
      case "$(basename "$d")" in Public|Default|"Default User"|"All Users"|WDAGUtilityAccount) continue ;; esac
      [[ "$d" == "$seen" ]] && continue
      [[ -d "$d" ]] && echo "$d|win"
    done
  fi
  echo "$HOME|linux"
}

settings_for() {  # settings_for home platform appname
  if [[ "$2" == win ]]; then
    echo "$1/AppData/Roaming/$3/User/settings.json"
  else
    echo "${XDG_CONFIG_HOME:-$HOME/.config}/$3/User/settings.json"
  fi
}

# 返回扩展目录中最新的 material 插件目录（按版本号排序）
latest_material() {
  local d="$1"
  find "$d" -maxdepth 1 -mindepth 1 -type d -iname "${EXT_ID}-*" 2>/dev/null | sort -V | tail -n 1
}

# ---- 1. 搜索 -------------------------------------------------------------
TARGET_NAME=(); TARGET_EXT=(); TARGET_MAT=(); TARGET_SET=()

add_target() {  # name extdir settings
  local mat; mat="$(latest_material "$2")"
  local i
  for i in "${!TARGET_EXT[@]}"; do [[ "${TARGET_EXT[$i]}" == "$2" ]] && return 0; done
  TARGET_NAME+=("$1"); TARGET_EXT+=("$2"); TARGET_MAT+=("$mat"); TARGET_SET+=("$3")
}

echo
info "正在搜索已安装的 Material Icon Theme（${EXT_ID}）……"

if [[ ${#MANUAL_EXT[@]} -gt 0 ]]; then
  for i in "${!MANUAL_EXT[@]}"; do
    e="${MANUAL_EXT[$i]%/}"
    [[ -d "$e" ]] || die "指定的扩展目录不存在：$e"
    s="${MANUAL_SET[$i]:-}"
    [[ -n "$s" ]] || die "使用 -e 时必须用 -c 为每个扩展目录指定 settings.json"
    add_target "手动指定" "$e" "$s"
  done
else
  while IFS='|' read -r home plat; do
    [[ -d "$home" ]] || continue
    # 已知编辑器
    for row in "${EDITORS[@]}"; do
      IFS='|' read -r name rel app <<<"$row"
      ext="$home/$rel"
      [[ -n "$(latest_material "$ext")" ]] || continue
      tag=$([[ $plat == win ]] && echo "Windows" || echo "Linux")
      add_target "$name ($tag)" "$ext" "$(settings_for "$home" "$plat" "$app")"
    done
    # 兜底：HOME 下任意 .xxx/extensions 中装有该插件（未知/新编辑器）
    while IFS= read -r ext; do
      [[ -n "$(latest_material "$ext")" ]] || continue
      known=0
      for e in "${TARGET_EXT[@]}"; do [[ "$e" == "$ext" ]] && known=1; done
      [[ $known -eq 1 ]] && continue
      add_target "未知编辑器 ($(basename "$(dirname "$ext")"))" "$ext" ""
    done < <(find "$home" -mindepth 2 -maxdepth 2 -type d -name extensions -path "$home/.*" 2>/dev/null)
  done < <(list_homes)
fi

if [[ ${#TARGET_EXT[@]} -eq 0 ]]; then
  warn "没有在任何编辑器中找到 Material Icon Theme 官方插件。"
  echo "      请先在编辑器扩展市场搜索 “Material Icon Theme”（作者 Philipp Kief）并安装，然后重新运行本脚本。"
  echo "      如果你的编辑器装在非常规位置，可手动指定："
  echo "        bash install.sh -e <扩展目录> -c <settings.json 路径>"
  if [[ $ASSUME_YES -eq 0 ]] && confirm "是否现在手动输入扩展目录？"; then
    ask "扩展目录（包含 ${EXT_ID}-* 的文件夹）：" e
    ask "settings.json 完整路径：" s
    e="${e%/}"
    [[ -d "$e" ]] || die "目录不存在：$e"
    [[ -n "$(latest_material "$e")" ]] || warn "该目录下没有找到 ${EXT_ID}-*，仍将继续。"
    add_target "手动指定" "$e" "$s"
  else
    exit 1
  fi
fi

# 未知编辑器的 settings 路径需要用户补充
for i in "${!TARGET_EXT[@]}"; do
  if [[ -z "${TARGET_SET[$i]}" ]]; then
    if [[ $ASSUME_YES -eq 1 ]]; then
      TARGET_SET[$i]="__SKIP__"
    else
      warn "${TARGET_NAME[$i]} 的 settings.json 位置未知（扩展目录：${TARGET_EXT[$i]}）"
      ask "  请输入其 settings.json 完整路径（直接回车跳过此项）：" s
      TARGET_SET[$i]="${s:-__SKIP__}"
    fi
  fi
done

# ---- 2. 打印检测结果 -------------------------------------------------------
echo
ok "共检测到 ${#TARGET_EXT[@]} 处安装："
for i in "${!TARGET_EXT[@]}"; do
  mat="${TARGET_MAT[$i]}"; set_f="${TARGET_SET[$i]}"
  echo "  [$((i + 1))] ${TARGET_NAME[$i]}"
  if [[ -n "$mat" ]]; then
    echo "      官方插件：$(basename "$mat")"
    [[ -f "$mat/dist/material-icons.json" ]] || echo "      ${c_ylw}注意：未找到 dist/material-icons.json，插件版本可能过旧或结构不同${c_rst}"
  fi
  echo "      图标安装到：${TARGET_EXT[$i]}/${ICON_DIR_NAME}/"
  if [[ "$set_f" == "__SKIP__" ]]; then
    echo "      settings：${c_ylw}跳过此项${c_rst}"
  elif [[ -f "$set_f" ]]; then
    echo "      settings：$set_f"
  else
    echo "      settings：$set_f ${c_ylw}（不存在，将新建）${c_rst}"
  fi
done
echo

# ---- 3. 选择 ---------------------------------------------------------------
SELECTED=()
if [[ ${#TARGET_EXT[@]} -eq 1 || $ASSUME_YES -eq 1 ]]; then
  for i in "${!TARGET_EXT[@]}"; do SELECTED+=("$i"); done
else
  ask "请选择要安装的编号（如 1 或 1,3；回车或 a = 全部；q = 退出）：" sel
  sel="${sel// /}"
  [[ "$sel" =~ ^[qQ]$ ]] && { info "已取消。"; exit 0; }
  if [[ -z "$sel" || "$sel" =~ ^[aA]$ ]]; then
    for i in "${!TARGET_EXT[@]}"; do SELECTED+=("$i"); done
  else
    IFS=',' read -ra parts <<<"$sel"
    for p in "${parts[@]}"; do
      [[ "$p" =~ ^[0-9]+$ && $p -ge 1 && $p -le ${#TARGET_EXT[@]} ]] || die "无效编号：$p"
      SELECTED+=("$((p - 1))")
    done
  fi
fi
for i in "${SELECTED[@]}"; do [[ "${TARGET_SET[$i]}" == "__SKIP__" ]] && SELECTED=("${SELECTED[@]/$i}"); done
SELECTED=($(printf '%s\n' "${SELECTED[@]}" | grep -E '^[0-9]+$' | sort -un))
[[ ${#SELECTED[@]} -gt 0 ]] || die "没有可安装的目标。"

echo "将要安装到："
for i in "${SELECTED[@]}"; do echo "  - ${TARGET_NAME[$i]}"; done
confirm "确认安装？" || { info "已取消，未做任何修改。"; exit 0; }

# ---- 4. 准备图标来源 -------------------------------------------------------
command -v python3 >/dev/null 2>&1 || die "需要 python3 来安全地修改 settings.json，请先安装（如 sudo apt install python3）。"

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
is_src() { [[ -d "$1/icons" && -f "$1/associations.json" && -f "$1/scripts/merge_settings.py" ]]; }

TMP=""
cleanup() { [[ -n "$TMP" ]] && rm -rf "$TMP"; }
trap cleanup EXIT

if [[ -n "$SOURCE" ]]; then
  is_src "$SOURCE" || die "--source 目录缺少 icons/、associations.json 或 scripts/merge_settings.py：$SOURCE"
elif [[ -n "$SCRIPT_DIR" ]] && is_src "$SCRIPT_DIR"; then
  SOURCE="$SCRIPT_DIR"
  info "使用本地仓库：$SOURCE"
else
  TMP="$(mktemp -d)"
  url="https://github.com/${REPO}/archive/refs/heads/${REF}.tar.gz"
  [[ "$REF" == v* ]] && url="https://github.com/${REPO}/archive/refs/tags/${REF}.tar.gz"
  info "正在从 GitHub 下载图标包：$url"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 3 "$url" -o "$TMP/src.tar.gz" || die "下载失败，请检查网络/代理后重试。"
  elif command -v wget >/dev/null 2>&1; then
    wget -q --tries=3 "$url" -O "$TMP/src.tar.gz" || die "下载失败，请检查网络/代理后重试。"
  else
    die "需要 curl 或 wget 来下载图标包。"
  fi
  tar -xzf "$TMP/src.tar.gz" -C "$TMP" || die "解压失败。"
  SOURCE="$(find "$TMP" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
  is_src "$SOURCE" || die "下载的压缩包结构不正确。"
fi

shopt -s nullglob
svgs=("$SOURCE"/icons/*.svg)
[[ ${#svgs[@]} -gt 0 ]] || die "图标来源中没有 SVG 文件：$SOURCE/icons"

# 检查 associations.json 引用的图标都存在（文件夹含 -open）
missing="$(python3 -I - "$SOURCE" <<'PY'
import json, sys, pathlib
src = pathlib.Path(sys.argv[1])
data = json.loads((src / "associations.json").read_text(encoding="utf-8"))
if "folders" not in data and "files" not in data:
    data = {"folders": data}
need = set()
for icon in data.get("folders", {}).values():
    need |= {icon, icon + "-open"}       # 文件夹需要关闭/展开两种状态
need |= set(data.get("files", {}).values())
for n in sorted(need):
    if not (src / "icons" / f"{n}.svg").exists():
        print(n)
PY
)"
[[ -z "$missing" ]] || die "图标包缺少以下 SVG：$(echo $missing)"

# ---- 5. 安装 ---------------------------------------------------------------
fail=0
for i in "${SELECTED[@]}"; do
  echo
  info "安装到 ${TARGET_NAME[$i]} ……"
  dest="${TARGET_EXT[$i]}/${ICON_DIR_NAME}"
  if ! mkdir -p "$dest"; then warn "无法创建目录 $dest，跳过"; fail=1; continue; fi
  find "$dest" -maxdepth 1 -name '*.svg' -delete 2>/dev/null || true
  if cp "${svgs[@]}" "$dest"/; then
    ok "已复制 ${#svgs[@]} 个 SVG -> $dest"
  else
    warn "复制图标失败（可能是权限问题）：$dest"; fail=1; continue
  fi
  if ! python3 -I "$SOURCE/scripts/merge_settings.py" "${TARGET_SET[$i]}" "$SOURCE/associations.json" "$ICON_DIR_NAME"; then
    fail=1; continue
  fi
  if ! grep -q '"workbench.iconTheme"[[:space:]]*:[[:space:]]*"material-icon-theme"' "${TARGET_SET[$i]}" 2>/dev/null; then
    warn "该编辑器当前的文件图标主题不是 Material Icon Theme。"
    echo "      请在命令面板执行 “Preferences: File Icon Theme”，选择 “Material Icon Theme”。"
  fi
done

echo
if [[ $fail -eq 0 ]]; then
  ok "全部完成！请在编辑器中按 Ctrl+Shift+P 执行 “Developer: Reload Window” 使图标生效。"
else
  warn "部分目标安装失败，请查看上方信息。"
  exit 1
fi
