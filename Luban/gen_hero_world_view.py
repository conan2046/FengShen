"""世界等级沿用原品质分组，以封神装备格颜色绘制纯色行底。"""
import gzip
import json
import re
from gen_hero_art import equipment_colors
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-世界等级展示_HeroWorldView.xlsx"
OUTPUT = ROOT / "scripts/hero_world_view_config.lua"
SCHEMA = {"品质":"id quality worldLevelBg", "颜色":"key fill edge", "充能":"limit reduceMinutes recoverMinutes"}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf8") as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    table = base["uIEquipQuality"]
    fields = {c["k"]:c["s"] for c in table["key"]}
    mapping = {}
    for r in table["data"] + patch.get("uIEquipQuality", []):
        mapping.setdefault(r[fields["quality"]], r[fields["worldLevelBg"]])
    palette = equipment_colors()
    colors = {}
    for q, key in mapping.items():
        _, edge, fill = palette[q]
        row = [key, fill, edge]
        require(colors.setdefault(key, row) == row, f"{key} 对应不同装备底色")
    settings = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    keys = ("BlessinglevelChargingTimes", "WorldLevelADSpeedUpTime", "WorldLevelADSpeedUpCD")
    return {"品质":[[q+1,q,key] for q,key in sorted(mapping.items())], "颜色":list(colors.values()),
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
