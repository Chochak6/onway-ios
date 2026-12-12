#!/bin/bash
# l10n-baseline.sh —— L10n key 与译文「只增不减」
#
# 为什么有这条（同一失效模式已经出现过三次，2026-12-12 T243）
# ------------------------------------------------------------------
#   1. T176 / T191 各带各的 key，等 13 个 key 进主干
#   2. PR #66 的某一版把分片全删了，门禁全绿 —— 靠人看 diff 才发现
#   3. 合并时删掉主干已有的 key，界面显示 key 原文，而编译/测试/门禁全过
#
# 现有两条门禁都罩不住「本来存在、后来被删」：
#   · G-25 查「代码引用的 key 在 catalog 里存不存在」——删掉一个没人引用的 key 它不报
#   · G-26 查「分片能合并 + 分片文件按名存在」——分片在、但 key 少了，它不报
#
# 判据必须记下「曾经有过什么」，然后只增不减。
#
# 而且不止「key 名」要守，「译文」也要守
# ------------------------------------------------------------------
# 只比对 key 名会漏掉一种更隐蔽的破坏：
#
#     把 map.picker.back 的 localizations 清成 {}、key 名保留
#     → G-25 通过（名字还在）、G-26 通过、只比 key 名的基线也通过
#     → 而界面显示 key 原文
#
# 「名字在、内容没了」比「名字消失」更难发现：review 时看 key 数量没变就放过了。
# 所以基线每行记三列：key、en 是否有非空译文、zh-Hans 是否有非空译文。
#
# 数据来源：localization/Localizable.xcstrings（分片合并后的产物）
#   不直接读 pieces/ 的原因：G-26 已保证产物与分片一致；读产物能同时覆盖
#   「分片被改」与「产物被手改」两条路径。
#
# 用法
# ----
#   ./scripts/l10n-baseline.sh                          检查（不一致则 exit 1）
#   ./scripts/l10n-baseline.sh --write                  重新生成基线（显式动作）
#   ./scripts/l10n-baseline.sh --accept-removal <key>…  批准删除指定 key 并留痕
#
# 为什么「更新基线」必须是显式动作
# --------------------------------
# 若检查失败时自动重写基线，删 key 会把基线一起缩小 —— 闸门自我失效，看起来永远绿。
# 只有人显式跑 --write / --accept-removal 才改文件，而这两个动作会出现在 diff 里。
#
# 退出码：0 = 一致；1 = 有删除或译文丢失；2 = 环境/用法错误

set -uo pipefail

usage() {
  cat >&2 <<USAGE
用法：
  $(basename "${0}")                          检查 key 与译文是否只增不减
  $(basename "${0}") --write                  重新生成基线（会覆盖，需 review）
  $(basename "${0}") --accept-removal <key>…  批准删除指定 key 并写进基线履历

退出码：0 = 一致；1 = 有删除/丢失；2 = 环境或用法错误
USAGE
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

if [ ! -f localization/Localizable.xcstrings ]; then
  echo "✗ 找不到 localization/Localizable.xcstrings（请在 mobile_app/ 下运行）" >&2
  exit 2
fi

python3 - \
  --baseline "localization/keys-baseline.txt" \
  --catalog "localization/Localizable.xcstrings" \
  "$@" <<'PYEOF'
import datetime
import json
import pathlib
import sys

def parse_args(argv):
    baseline = None
    catalog = None
    mode = 'check'
    accept = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == '--baseline':
            baseline = argv[i + 1]; i += 2
        elif a == '--catalog':
            catalog = argv[i + 1]; i += 2
        elif a == '--write':
            mode = 'write'; i += 1
        elif a == '--accept-removal':
            mode = 'accept'; i += 1
            while i < len(argv) and not argv[i].startswith('--'):
                accept.append(argv[i]); i += 1
            if not accept:
                print('✗ --accept-removal 后面要跟至少一个 key', file=sys.stderr)
                return None
        else:
            print(f'✗ 未知参数：{a}', file=sys.stderr)
            return None
    if not baseline or not catalog:
        print('✗ 内部错误：缺 --baseline / --catalog', file=sys.stderr)
        return None
    return baseline, catalog, mode, accept


def has_value(entry, lang):
    loc = entry.get('localizations') or {}
    unit = (loc.get(lang) or {}).get('stringUnit') or {}
    v = unit.get('value')
    return 1 if isinstance(v, str) and v.strip() else 0


def load_catalog(path):
    doc = json.loads(pathlib.Path(path).read_text())
    out = {}
    for key, entry in (doc.get('strings') or {}).items():
        out[key] = (has_value(entry, 'en'), has_value(entry, 'zh-Hans'))
    return out


def load_baseline(path):
    rows = {}
    p = pathlib.Path(path)
    if not p.exists():
        return rows
    for line in p.read_text().splitlines():
        if not line.strip() or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) < 3:
            continue
        rows[parts[0]] = (parts[1], parts[2])
    return rows


