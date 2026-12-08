#!/usr/bin/env python3
"""从 Swift 源码里抽出所有 SF Symbols 名称。

为什么需要它：`Image(systemName: "documents")` 编译是通过的——符号名只是个
String，写错不报错，运行时渲染成空白。本项目已经踩过一次：B1 的「Documents」
格里图标是空的，因为 `documents` 不是合法符号名。

所以把「取名字」和「验名字」拆开：本脚本负责取，symverify 负责验。
"""
import re, sys, pathlib

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "DesignPreview")

# 1) 所有 systemName: "xxx"
pat_systemname = re.compile(r'systemName:\s*"([^"]+)"')

# 2) DKIcon.swift 里的映射表：形如  "clock"  或  case .x: "clock"
pat_icon_map = re.compile(r'"([a-z][a-z0-9]*(?:\.[a-z0-9]+)+)"')

def strip_comments(text: str) -> str:
    """去掉行注释，避免把注释里举的坏例子（如 "xxx"）当成真符号名。"""
    out = []
    for line in text.splitlines():
        idx = line.find("//")
        out.append(line if idx < 0 else line[:idx])
    return "\n".join(out)


names = set()
for f in root.rglob("*.swift"):
    text = strip_comments(f.read_text(encoding="utf-8"))
    names.update(pat_systemname.findall(text))
    if f.name == "DKIcon.swift":
        # 只在这个文件里做宽匹配；其它文件里的点号字符串多是版本号/文件名
        names.update(pat_icon_map.findall(text))

# 3) 过滤掉明显不是符号名的（版本号、路径、mime 等）
bad = re.compile(r'^(\d|.*\.(png|jpg|json|swift|com|app|net)$)')
out = sorted(n for n in names if not bad.match(n))
print("\n".join(out))
