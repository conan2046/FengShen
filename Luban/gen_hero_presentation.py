"""物品展示索引仅保存排序和详情字段，物品品质及名称复用战斗资源表。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-物品展示_HeroPresentation.xlsx"
OUTPUT = ROOT / "scripts/hero_presentation_config.lua"
SCHEMA = {"物品": "id ordination spineBox definitionCN confirmType hideCount", "版本": "file sha256"}
FILES = [f"OfflineConfig/{v}.bin" for v in ("realm-base", "realm-patch")]


def snapshot(resources):
    def read(path):
        with gzip.open(resources / path, "rt", encoding="utf-8") as stream:
            return json.load(stream)

    base, patch = read(FILES[0])["lib"], read(FILES[1])["data"]

    def merged(name):
        keys = [col["k"] for col in base[name]["key"]]
        return {row[0]: dict(zip(keys, row, strict=True))
                for row in base[name]["data"] + patch.get(name, [])}

    names = merged("languageText")
    from hero_hunt_names import ITEM_DESCS
    from hero_rift_previews import PREVIEWS
    descriptions = {**ITEM_DESCS, **{key: value[1] for key, value in PREVIEWS.items()}}
    return {"物品": [[i, v["ordination"], v["spineBox"], descriptions.get(i, names.get(v["desc"], {}).get("cn", "")),
                    (v["twiceConfirm"] or [0])[0], 1 if i in PREVIEWS else v["isShowCount"]]
                   for i, v in merged("tItem").items()],
            "版本": [[p, hashlib.sha256((resources / p).read_bytes()).hexdigest().upper()] for p in FILES]}


def render(tables):
    rows = {}
    for i, o, s, d, confirm, hide in tables["物品"]:
        rows[i] = dict(ordination=o, spineBox=s, desc=d)
        if confirm:
            rows[i]["confirmType"] = confirm
        if hide:
            rows[i]["hideCount"] = True
    require(len(rows) == 9756 and set(dict(tables["版本"])) == set(FILES), "展示表不完整")
    from hero_single_job import GIFT_TEXT, excluded_items
    ids = sorted(rows.keys() - excluded_items())
    for i, (_, desc) in GIFT_TEXT.items():
        rows[i]["desc"] = desc
    outputs, index = {}, []
    header = "-- 由 Luban/gen_hero_presentation.py 从 " + BOOK.name + " 生成，禁止手改。\nreturn "
    for start in range(0, len(ids), 640):
        page = ids[start:start + 640]
        module = f"hero_presentation_{len(index) + 1:02d}"
        index.append(dict(first=page[0], last=page[-1], module=module))
        outputs[OUTPUT.with_name(module + ".lua")] = header + to_lua({i: rows[i] for i in page}) + "\n"
    outputs[OUTPUT] = header + to_lua(index) + "\n"
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, set(), {"definitionCN", "file", "sha256"}, snapshot, render)
