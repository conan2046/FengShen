"""单机常规首领。复用已从 Cocos 导出的前三组属性、血条阈值，玩法参数与天魔分表。"""
from hero_workbook import ROOT, generate, require
import gen_hero_invasion as shared

BOOK = ROOT / "Luban/Datas/func/R-首领讨伐_HeroCrusade.xlsx"
OUT = ROOT / "scripts/hero_crusade_config.lua"
SCHEMA = {"入口": "entry task free seconds essence cap first",
          "轮值": "id name icon spine skill element fx hits"}
TEXT = {"name", "icon", "spine", "skill", "element", "fx"}


def snapshot(resources):
    source = shared.snapshot(resources)
    entry, _, free, _, seconds = source["入口"][0]
    bosses = []
    for i, (name, icon, skill, element, fx, hits) in enumerate([
        ("龙须虎", "016", "烈焰吐息", "EleFire", "huobaofa_hit", [4400, 4400, 4400]),
        ("琵琶精", "017", "紫电毒弦", "EleThunder", "thunder_hit", [8000, 3000, 3000]),
        ("赤龙骑", "018", "赤龙冲阵", "Phy", "jingzhun_hit", [15000]),
    ], 1001):
        path, = (ROOT/"assets/sprites"/f"{icon}_{int(icon)}").glob("hero_????.json")
        bosses.append([i, name, icon, path.relative_to(ROOT/"assets").as_posix(), skill, element, fx, hits])
    return {"入口": [[entry, 1086, free, seconds, 100, 20, 2000]], "轮值": bosses}


def render(data):
    rule, = data["入口"]
    require(rule[:2] == [2001, 1086] and min(rule) > 0, "开放条件")
    bosses = data["轮值"]
    require([r[0] for r in bosses] == [1001, 1002, 1003], "轮值顺序")
    def emit(sheet, row):
        return ",".join(k+"="+shared.lua(v) for k,v in zip(SCHEMA[sheet].split(), row, strict=True))
    result = ["-- 由 gen_hero_crusade.py 从 "+BOOK.name+" 导出。", "return {"+emit("入口",rule)+",bosses={"]
    for row in bosses:
        require((ROOT/"assets"/row[3]).is_file() and all(type(x) is int and x>0 for x in row[-1]), "首领模型或技能")
        require((ROOT/"assets/sprites/skill_motion"/("efx_skill_"+row[6]+".skel")).is_file(), "技能效果")
        result.append("{"+emit("轮值",row)+"},")
    return "\n".join(result+["}}",""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"hits"}, TEXT, snapshot, render)
