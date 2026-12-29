"""神通推荐仅导入职业 2。保留原槽位顺序和每个部位的全部备选。"""
import gzip
import json
from hero_workbook import ROOT, MAIN_JOB, generate, require
from lua_table import compact_lua

BOOK = ROOT / "Luban/Datas/func/R-神通推荐_HeroRecommend.xlsx"
OUT = ROOT / "scripts/hero_recommend_config.lua"
SCHEMA = {"开放": "id tasks level", "推荐": "id season name runes passives pets powers marks"}
ARRAYS = {"runes","passives","pets","powers","marks"}
NAMES = {1:"擂台·三昧真火",3:"讨伐·赤焰截脉",6:"登塔·焚脉法相",7:"登塔·金光番天",
         1001:"讨伐·玉清神雷",1002:"擂台·五雷正法",1003:"秘境·离火旋风",
         1004:"擂台·番天法相",2002:"擂台·剑气封脉",2003:"擂台·雷霆剑舞"}


def snapshot(resources):
    def read(name, key):
        with gzip.open(resources / f"OfflineConfig/realm-{name}.bin") as f:
            return json.load(f)[key]
    base, patch = read("base","lib"), read("patch","data")
    def merged(key):
        return {r[0]:r for r in base[key]["data"]+patch.get(key,[])}
    conditions = dict(merged("OpenFeat")[121][4])
    require(set(conditions)=={23,2}, "推荐开放条件变化")
    plans = []
    for k,r in sorted(merged("cNBuildRecommend").items()):
        if r[1]==MAIN_JOB:
            plans.append([k,r[8],NAMES[k],*r[4:8],r[9]])
    return {"开放":[[121,conditions[23],conditions[2]]], "推荐":plans}


def render(data):
    (_,tasks,level), = data["开放"]
    lines = ["-- 由 R-神通推荐_HeroRecommend.xlsx 导出。",f"return {{tasks={tasks},level={level},plans={{"]
    require(len(data["推荐"])==10 and tasks>0 and level>0,"推荐数量与门槛")
    for r in data["推荐"]:
        k,season,name,runes,passives,pets,powers,marks = r
        require(season in (0,1) and len(runes)==5 and len(set(passives))==len(pets)==len(passives)==3, name)
        for groups,slots in ((powers,range(1,13)),(marks,range(5 if season else 0))):
            require([a[0] for a in groups]==list(slots) and all(a[1] and min(a[1])>0 for a in groups),name+"部位")
        lines.append("{"+",".join(f+"="+compact_lua(x) for f,x in zip(SCHEMA["推荐"].split(),r,strict=True))+"},")
    return "\n".join(lines+["}}",""])


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"name"},snapshot,render)
