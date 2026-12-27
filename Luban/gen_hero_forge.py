"""金吒普通秘境商店、器灵铸造和专精。"""
import gzip
import json
from hero_workbook import ROOT, generate, require, MAIN_JOB

BOOK = ROOT / "Luban/Datas/func/R-器灵铸造_HeroForge.xlsx"
OUT = ROOT / "scripts/hero_forge_config.lua"
TABLES = {
    "开放": ("rule", "id floor token box refund castDay skillDay task needFloor"),
    "商店": ("shop", "id price before limit reward count randomSpirit"),
    "自选": ("pool", "id level"),
    "器灵": ("items", "id base slots sealed stones"),
    "升级": ("levels", "id quality level price unlock extra stars locked"),
    "铸造词条": ("slots", "id mods"),
    "升星": ("stars", "id values weights"),
    "材料": ("stones", "id low high"),
    "熟练度": ("gain", "id points"),
    "专精": ("parts", "id stat scale quadratic linear baseCost"),
    "技能": ("buffs", "id group level nameCN limit mods mastery"),
    "单机暂定概率权重": ("localWeights", "id counts"),
}
SCHEMA = {s: t[1] for s, t in TABLES.items()}
ARRAYS = {"base","slots","stones","mods","values","weights","counts"}

# 单机确认的补给报价，仅用于初始化与对表。运行配置从工作簿读取。
LOCAL_SUPPLIES = [
    [5004,25,25,10,120,50,0],
    [5005,300,300,5,121,5,0],
    [5006,200,200,5,242,100,0],
    [5007,5500,5500,1,240,1,0],
    [5008,800,800,3,2000001,1,0],
]


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin")) as f:
            return json.load(f)
    src, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def rows(k):
        return {r[0]: r for r in src[k]["data"] + patch.get(k, [])}
    drops = {r[0]: r for r in read("drop-base")["lib"]["warFalling"]["data"]
             + read("drop-patch")["data"].get("warFalling", [])}
    g = {**src["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    data = {k: [] for k in TABLES}
    feat = rows("OpenFeat")
    require(feat[84][4] == [[24,14],[23,280]] and feat[165][4] == [[24,20],[23,280],[71,3001,60]], "开放变化")
    task = 1001
    tasks = rows("tGTask")
    for _ in range(279):
        task = tasks[task][8]
    require(task == 1208, "固定任务链变化")
    data["开放"].append([1,g["RiftShopOpenLevel"],248,462,g["EquipPowerReturnMaterialNum"],14,20,task,60])
    for r in rows("tGShop").values():
        if r[4] == 7:
            require(r[5] == 248 and r[8] in (0,2), "商店货币或周期变化")
            reward=drops[r[3]][3][0][1]
            require(reward in (249,462), "原版商店奖励类型变化")
            data["商店"].append([r[0],r[6],r[7],r[9],reward,1,int(reward==249)])
    data["商店"].extend(LOCAL_SUPPLIES)
    gift = rows("giftPack")[462]
    for kind,k,n,lv,*_ in drops[gift[2]][4]:
        require(kind == 3 and n == 1 and lv == 50, "自选箱变化")
        data["自选"].append([k,lv])
    eligible, entry_ids = set(), set()
    groups = rows("tGEquipPowerEntryGroup")
    for r in rows("tGEquipPower").values():
        if r[2] != MAIN_JOB or not r[13]:
            continue
        if not r[17] and r[4] in (7,8):
            eligible.add(r[0])
        data["器灵"].append([r[0],r[14],r[15],r[7],r[36]])
        for key in r[6]:
            entry_ids.update(pair[0] for pair in groups[key][1])
    require(eligible == {r[0] for r in data["自选"]}, "两池不同")
    for k,lv,q,cost,n,x,s,_,lock in rows("tGZZEquipFortify").values():
        require(cost[0][0] == 242, "强化材料变化")
        data["升级"].append([k,q,lv,cost[0][1],n,x,s,lock])
    options = rows("tGZZEquipPowerEntry")
    for k,pairs in rows("tGZZEquipPowerEntryGroup").values():
        require(len(pairs) == 1, "铸造组有多个候选")
        data["铸造词条"].append([k,options[pairs[0][0]][2]])
    entries = rows("tGEquipPowerEntry")
    for k in sorted(entry_ids):
        vals, weights = entries[k][3]
        if vals:
            data["升星"].append([k,vals,weights])
    for k in (238,239,240):
        q = rows("tItem")[k][7]
        rule = next(v for v in g["EquipPowerAddAttributeNum"] if v["Quality"] == q)
        data["材料"].append([k,rule["minValue"],rule["maxValue"]])
        data["单机暂定概率权重"].append([k,[1,1]])
    for r in rows("skillfulCost").values():
        if r[1] == 1:
            require(r[2][1] == 1 and r[6][0] == 374, "专精货币变化")
            data["熟练度"].append([r[2][0],r[6][1]])
    for k,cost,attr in rows("skillfulEquip").values():
        poly = cost[0][1]
        data["专精"].append([k,attr[0][0],attr[0][1][2],round(poly[1]*1000),poly[2],poly[3]])
    lang = rows("languageText")
    skills = {r[0]:r for r in read("war-config")["lib"]["gPassSkill"]["data"]}
    for k,group,level,special,buff,mods,limit in rows("skillfulEquipBuff").values():
        skill = skills[buff[0][4]]
        name = lang[skill[1]][1].replace("暗能","器灵")
        data["技能"].append([k,group,level,name,limit,mods,skill[4][0][2]*level if special else 0])
    return data


def render(data):
    def val(v):
        if isinstance(v,list):
            return "{" + ",".join(map(val,v)) + "}"
        return json.dumps(v,ensure_ascii=False)
    for name,count in zip(TABLES,[1,3+len(LOCAL_SUPPLIES),83,261,75,20,None,3,5,12,900,3],strict=True):
        require(len(data[name]) == count if count else bool(data[name]), name+"数量异常")
    for key,price,before,limit,reward,count,random_spirit in data["商店"]:
        require(0<price<=before and limit>=0 and count>0 and reward>0, f"商店 {key} 报价异常")
        require(random_spirit==int(reward==249) and (not random_spirit or count==1), f"商店 {key} 发放类型异常")
    for _,values,weights in data["升星"]:
        require(len(values)==len(weights) and sum(weights)>0, "词条升星权重错误")
    for _,weights in data["单机暂定概率权重"]:
        require(len(weights)==2 and min(weights)>=0 and sum(weights)>0, "单机权重异常")
    lines = ["-- 由 gen_hero_forge.py 从 "+BOOK.name+" 生成，禁止手改。","return {"]
    for sheet,(key,header) in TABLES.items():
        lines.append(key+"={")
        for row in data[sheet]:
            fields = ",".join(k+"="+val(v) for k,v in zip(header.split()[1:],row[1:],strict=True))
            lines.append(f"[{row[0]}]={{"+fields+"},")
        lines.append("},")
    return "\n".join(lines+["}",""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS,
             {"nameCN"}, snapshot, render)
