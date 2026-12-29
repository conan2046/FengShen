"""封神灵宝。首次从名录与数值表建表，之后只读正式工作簿。"""
import csv
import gzip
import json
from collections import Counter
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-封神灵宝_HeroRelic.xlsx"
OUT = ROOT / "scripts/hero_relic_config.lua"
SCHEMA = {
    "灵宝": "id nameCN grade story rank maxLevel maxStar attrs passive",
    "典故": "id nameCN members stars attrs definitionCN",
    "升级": "level costs smart",
    "升星": "grade costs",
    "寻宝": "id openDay tasks daily ad dailyLimit hammer single multi hundred normal high guarantee pieces convertStar essenceIds",
}
KEYS = ("items","stories","levels","stars","search")
ARRAYS = set("attrs passive members stars costs essenceIds".split())
TIERS = ["灵品","地品","天品","神品"]

def snapshot(resources):
    def read(name):
        with gzip.open(resources/"OfflineConfig"/(name+".bin")) as f:
            return json.load(f)
    base,patch=read("realm-base")["lib"],read("realm-patch")["data"]
    def rows(key):
        return base[key]["data"] + patch.get(key,[])
    with (ROOT/"docs/英雄没有闪迁移评审/封神灵宝名录.csv").open(encoding="utf-8-sig") as f:
        names={int(a["灵宝ID"]):a for a in csv.DictReader(f)}
    result={k:[] for k in SCHEMA}
    for i,r in {r[0]:r for r in rows("tRemainsBase")}.items():
        if r[8]:continue
        a=names[i]
        require(a["品质"]==TIERS[r[4]] and r[5][0]==[i,50],i)
        # 公会和妖王暂无正式结算，计次改为主线首领。经济被动保留原有配置，寻宝按原掉落结算。
        passive=r[9].copy()
        if passive[0]==0 and passive[1] in (5,9):passive[1]=2
        if passive[0]==5:passive=[5,r[10][-1]]
        result["灵宝"].append([i,a["名称"],r[4]+1,int(a["典故ID"]),int(a["固定排序"]),r[11],r[12],r[7],passive])
    with (ROOT/"docs/英雄没有闪迁移评审/封神典故短句.txt").open(encoding="utf8") as f:
        lore=f.read().splitlines()
    require(len(lore)==101,"短句数量")
    for i,r in {r[0]:r for r in rows("tRemainsBook")}.items():
        result["典故"].append([i,names[r[3][0]]["典故"],r[3],r[5],r[6],lore[i-1]])
    for r in rows("tRemainsUpgrade"):
        result["升级"].append([r[0],[x[0][1] for x in r[1:5]],r[5]])
    costs={i:[0]*10 for i in names}
    for i,s,c in rows("tRemainsStar"):
        if i in costs and 1<=s<=10: costs[i][s-1]=c[0][1]
    for q in range(1,5):
        unique={tuple(costs[r[0]]) for r in result["灵宝"] if r[2]==q}
        require(len(unique)==1,(q,unique))
        result["升星"].append([q,list(unique.pop())])
    def by_id(k,i):
        return {r[0]:r for r in rows(k)}[i]
    gate=by_id("OpenFeat",46)[4]
    require(gate==by_id("OpenFeat",83)[4] and [v[0] for v in gate]==[24,23],"灵宝门槛")
    pool=by_id("remainsPool",1)
    rules=base["tGlobalConfig"]["data"]
    prices=[pool[k][0] for k in (4,5,6)]
    require(prices==[[157,1],[157,10],[157,100]],"寻宝档位")
    essence=[159,160,170,202]
    fragments={r[0]:r[1] for r in rows("itemFragment")}
    require(all(fragments[r[0]]==[essence[r[2]-1],1] for r in result["灵宝"]),"五星转化")
    result["寻宝"]=[[1,gate[0][1],gate[1][1],pool[2],pool[3],rules["RelicDrawDayMaxTimes"],
                   prices[0][0],*[p[1] for p in prices],pool[1],pool[9],pool[8],50,rules["RelicDecomposeTime"],essence]]
    return result

def render(data):
    def val(v):
        if isinstance(v,list):return "{"+",".join(map(val,v))+"}"
        return json.dumps(v,ensure_ascii=False)
    items={r[0]:r for r in data["灵宝"]}
    require(Counter(r[2] for r in items.values())=={1:39,2:57,3:220,4:104},"品质或条数变化")
    require(len({r[1] for r in items.values()})==420 and {r[4] for r in items.values()}==set(range(1,421)),"重名或排序错误")

    linked={}
    require(len(data["典故"])==101,"典故数量")
    for i,name,m,stars,attrs,lore in data["典故"]:
        require(name and lore and len(m) in (2,3,4) and stars==[0,2,5,6,8,10] and attrs,name)
        for mid in m:
            require(mid not in linked and items[mid][3]==i,mid)
            linked[mid]=i
    for i,name,q,s,rank,lv,star,attrs,p in items.values():
        require(name and linked.get(i,0)==s and lv in (1,80) and star==10 and len(attrs)==2 and p[0] in (0,4,5),i)
    require({r[0] for r in data["升级"]}==set(range(1,81)) and all(len(c)==4 and min(c)>0 for _,c,_ in data["升级"]),"升级表")
    require({r[0] for r in data["升星"]}=={1,2,3,4} and all(len(c)==10 and min(c)>0 for _,c in data["升星"]),"升星表")
    [v]=data["寻宝"]
    require(v==[1,7,285,1,1,99999,157,1,10,100,137,138,20,50,5,[159,160,170,202]],"核对原表寻宝规则")
    lines=["-- 由 Luban/gen_hero_relic.py 导出。","return {"]
    for key,(sheet,header) in zip(KEYS,SCHEMA.items(),strict=True):
        lines.append(key+"={")
        for r in sorted(data[sheet]):
            lines.append(f"[{r[0]}]={{"+",".join(k+"="+val(v) for k,v in zip(header.split(),r,strict=True))+"},")
        lines.append("},")
    return "\n".join(lines+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"nameCN","definitionCN"},snapshot,render)
