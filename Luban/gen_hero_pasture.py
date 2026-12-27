"""灵兽牧场源表。大数以十进制文本穿过 Excel，战力显示不依赖浮点舍入。"""
import gzip
import json
from decimal import Decimal
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-灵兽牧场_HeroPasture.xlsx"
OUT = ROOT / "scripts/hero_pasture_config.lua"
SCHEMA = {
    "入口": "id feature taskCount sweepLimit prices adLimit",
    "关卡": "id level fight passDrops sweepDrops seconds scale waves",
    "怪群": "order group weight spawns",
    "角色": "id kind attrs",
}
ARRAYS = {"prices", "passDrops", "sweepDrops", "scale", "waves", "spawns", "attrs"}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name+".bin")) as src:
            return json.load(src, parse_float=Decimal)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def rows(k):
        return base[k]["data"] + patch.get(k, [])
    def table(k):
        return {r[0]: r for r in rows(k)}
    entry = table("tAdventure")[1001]
    feat = table("OpenFeat")[entry[9]]
    require(feat[4] == [[23,61]] and entry[9] == 6, "开放任务变化")
    levels = []
    for i, r in sorted(table("tCow").items()):
        require(not r[12] and not r[13] and len(r[10]) == 1, "额外初始属性或模板")
        require(all(int(x)==x for x in r[14:18]), "倍率与战力需整数")
        # 封神牧场挑战时限取参考 warTime 的两倍，源表 seconds 直接存最终秒数。
        seconds = r[7] * 2
        # 单机后百层只压缩进场等级，保留对应原层的战力、倍率及奖励。
        level = r[4] if i <= 100 else 1048 + ((i - 100) * 996 + 50) // 100
        levels.append([i,level,str(int(r[17])),r[5],r[6],seconds,[str(int(v)) for v in r[14:17]],r[10][0]])
    groups = [[r[1],r[0],r[2],r[3]] for r in rows("warMonsterGroup") if r[0] in (1001,1012)]
    roles, props = table("role"), table("gRoleProp")
    ids = sorted({i for g in groups for spawn in g[3] for i in spawn[3][::3]})
    return {"入口":[[entry[0],entry[9],feat[4][0][1],entry[5][1],entry[6],entry[7][1]]],
            "关卡":levels,"怪群":groups,"角色":[[i,roles[i][5],props[roles[i][12]][1]] for i in ids]}


def lua(v):
    if isinstance(v, list):
        return "{" + ",".join(map(lua,v)) + "}"
    require(type(v) is int or isinstance(v,str) and v.isdecimal(), "非数字")
    return json.dumps(v)


def render(t):
    rule, = t["入口"]
    require(rule[:3] == [1001,6,61] and rule[3] > 0 and rule[5]>=0 and rule[4]
            and all(i==105 and n>=0 for i,n in rule[4]), "牧场入口")
    out = ["-- 由 gen_hero_pasture.py 从 "+BOOK.name+" 导出，禁止手改。","return {"]
    for key, sheet in zip(("rules","levels","groups","roles"), SCHEMA):
        out.append(key+"={")
        for row in sorted(t[sheet]):
            out.append(f"[{row[0]}]={{"+",".join(k+"="+lua(v) for k,v in zip(SCHEMA[sheet].split(),row,strict=True))+"},")
        out.append("},")
    levels = sorted(t["关卡"])
    require(len(levels)==200, "难度数")
    for i, r in enumerate(levels,1):
        require(i==r[0] and r[1]>0 and r[2].isdecimal() and r[3] and r[4] and r[5]>0
                and len(r[6])==3 and all(int(v)>0 for v in r[6])
                and r[7]==[3,0,1001,[4000,3000,2000],18,20,1012], f"难度 {i}")
    return "\n".join(out+["}",""])


if __name__ == "__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"fight"},snapshot,render)
