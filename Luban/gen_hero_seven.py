"""七日目标。原任务编号、条件和掉落均保留，单机特殊处理只映射第 5 天公会挑战和券种。"""
import gzip
from hero_activity_price import gift_cost
import json
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua

BOOK = ROOT / "Luban/Datas/func/R-七日目标_HeroSeven.xlsx"
OUT = ROOT / "scripts/hero_seven_config.lua"
SCHEMA = {"开放": "feature tasks pointItem",
          "目标": "id day title condition reward",
          "积分": "id points reward",
          "礼包": "id day title cost reward limit"}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        base = json.load(f)["lib"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"]

    def rows(key):
        return {r[0]: r for r in base[key]["data"] + patch.get(key, [])}

    event = rows("activityTable")[19]
    feature = rows("OpenFeat")[event[3]]
    require(event[1:4] == [1, 9, 48] and feature[4:6] == [[[23, 36]], []], "七日目标开放条件")
    data = {"开放": [[feature[0], feature[4][0][1], event[10]]], "目标": [], "积分": [], "礼包": []}
    tasks, shop, texts = rows("tGTask"), rows("rechargeTableData"), rows("languageText")
    for day, ids, offers, *_ in rows("carnivalInSevenActivity").values():
        for i in ids:
            r = tasks[i]
            require(r[1] == 8 and len(r[4]) == len(r[7]) == 1, f"任务 {i}")
            cond = r[4][0]
            t, n = cond[:2]
            title = texts[r[3]][1].replace("侍从", "灵宠").replace("暗能秘境", "器灵秘境").replace("竞技场", "封神擂台")
            if t == 4:
                title = "境界达到"
            elif t == 26:
                title = f"累计登录{n}天"
            elif t == 42:
                require(i in (8504, 8505, 8506) and day == 5, "公会挑战映射")
                title = f"挑战天魔入侵{n}次"
            elif t == 38:
                title = "拥有1只传奇及以上品质灵宠" if cond[2] else title.replace("个", "只").replace("的灵宠", "灵宠")
            elif t == 16:
                title = f"召唤符文{n}次"
            elif t == 45:
                title = f"灵宝寻宝{n}次"
            elif t == 31:
                title = f"合成宝石{n}次"
            data["目标"].append([i, day, title, cond, r[7][0]])
        for i in offers:
            r = shop[i]
            require(r[12] == 4 and r[15] == 19 and not r[23] and (not r[4] or r[8]), f"礼包 {i}")
            name = r[2].replace("侍从", "灵宠").replace("遗物", "灵宝").replace("嘉年华登录", "七日登录")
            data["礼包"].append([i, day, name, gift_cost(r[4]), r[3], r[13]])
    for i, r in tasks.items():
        if r[1] == 9 and r[4] and r[4][0][:2] == [6, event[10]]:
            require(len(r[4]) == len(r[7]) == 1, "积分奖励")
            data["积分"].append([i, r[4][0][2], r[7][0]])
    return data


def render(tables):
    (feature, gate, item), = tables["开放"]
    require(feature == 48 and gate > 0 and item == 161, "活动配置")
    rows = []
    kinds = {26, 4, 5, 38, 10, 28, 31, 27, 42, 16, 45}
    for i, day, title, cond, group in sorted(tables["目标"]):
        require(1 <= day <= 7 and i//100 == 80+day and 1 <= i%100 <= 6 and group > 0, f"任务 {i}")
        require(cond[0] in kinds and all(type(v) is int and v >= 0 for v in cond), f"条件 {i}")
        require((cond[0] == 42) == (8504 <= i <= 8506), "天魔入侵范围")
        rows.append(dict(id=i, day=day, title=title, cond=cond, group=group))
    require(len(rows) == 42, "七日任务缺失")
    for i, points, group in sorted(tables["积分"]):
        require(i == 8801+len(rows)-42 and points > 0 and group > 0, "积分档")
        rows.append(dict(id=i, goal=points, group=group))
    require(len(rows) == 48, "积分档缺失")
    for i, day, title, cost, group, limit in sorted(tables["礼包"]):
        require(1 <= day <= 7 and i//100 == 400+day and 1 <= i%100 <= 4 and limit == 1
                and group > 0 and cost >= 0, f"礼包 {i}")
        rows.append(dict(id=i, day=day, title=title, cost=cost, group=group))
    require(len(rows) == 76, "七日礼包缺失")
    return ("-- 由 Luban/gen_hero_seven.py 从 R-七日目标_HeroSeven.xlsx 生成。\n"
            f"return {{gate={gate},point={item},rows={{\n" +
            "".join(compact_lua(r) + ",\n" for r in rows) + "}}\n")


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"condition"}, {"title"}, snapshot, render)
