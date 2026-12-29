"""多宝殿。初始导入使用配置值与封神命名，后续从正式工作簿导出。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-多宝殿_HeroDuobao.xlsx"
OUT = ROOT / "scripts/hero_duobao_config.lua"
SCHEMA = {
    "神器":"id nameCN material value shop day",
    "万灵幡":"level item count attrs large nameCN rotate talent inherit relief passive",
    "天机玉简":"level item count attrs large nameCN seat base high qualityRoll real third cap",
    "宝鼎":"level count attrs",
    "金身":"id nameCN item count order closed attrs",
    "升星":"level count",
    "助战":"parts nameCN skill gates",
    "阵眼":"id nameCN season quality amount attrs skill",
    "阵阶":"level attrs item count attempts skill",
    "对战":"id interval first early odds damage bound attack heals",
}
ARRAYS={"attrs","seat","qualityRoll","gates","heals"}
KEYS=["relics","banner","jade","pot","parts","stars","suit","eyes","ranks","pvp"]
NAMES=["镇邪杵","璇光冠","镇岳肩","八卦袍","缚魔手","踏云胫","逐日履","定风腕","束妖带","照心璎","护心符","降魔戒"]
def snapshot(p):
    def read(key):
        with gzip.open(next(p.glob("total_"+key+"__*.bin"))) as f:
            return json.load(f)
    base,patch=read("1")["lib"],read("1_1")["data"]
    def rows(k):
        return base[k]["data"]+patch.get(k,[])
    t={k:[] for k in SCHEMA}
    t["神器"]=[[1,"开天印",296,10,140002,20],[2,"万灵幡",273,100,140001,37],[3,"天机玉简",369,100,140003,120]]
    aura={69998:"入场恢复灵韵并护体",69999:"破甲灵光",69997:"镇魔灵光",69996:"破甲灵光强化",69995:"镇魔灵光强化"}
    for lv,cost,attrs,rotate,talent,inherit,relief,passive,_,big,*rest in rows("sQAttendant"):
        name=("候补位+"+str(rotate) if rotate else "天赋等级+1" if talent else "三维继承+5%" if inherit else "复活等待减10秒" if relief else aura.get(passive,""))
        t["万灵幡"].append([lv,*cost,attrs,int(bool(big)),name,rotate,talent,inherit,relief,passive])
    for lv,cost,attrs,seat,attr,high,quality,real,third,cap,big,*rest in rows("sQLibraryBook"):
        name=("供奉位"+"、".join(map(str,seat[0]))+"强化" if seat[0] else "典籍基础+50%" if attr else "供奉上限+75%" if cap else "高阶词条+20%" if high else "真残卷强化" if real else "解锁极品词条" if quality[0] else "")
        t["天机玉简"].append([lv,*cost,attrs,int(bool(big)),name,seat,attr,high,quality,real,third,cap])
    t["宝鼎"]=[r[:3] for r in rows("enhancedTemple")]
    parts=rows("godEquipParts")
    require({r[0] for r in parts if r[13]}=={101,104,109},"原版无相开放状态变化")
    # 封神单机通过周榜投放四组神石，保留每件原属性与消耗。
    t["金身"]=[[r[0],NAMES[r[0]-101],r[8],r[9],r[10],0,r[3]] for r in parts]
    t["升星"]=[r[:2] for r in rows("godEquipStar")]
    t["助战"]=[[r[0],n,r[1][0],r[2]] for r,n in zip(rows("godEquip")[0][3],["降魔一击","断脉","伏魔劲","先机"],strict=True)]
    t["阵眼"]=[[r[2],["青龙","白虎","朱雀","玄武"][r[2]-1],*r[4][0][1:],r[5],r[7]] for r in rows("eternalSanctuary") if r[0]==1]
    t["阵阶"]=[[r[1],r[2],*r[3],r[4],r[7]] for r in rows("eternalSanctuaryAscension") if r[0]==1]
    t["对战"]=[[1,3000,15000,9000,2000,300,100,70000,[2500,5000,7500,10000]]]
    return t

def render(t):
    def val(v):
        if type(v)==list:return "{"+",".join(map(val,v))+"}"
        return json.dumps(v,ensure_ascii=False)
    lines=["-- 由 R-多宝殿_HeroDuobao.xlsx 生成。","return {"]
    for (sheet,header),key,size in zip(SCHEMA.items(),KEYS,[3,210,150,100,12,20,4,4,40,1],strict=True):
        group=sorted(t[sheet])
        require(len(group)==size,sheet+" 记录数错误")
        fields=header.split()
        lines.append(key+"={")
        for i,row in enumerate(group,1):
            d=dict(zip(fields,row,strict=True))
            require(row[0]==(i*3 if key=="suit" else i+100 if key=="parts" else i),sheet+" 编号断档")
            if "count" in d:require(0<d["count"]<1000000,sheet+" 消耗无效")
            if key in ("banner","jade"):
                require(d["item"]==t["神器"][1 if key=="banner" else 2][2] and bool(d["attrs"])==(i%10!=0) and bool(d["nameCN"])==(i%10==0),sheet+"节点错误")
            if key=="parts":require(d["closed"]==0 and 400100<=d["item"]<=400103,"部件错误")
            if key=="ranks":require(d["item"]==1903 and 199701<=d["skill"]<=199704 and d["attempts"]>=0,"阵阶错误")
            if key=="relics":require(d["value"]>0 and d["material"] in (273,296,369),"神器材料错误")
            lines.append("{"+",".join(("name" if k=="nameCN" else k)+"="+val(v) for k,v in d.items())+"},")
        lines.append("},")
    return "\n".join(lines+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"nameCN"},snapshot,render)
