"""坐骑源表。预览造型与拥有、升星数据分别管理。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT/"Luban/Datas/func/R-坐骑_HeroMount.xlsx"
OUT = ROOT/"scripts/hero_mount_config.lua"
SCHEMA = {
    "规则": "id days tasks drop",
    "外观": "id nameCN quality item",
    "星级": "key item star cost finalUp finalDown",
    "喂养": "key level display exp core pveUp pveDown arenaUp arenaDown",
    "材料": "id exp",
}


def snapshot(folder):
    def load(part):
        with gzip.open(folder/"OfflineConfig"/f"realm-{part}.bin") as source:
            return json.load(source)
    base, patch = load("base")["lib"], load("patch")["data"]

    def table(name, keys=1):
        return {tuple(r[:keys]): r for r in base[name]["data"] + patch.get(name, [])}

    mounts = table("mount")
    names = "山河卷 离火盘 紫电珠 乾坤梭 寒焰剑 蝶影 星河筒 赤炎飞剑 四象盘 天音琴 青霄剑 祥云 玄冥鲲 流霞 金轮 锦云毯 冰莲台 碧玉莲台 紫霞莲台 玄冰台".split()
    preview = [3,4,5,5,4,4,3,6,5,6,3,3,6,5,6,3,4,5,4,5]
    looks = []
    for i in [19,11,4,8,1,2,18,13,3,5,6,7,9,10,12,14,15,16,17,20]:
        item = {11:1610, 19:1611}.get(i, 0)
        looks.append([i,names[i-1],mounts[item,][3] if item else preview[i-1],item])
    stars = []
    for (item, star), row in sorted(table("mountSkinStar",2).items()):
        spec = mounts[item,]
        require(spec[6] <= star <= spec[7] and len(row[4]) == 1, "星级范围")
        material, count = spec[8] if star == spec[6] else row[4][0]
        require(material == item, "本体材料")
        attrs = {k:((a*star+b)*star+c)*star+d for k,(a,b,c,d),*_ in spec[5]}
        stars.append([item*100+star,item,star,count,attrs[47],attrs[48]])
    levels = []
    for (i,), r in sorted(table("mountLevel").items()):
        attrs = {v[0]: v[1] for v in r[3]}
        require(not r[4] or len(r[4]) == 1 and r[4][0][0] == 1604, "突破材料")
        levels.append([i+1,i,r[5],r[1],r[4][0][1] if r[4] else 0,
                       *(attrs.get(k,0) for k in (175,176,60,61))])
    feat = table("OpenFeat")[193,]
    cond = dict(feat[4])
    require(set(cond)=={23,24} and feat[28]==303, "开放条件或首只坐骑掉落变化")
    return {"规则":[[193,cond[24],cond[23],feat[28]]],"外观":looks,"星级":stars,"喂养":levels,
            "材料":[[1601,10],[1602,50],[1603,200]]}


def render(t):
    def record(sheet, row):
        return "{"+",".join(k+"="+json.dumps(v,ensure_ascii=False)
                            for k,v in zip(SCHEMA[sheet].split(),row,strict=True) if k!="key")+"}"
    looks, stars, levels = t["外观"], sorted(t["星级"]), sorted(t["喂养"])
    require(sorted(x[0] for x in looks)==list(range(1,21)), "外观编号")
    require(len(levels)==440 and levels[-1][2]==400 and len(t["规则"])==1, "等级或规则")
    require(t["规则"][0][0]==193 and min(t["规则"][0][1:])>0, "开放与掉落")
    out = ["-- 由 Luban/gen_hero_mount.py 导出，修改源表后运行 --apply。",
           "return {rules="+record("规则",t["规则"][0])+",",
           "order={"+",".join(str(r[0]) for r in looks)+"},looks={"]
    ids = set()
    for r in looks:
        require(r[1] and 3<=r[2]<=6 and r[3] not in ids,"外观或物品")
        if r[3]:
            ids.add(r[3])
        out.append(f"[{r[0]}]="+record("外观",r)+",")
    require(ids=={r[1] for r in stars}, "外观与星级")
    out.append("},stars={")
    for item in sorted(ids):
        out.append(f"[{item}]={{")
        for i,r in enumerate(v for v in stars if v[1]==item):
            require(r[2]==i and r[3]>0 and min(r[4:])>=0, "星级或消耗")
            out.append(f"[{i}]="+record("星级",r)+",")
        out.append("},")
    out.append("},food={")
    for item,exp in t["材料"]:
        require(exp>0 and item in (1601,1602,1603), "喂养材料")
        out.append(f"[{item}]={exp},")
    out.append("},levels={")
    for i,r in enumerate(levels):
        require(r[1]==i and min(r[2:])>=0 and not r[3]*r[4], f"喂养 {i}")
        require(bool(r[3] or r[4]) or i in (0,len(levels)-1), f"零消耗 {i}")
        out.append(f"[{i}]="+record("喂养",r)+",")
    return "\n".join(out+["}}",""])


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,set(),{"nameCN"},snapshot,render)
