"""把 material-icon-theme.folders/files.associations 合并进 VS Code 系编辑器的 settings.json（JSONC）。

用法: python3 -I merge_settings.py <settings.json> <associations.json> <icon_dir_name>

- 文本级替换：只改写 associations 这一个键的值，其余内容（注释、格式、顺序）原样保留
- 用户已有的其他 associations 条目保留；同名（不区分大小写）条目被更新
- 旧布局（../../../../icons/folder-x 等）自动迁移
- 写入前备份为 settings.json.bak-时间戳；写入后再次校验，失败则自动回滚
"""
import json
import re
import shutil
import sys
import time
from pathlib import Path

LEGACY = re.compile(r"^(?:\.\./)+(?:icons|material-custom-icons)/((?:folder|file)-[\w-]+)$")


def mask_comments(text: str) -> str:
    """把注释替换为空格（保留换行与字符位置），字符串内容不动。"""
    out = list(text)
    i, n, in_str = 0, len(text), False
    while i < n:
        c = text[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                out[i] = " "
                i += 1
            continue
        elif text.startswith("/*", i):
            end = text.find("*/", i + 2)
            end = n if end < 0 else end + 2
            for j in range(i, end):
                if text[j] != "\n":
                    out[j] = " "
            i = end
            continue
        i += 1
    return "".join(out)


def loads_jsonc(text: str):
    s = mask_comments(text)
    s = re.sub(r",(\s*[}\]])", r"\1", s)
    return json.loads(s if s.strip() else "{}")


def string_end(s: str, i: int) -> int:
    """s[i] == '"'，返回字符串结束引号之后的位置。"""
    i += 1
    while s[i] != '"':
        i += 2 if s[i] == "\\" else 1
    return i + 1


def value_end(s: str, i: int) -> int:
    c = s[i]
    if c == '"':
        return string_end(s, i)
    if c in "{[":
        depth = 0
        while True:
            ch = s[i]
            if ch == '"':
                i = string_end(s, i)
                continue
            if ch in "{[":
                depth += 1
            elif ch in "}]":
                depth -= 1
                if depth == 0:
                    return i + 1
            i += 1
    m = re.compile(r"[^,}\]\s]*").match(s, i)
    return m.end()


def find_key_value(s: str, key: str):
    """在顶层对象中找 key，返回 (值起点, 值终点) 或 None。"""
    depth, i, n = 0, 0, len(s)
    while i < n:
        c = s[i]
        if c == '"':
            end = string_end(s, i)
            if depth == 1 and json.loads(s[i:end]) == key:
                j = end
                while s[j].isspace():
                    j += 1
                if s[j] == ":":
                    j += 1
                    while s[j].isspace():
                        j += 1
                    return j, value_end(s, j)
            i = end
            continue
        if c in "{[":
            depth += 1
        elif c in "}]":
            depth -= 1
        i += 1
    return None


def detect_indent(text: str) -> str:
    m = re.search(r'^([ \t]+)"', text, re.M)
    return m.group(1) if m else "\t"


def render(assoc: dict, ind: str) -> str:
    if not assoc:
        return "{}"
    lines = [f"{ind}{ind}{json.dumps(k, ensure_ascii=False)}: {json.dumps(v, ensure_ascii=False)}"
             for k, v in assoc.items()]
    return "{\n" + ",\n".join(lines) + "\n" + ind + "}"


# 主题对两类图标的路径拼接方式不同（见 dist/extension/desktop/extension.cjs）：
# - 文件夹：<插件>/dist/./../icons/folder-<值>.svg —— 值的第一个 "../" 与前缀拼成 "folder-.."，
#   其后 3 个 ".." 依次抵消 folder-..、icons、插件目录，因此需要 4 个 "../"
# - 文件：  <插件>/dist/./../icons/<值>.svg —— 2 个 ".." 抵消 icons、插件目录，因此需要 2 个 "../"
SECTIONS = (
    ("folders", "material-icon-theme.folders.associations", "../../../../{d}/", "文件夹"),
    ("files", "material-icon-theme.files.associations", "../../{d}/", "文件"),
)


def load_managed(path: str) -> dict:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    if "folders" not in data and "files" not in data:  # 旧格式：只有文件夹映射
        data = {"folders": data}
    return data


def merge_key(text: str, key: str, managed: dict, prefix: str) -> tuple[str, int]:
    s = mask_comments(text)
    loc = find_key_value(s, key)
    assoc: dict = {}
    if loc:
        old = loads_jsonc(text[loc[0]:loc[1]])
        if isinstance(old, dict):
            assoc = old
    for k, v in list(assoc.items()):
        m = LEGACY.match(v) if isinstance(v, str) else None
        if m:
            assoc[k] = prefix + m.group(1)
    lower = {k.lower(): k for k in assoc}
    for name, icon in managed.items():
        assoc[lower.get(name.lower(), name)] = prefix + icon
    ind = detect_indent(text)
    block = render(assoc, ind)
    if loc:
        return text[:loc[0]] + block + text[loc[1]:], len(assoc)
    close = s.rstrip().rfind("}")
    if close < 0:
        raise ValueError("settings.json 不是一个 JSON 对象")
    k = close - 1
    while k >= 0 and s[k].isspace():
        k -= 1
    sep = "" if s[k] in "{," else ","
    return text[:k + 1] + f"{sep}\n{ind}{json.dumps(key)}: {block}" + text[k + 1:], len(assoc)


def merge(text: str, managed: dict, icon_dir: str) -> tuple[str, list]:
    loads_jsonc(text)  # 先校验，无法解析则不动文件
    if not text.strip():
        text = "{\n}\n"
    counts = []
    for sect, key, prefix, label in SECTIONS:
        if managed.get(sect):
            text, n = merge_key(text, key, managed[sect], prefix.format(d=icon_dir))
            counts.append((key, label, n))
    return text, counts


def show_context(text: str, lineno: int, colno: int, at_end: bool = False) -> None:
    """打印出错位置附近的行，并给出常见原因提示。"""
    lines = text.splitlines()
    print(f"       出错位置：第 {lineno} 行第 {colno} 列，附近内容：", file=sys.stderr)
    for n in range(max(1, lineno - 3), min(len(lines), lineno + 1) + 1):
        mark = ">>" if n == lineno else "  "
        print(f"       {mark} {n:>5} | {lines[n - 1]}", file=sys.stderr)
    if at_end:
        depth = mask_comments(text).count("{") - mask_comments(text).count("}")
        print(f"       诊断：文件在此处意外结束，括号未闭合（缺少约 {max(depth, 1)} 个 }}）。"
              "通常是文件末尾少了最后的 }，在文件最后补上即可。", file=sys.stderr)
        return
    print("       常见原因：上一行末尾缺少逗号 ,；多了/少了括号 { } [ ]；字符串引号未闭合；"
          "Windows 路径中的 \\ 未写成 \\\\。", file=sys.stderr)
    print("       提示：在编辑器中打开该文件，有红色波浪线的地方就是需要修正之处。", file=sys.stderr)


def main(settings_path: str, assoc_path: str, icon_dir: str) -> int:
    sp = Path(settings_path)
    managed = load_managed(assoc_path)
    raw = sp.read_text(encoding="utf-8-sig") if sp.exists() else ""
    try:
        new, counts = merge(raw, managed, icon_dir)
    except (ValueError, json.JSONDecodeError) as e:
        print(f"[错误] 无法解析 {sp}：{e}", file=sys.stderr)
        if isinstance(e, json.JSONDecodeError):
            show_context(raw, e.lineno, e.colno, at_end=not e.doc[e.pos:].strip())
        print("       文件未被修改。修正上述语法后重新运行即可。", file=sys.stderr)
        return 2
    if new == raw:
        print(f"[成功] settings 已是最新，无需修改：{sp}")
        return 0
    backup = None
    if sp.exists():
        backup = sp.with_name(sp.name + time.strftime(".bak-%Y%m%d%H%M%S"))
        shutil.copy2(sp, backup)
    sp.parent.mkdir(parents=True, exist_ok=True)
    sp.write_text(new, encoding="utf-8")
    try:
        data = loads_jsonc(sp.read_text(encoding="utf-8"))
        for key, _, _ in counts:
            assert isinstance(data.get(key), dict), f"缺少 {key}"
    except Exception as e:  # noqa: BLE001
        if backup:
            shutil.copy2(backup, sp)
        print(f"[错误] 写入后校验失败，已回滚：{e}", file=sys.stderr)
        return 3
    summary = "，".join(f"{label}关联 {n} 条" for _, label, n in counts)
    print(f"[成功] 已写入 {summary} -> {sp}")
    if backup:
        print(f"       原文件备份：{backup}")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print(__doc__)
        sys.exit(1)
    sys.exit(main(*sys.argv[1:4]))
