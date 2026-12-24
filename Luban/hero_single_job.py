"""单机版导出边界。只筛物品字段，不把同号掉落组、货币数量、技能号当物品。"""
from functools import lru_cache

from hero_workbook import MAIN_JOB, read_book, require

# HeroResources 不含 giftPack.content / fashion.professions，按当前基表和补丁核对。
# 键是纯外职业礼包物品，值是对应掉落组。导出时反查这些组是否确实已空。
GIFT_GROUPS = {
    247: 290, 443: 445, 1935: 864, 1936: 865, 1939: 868, 1940: 869,
    1944: 873, 1945: 874, 1947: 876, 1948: 877, 1950: 879, 1951: 880,
    1953: 882, 1954: 883, 210011: 41, 210027: 44, 210028: 45,
    600003: 600003, 600004: 600004, 600006: 600006, 2007013: 2007013, 2007014: 2007014,
}
EXCLUSIVE_LOOKS = {
    500005,  # 600006 对应的方士羽翼。现有羽翼未使用原外观 16。
    502000, 502002, 502003, 502005, 502011, 502021, 502049, 502063, 502066, 502067,
    502068, 502070, 502071, 502074, 502076, 502078, 502079, 502080, 502081, 502084,
    507001, 507002, 507003, 507004, 507005, 507006, 507007, 507008, 507011, 507012,
    507013, 507014, 507016, 507017, 507018, 507021, 507024, 507025, 507027, 507028,
    507029, 507030, 507031, 507034, 507037, 507040, 507042, 507043, 507044, 507047,
    507049, 507051, 507053, 507056, 507057, 507058, 507061, 507063, 507066, 507067,
    507068, 507070, 507071, 507074, 507076, 507078, 507079, 507080, 507081, 507084,
}
GIFT_TEXT = {
    237: ("武将补给囊", "开启后获得武将装备补给包。"),
    246: ("武将装备补给包", "开启后获得七件武将装备。"),
    432: ("流派构筑宝匣", "开启后获得一枚地品符印和四件配套器灵。"),
    433: ("武将构筑宝匣", "开启后获得一枚地品符印和四件配套器灵。"),
    434: ("天命霓裳匣", "开启后获得武将霓裳【命运接引人】。"),
    1303: ("糖霜霓裳匣", "开启后获得武将的糖霜霓裳。"),
    500101: ("妖灵套装礼", "使用后获得武将霓裳【憨憨武将】。"),
}


@lru_cache(maxsize=1)
def excluded_items():
    from gen_hero_art import main_art_id
    from gen_hero_resources import BOOK, SCHEMA
    import gen_hero_special as special

    require(MAIN_JOB == 2, "变更职业请复核礼包、外观和职业心得")
    items = read_book(BOOK, {"物品": SCHEMA["物品"]}, set(), {"name", "nameCN"})["物品"]
    kinds = {row[0]: row[2] for row in items}
    tables = read_book(special.BOOK, {k: special.SCHEMA[k] for k in ("符文", "威能")},
                       {"fragment", "base", "groups"}, set())
    removed = set(GIFT_GROUPS) | EXCLUSIVE_LOOKS | {222, 1508}
    removed.update(i for i, kind in kinds.items() if kind == 5 and not main_art_id(i))
    removed.update(i for i, job, *_ in tables["威能"] if job != MAIN_JOB)
    for i, job, _, _, _, fragment, _ in tables["符文"]:
        if job != MAIN_JOB:
            removed.add(i)
            if fragment:
                require(kinds[fragment[0]] == 6, f"符印碎片编号变化 {i}")
                removed.add(fragment[0])
    require(removed <= kinds.keys() and not removed.intersection(GIFT_TEXT), "物品裁剪索引变化")
    return frozenset(removed)


def retired_ranges():
    # 仅用于读回旧档余额。只合并连续编号，未知编号仍须报错。
    ranges = []
    for i in sorted(excluded_items()):
        if ranges and ranges[-1][1] + 1 == i:
            ranges[-1][1] = i
        else:
            ranges.append([i, i])
    return ranges
