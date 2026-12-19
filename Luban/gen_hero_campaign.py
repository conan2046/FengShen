"""主线房间顺序和独立首领房。首通奖励继续由 HeroGear 唯一管理。"""
import gzip
import json
from collections import defaultdict
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-主线房间_HeroCampaign.xlsx"
OUT = ROOT / "scripts/hero_campaign_config.lua"
SCHEMA = {"关卡": "stage chapter sort child bossRoom bossGroup power rooms"}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/war-config.bin") as f:
        lib = json.load(f)["lib"]
    def rows(key):
        cols = {c["k"]: c["s"] for c in lib[key]["key"]}
        for row in lib[key]["data"]:
            yield {k: row[i] for k, i in cols.items()}
    rooms = defaultdict(list)
    for r in rows("warLevelChild"):
        rooms[r["id"]].append(r)
    data = []
    for stage, row in enumerate(rows("warLevel"), 1):
        boss, = rooms[row["bossLevel"]]
        template, = boss["template"]
        require(template[0] == 6 and row["firstReward"], f"第{stage}关首领配置")
        weights = []
        for room in rooms[row["child"]]:
            require(all(t[0] in (0, 1, 8) for t in room["template"]), stage)
            weights.append([sum(t[1] for t in room["template"] if t[0] == kind) for kind in (0, 1, 8)])
        data.append([stage, row["id"], row["sort"], row["child"], row["bossLevel"],
                     template[2], str(boss["bossFight"]), weights])
    return {"关卡": data}


def render(tables):
    rows = sorted(tables["关卡"])
    require(rows, "主线为空")
    patterns, pages = {}, {}
    for n, (stage, chapter, sort, child, boss, group, power, rooms) in enumerate(rows, 1):
        require(n == stage and boss > 0 and group > 0 and child != boss and power.isdecimal(), stage)
        require(rooms and all(len(w) == 3 and all(type(v) is int and v >= 0 for v in w)
                              and w[0] + w[1] > 0 for w in rooms), stage)
        pattern = tuple(map(tuple, rooms))
        pid = patterns.setdefault(pattern, len(patterns) + 1)
        page = pages.setdefault((stage - 1) // 512 + 1, [])
        page.append(f'[{stage}]={{chapter={chapter},sort={sort},pattern={pid},boss={boss},group={group},power="{power}"}},')
    header = "-- 由 gen_hero_campaign.py 从 " + BOOK.name + " 导出，禁止手改。\nreturn {\n"
    lines = ["patterns={"]
    for key in patterns:
        lines.append("{" + ",".join("{%d,%d,%d}" % w for w in key) + "},")
    lines.append("},pages={")
    files = {}
    for p, page in pages.items():
        name = f"hero_campaign_stages_{p:02d}"
        lines.append(f'{{first={(p-1)*512+1},last={min(p*512,len(rows))},module="{name}"}},')
        files[OUT.with_name(name + ".lua")] = header + "\n".join(page) + "\n}\n"
    files[OUT] = header + "\n".join(lines) + "\n}}\n"
    return files


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"rooms"}, {"power"}, snapshot, render)
