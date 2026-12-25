"""器灵单机表。原始基础与词条组继续由 HeroSpecial 提供。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require
from gen_hero_skill import ACTIVE
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-器灵_HeroSpirit.xlsx"
OUT = ROOT / "scripts/hero_spirit_config.lua"
SCHEMA = {"器灵": "id slot quality nameCN art suit effect materials limit",
          "套装": "id nameCN glyph tiers", "被动": "id definitionCN buffs attrs",
          "强化": "level item cost minimum", "洗炼": "quality item prices",
          "通用": "id condition refund bookLevel seasonBookLevel bookStrength fusionCount fusionQualities",
          "战斗": "id chance interval cooldown value duration stacks modifiers"}
ARRAYS = {"materials", "tiers", "buffs", "attrs", "prices", "condition", "modifiers", "fusionQualities"}
SETS = {1001: ("玄元", 10), 1002: ("破军", 13), 1003: ("七煞", 3),
        1004: ("混元真火", 22), 1005: ("山海战歌", 15), 1006: ("三才", 17)}
SLOTS = "神兵 战盔 肩甲 战甲 护手 护腿 云靴 护腕 腰带 灵链 护符 灵戒".split()
# 样稿对应 HeroArt 配置号，首次建表后由 Excel 维护。
ART = {
    10001011: 1216001, 10001021: 107102, 10001031: 1105003, 10001041: 91003, 10001051: 1114005, 10001061: 107206,
    10001071: 1115007, 10001081: 114008, 10001091: 109109, 10001101: 1202010, 10001111: 1205011, 10001121: 1205012,
    10002011: 101001, 10002021: 102002, 10002031: 1105003, 10002041: 102004, 10002051: 1114005, 10002061: 107206,
    10002071: 102007, 10002081: 102008, 10002091: 102009, 10002101: 1202010, 10002111: 1205011, 10002121: 1202012,
    10003011: 104001, 10003012: 102001, 10003021: 105002, 10003022: 102002, 10003031: 1105003, 10003032: 1115003,
    10003041: 105004, 10003042: 102004, 10003051: 1114005, 10003052: 1118005, 10003061: 107206, 10003062: 1115006,
    10003071: 105007, 10003072: 102007, 10003081: 105008, 10003082: 102008, 10003091: 105009, 10003092: 102009,
    10003101: 1205010, 10003102: 1202010, 10003111: 1205011, 10003112: 1202011, 10003121: 1205012, 10003122: 1202012,
    10004011: 104101, 10004012: 104001, 10004013: 90003, 10004017: 102001, 10004021: 104102, 10004023: 102002,
    10004031: 104103, 10004033: 104103, 10004041: 104104, 10004043: 1215004, 10004051: 1114005, 10004053: 112005,
    10004061: 107206, 10004063: 1148006, 10004071: 104107, 10004073: 1123007, 10004081: 104108, 10004082: 105008,
    10004083: 1217008, 10004084: 1118008, 10004085: 1116008, 10004091: 104109, 10004093: 1105009, 10004101: 1205010,
    10004102: 1214010, 10004103: 1218010, 10004104: 1223010, 10004111: 1205011, 10004112: 1202011, 10004113: 1210011,
    10004114: 1228011, 10004121: 1205012, 10004122: 1212012, 10004123: 1223012, 10004124: 1202012, 10005011: 109101,
    10005012: 91001, 10005013: 110001, 10005014: 112001, 10005015: 1207101, 10005016: 1233001, 10005017: 1211001,
    10005021: 110002, 10005022: 112002, 10005023: 109102, 10005031: 1105003, 10005032: 110003, 10005033: 1228003,
    10005041: 110004, 10005042: 112004, 10005043: 109104, 10005051: 1114005, 10005052: 107105, 10005053: 110005,
    10005061: 107206, 10005062: 123006, 10005063: 1112006, 10005071: 109107, 10005072: 91005, 10005073: 110007,
    10005081: 110008, 10005082: 112008, 10005083: 109108, 10005084: 91006, 10005085: 102008, 10005091: 109109,
    10005092: 91007, 10005093: 110009, 10005101: 1223010, 10005102: 1210010, 10005103: 1212010, 10005104: 1218010,
    10005111: 1205011, 10005112: 1202011, 10005113: 1212011, 10005114: 1210011, 10005121: 1212012, 10005122: 1223012,
    10005123: 1210012, 10005124: 1214012, 10006011: 114001, 10006012: 1217001, 10006013: 1112001, 10006014: 1215001,
    10006015: 1111001, 10006016: 1210001, 10006017: 91001, 10006021: 128002, 10006022: 114002, 10006023: 1299110,
    10006024: 91002, 10006031: 1105003, 10006032: 1117003, 10006033: 1115003, 10006034: 1228003, 10006041: 114004,
    10006042: 128004, 10006043: 1218004, 10006044: 102004, 10006051: 1114005, 10006052: 1116005, 10006053: 1148005,
    10006054: 118005, 10006061: 107206, 10006062: 112006, 10006063: 1217006, 10006064: 110006, 10006071: 114007,
    10006072: 92005, 10006073: 1211007, 10006074: 107107, 10006081: 114008, 10006082: 1223008, 10006083: 1204008,
    10006084: 107108, 10006085: 1123008, 10006086: 1109108, 10006091: 114009, 10006092: 1217009, 10006093: 1148009,
    10006094: 107209, 10006101: 1214010, 10006102: 1223010, 10006103: 1228010, 10006104: 1202010, 10006111: 1205011,
    10006112: 1202011, 10006113: 1218011, 10006114: 1214011, 10006121: 1214012, 10006122: 1210012, 10006123: 1299120,
    10006124: 1212012, 10016021: 110002, 10016031: 1111003, 10016041: 110004, 10016051: 1114005, 10016061: 107206,
    10016071: 110007, 10016091: 110009, 10017021: 110002, 10017031: 1105003, 10017041: 112004, 10017051: 1114005,
    10017061: 107206, 10017071: 112007, 10017091: 114009, 10018021: 118002, 10018031: 1105003, 10018041: 118004,
    10018051: 1114005, 10018061: 107206, 10018071: 1109107, 10018091: 118009, 10026021: 92002, 10026031: 1105003,
    10026041: 1214004, 10026051: 1204005, 10026061: 1143006, 10026071: 1118007, 10026091: 199117, 10027021: 114002,
    10027031: 1299111, 10027041: 110004, 10027051: 1216005, 10027061: 1118006, 10027071: 110007, 10027091: 112009,
    10028021: 1214002, 10028031: 199111, 10028041: 1138004, 10028051: 1110005, 10028061: 1109106, 10028071: 118007,
    10028091: 105009, 10036021: 1216002, 10036031: 1128003, 10036041: 1228004, 10036051: 1212005, 10036061: 1215006,
    10036071: 1217007, 10036091: 1210009, 10037021: 112002, 10037031: 105003, 10037041: 114004, 10037051: 123005,
    10037061: 199114, 10037071: 114007, 10037091: 110009, 10038021: 1228002, 10038031: 1138003, 10038041: 1214004,
    10038051: 1209105, 10038061: 1211006, 10038071: 1210007, 10038091: 1143009, 10047101: 1212010, 10047111: 1205011,
    10047121: 1214012, 10048101: 1218010, 10048111: 1205011, 10048121: 1218012, 10057101: 1210010, 10057111: 1218011,
    10057121: 1212012, 10058101: 1205010, 10058111: 1218011, 10058121: 1223012, 10067101: 1214010, 10067111: 1212011,
    10067121: 1210012, 10068101: 1299118, 10068111: 1228011, 10068121: 1202012, 10076101: 1210010, 10076111: 1205011,
    10076121: 1210012,
}


def snapshot(resources):
    def read(name):
        return json.loads(gzip.decompress((resources / "OfflineConfig" / (name + ".bin")).read_bytes()))
    base, patch, war = read("realm-base")["lib"], read("realm-patch")["data"], read("war-config")["lib"]

    def rows(k):
        return base[k]["data"] + patch.get(k, [])

    cfg = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    lang = {r[0]: r[1] for r in rows("languageText")}
    labels = {lang[r[3]]: ACTIVE[r[0]][0] for r in war["gSkill"]["data"] if r[0] in ACTIVE and lang.get(r[3])}
    labels.update({"暗能": "器灵", "威能": "器灵", "技能": "神通", "蛮灵": "仙灵"})
    rules = {r[0]: r[2] for r in rows("tGEquipPowerSuit")}
    buffs = {r[0]: r for r in war["gSkillBuff"]["data"]}
    items, ids = [], set()
    for r in rows("tGEquipPower"):
        if r[2] != 2 or r[17] or r[32]:
            continue
        suit = r[9] if r[8] else 0
        name = SETS[suit][0] + SLOTS[r[3]-1] if suit else lang[r[1]].replace("死士护肩", "断魂肩甲")
        tiers = rules.get(r[9], [])
        ids.update(p for _, p in tiers)
        if not suit and tiers:
            require(len(tiers) == 1 and tiers[0][0] == 1, name)
        items.append([r[0], r[3], r[4], name, ART[r[0]], suit, tiers[0][1] if not suit and tiers else 0,
                      [] if r[34] else r[10], 0 if r[35] else r[40]])
    passive = []
    for r in war["gPassSkill"]["data"]:
        if r[0] not in ids:
            continue
        desc = re.sub(r"<[^>]*>|#", "", lang[r[3]])
        for old in sorted(labels, key=len, reverse=True):
            desc = desc.replace(old, labels[old])
        # 原说明有旧版残留。按本项目实际消费的战斗列显示，保留对照记录。
        rewrites = {
            15220: ("急速提升15%", "伤害提升15%"),
            16090: ("持续3秒", "持续5秒"),
            16260: ("生命值低于45%", "生命值不高于45%"),
            16330: ("暴击伤害提升50%", "暴击伤害提升30%"),
            16350: ("200%攻击伤害", "400%攻击伤害"),
            16430: ("施放神通时", "施放核心神通时"),
            16440: ("持续10秒", "持续6秒"),
            18610: ("单次受到大于", "单次受到不低于"),
        }
        if r[6][0] in rewrites:
            old, new = rewrites[r[6][0]]
            require(old in desc, r[0])
            desc = desc.replace(old, new)
        attrs = []
        for k in r[6]:
            b = buffs[k]
            if b[10] == [[0]] and not b[20]:
                for t, a, s, res, arg in b[21]:
                    require(not any(a[:3]+s[:3]) and not res, k)
                    attrs.append([t, a[3], s[3], arg])
        passive.append([r[0], desc, r[6], attrs])
    effects = {r[0]: r for r in war["gSkillEffect"]["data"]}
    events = []
    for k, target in {15040: 0, 15070: 0, 15100: 15101, 15110: 15111, 15120: 0,
                      15150: 0, 15160: 15161, 15210: 0, 16020: 16021, 16060: 16061, 16080: 16081,
                      16100: 16102, 16110: 0, 16150: 0, 16220: 16221, 16260: 0,
                      16390: 16391, 16460: 16461, 16490: 16491, 16510: 16511, 18670: 18671}.items():
        b = buffs[k]
        prob = next((cond[1] for cond in b[14] if cond[0] == 1), 10000)
        interval = b[16][0][5] if b[16] and b[16][0][0] == 1 else 0
        cooldown = b[16][0][3] if k == 16100 else 0
        value = duration = stacks = 0
        modifiers = []
        if target:
            sub = buffs[target]
            require(any(op[:3] == [45, 0, target] for effect in range(10*k, 10*k+3)
                        if effect in effects for op in effects[effect][14]), target)
            duration, stacks = sub[9][0], sub[17][1]
            modifiers = [[a[0], a[1][3]] for a in sub[21]]
        if k in (15040, 15070, 15150, 16080):
            op = effects[k*10 + int(k == 16080)][14][0]
            require(op[0] == 12, k)
            value = op[8][3]
            if k == 16080:
                interval = buffs[target][16][0][5]
        elif k in (15120, 15210):
            value = effects[k*10][14][0][7][3]
        elif k in (15160, 16260):
            value = b[14][0][5]
        elif k == 16110:
            modifiers = [[a[2], a[7][3]//10000] for a in b[22]]
        events.append([k, prob, interval, cooldown, value, duration, stacks, modifiers])
    book = {r["season"]: r for r in cfg["EquipPowerShowBookLvs"]}
    require(book[0]["strengthen"] == book[1]["strengthen"], "图鉴强化等级需分赛季配置")
    return {"战斗": events, "器灵": items, "套装": [[k, *v, rules[k]] for k, v in SETS.items()], "被动": passive,
            "强化": [[r[0], *r[1][0], r[2]] for r in rows("tGEquipPowerFortify")],
            "洗炼": [[r["RefiningCost"], r["itemID"], r["num"]] for r in cfg["EquipPowerRefiningCost"]],
            # 蚀梦提前开放五合一，先祖散件与套装共用合成池。
            "通用": [[1, cfg["EquipPowerEntryCondition"], cfg["EquipPowerRefiningReturn"],
                    book[0]["lv"], book[1]["lv"], book[0]["strengthen"], 5, [9, 10]]]}


def render(tables):
    result = {}
    for k, prob, delay, cd, value, duration, limit, attrs in tables["战斗"]:
        require(0 <= prob <= 10000 and min(delay, cd, value, duration, limit) >= 0, k)
        require(k not in (15070, 15210, 16080) or delay > 0, k)
    for sheet, key in zip(SCHEMA, ("items", "sets", "passives", "levels", "prices", "rules", "events"), strict=True):
        result[key] = {r[0]: dict(zip(SCHEMA[sheet].split(), r, strict=True)) for r in tables[sheet]}
    require(len(result["items"]) == 265 and len(result["sets"]) == 6, "非赛季数量")
    for k, v in result["items"].items():
        require(1 <= v["slot"] <= 12 and v["art"] > 0 and v["limit"] >= 0, k)
        require(not v["suit"] or v["suit"] in result["sets"], k)
        require(not v["effect"] or v["effect"] in result["passives"], k)
        require(all(i > 0 and n > 0 for i, n in v["materials"]), k)
    for row in result["sets"].values():
        require(all(n > 0 and p in result["passives"] for n, p in row["tiers"]), row)
    for i, r in enumerate(sorted(tables["强化"]), 1):
        require(r[0] == i and r[1] == 120 and r[2] > 0 and 0 <= r[3] < i, r)
    require(len(result["levels"]) == 2000, "强化上限")
    for q, item, prices in tables["洗炼"]:
        require(item == 121 and prices and min(prices) > 0, q)
    require(result["rules"][1]["condition"] == [0]*6 and result["rules"][1]["refund"] == 5000, "洗炼规则")
    rules = result["rules"][1]
    require(min(rules["bookLevel"], rules["seasonBookLevel"]) > 0 and rules["bookStrength"] in result["levels"], "图鉴等级")
    require(rules["fusionCount"] == 5 and rules["fusionQualities"] == [9, 10], "先祖合成范围")
    return "-- 由 gen_hero_spirit.py 从 R-器灵_HeroSpirit.xlsx 导出。\nreturn " + to_lua(result, 0) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, {"nameCN", "definitionCN"}, snapshot, render)
