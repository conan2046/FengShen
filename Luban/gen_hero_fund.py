"""从 Cocos 原表首次导入，后续从封神成长基金 Excel 导出。"""
import gzip
import json
from hero_workbook import ROOT, require, generate

BOOK = ROOT / "Luban/Datas/func/R-成长基金_HeroFund.xlsx"
OUT = ROOT / "scripts/hero_fund_config.lua"
SCHEMA = {"开放": "id task seasonTask",
          "基金": "id nameCN desc icon season rank stage nextID rechargeId activationDrop enabled",
          "奖励": "key fundId prizeId goal condition free paid"}
ARRAYS = {"condition", "free", "paid"}
TEXTS = {"nameCN","goal","desc"}

def snapshot(resources):
    def load(part):
        with gzip.open(resources / ("OfflineConfig/realm-" + part + ".bin")) as src:
            return json.load(src)
    base, patch = load("base")["lib"], load("patch")["data"]
    def rows(k):
        return base[k]["data"] + patch.get(k, [])
    def table(k):
        return {r[0]:r for r in rows(k)}
    names = {
        100:("等级","提升角色等级",445),101:("征战","通关封神路",17),
        102:("天命","提升天命等级",2),103:("秘境","通关普通秘境",21),
        104:("擂台","累计挑战擂台",7),105:("灵宝","收集封神灵宝",6),
        106:("古籍","提升角色等级",65),107:("坐骑","提升坐骑等级",219),
        200:("蚀梦秘境","通关蚀梦秘境",214),201:("蚀梦灵韵","提升秘境灵韵",414),
        204:("蚀梦等级","提升角色等级",445),
        205:("蚀梦灵宝","收集封神灵宝",6),206:("蚀梦古籍","提升角色等级",65)}
    feat, funds, products = table("OpenFeat"),table("fund"),table("rechargeTableData")
    require(feat[36][4]==[[23,70]] and feat[126][4]==[[133,1,1],[23,279]], "基金开放条件变化")
    result = {"开放":[[36,feat[36][4][0][1],feat[126][4][1][1]]], "基金":[], "奖励":[]}
    # 单机版不设赛季总评价。保留源端校验，避免把新增的其他基金一并跳过。
    excluded = 20301
    for i, r in sorted(funds.items()):
        if i == excluded:
            continue
        name, desc, icon = names[i//100]
        product = products[r[5]]
        require(product[8] == (product[4]+99)//100, f"原版 voucherPrice 与人民币面额不匹配 {i}")
        result["基金"].append([i,name+"基金",desc,icon,r[14],r[3],r[4],r[1],r[5],product[3],1])
    prizes = {(r[3],r[0]):r for r in rows("fundPrize")}
    missing = [i for i,j in prizes if i not in funds]
    require(missing == [10203]*12, "奖励表引用异常发生变化，需复查")
    require(excluded in funds and sum(i == excluded for i,j in prizes) == 12, "蚀梦评价基金配置变化")
    for (i,j),r in sorted(prizes.items()):
        if i not in funds or i == excluded:
            continue
        result["奖励"].append([i*10000000+j,i,j,str(r[4]),r[6],r[1],r[2]])
    require(len(result["基金"])==26 and len(result["奖励"])==363,"基金表版本变化")
    return result

def render(t):
    def lua(x):
        return json.dumps(x,ensure_ascii=False,separators=(",",":")).replace("[","{").replace("]","}") if isinstance(x,list) else json.dumps(x,ensure_ascii=False)
    [(feature,gate,season_gate)] = t["开放"]
    require(feature == 36 and 0 < gate <= season_gate, "开放任务配置")
    out = ["-- 由 Luban/gen_hero_fund.py 从 R-成长基金_HeroFund.xlsx 导出。",
           f"return {{gate={gate},seasonGate={season_gate},tiers={{"]
    tiers = {r[0]:r for r in t["基金"]}
    prizes = {i:[] for i in tiers}
    for key,i,j,goal,cond,free,paid in t["奖励"]:
        require(i in tiers and i*10000000+j==key and j>0 and goal and free and paid, f"基金引用 {key}")
        require(all(type(v) is int and v>0 for v in free+paid) and all(type(v) is int for v in cond),f"奖励字段 {key}")
        require(len(cond)>=2 and cond[0] in (2,3,5,10,27,52,119,120,192), f"条件类型 {key}")
        require(cond[0]!=10 or cond[1]==3001, f"秘境类型 {key}")
        prizes[i].append((j,goal,cond,free,paid))
    for i,name,desc,icon,season,order,stage,nxt,product,drop,enabled in sorted(t["基金"]):
        require(enabled in (0,1) and season in (0,1) and 0<len(prizes[i])<=30 and min(icon,stage,product,drop)>0, f"基金 {i}")
        require(not nxt or nxt in tiers and tiers[nxt][4]==season and tiers[nxt][6]==stage+1, f"后续阶次 {i}")
        require(len({r[2][0] for r in prizes[i]})==1, f"单阶条件类型不一致 {i}")
        out.append(f"[{i}]={{id={i},name={lua(name)},desc={lua(desc)},icon={icon},season={season},order={order},stage={stage},nextId={nxt},product={product},drop={drop},enabled={lua(bool(enabled))},rows={{")
        for j,goal,c,free,paid in sorted(prizes[i]):
            target = c[4] if c[0]==52 else c[2] if c[0]==10 else c[1]
            require(target>0, f"目标值无效 {j}")
            out.append(f"{{id={j},goal={lua(goal)},cond={lua(c)},target={target},free={lua(free)},paid={lua(paid)}}},")
        out.append("}},")
    return "\n".join(out+["}}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,TEXTS,snapshot,render)
