#!/usr/bin/env python3
"""验收命令 lint —— 拦掉「写的时候就注定失败/注定通过」的验收。

## 为什么要有它

本项目三次因为**验收命令本身是坏的**而误判：

1. `{"kind":"file","path":...}` —— 工具不支持这个 kind，缺 run 时
   `execSync(undefined)` 抛 TypeError，该项**恒定失败**（T36 真实发生）
2. `grep -c 'error:'` 不带 `|| true` —— 零匹配时退出码是 1，
   于是「0 个错误」反而被判失败（T37 真实发生）
3. `grep -cE 'as!|try!' <目录>` 漏 `-r` —— 报 `Is a directory`、exit 2，
   永远不可能通过（T37 真实发生）

这三条的共同点：**写验收的人（Lead）没有跑过它**。
所以把「跑一遍」变成建卡前必须过的一道机器检查。

## 用法

    python3 mobile_app/scripts/lint-acceptance.py /tmp/acc-xxx.json

退出码 0 = 通过；1 = 有问题（会逐条列出）。
"""

import json
import re
import sys

# 允许的 kind（工具当前只支持 cmd）
ALLOWED_KINDS = {"cmd"}

problems = []


def check(index, item):
    tag = f"[{index}]"
    kind = item.get("kind")
    run = item.get("run")
    expect = item.get("expect", "")

    if kind not in ALLOWED_KINDS:
        problems.append(
            f"{tag} kind={kind!r} 不受支持，只允许 {sorted(ALLOWED_KINDS)}。"
            f"写 kind:file 会导致 execSync(undefined) 抛 TypeError，该项恒定失败。"
        )
        return

    if not run or not run.strip():
        problems.append(f"{tag} 缺 run 字段，该项会恒定失败。")
        return

    # 1) grep -c 且没有兜底退出码
    # 兜底形式：|| true、awk 聚合（grep -rc 输出多行由 awk 汇总）、或显式 [ ... ] 判断
    # 注意不能写 `[^|]*`：模式里本身可能带 `|`（如 grep 'as!|try!'），会被提前截断
    has_fallback = (
        "|| true" in run
        or ("grep" in run and re.search(r"\|\s*awk", run) is not None)
        or ("grep" in run and re.search(r"\|\s*head\b", run) is not None)
    )
    if re.search(r"\bgrep\s+(-[A-Za-z]*c[A-Za-z]*)\b", run) and not has_fallback:
        problems.append(
            f"{tag} grep -c 零匹配时退出码为 1，会把「0 个错误」判成失败。"
            f"补 `|| true` 或改成 `[ \"$(...)\" = 0 ]` 形式。"
        )

    # 2) grep 目标看起来是目录但没有 -r
    # 只把「没有扩展名的路径」当目录，避免把 AuthViewModel.swift 误判成目录
    candidates = re.findall(r"(?<![\w./-])((?:Sources|Tests|docs|mobile_app)/[\w./-]+)", run)
    dirs = [d for d in candidates if "." not in d.rsplit("/", 1)[-1]]
    has_r = re.search(r"\bgrep\s+-[A-Za-z]*[rR]", run) is not None
    if dirs and not has_r and re.search(r"\bgrep\b", run):
        problems.append(
            f"{tag} grep 目标像是目录 {dirs[:2]} 但没带 -r，会报 Is a directory、exit 2。"
        )

    # 3) 管线吞退出码
    if re.search(r"\|\s*tail\b", run) and "pipefail" not in run and "set -o" not in run:
        problems.append(
            f"{tag} 用 `| tail` 收尾但没开 pipefail，前面命令失败会被吞掉。"
            f"加 `set -o pipefail` 或改用 `$(... | tail -1)` 先取值再判断。"
        )

    # 4) 恒真 expect
    if expect in {"", "true", "ok\nok"} and "echo" not in run:
        problems.append(
            f"{tag} expect 为空或恒真（{expect!r}），这条检查没有判别力。"
        )


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1

    total = 0
    for path in sys.argv[1:]:
        try:
            items = json.load(open(path, encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{path}: 不是合法 JSON —— {exc}")
            continue
        if not isinstance(items, list) or not items:
            problems.append(f"{path}: 必须是非空数组")
            continue
        for i, item in enumerate(items, 1):
            total += 1
            check(i, item)

    if problems:
        print("✗ 验收命令有问题：\n")
        for p in problems:
            print("  · " + p)
        print(f"\n共 {len(problems)} 条问题（检查了 {total} 条）")
        return 1

    print(f"✓ {total} 条验收命令通过 lint")
    return 0


if __name__ == "__main__":
    sys.exit(main())
