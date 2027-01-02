"""功能预告。奖励和次序取自开放表，开关使用封神对应玩法的实际配置。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-功能预告_HeroForecast.xlsx"
OUT = ROOT / "scripts/hero_forecast_config.lua"
SCHEMA = {"功能预告": "id sort gate nameCN definitionCN itemID count"}
LABELS = {
    2: ("level", "神通", "修习仙法，自行搭配出战神通。"),
    4: ("pet", "灵宠", "招募灵宠，布置主战和助战阵位。"),
    18: ("arena", "封神擂台", "挑战守擂对手，提升擂台排名。"),
    3: ("wing", "羽翼", "培养羽翼，解锁新外观和属性。"),
    6: ("pasture", "灵兽牧场", "挑战灵兽，获得大量封神石。"),
    8: ("crusade", "首领讨伐", "击破首领血条，赢取灵宠养成材料。"),
    5: ("runeTask", "神通符文", "为神通镶嵌符文，变化招式。"),
    11: ("peak", "悟道", "参悟大道，分配悟道点。"),
    38: ("juling", "五行聚灵阵", "派工经营灵田，提升五行灵根。"),
    54: ("library", "藏经楼", "探索藏经楼，结缘仙师。"),
    15: ("rift", "器灵秘境", "挑战秘境，收集器灵和宝石。"),
    14: ("spirit", "器灵", "装配器灵，激活套装效果。"),
    13: ("gem", "装备宝石", "合成并镶嵌宝石，提升装备属性。"),
    79: ("yuxu", "玉虚宫", "研读古籍，提升自身属性。"),
    193: ("mount", "坐骑", "培养坐骑，穿戴骑装助战。"),
    46: ("relic", "封神灵宝", "寻宝集齐灵宝，解锁典故。"),
    82: ("plan", "神通方案", "保存多套神通和符文搭配。"),
    84: ("forge", "器灵铸造", "铸造器灵，强化器灵词条。"),
    87: ("tower", "玲珑塔", "选择灵签挑战塔层，领取登塔礼。"),
    88: ("artifactTask", "多宝殿", "入殿修炼开天印，强化被动神通。"),
    153: ("petBook", "灵宠图鉴升级", "升级图鉴组合，获得属性加成。"),
    178: ("scrolls", "封神绘卷", "在藏经楼收集绘卷，激活属性并领取集齐奖励。"),
    123: ("mark", "铭印", "镶嵌蚀梦铭印，提升战斗能力。"),
    138: ("abyss", "归墟深渊", "逐层挑战深渊，夺取通关奖励。"),
    165: ("spiritMastery", "器灵专精", "修炼专精，强化器灵效果。"),
    166: ("markMastery", "铭印专精", "修炼铭印专精，解锁专精技能。"),
}
# 原表有功能 ID 但未配置预告。封神追加至原预告之后，奖励规格与原有四项一致。
LOCAL_ORDER = {123: 29, 138: 30, 165: 31, 166: 32}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        table = json.load(f)["lib"]["OpenFeat"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"].get("OpenFeat", [])
    fields = [c["k"] for c in table["key"]]
    merged = {r[0]: dict(zip(fields, r, strict=True)) for r in table["data"] + patch}
    rows = []
    for key, labels in LABELS.items():
        r = merged[key]
        if key in LOCAL_ORDER:
            require(not r["preview"], f"原表已新增预告 {key}，请复核次序和奖励")
            rows.append([key, LOCAL_ORDER[key], *labels, 105, 20])
            continue
        require(r["preview"] and len(r["rewardId"]) == 1, f"功能预告 {key}")
        rows.append([key, r["order"], *labels, *r["rewardId"][0]])
    return {"功能预告": rows}


def render(tables):
    data = {}
    for key, order, gate, name, desc, item, count in tables["功能预告"]:
        require(key in LABELS and gate == LABELS[key][0] and order > 0 and name and desc, "预告条件")
        require(item == 105 and count == 20, "预告奖励")
        data[key] = dict(order=order, gate=gate, name=name, desc=desc, itemId=item, count=count)
    require(set(data) == set(LABELS), "预告列表不完整")
    return "-- 由 R-功能预告_HeroForecast.xlsx 生成。\nreturn " + to_lua(data) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), {"gate", "nameCN", "definitionCN"}, snapshot, render)
