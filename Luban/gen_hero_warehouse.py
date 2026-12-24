"""仓库筛选和合成配方。首次导入后使用工程内源表。"""
import gzip
import json
from hero_workbook import ROOT, generate, require, read_book
from lua_table import compact_lua as to_lua
from gen_hero_resources import BOOK as ITEMS, SCHEMA as ITEM_SCHEMA

BOOK = ROOT / "Luban/Datas/func/R-仓库_HeroWarehouse.xlsx"
OUT = ROOT / "scripts/hero_warehouse_config.lua"
SCHEMA = {"道具分类": "type", "隐藏物品": "id", "合成": "id costItem SeasonID red ordination"}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        base = json.load(f)["lib"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"]

    def merged(name):
        keys = [c["k"] for c in base[name]["key"]]
        return {r[0]: dict(zip(keys, r, strict=True))
                for r in base[name]["data"] + patch.get(name, [])}

    kinds = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}["bagItemType"]
    hidden = [[key] for key, row in merged("tItem").items()
              if row["type"] in kinds and row["twiceConfirm"][:1] == [11]]
    return {"道具分类": [[k] for k in kinds], "隐藏物品": hidden,
            "合成": [[r[k] for k in SCHEMA["合成"].split()] for r in merged("compose").values()]}


def render(tables):
    rows = read_book(ITEMS, {"物品": ITEM_SCHEMA["物品"]}, set(), {"name", "nameCN"})["物品"]
    items = {r[0]: r[2] for r in rows}
    kinds = {k: True for k, in tables["道具分类"]}
    hidden = {key: True for key, in tables["隐藏物品"]}
    require(kinds and all(k > 0 for k in kinds) and hidden.keys() <= items.keys(), "仓库分类")
    recipes = {}
    for key, costs, seasons, red, order in tables["合成"]:
        require(key in items and items[key] in kinds and key not in hidden, f"合成目标 {key}")
        require(1 <= len(costs) <= 2 and red in (0, 1), f"材料行数或提醒 {key}")
        require(all(type(v) is int and v > 0 for v in seasons), f"赛季 {key}")
        seen = set()
        for item, amount in costs:
            require(type(item) is int and item in items and item not in seen and item != key
                    and type(amount) is int and 0 < amount < 10**15, f"合成用量 {key}")
            seen.add(item)
        recipes[key] = dict(costs=costs, seasons=seasons, red=red, order=order)
    require(recipes, "缺少合成表")
    return "-- 由 R-仓库_HeroWarehouse.xlsx 生成。\nreturn " + to_lua(
        dict(types=kinds, hidden=hidden, recipes=recipes)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"costItem", "SeasonID"}, set(), snapshot, render)
