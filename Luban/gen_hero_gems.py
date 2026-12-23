"""封神常规装备宝石。原八类读取 S1，扩展四类只共用数值曲线。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-装备宝石_HeroGems.xlsx"
OUT = ROOT / "scripts/hero_gem_config.lua"
SCHEMA = {"入口": "feature task tutorial reward cost",
          "部位": "kind order slot part source attr label first second third",
          "等级": "id kind level sourceId value nextId iconId"}
PARTS = [("weapon","武器",9,1),("helmet","头盔",3,3),("shoulder","肩甲",7,7),
         ("chest","衣甲",2,2),("gloves","手套",1,1),("legs","护腿",8,8),
         ("boots","靴子",6,6),("bracer","护腕",4,4),("belt","腰带",5,5),
         ("amulet","项链",10,3),("charm","护符",11,1),("ring","戒指",12,3)]
ATTRS = {4:"攻击",5:"防御",6:"生命",89:"灵宠增伤",90:"灵宠减伤",57:"击中恢复",47:"最终增伤",48:"最终减伤"}


def snapshot(root):
    def read(name):
        with gzip.open(root / "OfflineConfig" / (name+".bin")) as f:
            return json.load(f)
    base,patch = read("realm-base")["lib"],read("realm-patch")["data"]
    def table(k):
        return {r[0]:r for r in base[k]["data"] + patch.get(k,[])}
    tasks,feat = table("tGTask"),table("OpenFeat")[13]
    require(feat[4]==[[23,365]] and tasks[1237][8]==1238 and tasks[1238][4]==[[30,1]],"任务链变化")
    slots,gem,color = map(table,["tGGemSlot","tGGem","tGGemColor"])
    series,levels = [],[]
    for order,(slot,part,k,s) in enumerate(PARTS,1):
        holes=[slots[100*s+i] for i in (1,2,3)]
        require(all(h[4]==s and (k>8 or h[1]==order) for h in holes),slot)
        attr=color[s][1]
        series.append([k,order,slot,part,s,attr,ATTRS[attr],*[h[7] for h in holes]])
        for l in range(1,21):
            src=gem[300000+s*1000+l]
            require(src[1:3]==[s,l] and src[3]==(src[0]+1 if l<20 else 0)
                    and len(src[4])==1 and src[4][0][0]==attr and src[4][0][2:]==[0,0,0],slot)
            i=300000+1000*k+l
            levels.append([i,k,l,src[0],src[4][0][1],i+1 if l<20 else 0,i-l+min(l,12)])
    return {"入口":[[13,1237,1238,tasks[1238][7][0],3]],"部位":series,"等级":levels}


def render(t):
    require(t["入口"]==[[13,1237,1238,8,3]],"入口参数")
    feat,task,tutorial,reward,cost=t["入口"][0]
    out=["-- 由 gen_hero_gems.py 从 R-装备宝石_HeroGems.xlsx 生成。",
         f"return {{feature={feat},task={task},tutorial={tutorial},reward={reward},cost={cost},",
         "series={"]
    rows={r[0]:r for r in t["等级"]}
    atlas=json.loads((ROOT/"assets/image/ui_atlases/hero_gems.json").read_text(encoding="utf-8"))["frames"]
    require(len(t["部位"])==12 and len(rows)==240,"部位或等级数量")
    for k,order,slot,part,s,attr,label,a,b,c in sorted(t["部位"]):
        require(1<=order<=12 and PARTS[order-1]==(slot,part,k,s) and 0<=a<b<c
                and attr==[4,5,6,89,90,57,47,48][s-1] and label==ATTRS[attr],part)
        values=[]
        for l in range(1,21):
            i=300000+k*1000+l
            _,kind,level,src,val,nxt,icon=rows[i]
            require((kind,level,src)==(k,l,300000+s*1000+l) and rows[src][4]==val
                    and val>(values[-1] if values else 0) and nxt==(i+1 if l<20 else 0)
                    and icon==i-l+min(l,12) and f"item_{icon}" in atlas, str(i))
            values.append(val)
        out.append(f'[{k}]={{order={order},slot="{slot}",part="{part}",source={s},attr={attr},label="{label}",'
                   f'holes={{{a},{b},{c}}},values={{{",".join(map(str,values))}}}}},')
    return "\n".join(out+["}}",""])


if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,set(),{"part","slot","label"},snapshot,render)
