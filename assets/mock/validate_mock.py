#!/usr/bin/env python3
"""GP08 mock 数据契约自检。
运行：python3 assets/mock/validate_mock.py
校验：六值状态、禁用词、错误信封、分页信封、三态 matchResult、数据一致性。
退出码 0 = 全部通过。
"""
import json, os, glob, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)))
SIX = {"PENDING","ACCEPTED","PICKED_UP","IN_TRANSIT","DELIVERED","CANCELLED"}
BAN = {"MATCHED","COMPLETED"}
ORDER_KEYS = {"orderId","requestId","status","hasCandidates","carrierId","senderId","createdAt","suggestedPrice"}
fail = []

files = sorted(glob.glob(os.path.join(ROOT,"**","*.json"), recursive=True))

def walk(o, ctx):
    if isinstance(o, dict):
        for k, v in o.items():
            if k == "status" and isinstance(v, str) and v not in SIX and "result" not in ctx:
                # 只校验订单状态；routeStatus 已改名为 result，错误体的 status 是整数
                fail.append(f"{ctx}: 非六值的 status='{v}'")
            walk(v, ctx)
    elif isinstance(o, list):
        for i in o:
            walk(i, ctx)

for f in files:
    txt = open(f, encoding="utf-8").read()
    rel = os.path.relpath(f, ROOT)
    try:
        obj = json.loads(txt)
    except Exception as e:
        fail.append(f"{rel}: JSON 解析失败 {e}")
        continue
    for b in BAN:
        if re.search(r'"'+b+r'"', txt):
            fail.append(f"{rel}: 出现禁用值 {b}")
    walk(obj, rel)
    # 错误信封
    if isinstance(obj, dict) and isinstance(obj.get("status"), int) and obj.get("status") >= 400:
        for req in ("status","code","message"):
            if req not in obj:
                fail.append(f"{rel}: 错误体缺 '{req}'")

mine = json.load(open(os.path.join(ROOT,"orders/mine_200.json")))
for it in mine["items"]:
    miss = ORDER_KEYS - set(it)
    if miss:
        fail.append(f"orders/mine_200.json: {it.get('orderId')} 订单摘要缺 {sorted(miss)}")
    if it["status"] == "PENDING" and it["carrierId"] is not None:
        fail.append(f"mine: {it['orderId']} PENDING 却有 carrierId")
    if it["status"] != "PENDING" and it["carrierId"] is None:
        fail.append(f"mine: {it['orderId']} 非 PENDING 但 carrierId 为空")

missing = SIX - {it["status"] for it in mine["items"]}
if missing:
    fail.append(f"orders/mine_200.json 未覆盖状态: {sorted(missing)}")

for name in ("orders/mine_200.json","orders/mine_200_empty.json",
             "delivery_requests/available_200.json","delivery_requests/available_200_empty.json"):
    o = json.load(open(os.path.join(ROOT,name)))
    for k in ("items","page","pageSize","total"):
        if k not in o:
            fail.append(f"{name}: 分页缺 '{k}'")
    if o.get("page",0) < 1:
        fail.append(f"{name}: page < 1")
    if o.get("pageSize",0) > 20:
        fail.append(f"{name}: pageSize 超上限 20（NFR-04）")

cand = json.load(open(os.path.join(ROOT,"delivery_requests/detail_200_candidates.json")))["matchResult"]
if cand["type"] != "CANDIDATES":
    fail.append("detail_200_candidates: type 错")
scores = [c["score"] for c in cand["candidates"]]
if scores != sorted(scores, reverse=True):
    fail.append("候选未按 score 降序")
for c in cand["candidates"]:
    if not (0 <= c["score"] <= 1):
        fail.append("score 越界")
    if c["detour"]["meters"] <= 0:
        fail.append("detour 必须 > 0")

ne = json.load(open(os.path.join(ROOT,"delivery_requests/detail_200_no_eligible.json")))["matchResult"]
if ne["type"] != "NO_ELIGIBLE_CANDIDATE":
    fail.append("no_eligible: type 错")
if "retryable" in ne:
    fail.append("no_eligible 不应有 retryable（不是错误）")

rf = json.load(open(os.path.join(ROOT,"delivery_requests/detail_200_route_failed.json")))["matchResult"]
if rf["type"] != "ROUTE_SERVICE_FAILED":
    fail.append("route_failed: type 错")
if rf.get("retryable") is not True:
    fail.append("route_failed 必须 retryable=true")
if '"meters"' in json.dumps(rf):
    fail.append("route_failed 里出现距离字段（禁止用 0 兜底）")

if len({ne["type"], rf["type"], cand["type"]}) != 3:
    fail.append("三种 matchResult 形态未区分")

print(f"检查 {len(files)} 个文件")
if fail:
    print("✗ 失败:")
    for x in fail:
        print("  -", x)
    sys.exit(1)
print("✓ 全部通过")
