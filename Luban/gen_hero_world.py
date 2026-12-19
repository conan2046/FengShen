"""世界等级展示概率与加速道具。实际抽取、消耗和升级时间沿用主线装备表。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-世界等级_HeroWorld.xlsx"
OUTPUT = ROOT / "scripts/hero_world_config.lua"
SCHEMA = {"展示":"level dropProbability", "加速":"itemId seconds"}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf8") as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    data = base["worldUpgrade"]
    idx = {c["k"]: c["s"] for c in data["key"]}
    rows = {r[idx["level"]]:r[idx["dropProbability"]] for r in data["data"] + patch.get("worldUpgrade", [])}
    cfg = base["tGlobalConfig"]["data"]
    return {"展示":[[i,rows[i]] for i in sorted(rows)],
            "加速":[[int(cfg["WorldSpeedUpItemId"]),int(cfg["WorldSpeedUpTime"])]]}


def render(tables):
    (item, seconds), = tables["加速"]
    require(item > 0 and seconds > 0, "加速配置错误")
    rows = tables["展示"]
    require([i for i,_ in rows] == list(range(1,101)), "世界等级不完整")
    lines = ["-- 由 gen_hero_world.py 从 "+BOOK.name+" 导出，禁止手改。",
             f"return {{itemId={item},seconds={seconds},rows={{"]
    for level, probs in rows:
        require(0 <= probs[0] < len(probs)-1 <= 105 and all(0 <= p <= 10000 for p in probs[1:]), level)
        lines.append(f"[{level}]={{"+",".join(map(str,probs))+"},")
    return "\n".join(lines+["}}",""])


if __name__ == "__main__":
    generate(BOOK,OUTPUT,SCHEMA,{"dropProbability"},set(),snapshot,render)
