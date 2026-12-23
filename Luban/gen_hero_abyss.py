"""归墟深渊常规关。保留同组不同 order、延时顺序与超大倍率的十进制原值。"""
import gzip
import json
from decimal import Decimal
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-归墟深渊_HeroAbyss.xlsx"
OUT = ROOT / "scripts/hero_abyss_config.lua"
SCHEMA = {
    "入口": "id keyId",
    "章节": "id name levels preview openTime",
    "关卡": "id level chapter unlock map seconds rank levelSkill1 levelSkill2 initPass waves attrs scale groups recommend powerLevel cost",
    "怪群": "order group weight spawns",
    "角色": "id kind attrs",
    "词缀": "id name",
}
ARRAYS = set("levels initPass waves attrs scale groups recommend spawns".split())
TEXTS = {"name"}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name+".bin")) as stream:
            return json.load(stream, parse_float=Decimal)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def rows(name):
        return base[name]["data"] + patch.get(name, [])
    def table(name):
        return {v[0]: v for v in rows(name)}
    cfg = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    chapters = sorted(v[:5] for v in table("plightAbyssChapter").values())
    owner = {i: c[0] for c in chapters for i in c[2]}
    stages, group_ids, tags = [], set(), set()
    for i, v in sorted(table("plightAbyss").items()):
        require(i in owner and chapters[owner[i]-1][1] == v[2], f"第 {i} 层归属异常")
        stages.append([i, v[1], owner[i], *v[3:7], *v[8:13], [format(Decimal(x),"f") for x in v[13:16]], *v[16:20]])
        group_ids.update(v[11][1])
        tags.update(p for row in v[10] for p in row[3])
    variants = {v[1]: [v[1], v[0], v[2], v[3]] for v in rows("warMonsterGroup") if v[0] in group_ids}
    ids = sorted({i for g in variants.values() for spawn in g[3] for i in spawn[3][::3]})
    roles, props, names = table("role"), table("gRoleProp"), table("languageText")
    return {"入口": [[1, int(cfg["PlightAbyssCostItem"])]], "章节": chapters, "关卡": stages,
            "怪群": sorted(variants.values()), "角色": [[i, roles[i][5], props[roles[i][12]][1]] for i in ids],
            "词缀": [[i, names[f"passiveskill_name_{i}"][1]] for i in sorted(tags)]}


def lua(v):
    if isinstance(v, list):
        return "{" + ",".join(map(lua, v)) + "}"
    require(isinstance(v, str) or type(v) is int and abs(v) < 2**53, "非安全数值")
    return json.dumps(v, ensure_ascii=False)


def render(t):
    (_, key), = t["入口"]
    chapters, floors = sorted(t["章节"]), sorted(t["关卡"])
    require(key > 0 and len(chapters) == 44 and len(floors) == 528, "归墟章节或层数变化")
    roles = {v[0] for v in t["角色"]}
    tags = {v[0] for v in t["词缀"]}
    groups = set()
    for order, group, weight, spawns in t["怪群"]:
        groups.add(group)
        require(weight > 0 and spawns, f"怪群 {order} 权重")
        for _, _, count, pool in spawns:
            require(0 < count[0] <= count[1] and pool and len(pool)%3 == 0 and
                    all(i in roles and n == 1 and w > 0 for i,n,w in zip(pool[::3],pool[1::3],pool[2::3])),
                    f"怪群 {order} 候选")
    for j, (cid, name, levels, preview, day) in enumerate(chapters, 1):
        require(cid == j and name and preview > 0 and day >= 0 and len(levels) == 12, f"章节 {j}")
        for k, i in enumerate(levels, 1):
            v = floors[i-1]
            require(i == (j-1)*12+k and v[:4] == [i,k,j,i-1], f"前置层 {i}")
            times, ids = v[10]
            require(times and len(times) == len(ids) and min(times) >= 0 and times[0] == 0
                    and set(ids) <= groups and sum(times) < 1000*v[5], f"怪群时间 {i}")
            require(len(v[12]) == 3 and all(isinstance(x,str) and Decimal(x).is_finite() and Decimal(x)>0 for x in v[12])
                    and v[13] and min(v[13]) > 0 and v[15] > 0 and v[16] > 0, f"关卡 {i}")
            require(all(tag in tags for entry in v[9] for tag in entry[3]), f"词缀 {i}")
    out = ["-- 由 gen_hero_abyss.py 从 "+BOOK.name+" 导出，禁止手改。", "return {keyId="+str(key)+","]
    for sheet, field in zip(list(SCHEMA)[1:], ("chapters","floors","variants","roles","tags"), strict=True):
        out.append(field+"={")
        for row in sorted(t[sheet]):
            values = ",".join(k+"="+lua(v) for k,v in zip(SCHEMA[sheet].split(), row, strict=True))
            out.append(f"[{row[0]}]={{"+values+"},")
        out.append("},")
    return "\n".join(out+["}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, TEXTS, snapshot, render)
