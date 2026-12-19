"""普通主线战利品。按关卡连续区间压缩，顺序与掉落表保持一致。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-主线战利品_HeroCampaignDrops.xlsx"
OUT = ROOT / "scripts/hero_campaign_drops_config.lua"
SCHEMA = {"关卡": "first last groups limits", "持有上限": "item cap"}


def snapshot(resources):
    def tables(name):
        with gzip.open(resources / f"OfflineConfig/{name}.bin") as f:
            return json.load(f)["lib"]
    levels = tables("war-config")["warLevel"]
    settings = tables("realm-base")["tGlobalConfig"]["data"]
    ix = {c["k"]: c["s"] for c in levels["key"]}
    result = []
    for i, row in enumerate(levels["data"], 1):
        fields = [row[ix[k]] for k in ("dropID", "dropLimit")]
        if result and result[-1][2:] == fields:
            result[-1][1] = i
        else:
            result.append([i, i, *fields])
    return {"关卡": result, "持有上限": [[settings["pvpTicketItemId"], settings["pvpTicketLimit"]]]}


def render(tables):
    (item, cap), = tables["持有上限"]
    require(item > 0 and cap >= 0, "挑战之证")
    lines = ["-- 由 gen_hero_campaign_drops.py 从 " + BOOK.name + " 导出，禁止手改。",
             f"return {{ticket={item},maxOwned={cap},ranges={{"]
    previous, unlocks = 0, {}
    for first, last, groups, limits in sorted(tables["关卡"]):
        require(first == previous + 1 and last >= first, first)
        previous = last
        require(len(groups) == len(set(groups)) and len(limits) == 2 * len(groups), first)
        require(all(type(n) is int and n > 0 for n in groups + limits), first)
        require(len(set(limits[::2])) == len(groups), first)
        for key in limits[::2]:
            unlocks.setdefault(key, first)
        gs = ",".join(map(str, groups))
        ls = ",".join(f"[{k}]={v}" for k, v in zip(limits[::2], limits[1::2]))
        lines.append(f"{{last={last},groups={{{gs}}},limits={{{ls}}}}},")
    lines.append("},items={" + ",".join(f"{{id={k},stage={v}}}" for k,v in unlocks.items()) + "}}")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"groups", "limits"}, set(), snapshot, render)
