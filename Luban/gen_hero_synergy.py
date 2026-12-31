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
        "藏宝阁货架":"id tab order useCN item count",
        "藏宝阁礼包":"id group drop period limit batch"}

# 只调整单机展示分类，发放与限购均复用原商品表和掉落表。
SHELVES = [
    [1, 1, 10, "主线征战", 103, 25],
    [2, 1, 20, "天命加速", 102, 1],
    [6, 1, 30, "擂台挑战", 125, 1],
    [8, 1, 40, "神通寻访", 100, 1],
    [9, 1, 50, "灵宝寻宝", 157, 1],
    [14, 1, 60, "修改名字", 141, 1],
    [16, 1, 70, "丹炉祈珍", 181, 1],
    [17, 1, 80, "玉虚宫祈愿", 182, 1],
    [18, 1, 90, "仙师好感", 163, 1],
    [5, 2, 10, "羽翼进阶", 109, 1],
    [7, 2, 20, "灵宠召请", 106, 1],
    [13, 2, 30, "灵宠升级", 107, 200],
    [10, 2, 40, "天命升级", 101, 10000],
    [11, 2, 50, "天命升级", 101, 22000],
    [12, 2, 60, "天命升级", 101, 47000],
    [3, 3, 10, "器灵秘境·普通", 116, 1],
    [24, 3, 20, "器灵洗炼", 121, 50],
    [19, 3, 30, "开启银宝箱", 279, 1],
    [25, 3, 40, "随机助战奖励", 1765, 1],
    [26, 3, 50, "试炼奖励", 298, 1],
    [27, 3, 60, "试炼奖励", 299, 1],
    [4, 4, 10, "神通寻访", 100, 10],
    [15, 4, 20, "灵宝寻宝", 157, 10],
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
    prices,offers,gifts=[],[],[]
    for r in {row[0]:row for row in rows("rechargeTableData")}.values():
        key,kind,cents=r[0],r[7],r[4]
        if cents>0:
            prices.append([key,cents,gift_cost(cents)])
        if kind==5 and not r[20]:
            require(r[9] and not r[15] and not r[18],"商店礼包出现特殊条件")
            gifts.append([key,r[16],r[3],r[12],r[13],r[14]])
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
            "藏宝阁汇率":[[105,100],[316,10]],"藏宝阁货架":SHELVES,
            "藏宝阁礼包":sorted(gifts,key=lambda r:(r[1],r[0]))}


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
    packs=[]
    for key,tab,order,use,item,count in shelves:
        require(1<=tab<=4 and order>0 and (tab,order) not in slots,"货架位置重复或无效")
        slots.add((tab,order))
        require(key in originals and item>0 and count>0 and use and len(use)<=8,"原商品或用途无效")
        _,_,drop,token,price,before,period,limit=originals.pop(key)
        row=(f"{{id={key},tab={tab},use={lua(use)},item={item},count={count},"
             f"drop={drop},sourceToken={token},sourcePrice={price},before={before},"
             f"numerator={price},denominator={rates.get(token,1)},period={period},limit={limit}}},\n")
        if tab==4:
            packs.append(row)
        else:
            shop+=row
    require(not originals and shelves[0][0]==1,"货架漏配或免费位置变化")
    prices={key:price for key,_,price in t["券价"]}
    gifts=sorted(t["藏宝阁礼包"],key=lambda r:(r[1],r[0]))
    require(len(gifts)==12 and gifts[0]==[30001,1,3000002,1,1,0],"非赛季礼包及免费档")
    for key,group,drop,period,limit,batch in gifts:
        require(key not in {r[0] for r in market} and group in (1,2,3,6) and drop>0,"礼包分组或掉落无效")
        require(period==1 and limit>0 and batch in (0,1),"礼包每日限购和批量购买")
        require((key==30001)==(key not in prices),"免费礼包或券价错误")
        shop+=f"{{id={key},tab=4,giftGroup={group},drop={drop},batch={lua(bool(batch))},"
        shop+=f"numerator={prices.get(key,0)},denominator=1,period={period},limit={limit}}},\n"
    # 每日赠礼在限购礼包首行，黑市多件装放在各组礼包后。
    return {OUT:data+"}\n",SHOP:shop+"".join(packs)+"}}\n"}


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,{"attrs","extra","variants"},{"nameCN","useCN"},snapshot,render)
