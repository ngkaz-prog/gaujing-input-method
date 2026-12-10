#!/usr/bin/env python3
"""Convert the 九形 Rime dictionary + 關聯字 data into compact JSON for the
standalone macOS input method (Gaujing.app).

Inputs (single source of truth — do NOT regenerate the dictionary):
  <goal>/files/jiuxing.dict.yaml   — "<char>\\t<code>\\t<weight>" per line,
                                     code = 3 digits, weight = candidate order.
  <goal>/files/lua/associate_data.lua — Lua table: ["<char>"] = "<up to 9 chars>".

Outputs (written into the app bundle's Resources by the Xcode build phase):
  CodeTable.json — {"<code>": [{"char": "<char>", "weight": <int>}, ...], ...}
                   candidates per code sorted by weight descending.
  Associate.json — {"<char>": ["<char>", ...], ...} (up to 9, best first).

Usage:
  python3 tools/convert_dict.py [--dict PATH] [--assoc PATH] [--out DIR]
Defaults resolve relative to this script: ../files/jiuxing.dict.yaml,
../files/lua/associate_data.lua, ../Gaujing/Resources/.
"""

import argparse
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
STANDALONE_ROOT = HERE.parent            # .../standalone/
GOAL_ROOT = STANDALONE_ROOT.parent       # .../q9-style-input-method-mac-first/
# Canonical source (local dev, whole goal folder present). The repo build
# (GitHub Actions, repo = standalone/ only) falls back to vendor/ — a
# snapshot of the same files, re-copied whenever the canonical dict changes.
DEFAULT_DICT = GOAL_ROOT / "files" / "jiuxing.dict.yaml"
DEFAULT_ASSOC = GOAL_ROOT / "files" / "lua" / "associate_data.lua"
VENDOR_DICT = STANDALONE_ROOT / "vendor" / "gaujing.dict.yaml"
VENDOR_ASSOC = STANDALONE_ROOT / "vendor" / "associate_data.lua"
DEFAULT_OUT = STANDALONE_ROOT / "Gaujing" / "Resources"


def resolve(path: Path, fallback: Path) -> Path:
    """Use `path` if it exists, else `fallback` (vendored snapshot)."""
    return path if path.exists() else fallback

# Lua associate lines look like:   ["一"] = "個下些樣起定直般點",
ASSOC_RE = re.compile(r'^\s*\["(.)"\]\s*=\s*"([^"]*)"\s*,?\s*$')


def convert_dict(path: Path):
    """Read the Rime dict, return {code: [{char, weight}, ...]} sorted by weight desc."""
    by_code = defaultdict(list)
    seen = set()
    malformed = 0
    total = 0
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line or line.startswith("#") or line == "...":
                continue
            if line.startswith("name:") or line.startswith("version:") or \
               line.startswith("sort:") or line.startswith("use_preset") or \
               line.startswith("max_phrase") or line == "---":
                continue
            parts = line.split("\t")
            if len(parts) != 3:
                malformed += 1
                continue
            char, code, weight_s = parts
            if len(char) != 1 or len(code) != 3 or not code.isdigit():
                malformed += 1
                continue
            try:
                weight = int(weight_s)
            except ValueError:
                malformed += 1
                continue
            key = (char, code)
            if key in seen:
                malformed += 1
                continue
            seen.add(key)
            by_code[code].append({"char": char, "weight": weight})
            total += 1
    for code in by_code:
        by_code[code].sort(key=lambda c: -c["weight"])
    return dict(by_code), total, malformed


def convert_assoc(path: Path):
    """Parse the Lua associate table, return {char: [char, ...]}."""
    assoc = {}
    unparsed = 0
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip() or line.strip().startswith("--") or \
               line.strip().startswith("return") or line.strip() == "}":
                continue
            m = ASSOC_RE.match(line)
            if not m:
                unparsed += 1
                continue
            char, following = m.group(1), m.group(2)
            chars = [c for c in following if c.strip()]
            if chars:
                assoc[char] = chars
    return assoc, unparsed


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dict", type=Path, default=None,
                    help="Rime dict (default: canonical ../files/jiuxing.dict.yaml, "
                         "else vendor/gaujing.dict.yaml)")
    ap.add_argument("--assoc", type=Path, default=None,
                    help="associate Lua (default: canonical, else vendor/)")
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = ap.parse_args()

    dict_path = resolve(args.dict or DEFAULT_DICT, VENDOR_DICT)
    assoc_path = resolve(args.assoc or DEFAULT_ASSOC, VENDOR_ASSOC)
    print(f"Using dict: {dict_path}")
    print(f"Using assoc: {assoc_path}")

    by_code, total, malformed = convert_dict(dict_path)
    assoc, unparsed = convert_assoc(assoc_path)

    args.out.mkdir(parents=True, exist_ok=True)
    code_path = args.out / "CodeTable.json"
    assoc_path = args.out / "Associate.json"
    with open(code_path, "w", encoding="utf-8") as f:
        json.dump(by_code, f, ensure_ascii=False, separators=(",", ":"))
    with open(assoc_path, "w", encoding="utf-8") as f:
        json.dump(assoc, f, ensure_ascii=False, separators=(",", ":"))

    print(f"CodeTable.json: {total} entries, {len(by_code)} codes, "
          f"{malformed} malformed skipped -> {code_path}")
    print(f"Associate.json: {len(assoc)} first-chars, "
          f"{unparsed} unparsed lines skipped -> {assoc_path}")

    # Sanity checks on codes Kazper has live-verified (see GOAL.md).
    # "first" means first candidate by weight; 440's first is 裏 by
    # frequency — 言/高 are present in 440, which is what matters.
    checks = {
        "313": "醫", "950": "香", "491": "港",
        "444": "說", "670": "嘅", "470": "為", "839": "數",
    }
    failed = []
    for code, want in checks.items():
        got = [c["char"] for c in by_code.get(code, [])]
        if not got or got[0] != want:
            failed.append(f"{code}: want first={want}, got first={got[0] if got else None}")
    for code, want in (("440", "言"), ("440", "高"),
                       ("220", "成"), ("740", "成"), ("975", "乜")):
        got = [c["char"] for c in by_code.get(code, [])]
        if want not in got:
            failed.append(f"{code}: want {want} present, got {got[:4]}")
    if "醫" not in assoc or "生" not in assoc.get("醫", []):
        failed.append('associate: 醫 should list 生')
    if failed:
        print("SANITY CHECKS FAILED:", file=sys.stderr)
        for x in failed:
            print("  " + x, file=sys.stderr)
        return 1
    print("Sanity checks passed (313 醫, 950 香, 491 港, 444 說, "
          "670 嘅, 470 為, 839 數 first; 言/高 in 440; 成 in 220+740; "
          "乜 in 975; 醫→生).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
