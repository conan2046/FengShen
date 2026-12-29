"""封神绘卷。原卡五元组来自合并表，人物与故事序由评审表指定。"""
import gzip
import json

import openpyxl
from hero_workbook import ROOT, generate, require

BOOK = ROOT/"Luban/Datas/func/R-封神绘卷_HeroScrolls.xlsx"
OUT = ROOT/"scripts/hero_scrolls_config.lua"
SCHEMA = {
    "绘卷":"id name story reward cover openDay",
    "主题":"id volume name frame cover reward",
    "原卡":"id team name item quality frame star cost attr fragment value",
    "绘卷包":"id volume group",
    "商店":"id currency price group",
    "秘境":"id volume rift first last groups odds",
    "掉落":"id cap pity delay",
    "狩猎收集奖":"id required item count"
}
KEYS = ["volumes","teams","cards","packs","shop","realms","pools","milestones"]
ARRAYS = {"groups","odds","attr"}
TEXT = {"name","story"}
# 单机版的开卷日，替代原活动日历。运行时从正式源表导出。
OPEN_DAYS = (1, 14, 21, 28)


def snapshot(folder):
    def read(name):
        return json.loads(gzip.decompress((folder/f"OfflineConfig/realm-{name}.bin").read_bytes()))
    base, patch = read("base")["lib"], read("patch")["data"]
    def table(name):
        fields = base[name]["key"]
        return {r[0]:{f["k"]:r[f["s"]] for f in fields}
                for r in base[name]["data"]+patch.get(name, [])}
    vols, teams, cards = (table("cardbagCard"+tag) for tag in ("Theme","Team",""))
    items, gifts = table("tItem"), table("giftPack")
    source = openpyxl.load_workbook(ROOT/"docs/英雄没有闪迁移评审/封神绘卷属性表.xlsx",read_only=True,data_only=True)
    rows = list(source["人物明细"].iter_rows(min_row=6,max_row=329,values_only=True))
    source.close()
    result = {name:[] for name in SCHEMA}
    stories = ["金吒仗剑出西岐","三清会战诛仙阵","巫妖交锋天地裂","龙凤争雄麒麟出"]
    for i,r in enumerate(rows):
        c = cards[r[18]]
        v, t, item = c["themeID"], c["teamID"], c["composeItem"]
        team = teams[t]
        require(v==i//81+1 and t==r[17] and item==r[19] and c["id"] in team["cards"],r[3])
        if i%81==0:
            segment = rows[i:i+81]
            cover = next(x[18] for x in segment if x[3]==["金吒","通天教主","东皇太一","祖龙"][v-1])
            result["绘卷"].append([v,r[0],stories[v-1],vols[v]["ThemeRewards"][0][0],cover,OPEN_DAYS[v-1]])
        if i%9==0:
            result["主题"].append([t,v,r[1],team["frameQuality"],team["cover"],team["CollectionRewards"]])
        result["原卡"].append([c["id"],t,r[3],item,c["quality"],items[item]["quality"],
                              c["star"],c["count"],c["attr"],*c["ShopItemNum"]])
    from hero_hunt_names import HUNTS, ITEM_NAMES
    hunts = {r["bossTeam"]:r for r in table("riftHunt").values()}
    for t in vols[5]["Team"]:
        h, team = hunts[t], teams[t]
        require(h["bossTheme"] == 5 and h["id"] == t-36 and not team["hide"], "狩猎分组变化")
        result["主题"].append([t,5,HUNTS[h["id"]][1],team["frameQuality"],team["cover"],team["CollectionRewards"]])
        for k in sorted(team["cards"],key=lambda k: cards[k]["CardOrder"]):
            c = cards[k]
            item = c["composeItem"]
            require(c["themeID"]==5 and c["teamID"]==t and not c["hide"], "狩猎绘章来源")
            result["原卡"].append([k,t,ITEM_NAMES[item],item,c["quality"],items[item]["quality"],
                                    c["star"],c["count"],c["attr"],*c["ShopItemNum"]])
    # 封神单机追加。保留 Cocos 各档掉落组，不影响其他发奖入口。
    for group, amount in vols[5]["ThemeRewards"]:
        result["狩猎收集奖"].append([group,amount,1611,1])
    for k,row in sorted(gifts.items()):
        if 80900000<=k<80904000 and row["content"]:
            require(row["type"]==1 and not row["consumeitem"] and not row["guarantee"],"绘卷包规则变化")
            # 后三卷的兑换包共用不存在的 80902100，沿用各自覆盖全部 81 张卡的同卷池。
            group = gifts[k-1]["content"] if k in (80901168,80902168,80903168) and row["content"]==80902100 else row["content"]
            result["绘卷包"].append([k,(k-80900000)//1000+1,group])
    product = table("tGShop")[150001]
    result["商店"].append([product["ID"],product["tokenId"],product["price"],product["FallingId"]])
    pools = {k:r for r in table("cardPackDropType").values() for k in r["dropId"]}
    for k,r in sorted(table("cardPackDropRealm").items()):
        if 1001<=r["actId"]<=1004:
            result["秘境"].append([k,r["actId"]-1000,r["riftId"],r["startNum"],r["endNum"],
                                  r["dropNormal"],r["probabilityNormal"]])
    for k in sorted({n for r in result["秘境"] for n in r[5]}):
        rule = pools[k]
        result["掉落"].append([k,rule["dropMax"],rule["mustTimes"],rule["mustNotTimes"]])
    return result


def literal(value):
    if isinstance(value,list):
        return "{"+",".join(map(literal,value))+"}"
    return json.dumps(value,ensure_ascii=False)


def render(data):
    require([len(data[n]) for n in SCHEMA]==[4,54,486,44,1,8,12,6],"绘卷配置数量")
    require(data["狩猎收集奖"]==[[81930000+i,3*i,1611,1] for i in range(1,7)], "狩猎收集档位或莲台数量变化")
    days = [v[5] for v in data["绘卷"]]
    require([v[0] for v in data["绘卷"]]==[1,2,3,4] and days[0]==1 and
            all(a < b for a,b in zip(days,days[1:])), "卷号和开放日必须从 1 开始并逐卷递增")
    src = ["-- 由 Luban/gen_hero_scrolls.py 导出，请修改封神绘卷源表。","return {"]
    groups = {t[0]:t for t in data["主题"]}
    ids = {c[0] for c in data["原卡"]}
    require(ids==set(range(1,487)) and len({c[3] for c in data["原卡"]})==486,"原卡或物品重复")
    require([sum(len(c[8]) for c in part) for part in (data["原卡"][:324],data["原卡"][324:])]==[448,270],"属性数")
    for i,c in enumerate(data["原卡"]):
        t = groups[c[1]]
        require(t==data["主题"][i//9], "组序 "+str(c))
        if i<324:
            require(t[1]==i//81+1 and (i%9 or t[4]==c[0]),"封面 "+str(c))
        else:
            require(t[1]==5 and t[0]==i//9+1 and t[5]==81920000+t[0]-36 and c[0]==i+1
                    and c[3]==81900001+i-324 and c[7]==1 and c[9:]==[0,0], "狩猎绘章 "+str(c))
        require(1<=c[4]<=5 and c[5]==c[4]+1 and c[7]>0 and len(c[8]) in (1,2)
                and all(len(a)==5 and all(type(x)==int for x in a) for a in c[8]),"品质或属性")
    for row in data["秘境"]:
        require(len(row[5])==len(row[6]) and set(row[5])<={x[0] for x in data["掉落"]},"掉落池")
    for sheet,key in zip(SCHEMA,KEYS):
        fields = SCHEMA[sheet].split()
        src.append(key+"={")
        for idx,row in enumerate(data[sheet],1):
            values = ",".join(f+"="+literal(x) for f,x in zip(fields,row,strict=True))
            index = idx if key in ("teams","cards","realms","shop","milestones") else row[0]
            src.append(f"[{index}]={{"+values+"},")
        src.append("},")
    return "\n".join(src+["}",""])


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,TEXT,snapshot,render)
