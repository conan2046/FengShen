"""玲珑塔 V4，规则、天赋、灵签、联动、每层战斗与奖励以 Excel 为准。"""
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-玲珑塔_HeroTower.xlsx"
OUT = ROOT / "scripts/hero_tower_config.lua"
SCHEMA = {
    "规则": "days seconds chargeMs periodMs heavyBP healBP exposedMs bonusBP last gate step ads cadence costs linkRates auxRates openingHpPct dailyBase dailyStepPct dailyMaxStacks",
    "篇章": "id name unlock",
    "流派": "id name icon skills title desc",
    "灵签": "id school name icon desc plus node weight",
    "联动": "id left right name desc",
    "守将": "id chapter floor name spine phases shields cap attack defense hp drops",
    "成就": "id chapter floor bonus",
}
ARRAYS = set("phases cadence costs linkRates auxRates openingHpPct drops bonus".split())
TEXT = set("name skills title desc plus spine".split())


def snapshot(source):
    raise ValueError("玲珑塔独立配置，请编辑工作簿并 --apply")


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
    require(all(x>0 for x in rule[:12]) and rule[2]<rule[3] and rule[5]<=10000,"规则范围")
    require(rule[8]==350 and rule[12]==[1,2,3,4,5,10,15,20,25,30] and
            len(rule[13])==6 and sum(rule[13])==10 and min(rule[13])>0 and
            all(len(a)==7 and min(a)>=0 and max(a)<=100 for a in rule[14:16]),"节奏与天赋")
    opening = rule[16]
    require(len(opening)==4 and all(type(p) is int and 0<p<100 for p in opening)
            and opening==sorted(opening), "开局四场守将生命百分比")
    base,step,stacks=rule[17:]
    require(1<=base<1050 and 1<=step<=100 and 1<=stacks<=1050-base and
            (1+step/100)**stacks<=100, "当日守将强化参数或倍率超出范围")
    for tab,n in zip(list(SCHEMA)[1:],(3,10,58,26,1050,105),strict=True):
        require([r[0] for r in data[tab]]==list(range(1,n+1)),tab+" 编号或数量")
    for i,_,unlock in data["篇章"]:
        require(unlock==(0 if i==1 else rule[9]),"解锁层")
    for i,s,name,icon,desc,plus,node,weight in data["灵签"]:
        require(s==((i+3)//4 if i<=40 else 0) and name and desc and icon>0 and
                node==([1,2,4,5][(i-1)%4] if s else 0) and weight>0,"灵签")
    require(sorted(x for r in data["联动"][:20] for x in r[1:3])==list(range(1,41)),"联动配对")
    for i,l,r,_,_ in data["联动"][20:]:
        require(l==20+i and 1<=r<=40,"破局联动")
    for i,ch,f,name,path,phases,sh,cap,atk,defense,hp,drops in data["守将"]:
        require(i==(ch-1)*350+f and 1<=f<=350 and name and (ROOT/"assets"/path).is_file(),"守将层号或模型")
        require(len(phases)>=2 and all(0<=a<=6 for a in phases) and phases[0]>0 and (ch==1 or phases[1]>0) and
                (sh>0)==(1 in phases) and min(atk,hp,cap)>0 and defense>=0,"机制或属性")
        rewards(drops)
    for i,ch,f,bonus in data["成就"]:
        require(i==(ch-1)*35+f//10 and f%10==0 and 10<=f<=350,"成就层")
        rewards(bonus)
    lines=["-- 由 R-玲珑塔_HeroTower.xlsx 导出。","return {"+row("规则",rule)+","]
    for key,field in zip(list(SCHEMA)[1:],("chapters","schools","cards","links","floors","awards"),strict=True):
        lines.append(field+"={")
        lines.extend("{"+row(key,r)+"}," for r in data[key])
        lines.append("},")
    return "\n".join(lines+["}",""])


if __name__ == "__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,TEXT,snapshot,render)
