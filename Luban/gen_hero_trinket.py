"""骑装和归墟词缀的单机结算参数。原版配置只用于建表和比对。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-骑装与归墟词缀_HeroTrinket.xlsx"
OUT = ROOT / "scripts/hero_trinket_config.lua"
SCHEMA = {
    "骑装": "id slot grade passive attrs maxStar cap identified groups weights limits",
    "技能": "id grade name passive attrs extra levels",
    "技能池": "id pool",
    "被动": "id pve arena",
    "概率周期": "id startDay",
    "开箱": "id pool",
    "回收": "id food count star refund",
    "升星": "id cost",
    "坐骑": "id entry rate window minimum interval",
    "词缀": "id attrs period stacks layers remove",
    "考验": "id params",
}
FIELDS = "items skills pools passives periods boxes returns stars mounts tags trials".split()
ARRAYS = set("attrs groups weights limits extra levels pool params".split())


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin")) as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def table(name):
        return {r[0]: r for r in base[name]["data"] + patch.get(name, [])}
    data = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    war = read("war-config")["lib"]
    def battle(name):
        return {r[0]: r for r in war[name]["data"]}
    buff, effects, passive = map(battle, ["gSkillBuff", "gSkillEffect", "gPassSkill"])
    def effect(i):
        return effects[i][14][0]
    trinkets = [[r[0], r[1], r[2], r[3], r[4]+r[5], r[7], r[9], r[10],
                 [x[0] for x in r[14]], [x[0] for x in r[15]], r[16]]
                for r in table("mountTrinket").values()]
    skills = [[*r[:4], r[4]+r[5], r[6]+r[7], r[8]] for r in table("mountTrinketSkill").values()]
    pools = [[i, [[k, w] for k, w in r[1] if w]] for i, r in table("mountTrinketSkillsGroup").items()]
    def target(i, scene):
        # 下马和助战的临时属性由实际战斗事件激活。负数代表属性增幅。
        if i >= 161100:
            for link in buff[i//100*1000+1][22]:
                if link[2] == i:
                    return -link[4] if link[7] else link[4]
            return 0
        row = passive[i]
        for ids, scenes in [[row[6], row[12]], *row[13]]:
            if ids and (not scenes or scene in scenes):
                b = buff[ids[0]]
                if b[22]:
                    return b[22][0][4]
                if b[16] and b[16][0][5] == [1600040]:
                    return -1  # 护主独立受击判定
        return 0
    links = [[i, target(i, 0), target(i, 7)] for i in sorted({r[3] for r in skills+trinkets} - {0})]
    drops = {r[0]:r for r in read("drop-base")["lib"]["warFalling"]["data"]
             + read("drop-patch")["data"]["warFalling"]}
    boxes = [[i, [[v[2],v[1]] for v in drops[table("giftPack")[i][2]][8] if v[1]]] for i in range(1690,1695)]
    def values(name, field):
        return {v["ItemQuality"]:v[field] for v in data["MountTrinketDisenchant"+name]}
    fixed, refund = values("Star","count"), values("StarRefund","ratio")
    returns = [[q,v["itemID"][0],v["count"][0],fixed.get(q,0),refund.get(q,0)]
               for v in data["MountTrinketDisenchantEXP"] for q in [v["ItemQuality"]]]
    mounts = []
    for i in (1610,1611):
        assist = effect(i*1000+100)
        entry = effect(i*1000)
        action = battle("gSkillAction")[i*100+10]
        mounts.append([i,entry[9][3],assist[2][3],assist[9],assist[-1][3],
                       action[2]+battle("gSkill")[i*100+10][14]])
    ids = sorted({i for r in table("plightAbyss").values() for v in r[10] for i in v[3]})
    tags = []
    for i in ids:
        b = buff[i*10]
        state = buff[i*10+1] if i in (70054,70055,70076,70088,70089,70090) else b
        timers = [e for e in b[16] if e[0]==1]
        plus = effect(timers[0][2][0])[3] if timers and i<70200 else 0
        minus = effect(b[16][1][5][0])[3] if i in (70076,70089,70090) else 0
        if i==70088:
            minus=effect(900881)[3]
        attrs=[[v[0],v[1][3]] for v in state[21]]
        tags.append([i, attrs, timers[0][5] if timers else 0, state[17][1], plus, minus])
    def attrs(i):
        return [x[1][3] for x in buff[i][21]]
    trials = [
        [70055,buff[700551][9]],
        [70056,[effect(900560)[7][3],buff[700561][9][0]]],
        [70061,[buff[700611][9][0],effect(900612)[2][3],effect(900612)[-1]]],
        [70081,[buff[700810][16][0][3]]],
        [70090,[buff[700900][14][0][-1]]],
        [70200,[buff[702001][29][5][3],effect(902002)[4][3],*attrs(702001)]],
        [70201,[buff[702011][16][0][5],buff[702011][14][0][-1],buff[702012][9][0],
                effect(902014)[4][3],buff[702014][29][5][3],buff[702013][16][0][5]]],
        [70202,[buff[702021][16][0][5],buff[702022][17][1],*attrs(702021),effect(902026)[4][3],
                buff[702023][16][0][5]]],
        [70203,[buff[702031][9][0],buff[702031][16][0][5],buff[702032][17][1],
                effect(902036)[4][3],*attrs(702031)]],
        [70299,[buff[702990][9][0],*attrs(702990)]],
    ]
    return dict(zip(SCHEMA,[trinkets,skills,pools,links,
        [[n+1,r["startDay"]] for n,r in enumerate(data["MountTrinketProbTime"])], boxes, returns,
        [[v["star"],v["count"]] for v in data["MountTrinketStarCost"]],mounts,tags,trials],strict=True))


def render(t):
    def literal(x):
        if isinstance(x,list):
            return "{"+",".join(map(literal,x))+"}"
        return json.dumps(x,ensure_ascii=False)
    require([len(t[n]) for n in ("骑装","技能","技能池","词缀")] == [48,194,180,24],"骑装或词缀条数变化")
    items = {v[0] for v in t["骑装"]}
    pools = {v[0] for v in t["技能池"]}
    skills = {v[0] for v in t["技能"]}
    for r in t["骑装"]:
        require(len(r[8])==len(r[9])==len(t["概率周期"]) and set(r[8])<=pools
                and all(len(x)+r[5]<=r[6] for x in r[9]),f"技能池 {r[0]}")
    for key,ids in (("开箱",items),("技能池",skills)):
        for k,pool in t[key]:
            require(pool and all(i in ids and w>0 for i,w in pool),f"{key} {k}")
    lines=["-- 由 gen_hero_trinket.py 从 "+BOOK.name+" 导出，禁止手改。","return {"]
    for field,(key,header) in zip(FIELDS,SCHEMA.items(),strict=True):
        lines.append(field+"={")
        for row in sorted(t[key]):
            attrs = ",".join(k+"="+literal(v) for k,v in zip(header.split()[1:],row[1:],strict=True))
            lines.append(f"[{row[0]}]={{"+attrs+"},")
        lines.append("},")
    return "\n".join([*lines,"}",""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, {"name"}, snapshot, render)
