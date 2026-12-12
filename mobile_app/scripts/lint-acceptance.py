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

## 判据里刻意**不做**的两件事（判断过的取舍，不是漏了）

1. **不检查绝对路径**（`/Users/...`）
   实测 262 条验收命令里有 **115 条含绝对路径、涉及 68 张卡**，而其中多数是**合法**的：
   「修主干」类卡的验收本来就该在主仓跑（验的是合并后主干是否转绿）。
   一条会在 68 张卡上误报的检查，最后一定会被关掉 —— 关掉之后连它本来能挡的也挡不住了。
   （通配符假绿只有 2 条，但每一条都是真假绿，所以只做那一条。）

2. **不禁止通配符本身**
   `ls *.swift | wc -l | grep -qE '^[1-9]'` 是有意义的（断言「至少有一个」）。
   只禁「通配符 + 有匹配就通过」这个**组合**（见 check 5）。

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

    # 5) 「通配符 + 有匹配就通过」—— 通配符假绿
    #
    # 为什么单独拦这一条（2026-12-12 T274，拿真实假绿换来的）：
    #   T243 的验收里有
    #       ls scripts/*l10n* scripts/*keys* 2>/dev/null | head -1 | grep -q .
    #   它**通过了**，但通过的原因是主仓恰好有 lint-l10n-imports.py 命中 `*l10n*`，
    #   与「被验的那两个文件在不在」毫无关系。
    #
    #   更早还有两条同型：T226 #3 的 `ls Tests/OnwayDataTests/Location*.swift | grep -q .`
    #   （命中的可能是任何 Location*.swift）、T258 #1 的 `ls OnwayApp/*.lproj/InfoPlist.strings | grep -q .`。
    #
    #   这类写法的共同点：**通配符 + 「有任何匹配就通过」**。
    #   它证明的只是「存在某个匹配文件」，不证明「我要的那个文件在」。
    #
    # 判据为什么不写成「禁通配符」：
    #   `ls *.swift | wc -l | grep -qE '^[1-9]'` 是**有意义**的（断言「至少有一个」），
    #   把它一起禁掉会误伤。所以只在「通配符 + 宽松判据」同时出现时才报。
    #
    # 什么算宽松判据（只要有一个匹配就算过，不看数量/具体名）：
    #   grep -q .            grep -q ''           grep -q '^'  （几乎匹配任何非空行）
    #   test -n "$(ls …*)"
    #   [ -n "$(ls …*)" ]
    # 什么不算（数量断言 / 点名 / 取首个再断言具体值）：
    #   ls …* | wc -l | grep -qE '^[1-9]'      ← 数量断言
    #   ls …* | head -1 | grep -q '具体文件名'  ← 点名
    #   test -f 具体文件                        ← 点名
    has_wildcard = re.search(r"\b(ls|git\s+ls-files)\b[^|;&]*\*", run) is not None
    if has_wildcard:
        # 宽松判据：grep -q 后面跟「几乎匹配一切」的模式
        loose_grep = re.search(
            r"\bgrep\s+-[A-Za-z]*q[A-Za-z]*\s+(?:\.|''|\"\"|'\^'|\^\$?)\s*(?:[|;&]|$)",
            run,
        )
        # test -n / [ -n 套在 $(ls …*) 上
        loose_test = re.search(r"(?:test\s+-n|\[\s+-n)\s+\"?\$\(\s*ls\b[^)]*\*", run)
        if loose_grep or loose_test:
            problems.append(
                f"{tag} 「通配符 + 有匹配就通过」是通配符假绿："
                f"`ls …*` 命中的可能是任何匹配文件，与「我要的那个在不在」无关。"
                f"改法：点名具体文件（test -f 具体路径），或断言具体数量"
                f"（ls …* | wc -l | grep -qE '^[1-9]'）。"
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
