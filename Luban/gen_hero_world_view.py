"""世界等级品质底色。只读颜色与分组，界面使用纯色块，不依赖外部图集。"""
import gzip
import json
import plistlib
import re
from hero_workbook import ROOT, generate, require
from lua_table import to_lua

BOOK = ROOT / "Luban/Datas/func/R-世界等级展示_HeroWorldView.xlsx"
OUTPUT = ROOT / "scripts/hero_world_view_config.lua"
SCHEMA = {"品质":"id quality worldLevelBg", "颜色":"key fill edge", "充能":"limit reduceMinutes recoverMinutes"}


def snapshot(resources):
    from PIL import Image
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf8") as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    table = base["uIEquipQuality"]
    fields = {c["k"]:c["s"] for c in table["key"]}
    mapping = {}
    for r in table["data"] + patch.get("uIEquipQuality", []):
        mapping.setdefault(r[fields["quality"]], r[fields["worldLevelBg"]])
    layout = resources.parent / "RecoveredOriginal/Textures/commonModule/1b/1b757523e__25e75a86.plist"
    frames = plistlib.loads(layout.read_bytes())["frames"]
    colors = []
    with Image.open(layout.with_suffix(".png")) as atlas:
        for key in dict.fromkeys(mapping.values()):
            frame = frames[key+".png"]
            x,y,w,h = map(int,re.findall(r"\d+",frame["textureRect"]))
            def color(offset):
                point = (x+offset,y+w//2) if frame["textureRotated"] else (x+w//2,y+offset)
                return "#"+bytes(atlas.getpixel(point)[:3]).hex().upper()
            colors.append([key,color(h//2),color(1)])
    settings = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    keys = ("BlessinglevelChargingTimes", "WorldLevelADSpeedUpTime", "WorldLevelADSpeedUpCD")
    return {"品质":[[q+1,q,key] for q,key in sorted(mapping.items())], "颜色":colors,
            "充能":[[int(settings[k]) for k in keys]]}


def render(tables):
    def rgba(code):
        require(re.fullmatch("#[0-9A-Fa-f]{6}",code),code)
        return list(bytes.fromhex(code[1:]))+[255]
    colors = {key:dict(fill=rgba(fill),edge=rgba(edge)) for key,fill,edge in tables["颜色"]}
    mapping = {}
    for i,q,key in tables["品质"]:
        require(i==q+1 and key in colors,q)
        mapping[q]=key
    (limit, reduce, recover), = tables["充能"]
    require(sorted(mapping)==list(range(105)) and min(limit, reduce, recover)>0,"世界等级展示配置不完整")
    return "-- 由 gen_hero_world_view.py 从 "+BOOK.name+" 导出，禁止手改。\nreturn "+to_lua(
        dict(limit=limit,reduceMinutes=reduce,recoverMinutes=recover,backgrounds=mapping,colors=colors))+"\n"


if __name__ == "__main__":
    generate(BOOK,OUTPUT,SCHEMA,set(),{"key","worldLevelBg","fill","edge"},snapshot,render)
