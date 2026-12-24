"""功能预告。奖励和次序取自开放表，开关使用封神对应玩法的实际配置。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-功能预告_HeroForecast.xlsx"
OUT = ROOT / "scripts/hero_forecast_config.lua"
SCHEMA = {"功能预告": "id sort gate nameCN definitionCN itemID count"}
LABELS = {
    2: ("level", "神通", "修习仙法，自行搭配出战神通。"),
    5: ("runeTask", "神通符文", "为神通镶嵌符文，变化招式。"),
    11: ("peak", "悟道", "参悟大道，分配悟道点。"),
    88: ("artifactTask", "多宝殿", "入殿修炼开天印，强化被动神通。"),
}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        table = json.load(f)["lib"]["OpenFeat"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"].get("OpenFeat", [])
    fields = [c["k"] for c in table["key"]]
    merged = {r[0]: dict(zip(fields, r, strict=True)) for r in table["data"] + patch}
    rows = []
    for key, labels in LABELS.items():
        r = merged[key]
        require(r["preview"] and len(r["rewardId"]) == 1, f"功能预告 {key}")
        rows.append([key, r["order"], *labels, *r["rewardId"][0]])
    return {"功能预告": rows}


def render(tables):
    data = {}
    for key, order, gate, name, desc, item, count in tables["功能预告"]:
        require(key in LABELS and gate == LABELS[key][0] and order > 0 and name and desc, "预告条件")
        require(item == 105 and count > 0, "预告奖励")
        data[key] = dict(order=order, gate=gate, name=name, desc=desc, itemId=item, count=count)
    require(set(data) == set(LABELS), "预告列表不完整")
    return "-- 由 R-功能预告_HeroForecast.xlsx 生成。\nreturn " + to_lua(data) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), {"gate", "nameCN", "definitionCN"}, snapshot, render)
