"""自动模式。消耗按源表导入，战斗倍速由征战首页独立管理。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-自动模式_HeroAuto.xlsx"
OUT = ROOT / "scripts/hero_auto_config.lua"
SCHEMA = {"单次消耗": "cost world",
          "自动规则": "id count logSize protectedIds",
          "勾选条件": "option nameCN featureId world riftId floor stage"}
OPTIONS = {"low", "equip", "boss", "stop", "task"}


def gates(resources, patch):
    catalog = (resources.parent / "scripts/FeatureCatalog.ts").read_text(encoding="utf-8")
    def world(feature):
        row = next(line for line in catalog.splitlines() if f"{{ id: {feature}," in line)
        return int(re.search(r"世界等级达到\s*(\d+)\s*级", row)[1])
    boss, = next(row[4] for row in patch["OpenFeat"] if row[0] == 150)
    require(boss[:2] == [71, 3001], "自动挑战普通秘境条件")
    require((world(155), world(156)) == (12, 14), "源自动换装与任务条件变化")
    # 封神按天命和主线进度开放。第 6 关是 2-1，失败停止继承首领条件。
    return [["low", "自动分解低战力装备", 0, 0, 0, 0, 0],
            ["equip", "自动替换高战力装备", 155, 4, 0, 0, 0],
            ["boss", "自动挑战首领", 150, 0, 0, 0, 6],
            ["stop", "挑战失败后停止自动模式", 150, 0, 0, 0, 0],
            ["task", "自动完成任务", 156, 6, 0, 0, 0]]


def snapshot(resources):
    def read(name):
        with gzip.open(resources / f"OfflineConfig/{name}.bin") as f:
            return json.load(f)
    base = read("realm-base")["lib"]
    table = base["worldUpgrade"]
    index = next(c["s"] for c in table["key"] if c["k"] == "multipleDrop")
    costs = {}
    patch = read("realm-patch")["data"]
    for row in table["data"] + patch.get("worldUpgrade", []):
        costs.setdefault(row[index], row[0])
    return {"单次消耗": sorted([k, v] for k, v in costs.items()), "勾选条件": gates(resources, patch),
            "自动规则": [[1, 5, 20, base["tGlobalConfig"]["data"]["FirstRechargeEquipID"]]]}


def render(t):
    (_, count, limit, protected), = t["自动规则"]
    require(0 < count <= 5 and limit > 0 and all(type(k) is int and k > 0 for k in protected), "自动规则")
    lines = ["-- 由 gen_hero_auto.py 从 " + BOOK.name + " 导出，禁止手改。",
             f"return {{count={count},logSize={limit},",
             "protected={" + ",".join(f"[{k}]=true" for k in protected) + "},costs={"]
    costs = sorted(t["单次消耗"])
    require(costs[0] == [1, 1], "初始消耗")
    for cost, world in costs:
        require(cost >= 1 and world > 0, "消耗")
        lines.append(f"{{cost={cost},world={world}}},")
    lines.append("},gates={")
    require({row[0] for row in t["勾选条件"]} == OPTIONS, "自动选项不全")
    for key, name, feature, world, rift, floor, stage in t["勾选条件"]:
        require(name and feature >= 0 and world >= 0 and stage >= 0 and
                ((rift == 3001 and floor > 0) or (rift == floor == 0)), key)
        lines.append(f"{key}={{feature={feature},world={world},rift={rift},floor={floor},stage={stage}}},")
    return "\n".join(lines + ["}}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"protectedIds"}, {"option", "nameCN"}, snapshot, render)
