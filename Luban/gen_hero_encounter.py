"""遗物奇遇。永久保留寻宝档位，日常任务、礼包按自然日刷新。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from hero_activity_price import gift_cost
from lua_table import compact_lua

BOOK = ROOT / "Luban/Datas/func/R-遗物奇遇_HeroEncounter.xlsx"
OUT = ROOT / "scripts/hero_encounter_config.lua"
SCHEMA = {"活动": "id feature progress", "每日": "id title condition reward",
          "累计": "id draws reward replaceFragment", "礼包": "id title cents cost reward limit"}
DAILY = {
    14: ("pet", "petTrain", "灵宠升级"),
    28: ("rift", "normal", "挑战器灵秘境"),
    16: ("rune", "summon", "召唤技能符文"),
    47: ("gift", "sage", "向仙师赠礼"),
}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        base = json.load(f)["lib"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"]

    def rows(key):
        return {r[0]: r for r in base[key]["data"] + patch.get(key, [])}

    event = rows("activityTable")[26]
    progress = rows("progressActivity")[event[10]]
    tasks, goods = rows("tGTask"), rows("rechargeTableData")
    data = {"活动": [[event[0], 83, progress[0]]], "每日": [], "累计": [], "礼包": []}
    require([i for i in progress[2] if i not in tasks] == [10501, 10502], "复核缺失条件")
    for i in progress[2]:
        if i not in tasks:
            continue
        r = tasks[i]
        require(len(r[4]) == len(r[7]) == 1, f"每日任务 {i}")
        cond = r[4][0]
        data["每日"].append([i, DAILY[cond[0]][2] + f" {cond[1]} 次", cond, r[7][0]])
    for i in progress[3]:
        r = tasks[i]
        require(len(r[4]) == len(r[7]) == 1 and r[4][0][0] == 45, f"寻宝次数 {i}")
        data["累计"].append([i, r[4][0][1], r[7][0], {10607: 8229, 10609: 8230}.get(i, 0)])
    for j, i in enumerate(progress[4]):
        g = goods[i]
        require(g[12] == 1 and not g[23], f"日礼包 {i}")
        title = "奇遇礼包 · " + "一二三四五六"[j-1] if j else "每日赠礼"
        data["礼包"].append([i, title, g[4], gift_cost(g[4]), g[3], g[13]])
    return data


def render(t):
    require(t["活动"] == [[26, 83, 10001]], "活动编号")
    rows = []
    for i, title, cond, group in sorted(t["每日"]):
        key, page, _ = DAILY[cond[0]]
        require(cond[1] > 0 and not any(cond[2:]) and group > 0, f"任务 {i}")
        rows.append(dict(id=i, title=title, cond=cond, key=key, page=page, target=cond[1], group=group))
    require(len(rows) == 4 and len({r["key"] for r in rows}) == 4, "每日种类")
    prev = 0
    for i, goal, group, replace in sorted(t["累计"]):
        require(prev < goal and group > 0 and replace == {150: 8229, 300: 8230}.get(goal, 0), f"档位 {i}")
        prev = goal
        row = dict(id=i, goal=goal, group=group, page="seek")
        if replace:
            row["replace"] = replace
        rows.append(row)
    require(len(rows) == 19 and prev == 1500, "累计档数")
    for i, title, cents, cost, group, limit in sorted(t["礼包"]):
        require(cost == gift_cost(cents) and (cost == 0) == (i == 51001) and limit > 0 and group > 0, f"礼包 {i}")
        rows.append(dict(id=i, title=title, cost=cost, group=group, limit=limit))
    require(len(rows) == 26 and len({r["id"] for r in rows}) == 26, "条目编号")
    return ("-- 由 Luban/gen_hero_encounter.py 从 R-遗物奇遇_HeroEncounter.xlsx 生成。\n"
            "return {rows={\n" + "".join(compact_lua(r)+",\n" for r in rows) + "}}\n")


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"condition"}, {"title"}, snapshot, render)
