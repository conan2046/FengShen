"""玉虚宫。首次建表读取迁移评审已合并的数值快照，日常仅从项目工作簿导出。"""
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-玉虚宫_HeroYuxu.xlsx"
OUT = ROOT / "scripts/hero_yuxu_config.lua"
SCHEMA = {
    "规则": "id openNow tasks costItem potionItem cost recovery grid pending capacity factor freeLimit freeCount days",
    "单机补充": "id progressStep qualityStep highRank partnerCount",
    "典籍": "id type weight name finalName initial final plus attr attrQualityPro attrQualityValue npcID",
    "宫殿": "id limit name probability attr award fontColor outlineColor",
    "研读": "id standardNum bookExpAdd localMaxEnergy readMaxUse pairLimit allLimit",
    "词条": "id rank color outlineColor",
    "供奉": "id unlock addAttr",
    "模拟书友": "id name"
}
KEYS = ["rules","localRule","books","quality","exp","ranks","slots","friends"]
ARRAYS = set("grid attr attrQualityPro attrQualityValue npcID award pairLimit allLimit unlock".split())
TEXTS = set("name finalName initial final plus fontColor outlineColor color".split())

def snapshot(folder):
    def read(k):
        return json.loads((folder / (k+".json")).read_text(encoding="utf-8-sig"))
    params = {row["name"]:row["value"] for row in read("tGlobalConfig")}
    def val(k):
        return params["LibraryBooks"+k]
    mapping = json.loads((ROOT/"Outputs/GeneratedImages/玉虚宫正式素材/书籍映射.json").read_text(encoding="utf8"))
    art = {row["id"]:row for row in mapping}
    result = {"规则":[[1,0,80,val("VisitNPCItem"),val("RepairItem")["AddItem"],val("RepairItemNum"),
        val("EnergyRecoverTime"),val("GridUnlockLevel"),val("UnCombinedMax"),val("CombinedMax"),
        val("AttrMaxFactor"),params["LibraryBookAdLimit"],params["LibraryBookAdNum"],3]],
        "单机补充":[[1,5,1,4,3]],
        "模拟书友":[[i+1,s] for i,s in enumerate(("青峰散人","碧游居士","云中客","昆仑弟子","朝歌隐士","西岐道人","东海游仙"))]}
    for sheet,suffix in zip(("典籍","宫殿","研读","词条","供奉"),("","Quality","Exp","AttrQuality","Slot")):
        rows=result[sheet]=[]
        for row in read("libraryBook"+suffix):
            if sheet=="典籍":
                row.update(art[row["id"]])
            if sheet=="宫殿":
                row["name"]=row["_cn"]["qualityName"]
            if sheet=="词条":
                row.update(rank=row["id"],id=row["id"]+1)
            rows.append([row[f] for f in SCHEMA[sheet].split()])
    return result

def lua(v):
    if isinstance(v,list):
        return "{"+",".join(map(lua,v))+"}"
    require(type(v) in (int,str),"类型无效")
    return json.dumps(v,ensure_ascii=False)

def render(tables):
    require(len(tables["典籍"])==10 and len(tables["研读"])==200 and len(tables["供奉"])==5,"配置缺失")
    require(len({key for row in tables["典籍"] for key in row[5:8]})==20,"图集映射")
    for i,row in enumerate(sorted(tables["研读"]),1):
        require(row[0]==i and 0<row[4]<=row[3] and len(row[5])==len(row[6])==12,"研读等级")
    out=["-- 由 Luban/gen_hero_yuxu.py 导出，请修改玉虚宫源表。","return {"]
    for (title,fields),key in zip(SCHEMA.items(),KEYS,strict=True):
        out.append(key+"={")
        for row in sorted(tables[title]):
            out.append(f"[{row[0]}]={{"+",".join(k+"="+lua(v) for k,v in zip(fields.split(),row,strict=True))+"},")
        out.append("},")
    return "\n".join(out+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,TEXTS,snapshot,render)
