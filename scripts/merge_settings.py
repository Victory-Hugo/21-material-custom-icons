"""Merge material-icon-theme folder associations into a (JSONC) settings.json.

Usage: python3 -I merge_settings.py <settings.json> <associations.json> <icon_dir_name>
Keeps all other settings; leading // comment lines are preserved; a .bak copy is written.
"""
import json
import shutil
import sys
from pathlib import Path

KEY = "material-icon-theme.folders.associations"
LEGACY_PREFIX = "../../../../icons/"


def strip_jsonc(text: str) -> str:
    out, i, n, in_str = [], 0, len(text), False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\":
                out.append(text[i + 1]); i += 1
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True; out.append(c)
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
            continue
        elif text.startswith("/*", i):
            i = text.index("*/", i) + 2
            continue
        else:
            out.append(c)
        i += 1
    s = "".join(out)
    # remove trailing commas
    import re
    return re.sub(r",(\s*[}\]])", r"\1", s)


def main(settings_path: str, assoc_path: str, icon_dir: str) -> None:
    sp = Path(settings_path)
    raw = sp.read_text(encoding="utf-8-sig") if sp.exists() else "{}"
    header = []
    for line in raw.splitlines():
        if line.strip().startswith("//"):
            header.append(line)
        else:
            break
    data = json.loads(strip_jsonc(raw) or "{}")
    prefix = f"../../{icon_dir}/"
    assoc = data.get(KEY) or {}
    # migrate stale entries from older layout
    for k, v in list(assoc.items()):
        if isinstance(v, str) and v.startswith(LEGACY_PREFIX):
            assoc[k] = prefix + v[len(LEGACY_PREFIX):]
    for folder, icon in json.loads(Path(assoc_path).read_text(encoding="utf-8")).items():
        assoc[folder] = prefix + icon
    data[KEY] = assoc
    if sp.exists():
        shutil.copy2(sp, sp.with_suffix(".json.bak"))
    body = json.dumps(data, ensure_ascii=False, indent="\t")
    sp.write_text("\n".join(header + [body]) + "\n", encoding="utf-8")
    print(f"[ok] {len(assoc)} folder associations written to {sp}")


if __name__ == "__main__":
    main(*sys.argv[1:4])
