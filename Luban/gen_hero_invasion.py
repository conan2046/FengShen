"""天魔入侵独立源表。首领等级与宝石权重为封神试配，累计生命、攻击倍率使用十进制文本。"""
import gzip
import json
from decimal import Decimal
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-天魔入侵_HeroInvasion.xlsx"
OUT = ROOT / "scripts/hero_invasion_config.lua"
SCHEMA = {
    "入口": "entry task free extra seconds",
    "首领": "id level name icon spine template chanceBP grades weights",
    "血条": "id template source hp attack defense drop",
    "首领基础": "id attrs",
    "日榜奖励": "id cap drop",
    "个人奖励": "id bars drop",
}
BOSSES = [
    (1001, 100, "火灵圣母", "038", 1001, [80, 20]),
    (1002, 150, "寒戟龙将", "034", 1002, [70, 25, 5]),
    (1003, 200, "赤刃妖王", "044", 1003, [65, 24, 9, 2]),
    (1004, 250, "申公豹", "023", 1004, [60, 25, 10, 4, 1]),
    (1005, 300, "妲己", "033", 1005, [60, 25, 10, 4, 1]),
    (1006, 350, "敖光", "031", 1006, [60, 25, 10, 4, 1]),
    (1007, 400, "赤袍法师", "029", 1006, [60, 25, 10, 4, 1]),
    (1008, 450, "白发枪将", "039", 1006, [60, 25, 10, 4, 1]),
    (1009, 500, "高兰英", "040", 1006, [60, 25, 10, 4, 1]),
    (1010, 550, "赤甲战将", "042", 1006, [60, 25, 10, 4, 1]),
    (1011, 600, "金光仙", "045", 1006, [60, 25, 10, 4, 1]),
]


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin")) as src:
            return json.load(src, parse_float=Decimal)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]

    def rows(k):
        return base[k]["data"] + patch.get(k, [])

    def table(k):
        return {r[0]: r for r in rows(k)}

    entry = table("tAdventure")[2001]
    require(entry[9] == 8 and table("OpenFeat")[8][4] == [[23, 86]], "开放条件变化")
    bosses, tiers, roles = [], [], []
    for i, (bid, level, name, icon, template, weights) in enumerate(BOSSES, 2):
        spine, = (ROOT / "assets/sprites" / f"{icon}_{int(icon)}").glob("hero_????.json")
        bosses.append([bid, level, name, icon, spine.relative_to(ROOT / "assets").as_posix(),
                       template, 2000, list(range(i-len(weights)+1, i+1)), weights])
    groups, role, prop = map(table, ("warMonsterGroup", "role", "gRoleProp"))
    for tid in sorted({b[4] for b in BOSSES}):
        source = table("tLeaderCrusade").get(tid, table("tLeaderCrusade")[1003])
        group = source[10][0][2][0]
        rid = groups[group][3][0][3][0]
        roles.append([tid, prop[role[rid][12]][1]])
        for r in sorted(row for row in rows("tLeaderCrusadeReward") if row[0] == tid):
            require(r[7] == 90 and r[9] == [3001] and all(int(x) == x for x in r[2:4]), "血条配置变化")
            if tiers and tiers[-1][1] == tid and tiers[-1][3] == str(int(r[2])):
                require(tid > 1001 and r[1] == 181, "未知的重复血条")
                continue
            tiers.append([tid*1000+r[1], tid, r[1], str(int(r[2])), str(int(r[3])), r[6], r[9][0]])
    ranks = [[i, cap, drops[0]] for i, cap, season, drops in rows("tLeaderCrusadeRank") if season == 0]
    return {"入口": [[2001, 1086, entry[4][1], entry[7][1], 90]], "首领": bosses,
            "血条": tiers, "首领基础": roles, "日榜奖励": ranks,
            "个人奖励": [[i, bars, 5309-i] for i, bars in enumerate((1, 10, 20, 30, 50), 1)]}


def lua(x):
    if isinstance(x, list):
        return "{" + ",".join(map(lua, x)) + "}"
    return json.dumps(x, ensure_ascii=False)


def render(t):
    def fields(sheet, row):
        return ",".join(k+"="+lua(v) for k, v in zip(SCHEMA[sheet].split(), row, strict=True))
    rule, = t["入口"]
    require(rule[:2] == [2001, 1086] and min(rule[2], rule[4]) > 0 and rule[3] >= 0, "入口参数")
    out = ["-- 由 gen_hero_invasion.py 从 " + BOOK.name + " 导出。", "return {"+fields("入口", rule)+",", "bosses={"]
    bosses = sorted(t["首领"])
    require([r[1] for r in bosses] == list(range(100, 601, 50)), "解锁级别")
    for row in bosses:
        bid, level, name, icon, spine, template, chance, grades, weights = row
        require(name and icon.isdecimal() and (ROOT/"assets"/spine).is_file(), "首领资源")
        require(0 < chance < 10000 and grades == sorted(set(grades)) and 1 <= min(grades) <= max(grades) <= 12
                and len(grades) == len(weights) and sum(weights) == 100 and min(weights) > 0
                and all(type(v) is int for v in grades+weights), "概率")
        require(level != 600 or grades == [8, 9, 10, 11, 12], "600级范围")
        out.append("{"+fields("首领", row)+"},")
    out.append("},attrs={")
    templates = {b[5] for b in bosses}
    require(templates == {r[0] for r in t["首领基础"]} == {r[1] for r in t["血条"]}, "模板引用")
    for tid, attrs in sorted(t["首领基础"]):
        out.append(f"[{tid}]="+lua(attrs)+",")
    out.append("},tiers={")
    for tid in sorted(templates):
        out.append(f"[{tid}]={{")
        prev = 0
        for _, _, source, hp, attack, defense, drop in sorted(r for r in t["血条"] if r[1] == tid):
            require(hp.isdecimal() and prev < int(hp) < 2**63 and attack.isdecimal()
                    and int(attack) > 0 and defense >= 0 and drop > 0, "血条参数")
            prev = int(hp)
            out.append(f'{{hp={hp},attack="{attack}",defense={defense},drop={drop}}},')
        out.append("},")
    out.append("},rank={")
    prev = 0
    for row in sorted(t["日榜奖励"]):
        require(row[1] > prev and row[2] > 0, "榜单名次")
        prev = row[1]
        out.append("{"+fields("日榜奖励", row)+"},")
    require(prev == 9999, "榜单尾档")
    out.append("},personal={")
    rewards = sorted(t["个人奖励"])
    require(len(rewards) == 5 and rewards[0][1] == 1, "个人奖励需五档，首档为一条")
    limit = min(sum(r[1] == tid for r in t["血条"]) for tid in templates)
    prev = 0
    for i, row in enumerate(rewards, 1):
        require(row[0] == i and prev < row[1] <= limit and row[2] in range(5304, 5309), "个人奖励档位或掉落组无效")
        out.append("{"+fields("个人奖励", row)+"},")
        prev = row[1]
    return "\n".join(out+["}}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"attrs", "grades", "weights"}, {"hp", "attack", "name", "icon", "spine"}, snapshot, render)
