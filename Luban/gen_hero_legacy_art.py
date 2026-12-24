"""无配置编号的八部位装备按封神武将的部位、品质选择现有图集外观，不改变存档编号。"""
import gzip
import json
from collections import defaultdict

from hero_workbook import ROOT, generate, require
from gen_hero_art import SLOTS
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-装备外观索引_HeroLegacyArt.xlsx"
OUTPUT = ROOT / "scripts/hero_legacy_art_config.lua"
SCHEMA = {"外观": "configId slot quality"}
ACTIVE = {1, 2, 4, 7, 8, 9, 10, 12}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf-8") as f:
            return json.load(f)
    cfg = read("realm-base")["lib"]["equipConfig"]
    rows = cfg["data"] + read("realm-patch")["data"]["equipConfig"]
    idx = {c["k"]: c["s"] for c in cfg["key"]}
    items = json.loads((resources / "RecoveredEquipment/EquipmentDisplay.json").read_text(encoding="utf-8"))["items"]
    result = {}
    for row in rows:
        item, slot, q = (row[idx[k]] for k in ("id", "type", "quality"))
        if slot in ACTIVE and 1 <= q <= 8 and 2 in row[idx["professions"]] and str(item) in items:
            result[item] = [item, SLOTS[slot], q]
    return {"外观": sorted(result.values())}


def render(tables):
    groups = defaultdict(dict)
    for key, slot, quality in tables["外观"]:
        groups[slot].setdefault(quality, []).append(key)
    require(set(groups) == {SLOTS[i] for i in ACTIVE}, "八部位外观")
    for qualities in groups.values():
        require(sorted(qualities) == list(range(1, 9)), "品质外观缺失")
    return "-- 由 Luban/gen_hero_legacy_art.py 从 " + BOOK.name + " 导出，禁止手改。\nreturn " + to_lua(dict(groups)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, set(), {"slot"}, snapshot, render)
