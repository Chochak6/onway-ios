#!/usr/bin/env python3
"""要求 String Catalog 里每个 key 在所有 locale 都有非空译文。

为什么需要它
------------
`Localizable.xcstrings` 是 JSON，缺一条译文不会编译失败、也不会运行时报错——
页面上直接显示 key 本身（例如 `auth.register.title`）。
这种缺陷只有人肉点开每个页面才看得见，所以必须机器挡。

判据
----
1. 每个 key 的 `localizations` 必须覆盖所有出现过的 locale
2. 每个 locale 的 `stringUnit.value` 必须非空（只有空白也算空）
3. `state` 为空或缺省时也报警——Xcode 未翻译的条目 `state` 是 `new`

用法
----
    python3 scripts/lint-xcstrings-locales.py
    python3 scripts/lint-xcstrings-locales.py --catalog path/to/Localizable.xcstrings

退出码：0 = 通过；1 = 有缺失；2 = 文件或格式有问题。
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

DEFAULT_CATALOG = Path("Sources/OnwayLocalization/Resources/Localizable.xcstrings")

# 源语言：可以缺省（Xcode 以 key 本身作为源语言文案时允许不写），
# 其余 locale 一律必须显式给译文。
SOURCE_LANGUAGE = "en"


def load_catalog(path: Path) -> dict:
    if not path.is_file():
        print(f"✗ 找不到 String Catalog: {path}", file=sys.stderr)
        raise SystemExit(2)
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        print(f"✗ String Catalog 不是合法 JSON: {exc}", file=sys.stderr)
        raise SystemExit(2)


def collect_locales(strings: dict) -> list[str]:
    seen: set[str] = set()
    for entry in strings.values():
        for locale in (entry.get("localizations") or {}):
            seen.add(locale)
    return sorted(seen)


def value_of(entry: dict, locale: str) -> tuple[str | None, str | None]:
    """返回 (值, state)。"""
    loc = (entry.get("localizations") or {}).get(locale)
    if loc is None:
        return None, None
    # 复数等变体不在本项目范围内，只認 stringUnit
    unit = loc.get("stringUnit") or {}
    return unit.get("value"), unit.get("state")


def main() -> int:
    parser = argparse.ArgumentParser(description="检查 String Catalog 的 locale 完整性")
    parser.add_argument("--catalog", default=None, help="catalog 路径（默认自动定位）")
    args = parser.parse_args()

    path = Path(args.catalog) if args.catalog else (
        Path(__file__).resolve().parent.parent / DEFAULT_CATALOG
    )

    doc = load_catalog(path)
    strings = doc.get("strings") or {}
    if not strings:
        print("✗ catalog 里一个 key 都没有", file=sys.stderr)
        return 2

    locales = collect_locales(strings)
    source = doc.get("sourceLanguage") or SOURCE_LANGUAGE

    print(f"catalog: {path}")
    print(f"key 数: {len(strings)}  locale: {', '.join(locales)}  源语言: {source}")

    problems: list[str] = []

    for key in sorted(strings):
        entry = strings[key]
        localizations = entry.get("localizations") or {}

        if not localizations:
            problems.append(f"{key}: 没有任何 locale 译文（页面会直接显示 key）")
            continue

        for locale in locales:
            value, state = value_of(entry, locale)

            if locale not in localizations:
                problems.append(f"{key}: 缺少 locale '{locale}'")
                continue
            if value is None:
                problems.append(f"{key}: locale '{locale}' 没有 stringUnit.value")
                continue
            if not value.strip():
                problems.append(f"{key}: locale '{locale}' 译文为空")
                continue
            # 非源语言的条目如果还是 new，说明没真正翻译过
            if locale != source and state in (None, "new"):
                problems.append(
                    f"{key}: locale '{locale}' 的 state='{state}'（未翻译，Xcode 标为待处理）"
                )

    if problems:
        print("")
        print(f"✗ 发现 {len(problems)} 处缺失：")
        for p in problems[:80]:
            print(f"  {p}")
        if len(problems) > 80:
            print(f"  ... 另有 {len(problems) - 80} 处")
        print("")
        print("该怎么做：在 Localizable.xcstrings 里补齐对应 locale 的 stringUnit.value，")
        print("         并把 state 由 new 改为 translated。")
        return 1

    print("pass")
    return 0


if __name__ == "__main__":
    sys.exit(main())