HEADER = """# L10n key 与译文基线 —— 只增不减（由 scripts/l10n-baseline.sh 维护）
#
# 格式：<key>\\t<en 有非空译文 1/0>\\t<zh-Hans 有非空译文 1/0>
# 数据来源：localization/Localizable.xcstrings（分片合并产物）
#
# 为什么记三列而不是只记 key：只比 key 名会漏掉「清空 localizations 但保留 key 名」
# 这种破坏 —— 名字还在，界面却显示 key 原文。三列能同时守住「key 存在」与「译文还在」。
#
# 怎么更新（都必须是显式动作，不会自动发生）：
#   新增 key        → ./scripts/l10n-baseline.sh --write          （新 key 不报错，但要同步基线）
#   批准删除 key    → ./scripts/l10n-baseline.sh --accept-removal <key>
#
# 为什么更新必须是显式动作：若检查失败时自动重写，删 key 会把基线一起缩小 ——
# 闸门自我失效，看起来永远绿。显式动作会出现在 diff 里，review 时看得见。
"""


def render(rows, history):
    lines = [HEADER]
    for key in sorted(rows):
        en, zh = rows[key]
        lines.append(f'{key}\t{en}\t{zh}')
    if history:
        lines.append('')
        lines.append('# ── 删除履历（--accept-removal 追加，供 review 追溯）──')
        lines.extend(history)
    return '\n'.join(lines) + '\n'


def history_lines(path):
    p = pathlib.Path(path)
    if not p.exists():
        return []
    keep = []
    for line in p.read_text().splitlines():
        if line.startswith('# removed '):
            keep.append(line)
    return keep


def main(argv):
    parsed = parse_args(argv)
    if parsed is None:
        return 2
    baseline, catalog, mode, accept = parsed

    current = load_catalog(catalog)
    old = load_baseline(baseline)

    if mode == 'write':
        pathlib.Path(baseline).write_text(render(current, history_lines(baseline)))
        print(f'✓ 已写入基线 {baseline}（{len(current)} 个 key）')
        return 0

    if mode == 'accept':
        hist = history_lines(baseline)
        today = datetime.date.today().isoformat()
        dropped = []
        for key in accept:
            if key in old:
                del old[key]
                dropped.append(key)
                hist.append(f'# removed {today} {key}')
            else:
                print(f'⚠ {key} 不在基线里，跳过', file=sys.stderr)
        if not dropped:
            print('✗ 没有任何 key 被移除，基线未改动', file=sys.stderr)
            return 2
        pathlib.Path(baseline).write_text(render(old, hist))
        print(f'✓ 已批准删除 {len(dropped)} 个 key 并写入履历：')
        for key in dropped:
            print(f'    - {key}')
        return 0

    # ── 检查模式 ──
    if not old:
        print(f'✗ 基线文件 {baseline} 不存在或为空', file=sys.stderr)
        print('  怎么办：先跑 ./scripts/l10n-baseline.sh --write 生成首版基线并提交', file=sys.stderr)
        return 2

    missing = sorted(set(old) - set(current))
    lost_en = sorted(k for k in set(old) & set(current) if old[k][0] == '1' and current[k][0] == 0)
    lost_zh = sorted(k for k in set(old) & set(current) if old[k][1] == '1' and current[k][1] == 0)
    added = sorted(set(current) - set(old))

    problems = bool(missing or lost_en or lost_zh)

    if missing:
        print(f'✗ 有 {len(missing)} 个 key 从 catalog 里消失了（基线里有、现在没有）：')
        for k in missing[:40]:
            print(f'    - {k}')
        if len(missing) > 40:
            print(f'    …还有 {len(missing) - 40} 个')
    if lost_en:
        print(f'✗ 有 {len(lost_en)} 个 key 的 en 译文变成了空（key 名还在，界面会显示 key 原文）：')
        for k in lost_en[:40]:
            print(f'    - {k}')
        if len(lost_en) > 40:
            print(f'    …还有 {len(lost_en) - 40} 个')
    if lost_zh:
        print(f'✗ 有 {len(lost_zh)} 个 key 的 zh-Hans 译文变成了空（中文界面会显示 key 原文或英文）：')
        for k in lost_zh[:40]:
            print(f'    - {k}')
        if len(lost_zh) > 40:
            print(f'    …还有 {len(lost_zh) - 40} 个')

    if added and not problems:
        print(f'⚠ 有 {len(added)} 个新 key 尚未进基线（不失败）：')
        for k in added[:10]:
            print(f'    + {k}')
        if len(added) > 10:
            print(f'    …还有 {len(added) - 10} 个')
        print('  要让基线跟上：./scripts/l10n-baseline.sh --write')

    if problems:
        return 1

    print(f'✓ {len(current)} 个 key 与译文都在（基线一致）')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
PYEOF
exit $?
