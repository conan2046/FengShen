"""每日功课。目标、数量与奖励继续由 HeroProgress 维护，只定义已接玩法的入口及展示。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-每日功课_HeroDaily.xlsx"
OUT = ROOT / "scripts/hero_daily_config.lua"
SCHEMA = {"入口": "id completed", "功课": "id guide nameCN definitionCN route"}
LABELS = {
    6001: ("引石施法", "施法消耗%d个封神石", "battle"),
    6002: ("初试锋芒", "征战中斩妖%d只", "battle"),
    6003: ("荡尽群妖", "征战中斩妖%d只", "battle"),
    6004: ("熔炼兵甲", "分解兵甲%d件", "pendingGear"),
    6005: ("招募灵宠", "招募灵宠%d次", "petRecruit"),
    6006: ("灵宠成长", "灵宠升级%d次", "pet"),
    6007: ("灵宠升星", "灵宠升星%d次", "pet"),
    6008: ("灵兽牧场", "通关灵兽牧场%d次", "pasture"),
    6009: ("寻访神符", "召唤神通符文%d次", "skill"),
    6010: ("聚灵成晶", "收集灵晶%d枚", "pendingGear"),
    6011: ("振羽凌霄", "羽翼升级%d次", "wing"),
    6012: ("天魔入侵", "击退天魔%d次", "invasion"),
    6013: ("书阁探索", "探索消耗寻幽镜%d面", "library"),
    6014: ("仙师结缘", "赠予仙师礼物%d份", "sage"),
    6015: ("秘境历练", "挑战器灵秘境%d次", "rift"),
}


def snapshot(resources):
    def load(name):
        with gzip.open(resources / f"OfflineConfig/realm-{name}.bin") as f:
            return json.load(f)
    base, patch = load("base")["lib"], load("patch")["data"]

    def rows(name):
        return {r[0]: r for r in base[name]["data"] + patch.get(name, [])}

    gates, tasks = rows("OpenFeat"), rows("tGTask")
    result = {"入口": [], "功课": []}
    for key in (33, 24):
        condition, = gates[key][4]
        require(condition[0] == 23 and not gates[key][5], "固定任务进度条件")
        result["入口"].append([key, condition[1]])
    for key, labels in LABELS.items():
        require(tasks[key][1] == 2 and not tasks[key][6], "非日常任务")
        result["功课"].append([key, tasks[key][10], *labels])
    return result


def render(tables):
    gates, rows = dict(tables["入口"]), {}
    require(0 < gates[33] <= gates[24], "入口顺序")
    for key, guide, name, desc, route in tables["功课"]:
        require(key in LABELS and name and desc.count("%d") == 1 and desc.count("%") == 1, "功课文案")
        require(route == LABELS[key][2], f"功课 {key} 前往目标错误")
        rows[key] = dict(guide=guide, name=name, desc=desc, route=route)
    require(set(rows) == set(LABELS), "功课列表不全")
    return "-- 由 R-每日功课_HeroDaily.xlsx 生成。\nreturn " + to_lua(
        dict(activity=gates[33], unlock=gates[24], tasks=rows)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), {"nameCN", "definitionCN", "route"}, snapshot, render)
