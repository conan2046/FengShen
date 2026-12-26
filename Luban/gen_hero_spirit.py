"""器灵单机表。原始基础与词条组继续由 HeroSpecial 提供。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require, battle_text
from gen_hero_skill import ACTIVE
from hero_spirit_names import SLOTS, SUIT_NAMES, spirit_name
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-器灵_HeroSpirit.xlsx"
OUT = ROOT / "scripts/hero_spirit_config.lua"
SCHEMA = {"器灵": "id slot quality nameCN art suit effect materials limit",
          "套装": "id nameCN glyph tiers", "被动": "id definitionCN buffs attrs",
          "强化": "level item cost minimum", "洗炼": "quality item prices",
          "通用": "id condition refund bookLevel seasonBookLevel bookStrength fusionCount fusionQualities",
          "战斗": "id chance interval cooldown value duration stacks modifiers",
          "蚀梦外观": "id slot art"}
ARRAYS = {"materials", "tiers", "buffs", "attrs", "prices", "condition", "modifiers", "fusionQualities"}
SETS = {1001: 10, 1002: 13, 1003: 3, 1004: 22, 1005: 15, 1006: 17}


# icon 字段只作为同款索引。格号来自封神装备原画，首饰同页每类 12 格。
def spirit_art(source):
    import openpyxl
    from gen_hero_art import BOOK as ART_BOOK, SLOTS as SLOT_KEYS
    atlas = ROOT / "assets/image/ui_atlases"
    existing = set()
    for name in ("hero_equipment", "hero_equipment_extra"):
        existing.update(json.loads((atlas / (name + ".json")).read_text(encoding="utf-8"))["frames"])
    wb = openpyxl.load_workbook(ART_BOOK, read_only=True)
    try:
        by_cell = {(b, c): key for key, _, _, _, _, b, c in list(wb["美术"].values)[1:] if key in existing}
    finally:
        wb.close()

    # 普通、精良、稀有先用基础款。高品质穿插青铜、炎纹、云纹、八卦和龙纹。
    weapons = [9,17,14,3, 1,10,13,16, 8,25,11,4,6,20,28, 21,30,12,7,5,47,27,
               15, 18,32,26,22,29,31,24, 34,19,2,23,33,62]
    armor = [1,3,5,7, 9,16, 11,23,31, 43,21,35,39, 8,25,44,12,15,38,10,29,46,
             13,22,45,17,18,40,30,32,34, 49,41,28,14, 48,42,36,47,26,19,20]
    wrists = [1,3,5,7, 8,16,23,29,11, 14,18,28,35,39, 43,32,15,13,21,40,
              10,17,26,12,19,31,38,44,34, 47,41,27,20,33,49]
    jewels = [1,2,3,4, 11,6,7,8, 5,9,12]
    slots, result, groups = {}, {}, {}
    for r in sorted(source, key=lambda v: (v[17], v[0])):
        if r[2] != 2 or r[17] not in (0, 1):
            continue
        slot, icon = r[3], r[23]
        used = slots.setdefault(slot, {})
        if icon not in used:
            cells = weapons if slot == 1 else wrists if slot == 8 else jewels if slot >= 10 else armor
            cell = cells[len(used)] + max(0, slot-10)*12
            used[icon] = by_cell.get((min(slot,10),cell), f"{SLOT_KEYS[slot]}_spirit_{cell:02}")
        result[r[0]] = used[icon]
        if not r[8] and not r[32]:
            groups.setdefault((slot, r[4]), []).append(r[0])
    # 同品质散件在同一个图鉴分组。保留首件的款式，重图的从本部位已有帧补齐。
    for (slot, quality), ids in groups.items():
        occupied = {result[i] for i in ids}
        choices = iter(key for key in slots[slot].values() if key not in occupied)
        seen = set()
        for i in ids:
            if result[i] in seen:
                result[i] = next(choices, None)
                require(result[i], f"部位 {slot} 品质 {quality} 器灵款式不足")
            seen.add(result[i])
    require(len(result) == 625 and len(set(result.values())) == 381, "器灵图标映射重复或遗漏")
    return result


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
    powers = {r[0]: r for r in rows("tGEquipPower")}.values()
    art = spirit_art(powers)
    for r in powers:
        if r[2] != 2 or r[17] or r[32]:
            continue
        suit = r[9] if r[8] else 0
        name = spirit_name(r, lang[r[1]])
        tiers = rules.get(r[9], [])
        ids.update(p for _, p in tiers)
        if not suit and tiers:
            require(len(tiers) == 1 and tiers[0][0] == 1, name)
        items.append([r[0], r[3], r[4], name, art[r[0]], suit, tiers[0][1] if not suit and tiers else 0,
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
        passive.append([r[0], battle_text(desc), r[6], attrs])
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
    return {"战斗": events, "器灵": items, "套装": [[k, SUIT_NAMES[k], v, rules[k]] for k, v in SETS.items()], "被动": passive,
            "强化": [[r[0], *r[1][0], r[2]] for r in rows("tGEquipPowerFortify")],
            "洗炼": [[r["RefiningCost"], r["itemID"], r["num"]] for r in cfg["EquipPowerRefiningCost"]],
            # 蚀梦提前开放五合一，先祖散件与套装共用合成池。
            "通用": [[1, cfg["EquipPowerEntryCondition"], cfg["EquipPowerRefiningReturn"],
                    book[0]["lv"], book[1]["lv"], book[0]["strengthen"], 5, [9, 10]]],
            "蚀梦外观": [[r[0], r[3], art[r[0]]] for r in powers if r[2] == 2 and r[17] == 1]}


def render(tables):
    result = {}
    for k, prob, delay, cd, value, duration, limit, attrs in tables["战斗"]:
        require(0 <= prob <= 10000 and min(delay, cd, value, duration, limit) >= 0, k)
        require(k not in (15070, 15210, 16080) or delay > 0, k)
    for sheet, key in zip(SCHEMA, ("items", "sets", "passives", "levels", "prices", "rules", "events",
                                  "seasonArt"), strict=True):
        result[key] = {r[0]: dict(zip(SCHEMA[sheet].split(), r, strict=True)) for r in tables[sheet]}
    require(len(result["items"]) == 265 and len(result["sets"]) == 6, "非赛季数量")
    for k, v in result["items"].items():
        require(1 <= v["slot"] <= 12 and v["limit"] >= 0, k)
        require(not v["suit"] or v["suit"] in result["sets"], k)
        require(not v["effect"] or v["effect"] in result["passives"], k)
        require(all(i > 0 and n > 0 for i, n in v["materials"]), k)
    from gen_hero_art import SLOTS as SLOT_KEYS
    require(len(result["seasonArt"]) == 360, "器灵外观缺失")
    for row in (*result["items"].values(), *result["seasonArt"].values()):
        require(row["art"].startswith(SLOT_KEYS[row["slot"]] + "_"), row["id"])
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
    from home_atlases import arrange, MAX_SIDE
    path = ROOT / "assets/image/ui_atlases/hero_spirit.json"
    art = json.loads(path.read_text("utf-8"))
    require(art == arrange(path, art["frames"], art["meta"], MAX_SIDE),
            "器灵图集排版已过期，请用 Luban/home_atlases.py --apply 重排")
    generate(BOOK, OUT, SCHEMA, ARRAYS, {"nameCN", "definitionCN", "art"}, snapshot, render)
