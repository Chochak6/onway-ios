#!/usr/bin/env python3
"""把 localization/pieces/*.xcstrings 合并成 localization/Localizable.xcstrings。

## 为什么不直接用 xcstringstool

原有的所有文案 dispatch 都是单表（`NSLocalizedString(key, bundle:)` 走
`Localizable.strings`）。改成分表要动 300+ 处调用点，而任何一处漏改
都会让界面显示 key 原文 —— 那正是本项目已经踩过两次的事故形态。

所以分片只分**编辑**，不分**运行期表**：
  · 作者按功能改自己的 pieces/<feature>.xcstrings（物理文件不重叠）
  · 构建前合并成单文件、单表（运行时零改动）

这样既消掉「两张卡改同一个文案文件」的冲突，又不动任何调用点。
"""
import json
import pathlib
import sys

PIECES = pathlib.Path('localization/pieces')
OUT = pathlib.Path('localization/Localizable.xcstrings')


def main() -> int:
    if not PIECES.is_dir():
        print(f'✗ 找不到分片目录：{PIECES}', file=sys.stderr)
        return 2

    files = sorted(PIECES.glob('*.xcstrings'))
    if not files:
        print(f'✗ {PIECES} 里没有 *.xcstrings', file=sys.stderr)
        return 2

    merged: dict[str, dict] = {}
    origin: dict[str, str] = {}
    source_language = 'en'
    conflicts = []

    for f in files:
        doc = json.loads(f.read_text())
        source_language = doc.get('sourceLanguage', source_language)
        for key, entry in doc.get('strings', {}).items():
            if key in merged:
                # 同一个 key 出现在两个分片里 —— 后合并的会静默覆盖前一个，
                # 那会让「我改了文案但界面没变」变成一起查不出原因的事故。
                conflicts.append((key, origin[key], f.name))
                continue
            merged[key] = entry
            origin[key] = f.name

    if conflicts:
        print('✗ 同一个 key 出现在多个分片里：', file=sys.stderr)
        for key, a, b in conflicts[:20]:
            print(f'    {key}  ({a} 与 {b})', file=sys.stderr)
        return 1

    doc = {
        'sourceLanguage': source_language,
        'strings': dict(sorted(merged.items())),
        'version': '1.0',
    }
    OUT.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + '\n')
    print(f'已合并 {len(files)} 个分片 → {OUT}（{len(merged)} keys）')
    return 0


if __name__ == '__main__':
    sys.exit(main())
