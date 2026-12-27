"""藏经楼。仅首次建表从合并配置提取数值，日常从正式工作簿导出。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-藏经楼_HeroLibrary.xlsx"
OUT = ROOT / "scripts/hero_library_config.lua"
SCHEMA = {
    "规则": "id openNow tasks mirror cap seconds adLimit adAmount",
    "书格": "id kind weight cost awards",
    "神像": "id weight width height steps awards",
    "仙师": "id name quality unlock gifts attrs passive special maxLevel",
    "好感": "id cost passiveLevel awards"
}
ARRAYS = set("awards steps unlock gifts attrs passive special".split())
NAMES = """姜子牙 太乙真人 云中子 黄飞虎 雷震子 龙吉公主 道行天尊 南极仙翁 赤精子
玉鼎真人 广成子 文殊广法天尊 普贤真人 慈航道人 清虚道德真君 黄龙真人 灵宝大法师 惧留孙
哪吒 杨戬 金吒 木吒 李靖 韦护 土行孙 邓婵玉 杨任
黄天化 黄天禄 黄天爵 黄天祥 武吉 龙须虎 韩毒龙 薛恶虎 杨森
赵公明 云霄 琼霄 碧霄 金灵圣母 无当圣母 龟灵圣母 多宝道人 孔宣
闻仲 余元 余化 张奎 高兰英 魔礼青 魔礼红 魔礼海 魔礼寿
赵江 秦完 董全 袁角 白礼 金光圣母 姚宾 王变 孙江 张绍
陆压道人 燃灯道人 玄都大法师 太上老君""".split()

def snapshot(folder):
    def read(name):
        return json.loads(gzip.decompress((folder/"OfflineConfig"/f"realm-{name}.bin").read_bytes()))
    base, patch = read("base")["lib"], read("patch")["data"]
    def rows(key):
        return {r[0]:r for r in base[key]["data"]+patch.get(key,[])}.values()
    def unlock(row):
        if row[0] == 6:
            require(row[8] == [40,6], "龙吉公主原始矿工条件变化")
            return [40,16]  # 封神改用灵田总仆役数，初始 10 人，再招募 6 人。
        return row[8]
    g={**base["tGlobalConfig"]["data"],**patch.get("tGlobalConfig",{})}
    require(g["LibraryArea"]=={"row":6,"list":5},"棋盘尺寸")
    rule=[1,1,40,g["LibrarySpiritPointItemId"],g["LibrarySpiritPointMax"],g["LibrarySpiritPointRecoverTime"],
          g["LibraryAdRecoverTimes"],g["LibraryAdRecoverItemNum"]["count"]]
    sizes={1:[1,1],4:[2,2],6:[2,3]}
    return {"规则":[rule],"书格":[[*r[:3],*r[4:6]] for r in rows("tSearchLibrary")],
        "神像":[[*r[:2],*sizes[r[4]],*r[5:7]] for r in rows("tStatueGrid")],
        "仙师":[[r[0],NAMES[r[0]-1],r[3],unlock(r),*r[11:15],r[16]] for r in rows("tNpcList") if not r[10]],
        "好感":[r for r in rows("tNpcLevel") if r[0]]}

def lua(v):
    if isinstance(v,list):
        return "{"+",".join(map(lua,v))+"}"
    require(type(v) in (int,str),"非法字段")
    return json.dumps(v,ensure_ascii=False)

def render(data):
    for k,i in [("神像",1),("书格",2)]:
        require(sum(r[i] for r in data[k])==10000,"权重合计")
    for _,_,w,h,steps,awards in data["神像"]:
        require(0<w<5 and 0<h<6 and len(steps)==5,"神像格数和档数")
        for i,(lv,chance) in enumerate(steps):
            require(lv==steps[0][0]+i and lv<=6 and 0<=chance<=10000 and any(a[0]==lv for a in awards),"升阶配置")
    require(all(r[0]==i and r[1]>0 for i,r in enumerate(sorted(data["好感"]),1)),"好感配置")
    out=["-- 由 Luban/gen_hero_library.py 导出，请修改藏经楼源表。","return {"]
    for (sheet,fields),key in zip(SCHEMA.items(),["rules","cards","statues","sages","levels"],strict=True):
        out.append(key+"={")
        for row in sorted(data[sheet]):
            out.append(f"[{row[0]}]={{"+",".join(k+"="+lua(v) for k,v in zip(fields.split(),row,strict=True))+"},")
        out.append("},")
    return "\n".join(out+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"name"},snapshot,render)
