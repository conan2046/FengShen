"""羽翼独立源表。首次导入参考源数据，此后只读 Excel，按阶延迟加载逐级数据。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT/"Luban/Datas/func/R-羽翼_HeroWing.xlsx"
OUT = ROOT/"scripts/hero_wing_config.lua"
SCHEMA = {
    "规则": "id unlockTask defaultSet feather breath",
    "外观": "id nameCN quality stage sourceId arenaUp arenaDown",
    "本体": "id stage level material cost atk def hp arenaUp arenaDown",
}


def snapshot(folder):
    # 美术与名称按封神顺序，数值取原表与同 ID 补丁合并后的实际行。
    def load(part):
        with gzip.open(folder/"OfflineConfig"/f"realm-{part}.bin") as f:
            return json.load(f)
    base, patch = load("base")["lib"], load("patch")["data"]
    def table(key):
        return {r[0]:r for r in base[key]["data"]+patch.get(key,[])}
    raw, looks = table("tWingUpgrade"), table("tWingSkin")
    sample = json.loads((ROOT/"Outputs/羽翼方案/sample.json").read_text(encoding="utf-8"))
    stages = [0,1,2,3,4,5,6,7,7,8,9,9,10,11,11,12,13,14,14,15,16,17,17,18,19,20,20]
    # 前七套自有美术对应常规白羽档，其余套装按实际来源。无升星时公式只取常数项。
    sources = [2,3,4,5,6,7,8,29,29,29,4,17,17,17,19,19,19,20,20,20,35,35,35,500123,500124,500125,500127]
    skins = []
    for o,stage,ref in zip(sample["items"],stages,sources,strict=True):
        attrs = looks[ref][8]
        require([a[0] for a in attrs]==[60,61] and (o["id"]<=7 or o["from"].split(":")[1]==str(ref)), "外观来源")
        skins.append([o["id"],o["name"],o["q"],stage,ref,*[v[1][3] for v in attrs]])
    levels = []
    for idx,(_,cost,lv,stage,attrs,special,*_) in sorted(raw.items()):
        require([v[0] for v in attrs+special]==[4,5,6,60,61] and all(v[2:]==[0,0,0] for v in attrs+special), f"属性 {idx}")
        levels.append([idx,stage,lv,*(cost if idx<len(raw) else [0,0]),*[v[1] for v in attrs+special]])
    return {"规则":[[1,1061,1,108,109]], "外观":skins, "本体":levels}


def level_page(rows):
    """逐列核对完整周期，单独保存进阶行。非周期数据仍按原表输出。"""
    def vector(values):
        return "{" + ",".join(map(str, values)) + "}"

    last = rows[-1]
    body = rows[:-1]
    for period in range(1, min(12, len(body) // 2) + 1):
        delta = [b - a for a, b in zip(body[0][1:], body[period][1:], strict=True)]
        if not all(all(b - a == d for a, b, d in zip(left[1:], right[1:], delta, strict=True))
                   for left, right in zip(body, body[period:])):
            continue
        # 索引连续性由 render 校验。整型步长只还原本阶，不跨阶外推。
        seeds = ",".join(vector(row[1:]) for row in body[:period])
        values = ",".join(f"base[{i}]+step*{d}" if d else f"base[{i}]"
                          for i, d in enumerate(delta, 1))
        return (f"local seeds={{{seeds}}}\nlocal rows={{}}\n"
                f"for n=0,{len(body)-1} do\n"
                f"    local base,step=seeds[n%{period}+1],n//{period}\n"
                f"    rows[{body[0][0]}+n]={{{values}}}\nend\n"
                f"rows[{last[0]}]={vector(last[1:])}\nreturn rows\n")
    return "return {\n" + "".join(f"[{r[0]}]={vector(r[1:])},\n" for r in rows) + "}\n"


def render(data):
    rule, = data["规则"]
    skins, levels = sorted(data["外观"]), sorted(data["本体"])
    require(rule == [1,1061,1,108,109] and len(skins)==27 and len(levels)==20819, "羽翼入口或行数")
    require(len({s[1] for s in skins})==27 and skins[0][3]==0, "套装重名或默认未开放")
    stages = [r[3] for r in skins]
    require(stages == sorted(stages) and set(stages)==set(range(21)) and stages[1]==1, "顺序或进阶激活缺失")
    header = "-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。\n"
    def record(sheet,row):
        return "{"+",".join(k+"="+json.dumps(v,ensure_ascii=False)
                              for k,v in zip(SCHEMA[sheet].split(),row,strict=True))+"}"
    out = [header+"return {rules="+record("规则",rule)+",","sets={"]
    for i,s in enumerate(skins,1):
        require(s[0]==i and s[1] and 3<=s[2]<=6 and 0<=s[3]<=20 and min(s[4:])>=0, f"外观 {i}")
        out.append(record("外观",s)+",")
    out += ["},pages={"]
    pages, files, costs = {}, {}, {108:0,109:0}
    for i,r in enumerate(levels,1):
        idx,stage,lv,mat,cost,*attrs = r
        require(idx==i and min(attrs)>=0, f"逐级 {i}")
        if i==1:
            require((stage,lv)==(0,1), "初始阶级")
        else:
            prev=levels[i-2]
            expected=(prev[1]+1,0) if prev[3]==109 else (prev[1],prev[2]+1)
            require(expected==(stage,lv) and all(x>=y for x,y in zip(attrs[:3],prev[5:8])), f"阶级衔接或三维 {i}")
        if i<len(levels):
            require(mat in costs and cost>0, f"材料 {i}")
            costs[mat]+=cost
        else:
            require((stage,lv,mat,cost)==(20,1599,0,0), "满级")
        pages.setdefault(stage,[]).append(r)
    for stage,rows in pages.items():
        name=f"hero_wing_levels_{stage:02d}"
        out.append(f'{{first={rows[0][0]},last={rows[-1][0]},module="{name}"}},')
        files[OUT.with_name(name+".lua")]=header+level_page(rows)
    files[OUT]="\n".join(out+["}}",""])
    print("材料合计",costs,"满级三维",levels[-1][5:8],"满配擂台万分点",
          [levels[-1][j]+sum(r[j] for r in skins) for j in (-2,-1)])
    return files


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,set(),{"nameCN"},snapshot,render)
