"""提取共用进度和有保底的抽取结算所需字段，无商店、支付或渠道操作。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-进度结算_HeroProgress.xlsx"
OUTPUT = ROOT / "scripts/hero_progress_config.lua"
SCHEMA = {"进度": "id kind goal rewards",
          "周期": "activity feature pointItem",
          "保底": "id group gtType target limit guaranteed free ads max one continuous ten preview feature openDay tasks",
          "版本": "file sha256"}
FILES = ["OfflineConfig/realm-base.bin", "OfflineConfig/realm-patch.bin"]


def snapshot(resources):
    base, patch = [json.loads(gzip.decompress((resources / f).read_bytes()))[key]
                   for f, key in zip(FILES, ("lib", "data"))]

    def rows(key):
        return {r[0]: r for r in base[key]["data"] + patch.get(key, [])}

    activity = rows("activityTable")[11]
    require(activity[2] == 2 and activity[3] == 24 and activity[10] == 126, "activityTable 11")
    tasks = []
    for key, row in rows("tGTask").items():
        if row[1] in (2, 6):
            require(len(row[4]) == 1 and not row[6] and row[8] == row[11] == 0, f"tGTask {key}")
            goal = row[4][0]
            if goal[0] == 8:
                goal = [8, {20: 200, 50: 500}[goal[1]]]
            elif key == 6004:
                require(goal == [9, 20], "每日分解任务源条件已变化")
                goal = [9, 12]
            tasks.append([key, row[1], goal, row[7]])
    g = rows("alchemyGacha")[1]
    # 封神从活动第八天开放，主线领奖条数沿用 Cocos 功能 62。
    feature = rows("OpenFeat")[62]
    require(feature[4] == [[24, 10], [23, 36]] and not feature[5], "OpenFeat 62")
    open_day = 8
    return {"进度": tasks, "周期": [[activity[0], activity[3], activity[10]]],
            "保底": [[*g[:13], feature[0], open_day, feature[4][1][1]]],
            "版本": [[f, hashlib.sha256((resources / f).read_bytes()).hexdigest().upper()] for f in FILES]}


def render(tables):
    def single(sheet):
        require(len(tables[sheet]) == 1, sheet)
        return dict(zip(SCHEMA[sheet].split(), tables[sheet][0], strict=True))

    daily, draw = single("周期"), single("保底")
    require(draw["feature"] == 62 and draw["openDay"] > 0 and draw["tasks"] > 0, "丹炉祈珍开放条件")
    require(draw["gtType"] == 1 and draw["continuous"] == 10 and draw["limit"] > 0 and
            draw["group"] == draw["preview"] and min(draw["free"], draw["ads"]) >= 0 and
            draw["free"] + draw["ads"] <= draw["max"] and all(len(draw[k]) == 2 and min(draw[k]) > 0
            for k in ("one", "ten")), "alchemyGacha 1")
    goals = {}
    for key, kind, goal, rewards in tables["进度"]:
        require(kind in (2, 6) and len(rewards) == 1 and rewards[0] > 0, f"tGTask {key}")
        require(len(goal) >= 2 and all(type(n) is int and n >= 0 for n in goal), f"tGTask {key}")
        index = {6: 2, 10: 3}.get(goal[0], 1)
        require(index < len(goal) and goal[index] > 0, f"tGTask {key}")
        goals[key] = dict(kind=kind, goal=goal, target=goal[index], rewards=rewards)
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES) and len(goals) == 20, "进度缺失")
    return "-- 由 Luban/gen_hero_progress.py 生成，禁止手改。\nreturn " + to_lua(
        dict(goals=goals, draw=draw, daily=daily, versions=versions)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, {"goal", "rewards", "one", "ten"}, {"file", "sha256"}, snapshot, render)
