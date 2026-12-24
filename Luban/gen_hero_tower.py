"""玲珑塔首版试配。首次建表引用本项目首领原画，其后从独立 Excel 导出。"""
import json
import re
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-玲珑塔_HeroTower.xlsx"
OUT = ROOT / "scripts/hero_tower_config.lua"
SCHEMA = {
    "规则": "level seconds chargeMs periodMs heavyBP healBP exposedMs bonusBP",
    "塔印": "attr name gainBP cap",
    "篇章": "id name last bonus",
    "守将": "id chapter name spine rule shields attack defense hp drops",
}


def snapshot(source):
    bosses = re.findall(r'name="([^"]+)",icon="\d+",spine="([^"]+)"',
                        (source / "hero_invasion_config.lua").read_text(encoding="utf-8"))
    floors = []
    rules = ["shield","charge","heal","expose","storm",
             "charge","expose","storm","charge","storm",
             "heal","storm","mirror","storm","mirror"]
    for i, bid in enumerate([2, 1, 5, 7, 11, 3, 8, 4, 9, 6, 10, 2, 5, 4, 11]):
        name, spine = bosses[bid-1]
        chapter = 1 + i//5
        shield = 2+chapter if rules[i] in ("shield","storm","mirror") else 0
        floors.append([i+1,chapter,name,spine,rules[i],shield,round(48*1.33**i),
                       round(6*1.28**i),round(850*1.53**i),[[101,chapter*10],[102,chapter]]])
    return {"规则":[[3,60,2500,6000,22000,500,3000,5000]],
            "塔印":[[4,"御剑",500,5],[6,"护身",500,5],[5,"固元",500,5]],
            "篇章":[[j,name,5*j,[[100,j],[103,10*j]]] for j,name in enumerate(["镇妖","破阵","问心"],1)],
            "守将":floors}


def render(data):
    def val(x):
        if isinstance(x,list):
            return "{"+",".join(map(val,x))+"}"
        return json.dumps(x,ensure_ascii=False)
    def row(key,values):
        return ",".join(k+"="+val(v) for k,v in zip(SCHEMA[key].split(),values,strict=True))
    def rewards(pairs):
        require(pairs and all(k in (100,101,102,103) and type(n) is int and n>0
                              for k,n in pairs),"奖励配置错误")
    rule, = data["规则"]
    require(all(x>0 for x in rule) and rule[2]<rule[3] and rule[5]<=10000,"规则范围")
    require({r[0] for r in data["塔印"]}=={4,5,6} and all(n and b>0 and 0<c<=99
            for _,n,b,c in data["塔印"]),"塔印配置")
    last = 0
    for j,(key,name,end,bonus) in enumerate(data["篇章"],1):
        require(j==key and name and end>last,"篇章顺序")
        rewards(bonus)
        for i in range(last,end):
            num,chapter,title,path,kind,shield,a,d,h,items=data["守将"][i]
            require(num==i+1 and chapter==j and title and (ROOT/"assets"/path).is_file(),"守将顺序或模型")
            require(kind in ("shield","charge","heal","expose","storm","mirror") and
                    (shield>0)==(kind in ("shield","storm","mirror")) and
                    min(a,h)>0 and min(d,shield)>=0,"机制或属性")
            rewards(items)
        last=end
    require(len(data["篇章"])==3 and last==len(data["守将"]),"篇章范围")
    lines=["-- 由 R-玲珑塔_HeroTower.xlsx 导出。","return {"+row("规则",rule)+","]
    for key,field in [("塔印","talents"),("篇章","chapters"),("守将","floors")]:
        lines.append(field+"={")
        lines.extend("{"+row(key,r)+"}," for r in data[key])
        lines.append("},")
    return "\n".join(lines+["}",""])


if __name__ == "__main__":
    generate(BOOK,OUT,SCHEMA,{"bonus","drops"},{"name","spine","rule"},snapshot,render)
