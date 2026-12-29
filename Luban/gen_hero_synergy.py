"""共鸣与坊市。只导入技能组和定价，商品实际发放复用掉落表。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from hero_activity_price import CENTS_PER_COUPON, gift_cost

BOOK=ROOT/"Luban/Datas/func/R-符文共鸣与坊市_HeroSynergy.xlsx"
OUT=ROOT/"scripts/hero_synergy_config.lua"
SHOP=ROOT/"scripts/hero_coupon_config.lua"
SCHEMA={"共鸣组":"id exp variants","共鸣等级":"id group level need attrs extra",
        "券规则":"id nameCN cents task","券价":"id cents price","坊市":"id tab drop bonus daily",
        "藏宝阁":"id order drop sourceToken price beforePrice period limit",
        "藏宝阁汇率":"id perCoupon",
        "藏宝阁货架":"id tab order useCN item count gate numerator denominator period limit"}

# 单机分类及补给的建表/对表基准。base 只定义展示顺序与预期掉落，价格和限购仍从原币表读取。
# 其余按一份的未取整券值保存分子分母。新增编号 = 10000000 + 道具号，避免挤占旧档商品号。
SHELVES = [
    [1, 1, 10, "主线征战", 103, 25, "base", 0, 0, 0, 0],
    [2, 1, 20, "天命加速", 102, 1, "base", 0, 0, 0, 0],
    [6, 1, 30, "擂台挑战", 125, 1, "base", 0, 0, 0, 0],
    [8, 1, 40, "神通寻访", 100, 1, "base", 0, 0, 0, 0],
    [9, 1, 50, "灵宝寻宝", 157, 1, "base", 0, 0, 0, 0],
    [14, 1, 60, "修改名字", 141, 1, "base", 0, 0, 0, 0],
    [16, 1, 70, "丹炉祈珍", 181, 1, "base", 0, 0, 0, 0],
    [17, 1, 80, "玉虚宫祈愿", 182, 1, "base", 0, 0, 0, 0],
    [18, 1, 90, "仙师好感", 163, 1, "base", 0, 0, 0, 0],
    [10, 1, 100, "天命升级", 101, 10000, "base", 0, 0, 0, 0],
    [11, 1, 110, "天命升级", 101, 22000, "base", 0, 0, 0, 0],
    [12, 1, 120, "天命升级", 101, 47000, "base", 0, 0, 0, 0],
    [10000120, 2, 10, "器灵强化", 120, 100, "spirit", 1, 40, 1, 5],
    [10000108, 2, 20, "羽翼升级", 108, 100, "wing", 10, 1, 1, 3],
    [10000371, 2, 30, "合成天工神心", 371, 100, "duobao", 162, 25, 1, 1],
    [10000158, 2, 40, "灵宝升级", 158, 100, "relic", 20, 1, 1, 2],
    [10000110, 2, 50, "灵宠觉醒", 110, 1, "pet", 162, 25, 2, 5],
    [10000111, 2, 60, "灵宠天赋洗练", 111, 50, "pet", 4, 1, 1, 2],
    [24, 2, 70, "器灵洗炼", 121, 50, "base", 0, 0, 0, 0],
    [5, 2, 80, "羽翼进阶", 109, 1, "base", 0, 0, 0, 0],
    [12000006, 2, 90, "铭印升级", 2000006, 100, "season", 3, 10, 1, 2],
    [7, 2, 100, "灵宠召请", 106, 1, "base", 0, 0, 0, 0],
    [13, 2, 110, "灵宠升级", 107, 200, "base", 0, 0, 0, 0],
    [10000162, 2, 120, "藏经楼探索", 162, 30, "library", 2, 1, 1, 2],
    [10001603, 2, 130, "坐骑喂养", 1603, 20, "mount", 292, 75, 1, 3],
    [10001604, 2, 140, "坐骑突破", 1604, 5, "mount", 73, 30, 2, 3],
    [10001606, 2, 150, "神品骑装升星", 1606, 5, "mount", 73, 75, 2, 3],
    [3, 3, 10, "器灵秘境·普通", 116, 1, "base", 0, 0, 0, 0],
    [12000001, 3, 20, "器灵秘境·蚀梦", 2000001, 5, "season", 35, 2, 1, 2],
    [19, 3, 30, "开启银宝箱", 279, 1, "base", 0, 0, 0, 0],
    [10000360, 3, 40, "归墟深渊", 360, 10, "abyss", 125, 99, 1, 1],
    [10000361, 3, 50, "贪婪深渊", 361, 10, "season", 10, 3, 1, 1],
    [10000242, 3, 60, "铸造强化", 242, 100, "forge", 1, 10, 1, 2],
    [10000238, 3, 70, "器灵铸造", 238, 10, "forge", 9, 4, 2, 5],
    [10000239, 3, 80, "器灵铸造", 239, 5, "forge", 45, 2, 2, 2],
    [10000240, 3, 90, "器灵铸造", 240, 1, "forge", 90, 1, 2, 1],
    [4, 4, 10, "神通寻访", 100, 10, "base", 0, 0, 0, 0],
    [15, 4, 20, "灵宝寻宝", 157, 10, "base", 0, 0, 0, 0],
    [10000131, 4, 30, "随机获得宝石", 131, 10, "gems", 23, 5, 2, 10],
    [25, 4, 40, "随机助战奖励", 1765, 1, "base", 0, 0, 0, 0],
    [26, 4, 50, "试炼奖励", 298, 1, "base", 0, 0, 0, 0],
    [27, 4, 60, "试炼奖励", 299, 1, "base", 0, 0, 0, 0],
]


def snapshot(resources):
    def load(name):
        with gzip.open(resources/f"OfflineConfig/{name}.bin") as stream:
            return json.load(stream)
    base,patch=load("realm-base")["lib"],load("realm-patch")["data"]
    def rows(key):
        return base[key]["data"]+patch.get(key,[])
    gates={v[0]:v[4] for v in rows("OpenFeat")}
    require(gates[63]==gates[5]==[[23,136]] and gates[102]==gates[32]==[[23,36]],"功能门槛变化")
    item=99800001
    require(all(r[0]!=item for r in rows("tItem")),"广告代金券编号冲突")
    groups=[[i,n,ids] for i,ids,n in rows("skillGroupExp")]
    prices,offers=[],[]
    for r in {row[0]:row for row in rows("rechargeTableData")}.values():
        key,kind,cents=r[0],r[7],r[4]
        if cents>0:
            prices.append([key,cents,gift_cost(cents)])
        if kind not in (0,24) or not r[9] or r[20] not in ([],[0]):
            continue
        require((r[12]==0 if kind==0 else r[12]==1) and not r[15] and not r[18],"专属商品")
        offers.append([key,1 if kind==0 else 2,r[3],r[11],r[13]])
    cols={col["k"]:col["s"] for col in base["tGShop"]["key"]}
    market=[]
    for key,r in {r[cols["ID"]]:r for r in rows("tGShop")}.items():
        if r[cols["type"]]!=0 or r[cols["SeasonID"]] or key==20:
            continue
        require(not r[cols["unlock"]] and not r[cols["holdingLimit"]],"新增解锁或持有条件")
        market.append([key]+[r[cols[k]] for k in
                       ("order","FallingId","tokenId","price","beforePrice","limit","limitTimes")])
    market.sort(key=lambda r:(r[1],r[0]))
    return {"共鸣组":groups,"共鸣等级":rows("newSkillGroupLevelUp"),"藏宝阁":market,
            "券规则":[[item,"广告代金券",CENTS_PER_COUPON,gates[32][0][1]]],"券价":prices,"坊市":offers,
            # 105 按基础直充 10 暗金币/元、10 元/券。316 为单机单独约定。
            "藏宝阁汇率":[[105,100],[316,10]],"藏宝阁货架":SHELVES}


def render(t):
    def lua(data):
        return json.dumps(data,ensure_ascii=False,separators=(",",":")).replace("[","{").replace("]","}")
    head="-- 由 R-符文共鸣与坊市_HeroSynergy.xlsx 生成。\nreturn {\n"
    data=head
    levels=t["共鸣等级"]
    require(len(t["共鸣组"])==5 and len(levels)==750,"五组各150级")
    for g,exp,variants in t["共鸣组"]:
        require(1<=g<=5 and exp>0,"共鸣组")
        data+=f"[{g}]={{exp={exp},variants={lua(variants)},levels={{\n"
        rows=sorted([a for a in levels if a[1]==g],key=lambda a:a[2])
        require(len(rows)==150,"共鸣等级")
        for idx,(_,_,lv,cost,attrs,extra) in enumerate(rows,1):
            require(idx==lv and cost>0,"共鸣门槛")
            merged={}
            for k,up,scale,res,arg in attrs+extra:
                require(not res and not arg and (scale==0)==(k not in (4,5,6)),"共鸣属性")
                merged[k]=merged.get(k,0)+up+scale
            data+=f"{{need={cost},attrs={lua(list(merged.items()))}}},\n"
        data+="}},\n"
    (item,name,unit,task),=t["券规则"]
    require(unit==CENTS_PER_COUPON,"券面值")
    shop=head+f"id={item},nameCN={lua(name)},task={task},prices={{\n"
    for key,cents,price in t["券价"]:
        require(price==gift_cost(cents) and price>0,"券价")
        shop+=f"[{key}]={price},\n"
    shop+="},offers={\n"
    for key,tab,drop,bonus,daily in sorted(t["坊市"]):
        require(key==152 or key in {a[0] for a in t["券价"]},"缺少券价")
        shop+=f"{{id={key},tab={tab},drop={drop},bonus={bonus},daily={daily}}},\n"
    # 原充值券价与黑市 ID 重复，两个编号空间不能混用。
    rates=dict(t["藏宝阁汇率"])
    require(set(rates)=={105,316} and all(0<n<=100000 for n in rates.values()),"藏宝阁汇率无效")
    shop+="},marketRates={"+",".join(f"[{k}]={v}" for k,v in sorted(rates.items()))+"},market={\n"
    market=sorted(t["藏宝阁"],key=lambda r:(r[1],r[0]))
    require(len(market)==23 and market[0]==[1,10,6001,0,0,0,1,1],"常规商品与每日封神石")
    for key,order,drop,token,price,before,period,limit in market:
        require(drop>0 and order>0 and key>0 and before>=price,"商品参数")
        require(key!=20 and drop!=6020 and (key==1 or (price>0 and token in (105,316))),"原货币与广告券价格")
        require((period==0 and limit==0) or (period in (1,2) and limit>0),"日周限购")
    originals={r[0]:r for r in market}
    slots=set()
    shelves=sorted(t["藏宝阁货架"],key=lambda r:(r[1],r[2]))
    for key,tab,order,use,item,count,gate,num,den,period,limit in shelves:
        require(1<=tab<=4 and order>0 and (tab,order) not in slots,"货架位置重复或无效")
        slots.add((tab,order))
        require(item>0 and count>0 and use and len(use)<=8,"商品或用途无效")
        head=f"{{id={key},tab={tab},use={lua(use)},item={item},count={count},gate={lua(gate)},"
        if gate=="base":
            require(key in originals and (num,den,period,limit)==(0,0,0,0),"原商品重复配价或缺失")
            _,_,drop,token,price,before,period,limit=originals.pop(key)
            head+=f"drop={drop},sourceToken={token},sourcePrice={price},before={before},"
            num,den=price,rates.get(token,1)
        else:
            require(gate in {"spirit","wing","duobao","relic","pet","season","library",
                             "mount","abyss","forge","gems"},"功能门槛未知")
            require(key==10000000+item and 0<num<=1000000 and 0<den<=1000000,"补给编号或折券比例")
            require(period in (1,2) and limit>0,"补给限购")
        shop+=head+f"numerator={num},denominator={den},period={period},limit={limit}}},\n"
    require(not originals and len(shelves)==42 and shelves[0][0]==1,"货架漏配或免费位置变化")
    return {OUT:data+"}\n",SHOP:shop+"}}\n"}


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,{"attrs","extra","variants"},{"nameCN","useCN","gate"},snapshot,render)
