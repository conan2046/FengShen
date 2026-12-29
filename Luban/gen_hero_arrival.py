"""神器降临。保留活动 40 的任务、积分档与限购。开放条件共用神通表的神器开放。"""
import gzip
import json

from hero_workbook import ROOT, generate, require
from hero_activity_price import gift_cost
from lua_table import compact_lua

BOOK = ROOT / "Luban/Datas/func/R-神器降临_HeroArrival.xlsx"
OUT = ROOT / "scripts/hero_arrival_config.lua"
SCHEMA = {"活动": "id feature pointItem",
          "任务": "id day title condition reward",
          "积分": "id points reward",
          "礼包": "id day title cost reward limit"}
KINDS = [
    (7, "stone", "消耗{}个封神石", "battle"),
    (10, "pasture", "累计通关灵兽牧场{}次", "pasture"),
    (27, "arena", "参与封神擂台{}次", "arena"),
    (46, "mirror", "在藏经楼消耗{}面寻幽镜", "library"),
    (50, "rift", "挑战器灵秘境{}次", "normal"),
    (10, "invasion", "挑战天魔入侵{}次", "invasion"),
    (55, "keys", "消耗{}把秘境钥匙", "normal"),
]


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        base = json.load(f)["lib"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"]

    def rows(key):
        return {r[0]: r for r in base[key]["data"] + patch.get(key, [])}

    event = rows("activityTable")[40]
    require(rows("OpenFeat")[91][4:6] == [[[24, 37], [23, 36]], []], "原服条件变化")
    data = {"活动": [[event[0], event[3], event[10]]], "任务": [], "积分": [], "礼包": []}
    tasks, goods = rows("tGTask"), rows("rechargeTableData")
    for _, activity, day, ids, offers, *_ in rows("artifactArrivalActivity").values():
        if activity != 40:
            continue
        for i in ids:
            r = tasks[i]
            require(len(r[4]) == len(r[7]) == 1, f"任务 {i}")
            cond = r[4][0]
            template = KINDS[(i-38001)//7][2]
            title = template.format(cond[3] if cond[0] == 10 else cond[1])
            data["任务"].append([i, day, title, cond, r[7][0]])
        for i in offers:
            g = goods[i]
            require(g[15] == 40 and not g[23] and (not g[4] or g[8]), f"商品 {i}")
            data["礼包"].append([i, day, g[2], gift_cost(g[4]), g[3], g[13]])
    for i in event[14]:
        r = tasks[i]
        require(len(r[4]) == len(r[7]) == 1 and r[4][0][:2] == [6, event[10]], "积分条件")
        data["积分"].append([i, r[4][0][2], r[7][0]])
    return data


def render(tables):
    require(tables["活动"] == [[40, 91, 275]], "活动配置")
    rows = []
    for i, day, title, cond, group in sorted(tables["任务"]):
        j, offset = divmod(i-38001, 7)
        require(0 <= j < 7 and day == offset+1 and group > 0, f"任务 {i}")
        kind, key, _, page = KINDS[j]
        require(cond[0] == kind and all(type(v) is int and v >= 0 for v in cond), f"条件 {i}")
        if kind == 10:
            require(cond[1:3] == [1001 if j == 1 else 2001, 0], f"副本 {i}")
        target = cond[3] if kind == 10 else cond[1]
        require(target > 0, f"目标 {i}")
        rows.append(dict(id=i, day=day, title=title, cond=cond, key=key, target=target, page=page, group=group))
    require(len(rows) == 49, "任务缺失")
    for i, points, group in sorted(tables["积分"]):
        require(i == 39001+len(rows)-49 and points > 0 and group > 0, "积分档")
        rows.append(dict(id=i, goal=points, group=group))
    require(len(rows) == 55, "积分档缺失")
    for i, day, title, cost, group, limit in sorted(tables["礼包"]):
        require(1 <= day <= 7 and i//100 == 410+day and
                i % 100 in ((1, 5) if day == 1 else range(1, 8)), f"礼包 {i}")
        require((cost == 0) == (i % 100 == 1) and cost >= 0 and group > 0
                and limit == (2 if i % 100 == 7 else 1), f"兑换 {i}")
        rows.append(dict(id=i, day=day, title=title, cost=cost, group=group, limit=limit))
    require(len(rows) == 99, "礼包缺失")
    return ("-- 由 Luban/gen_hero_arrival.py 从 R-神器降临_HeroArrival.xlsx 生成。\n"
            "return {point=275,rows={\n" + "".join(compact_lua(r)+",\n" for r in rows) + "}}\n")


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"condition"}, {"title"}, snapshot, render)
