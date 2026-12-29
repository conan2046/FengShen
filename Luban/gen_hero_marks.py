"""铭印扩展，沿用器灵秘境的实例、等级、属性与掉落主表。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require, battle_text

BOOK = ROOT / "Luban/Datas/func/R-铭印_HeroMarks.xlsx"
OUT = ROOT / "scripts/hero_marks_config.lua"
SCHEMA = {
    "图鉴": "id kind job nameCN reward",
    "效果": "id description",
    "扩容": "id capacity item cost",
    "专精": "id item quadratic linear base stat scale",
    "熟练度": "id material unit exp gain quality task",
    "专精技能": "id group level nameCN attrs limit",
    "融合等级": "id normal mythic need",
    "重构": "id sandPerDew stonesPerDew swapCost fusionCost coreCost normalBase mythicBase mythicEntries",
}
KEYS = ["book","skills","capacity","mastery","rule","buffs","fusion","rebuild"]
ARRAYS = {"reward","attrs","mythicEntries"}


def snapshot(resources):
    def read(key):
        with gzip.open(resources / "OfflineConfig" / (key+".bin")) as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def rows(key):
        return {r[0]:r for r in base[key]["data"]+patch.get(key,[])}
    glob = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig",{})}
    lang = rows("languageText")
    types = rows("seasonErodeMarkType")
    marks = rows("seasonErodeMark")
    data = {key:[] for key in SCHEMA}
    for r in marks.values():
        kind = types[r[2]]
        data["图鉴"].append([r[0],r[2],kind[4],kind[1],r[10][0]])
    skills = {r[8] for r in marks.values()} | {r[3] for r in rows("seasonErodeMarkElementEffect").values()}
    for key in sorted(skills-{0}):
        text = lang.get(f"passiveskill_desc_{key}",[0,""])[1]
        data["效果"].append([key,battle_text(re.sub(r"<[^>]+>|#|\n","",text).replace("刻印","铭印"))])
    for i,r in enumerate(glob["ErodeMarkCapacityCost"],1):
        data["扩容"].append([i,r["capacity"],r["itemID"],r["num"]])
    for k,cost,attrs in rows("skillfulErode").values():
        item,poly = cost[0]
        data["专精"].append([k,item,round(poly[1]*1000),poly[2],poly[3],attrs[0][0],attrs[0][1][2]])
    rule = rows("skillfulCost")[8]
    data["熟练度"].append([1,*rule[2],*rule[6],3,1208])
    for k,g,level,buff,attrs,limit in rows("skillfulErodeBuff").values():
        data["专精技能"].append([k,g,level,lang[f"passiveskill_name_{buff[0][4]}"][1],attrs,limit])
    # 实机 afca31d5 六档加成，升级费用、词条分类和基础成功率按封神单机规则。
    data["融合等级"] = [[i,1600+400*i,400+100*i,2000 if i<6 else 0] for i in range(1,7)]
    mythic = sorted(k for k in rows("seasonErodeMarkEntry") if k//100%10==5)
    data["重构"] = [[1,10,1,20000,100,200,3000,500,mythic]]
    return data


def render(data):
    def val(v):
        if isinstance(v,list):
            return "{"+",".join(map(val,v))+"}"
        return json.dumps(v,ensure_ascii=False)
    require(len(data["图鉴"])==300 and len(data["专精"])==5 and len(data["专精技能"])==500,"铭印表缺行")
    require(all(r[4]>0 and r[2]>=0 and r[3]>=0 for r in data["专精"]),"专精消耗无效")
    require(all(r[1]>0 and r[3]>=0 for r in data["扩容"]),"容量无效")
    rule, = data["重构"]
    require(rule[0]==1 and min(rule[1:6])>0 and rule[5]>rule[4] and rule[8],"重构规则无效")
    ranks = data["融合等级"]
    for i,(level,normal,mythic,need) in enumerate(ranks,1):
        require(level==i and (need>0 if i<len(ranks) else need==0) and
                0<=mythic+rule[7]<normal+rule[6]<=10000,"融合档位或概率无效")
    lines = ["-- 由 gen_hero_marks.py 从 "+BOOK.name+" 导出，禁止手改。","return {"]
    for name,(sheet,header) in zip(KEYS,SCHEMA.items(),strict=True):
        lines.append(name+"={")
        for row in data[sheet]:
            fields = ",".join(k+"="+val(v) for k,v in zip(header.split(),row,strict=True))
            lines.append(f"[{row[0]}]={{"+fields+"},")
        lines.append("},")
    return "\n".join(lines+["}",""])


if __name__=="__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, {"nameCN","description"}, snapshot, render)
