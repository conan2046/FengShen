"""装备对比的品质文字、描边和边缘色。仅导入颜色与效果开关。"""
import gzip
import json
import re

from hero_workbook import ROOT, generate, require
from lua_table import to_lua

BOOK = ROOT / "Luban/Datas/func/R-装备对比_HeroCompare.xlsx"
OUTPUT = ROOT / "scripts/hero_compare_config.lua"
SCHEMA = {"品质": "id textColor textSideColor compareSpineColor glow"}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf-8") as f:
            return json.load(f)
    base = read("realm-base")["lib"]["uIEquipQuality"]
    patch = read("realm-patch")["data"].get("uIEquipQuality", [])
    rows = {}
    for row in base["data"] + patch:
        v = {c["k"]: row[c["s"]] for c in base["key"]}
        q = v["quality"]
        if 1 <= q <= 8:
            rows.setdefault(q, [q, v["textColor"], v["textSideColor"],
                                v["compareSpineColor"] or "none", int(bool(v["compareSpine"]))])
    return {"品质": [rows[i] for i in range(1, 9)]}


def render(tables):
    def rgba(code):
        require(re.fullmatch("#[0-9a-fA-F]{6}", code), code)
        return list(bytes.fromhex(code[1:])) + [255]
    data = {}
    for q, fill, outline, edge, glow in tables["品质"]:
        rgba(outline)
        require(glow in (0, 1), "品质特效开关")
        data[q] = dict(fill=rgba(fill), outline=outline,
                       rim=rgba(edge if edge != "none" else fill), glow=bool(glow))
    require(sorted(data) == list(range(1, 9)), "对比品质范围")
    return "-- 由 Luban/gen_hero_compare.py 从 " + BOOK.name + " 导出，禁止手改。\nreturn " + to_lua(data) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, set(), {"textColor", "textSideColor", "compareSpineColor"}, snapshot, render)
