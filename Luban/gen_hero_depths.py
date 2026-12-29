"""归墟周挑战、任务与单人贪婪深渊。巨大生命值保留十进制字符串。"""
import gzip
import json
from decimal import Decimal
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-深渊挑战_HeroDepths.xlsx"
OUT = ROOT / "scripts/hero_depths_config.lua"
SCHEMA = {
    "规则": "id unlock weekly back key cost daily seconds preview",
    "周任务": "id wave rewards",
    "无尽": "id seconds waves initPass attrs scale curve",
    "倍率": "id steps",
    "怪群": "order group weight spawns",
    "角色": "id kind attrs",
    "宝箱": "id hp attack defense rewards",
    "星辉": "id mutation normal promoted slot stars materials",
}
ARRAYS = set("preview rewards waves initPass attrs scale steps spawns materials".split())
TEXTS = {"hp", "attack", "defense"}


def snapshot(resources):
    def read(file):
        with gzip.open(resources / "OfflineConfig" / (file + ".bin")) as stream:
            return json.load(stream, parse_float=Decimal)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]

    def rows(name, key=0):
        fields = [v["k"] for v in base[name]["key"]]
        return {v[key]: dict(zip(fields, v, strict=True)) for v in base[name]["data"] + patch.get(name, [])}

    def digits(x):
        return format(Decimal(x), "f")

    g = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    greed = rows("adventureAbyss")[1]
    daily, cost = greed["costNum"][0]
    rules = [[1, g["PlightAbyssEndlessUnlockNum"], g["PlightAbyssEndlessWeekNum"],
              g["PlightAbyssWaveBackNum"], greed["costItemId"], cost, daily, greed["fightTime"][0], greed["showReward"]]]
    tasks = []
    for key, v in rows("tGTask").items():
        if v["type"] == 54:
            require(v["data"][0][0] == 163, "新深渊任务条件")
            tasks.append([key, v["data"][0][1], v["rewardId"]])
    tiers, chapters, curves, groups = [], [], [], set()
    for n, v in sorted(rows("plightAbyssChapter").items()):
        groups.update(v["monsterGroup"][1])
        steps = v["increasing"]
        if steps not in curves:
            curves.append(steps)
        chapters.append([n, v["FightTime"], v["monsterGroup"], v["initPass"], v["initAtrs"],
                         [digits(v[k]) for k in ("atkScale", "defScale", "hpScale")], curves.index(steps)+1])
    variants = [[n, v["id"], v["weight"], v["list"]] for n, v in rows("warMonsterGroup", 1).items() if v["id"] in groups]
    roles, props = rows("role"), rows("gRoleProp")
    ids = sorted({i for r in variants for s in r[3] for i in s[3][::3]})
    actors = [[i, roles[i]["type"], props[roles[i]["propId"]]["atrs"]] for i in ids]
    for n, v in sorted(rows("adventureAbyssHp", 1).items()):
        tiers.append([n, digits(v["hpValue"]), digits(v["atkScale"]), digits(v["defScale"]), v["hpReward"]])
    mutations, stars = rows("tGEquipPowerMutation"), []
    for key, v in sorted(rows("tGEquipPower").items()):
        if v["profession"] != 2 or v["quality"] != 11 or v["hide"]:
            continue
        plain, rare = v["mutationConfig"]
        m = mutations[rare[4]]
        require(plain[0] == 1 and rare[:3] == [2, 0, 1] and m["ZZslot"] == [0, 0, 0, 100]
                and m["ZZup"] == [[0, 0], [1, 0], [2, 100]], "星辉固有铸造规则有变化")
        stars.append([key, rare[4], plain[1], rare[3], m["ZZslot"].index(100)+1, m["ZZup"][-1][0], m["decompose"]])
    return {"规则": rules, "周任务": sorted(tasks), "无尽": chapters, "倍率": [[i, v] for i, v in enumerate(curves, 1)],
            "怪群": sorted(variants), "角色": actors, "宝箱": tiers, "星辉": stars}


def render(t):
    from lua_table import compact_lua as lua
    rule, = t["规则"]
    require(rule[0] == 1 and min(rule[1:3]+rule[4:8]) > 0 and rule[3] >= 0 and rule[8], "入口参数")
    require([v[:2] for v in sorted(t["周任务"])] == [[20800001+i, 30+i*10] for i in range(9)], "无尽任务变化")
    require(all(v[2] and min(v[2]) > 0 for v in t["周任务"]), "任务奖励")
    require([r[0] for r in sorted(t["无尽"])] == list(range(1,45)), "章节缺失")
    require([r[0] for r in sorted(t["宝箱"])] == list(range(1,31)), "宝箱档位缺失")
    curves = dict(t["倍率"])
    require(all(a and min(a) > 0 for a in curves.values()), "无尽倍率")
    groups = {v[1] for v in t["怪群"]}
    roles = {v[0] for v in t["角色"]}
    for _, _, weight, spawns in t["怪群"]:
        require(weight > 0 and spawns and all(set(v[3][::3]) <= roles for v in spawns), "怪群引用")
    for n, seconds, waves, tags, attrs, scale, curve in t["无尽"]:
        require(seconds > 0 and set(waves[1]) <= groups and set(waves[0]) == {0}
                and tags and curve in curves and len(scale) == 3 and min(map(Decimal,scale)) > 0, f"无尽第{n}章")
    last = 0
    for i, hp, attack, defense, choices in sorted(t["宝箱"]):
        require(Decimal(hp)>last and min(Decimal(attack),Decimal(defense))>0 and sum(r[2] for r in choices)==100
                and all(r[1] and min(r[1])>0 and r[2]>0 for r in choices), f"贪婪第{i}档")
        last = Decimal(hp)
    require([r[0] for r in sorted(t["星辉"])] == [2000502,2000504,2000505,2000509], "星辉范围")
    for key, mutation, normal, promoted, slot, stars, materials in t["星辉"]:
        require(mutation == key*10+1 and normal == promoted*4 > 0 and slot == 4 and stars == 2
                and materials == [[1903,100]], "星辉配置与器灵说明不符")
    lines = ["-- 由 gen_hero_depths.py 从 "+BOOK.name+" 生成，禁止手改。", "return {"]
    for sheet, field in zip(SCHEMA, ("rule","tasks","chapters","curves","variants","roles","bars","mutations"), strict=True):
        names = SCHEMA[sheet].split()
        lines.append(field+"={")
        for row in sorted(t[sheet]):
            prefix = f"[{row[0]}]=" if field in ("roles","mutations") else ""
            lines.append(prefix+"{"+",".join(k+"="+lua(v) for k,v in zip(names,row,strict=True))+"},")
        lines.append("},")
    return "\n".join(lines)+"\n}\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, TEXTS, snapshot, render)
