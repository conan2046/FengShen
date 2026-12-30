"""境界名称使用封神源表，属性、等级上限和任务顺序由 HeroOrigin 统一维护。"""
import gzip
import json
from gen_realtime_progression import read
from gen_hero_campaign import BOOK as CAMPAIGN, SCHEMA as STAGES
from hero_workbook import ROOT, generate, read_book, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-境界晋升_HeroRealm.xlsx"
OUTPUT = ROOT / "scripts/hero_realm_config.lua"
SCHEMA = {"境界": "id stage rank name", "晋升任务": "id title goal rewards"}


def snapshot(resources):
    base, patch = [json.loads(gzip.decompress((resources / f"OfflineConfig/realm-{part}.bin").read_bytes()))[field]
                   for part, field in (("base", "lib"), ("patch", "data"))]

    def rows(name):
        return {r[0]: r for r in base[name]["data"] + patch.get(name, [])}

    names = {v["realm"]: v["realmName"][:-2] for v in read()["growth"] if v["realmName"].endswith("一阶")}
    source = rows("tGTask")
    levels, tasks = [], []
    for key, row in sorted(rows("tGTitle").items()):
        stage, rank = row[1:3]
        name = names.get(stage)
        require(name, f"封神境界名缺失 {stage}")
        levels.append([key, stage, rank, name + (" " + "ⅠⅡⅢ"[rank-1] if key > 1 else "")])
        for task in row[7]:
            rule = source[task]
            require(rule[1] == 3 and len(rule[4]) == 1 and not rule[6], task)
            goal = rule[4][0]
            if goal[0] == 8:
                # 从第 35 阶开始逐阶增加，至第 44 阶恢复原上限。
                require(goal[1] in (100, 2000), "境界击杀条件")
                goal = [8, 1000 if goal[1] == 100 else min(20000, (key-34)*2000)]
            tasks.append([task, key, goal, rule[7]])
    return {"境界": levels, "晋升任务": tasks}


def render(tables):
    stages = read_book(CAMPAIGN, STAGES, {"rooms"}, {"power"})["关卡"]
    levels = {(chapter, sort-1): stage for stage, chapter, sort, *_ in stages}
    titles = {key: dict(stage=stage, rank=rank, name=name) for key, stage, rank, name in tables["境界"]}
    tasks = {}
    for key, title, goal, rewards in tables["晋升任务"]:
        kind, target, *extra = goal
        require(title in titles and kind in (2, 3, 5, 7, 8) and target > 0 and len(rewards) == 1, key)
        stage = 0
        if kind == 5:
            require(len(extra) == 2 and extra[1] == 0, key)
            stage, target = levels[target, extra[0]], 1
        else:
            require(extra == ([0] if kind == 7 else []), key)
        tasks[key] = dict(title=title, kind=kind, target=target, stage=stage, rewards=rewards)
    require(set(titles) == set(range(1, 53)) and len(tasks) == 156, "境界数量")
    for key in titles:
        require(sum(t["title"] == key for t in tasks.values()) == 3, key)
    return "-- 由 Luban/gen_hero_realm.py 生成，禁止手改。\nreturn " + to_lua(dict(titles=titles, tasks=tasks)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, {"goal", "rewards"}, {"name"}, snapshot, render)
