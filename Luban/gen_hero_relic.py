"""封神灵宝。首次从名录与数值表建表，之后只读正式工作簿。"""
import csv
import gzip
import json
from collections import Counter
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-封神灵宝_HeroRelic.xlsx"
OUT = ROOT / "scripts/hero_relic_config.lua"
SCHEMA = {
    "灵宝": "id nameCN grade story gate rank maxLevel maxStar attrs passive",
    "典故": "id nameCN members stars attrs definitionCN",
    "升级": "level costs smart",
    "升星": "grade costs",
    "寻宝": "id daily perStage guarantee pieces fragment fullChance weights sandBase sandStep essence",
}
KEYS = ("items","stories","levels","stars","search")
ARRAYS = set("attrs passive members stars costs weights".split())
TIERS = ["灵品","地品","天品","神品"]

def snapshot(resources):
    def read(key):
        with gzip.open(next(resources.glob(key+"*.bin"))) as f:
            return json.load(f)
    base, patch = read("total_1__")["lib"],read("total_1_1__")["data"]
    def rows(key):
        return base[key]["data"] + patch.get(key,[])
    with (ROOT/"docs/英雄没有闪迁移评审/封神灵宝名录.csv").open(encoding="utf-8-sig") as f:
        names={int(a["灵宝ID"]):a for a in csv.DictReader(f)}
    result={k:[] for k in SCHEMA}
    for i,r in {r[0]:r for r in rows("tRemainsBase")}.items():
        if r[8]:continue
        a=names[i]
        require(a["品质"]==TIERS[r[4]] and r[5][0]==[i,50],i)
        # 公会和妖王暂无正式结算，计次改为主线首领。经济被动改为每抽增加灵砂。
        passive=r[9].copy()
        if passive[0]==0 and passive[1] in (5,9):passive[1]=2
        if passive[0]==5:passive=[5,r[10][-1]]
        result["灵宝"].append([i,a["名称"],r[4]+1,int(a["典故ID"]),int(a["入池关数"]),int(a["固定排序"]),r[11],r[12],r[7],passive])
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
    result["寻宝"]=[[1,10,1,10,50,5,800,[38,27,25,10],120,18,40]]
    return result

def render(data):
    def val(v):
        if isinstance(v,list):return "{"+",".join(map(val,v))+"}"
        return json.dumps(v,ensure_ascii=False)
    items={r[0]:r for r in data["灵宝"]}
    require(Counter(r[2] for r in items.values())=={1:39,2:57,3:220,4:104},"品质或条数变化")
    require(len({r[1] for r in items.values()})==420 and {r[5] for r in items.values()}==set(range(1,421)),"重名或排序错误")
    gates=Counter(r[4] for r in items.values())
    require(min(gates)==60 and max(gates)<=4988 and set(gates.values())=={20},"入池关卡")
    linked={}
    require(len(data["典故"])==101,"典故数量")
    for i,name,m,stars,attrs,lore in data["典故"]:
        require(name and lore and len(m) in (2,3,4) and stars==[0,2,5,6,8,10] and attrs,name)
        require(len({items[mid][4] for mid in m})==1,"成员门槛不同 "+name)
        for mid in m:
            require(mid not in linked and items[mid][3]==i,mid)
            linked[mid]=i
    for i,name,q,s,gate,rank,lv,star,attrs,p in items.values():
        require(name and linked.get(i,0)==s and lv in (1,80) and star==10 and len(attrs)==2 and p[0] in (0,4,5),i)
    require({r[0] for r in data["升级"]}==set(range(1,81)) and all(len(c)==4 and min(c)>0 for _,c,_ in data["升级"]),"升级表")
    require({r[0] for r in data["升星"]}=={1,2,3,4} and all(len(c)==10 and min(c)>0 for _,c in data["升星"]),"升星表")
    [v]=data["寻宝"]
    require(v[0]==1 and v[4]==50 and len(v[7])==4 and min(v[7])>0 and 0<=v[6]<=10000 and min(v[1:6])>0 and min(v[8:])>=0,"寻宝表")
    lines=["-- 由 Luban/gen_hero_relic.py 导出。","return {"]
    for key,(sheet,header) in zip(KEYS,SCHEMA.items(),strict=True):
        lines.append(key+"={")
        for r in sorted(data[sheet]):
            lines.append(f"[{r[0]}]={{"+",".join(k+"="+val(v) for k,v in zip(header.split(),r,strict=True))+"},")
        lines.append("},")
    return "\n".join(lines+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"nameCN","definitionCN"},snapshot,render)
