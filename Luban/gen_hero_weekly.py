"""每周赏赐。免费和进阶分别关联原固定掉落组，进阶只用于预览。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-每周赏赐_HeroWeekly.xlsx"
OUT = ROOT / "scripts/hero_weekly_config.lua"
SCHEMA = {"每周赏赐": "id score free advanced"}


def snapshot(resources):
    def load(name):
        with gzip.open(resources / f"OfflineConfig/realm-{name}.bin") as stream:
            return json.load(stream)
    base = load("base")["lib"]["weekFundAward"]
    patch = load("patch")["data"].get("weekFundAward", [])
    fields = [f["k"] for f in base["key"]]
    merged = {row[0]: dict(zip(fields, row, strict=True)) for row in base["data"] + patch}
    result = []
    for key, row in sorted(merged.items()):
        score = row["schedule"]
        require(row["receiveCond"] == [6, 126, score], f"功课玉牌条件 {key}")
        result.append([key, score, row["rewardFreeNew"], row["rewardPayNew"]])
    return {"每周赏赐": result}


def render(tables):
    rows = []
    for i, (key, score, free, advanced) in enumerate(sorted(tables["每周赏赐"]), 1):
        require(key == i and score == i * 40 and free > 0 and advanced > 0 and free != advanced, f"周档 {i}")
        rows.append(dict(score=score, free=free, advanced=advanced))
    require(len(rows) == 16, "每周赏赐档数")
    return "-- 由 R-每周赏赐_HeroWeekly.xlsx 生成。\nreturn " + to_lua(rows) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), set(), snapshot, render)
