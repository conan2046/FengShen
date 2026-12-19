"""主线装备品质和封神命名。与旧装备表共用颜色读取规则。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require
from gen_hero_art import SLOTS
from lua_table import to_lua

BOOK = ROOT / "Luban/Datas/func/R-主线装备展示_HeroGearView.xlsx"
OUTPUT = ROOT / "scripts/hero_gear_view_config.lua"
SCHEMA = {"品质":"id quality nameCN prefix textColor textSideColor edge glow",
          "部位":"id slot label suffix"}
TEXT = set("nameCN prefix textColor textSideColor edge slot label suffix".split())


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf8") as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def rows(key):
        return base[key]["data"] + patch.get(key, [])
    words = {r[0]:r[1] for r in rows("languageText")}
    tiers = "粗品 凡品 灵品 玄品 地品 天品 神品 仙品 圣品 道品".split()
    prefixes = "素布 青铜 玄铁 青霄 赤霞 紫微 太乙 昆仑 玉虚 混元".split()
    palette = {}
    for row in rows("uIEquipQuality"):
        v = {c["k"]:row[c["s"]] for c in base["uIEquipQuality"]["key"]}
        q = v["quality"]
        name = tiers[q] if q < 10 else words[f"equipQuality_{q}"]
        prefix = prefixes[q] if q < 10 else name[:2]
        palette.setdefault(q,[q+1,q,name,prefix,v["textColor"],v["textSideColor"],
                               v["compareSpineColor"] or v["textColor"],int(bool(v["compareSpine"]))])
    labels = "武器 头盔 肩甲 衣甲 手套 护腿 靴子 护腕 腰带 项链 护符 戒指".split()
    suffix = "神兵 战盔 肩甲 战甲 护手 护腿 云靴 护腕 腰带 灵链 护符 灵戒".split()
    return {"品质":list(palette.values()),"部位":[[i,SLOTS[i],name,suffix[i-1]] for i,name in enumerate(labels,1)]}


def render(tables):
    def rgba(code):
        require(re.fullmatch("#[0-9A-Fa-f]{6}",code), code)
        return list(bytes.fromhex(code[1:]))+[255]
    palette, slots = {}, {}
    for i,q,name,prefix,fill,outline,edge,glow in tables["品质"]:
        require(i==q+1 and glow in (0,1) and len(name)<=5 and len(prefix)==2,q)
        rgba(outline)
        palette[q]=dict(name=name,prefix=prefix,fill=rgba(fill),outline=outline,rim=rgba(edge),glow=bool(glow))
    for i,key,label,suffix in tables["部位"]:
        require(SLOTS[i]==key,key)
        slots[key]=dict(label=label,suffix=suffix)
    require(sorted(palette)==list(range(105)) and len(slots)==12,"品质或部位缺失")
    return "-- 由 gen_hero_gear_view.py 从 "+BOOK.name+" 导出，禁止手改。\nreturn "+to_lua(dict(palette=palette,slots=slots))+"\n"


if __name__ == "__main__":
    generate(BOOK,OUTPUT,SCHEMA,set(),TEXT,snapshot,render)

