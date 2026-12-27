"""统一物品索引、战斗资源与历练秘典。仅投影本模块需要的列。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-战斗资源_HeroResources.xlsx"
OUTPUT = ROOT / "scripts/hero_resources_config.lua"
SCHEMA = {
    "物品": "id name type quality stacking ownnum nameCN",
    "施法": "key value",
    "历练秘典": "id level exp expLimit crystal crystalLimit need",
    "封神秘典激活": "key value",
    "版本": "file sha256",
}
RULES = {"energyItemId", "crystalItemId", "commonCooldownMs", "costPerSkill", "expEnergy", "crystalEnergy"}
FILES = [f"OfflineConfig/{name}.bin" for name in ("realm-base", "realm-patch", "war-config")]


def snapshot(resources):
    def read(index):
        with gzip.open(resources / FILES[index], "rt", encoding="utf-8") as f:
            return json.load(f)

    base, patch = read(0)["lib"], read(1)["data"]
    war = read(2)["lib"]["warConfig"]["data"]
    config = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}

    def merged(table):
        fields = [column["k"] for column in base[table]["key"]]
        return {r[0]: dict(zip(fields, r, strict=True))
                for r in base[table]["data"] + patch.get(table, [])}

    names = merged("languageText")
    from hero_spirit_names import spirit_name
    from hero_hunt_names import ITEM_NAMES
    from hero_rift_previews import PREVIEWS
    titles = {**ITEM_NAMES, **{key: value[0] for key, value in PREVIEWS.items()}}
    spirits = {r[0]: r for r in base["tGEquipPower"]["data"] + patch.get("tGEquipPower", [])
               if r[2] == 2 and r[17] in (0, 1)}
    items = []
    for item in merged("tItem").values():
        item["nameCN"] = titles.get(item["id"], names.get(item["name"], {}).get("cn", ""))
        if item["id"] in spirits:
            row = spirits[item["id"]]
            require(item["type"] == 9, item["id"])
            item["nameCN"] = spirit_name(row, names[row[1]]["cn"])
        items.append([item[k] for k in SCHEMA["物品"].split()])
    manual = [[r[k] for k in ("ID", "level", "extrapercent", "limit", "itemextrapercent",
                                "itemlimit", "upgradecost")] for r in merged("expExtra").values()]
    return {
        "物品": items,
        "施法": [["energyItemId", config["StrengthResourcesId"]], ["commonCooldownMs", config["CommonCD"]],
                 ["costPerSkill", config["costPerSkill"]], ["expEnergy", war["expEnergy"]],
                 ["crystalItemId", config["CrystalEnergy"]["itemID"]],
                 ["crystalEnergy", config["CrystalEnergy"]["count"]]],
        "历练秘典": manual,
        "封神秘典激活": [["activationVideoCount", 2]],
        "版本": [[p, hashlib.sha256((resources / p).read_bytes()).hexdigest().upper()] for p in FILES],
    }


def render(tables):
    rules = dict(tables["施法"])
    require(set(rules) == RULES and min(rules.values()) >= 0, "施法配置")
    items = {}
    for key, name, kind, quality, stacking, limit, cn in tables["物品"]:
        require(key > 0 and kind > 0 and limit > 0 and min(quality, stacking) >= 0, f"物品 {key}")
        items[key] = dict(name=name, nameCN=cn, type=kind, quality=quality, stacking=stacking, ownnum=limit)
    require(len(items) == 9756 and rules["energyItemId"] in items and rules["crystalItemId"] in items
            and rules["energyItemId"] != rules["crystalItemId"], "物品索引")
    manual = {}
    for row in tables["历练秘典"]:
        require(min(row) >= 0, "秘典参数")
        manual[row[1]] = dict(zip(SCHEMA["历练秘典"].split(), row, strict=True))
    require(sorted(manual) == list(range(1, 11)), "秘典等级缺失或重复")
    activation = dict(tables["封神秘典激活"])
    require(set(activation) == {"activationVideoCount"} and 1 <= activation["activationVideoCount"] <= 99,
            "封神秘典激活次数无效")
    costs = [manual[i]["need"] for i in sorted(manual)]
    require(costs[-1] == 0 and all(a < b for a, b in zip([0] + costs, costs[:-1])), "秘典升级门槛无效")
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES), "版本表缺失")
    header = "-- 由 Luban/gen_hero_resources.py 从 " + BOOK.name + " 生成，禁止手改。\nreturn "
    outputs, index = {}, []
    from hero_single_job import GIFT_TEXT, excluded_items, retired_ranges
    ids = sorted(items.keys() - excluded_items())
    for i, (name, _) in GIFT_TEXT.items():
        items[i]["nameCN"] = name
    for start in range(0, len(ids), 640):
        page = ids[start:start + 640]
        module = f"hero_items_{len(index) + 1:02d}"
        index.append(dict(first=page[0], last=page[-1], module=module))
        outputs[OUTPUT.with_name(module + ".lua")] = header + to_lua({i: items[i] for i in page}) + "\n"
    data = dict(rules=rules, manual=manual, activationVideoCount=activation["activationVideoCount"],
                pages=index, versions=versions, retired=retired_ranges())
    outputs[OUTPUT] = header + to_lua(data) + "\n"
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, set(), {"key", "name", "nameCN", "file", "sha256"}, snapshot, render)
