"""导入即时主线可执行的五类任务，保留原任务编号、逐条自动标记及掉落组。"""
import gzip
import json
from hero_workbook import ROOT, generate, require, read_book
import gen_hero_campaign as campaign

BOOK = ROOT / "Luban/Datas/func/R-主线任务_HeroMainTask.xlsx"
OUT = ROOT / "scripts/hero_main_task_config.lua"
SCHEMA = {"主线任务": "order sourceId kind target rewardGroup autoTask"}
KINDS = {2, 5, 7, 8, 9}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / f"OfflineConfig/{name}.bin") as f:
            return json.load(f)
    data = read("realm-base")["lib"]["tGTask"]["data"] + read("realm-patch")["data"]["tGTask"]
    tasks = {r[0]: r for r in data if isinstance(r, list)}
    stages = read_book(campaign.BOOK, campaign.SCHEMA, {"rooms"}, {"power"})["关卡"]
    mapping = {(r[1], r[2]-1): r[0] for r in stages}
    key, seen, rows = 1001, set(), []
    while key:
        require(key not in seen and tasks[key][1] == 0, f"主线链断裂 {key}")
        seen.add(key)
        r = tasks[key]
        key = r[8]
        goal, = r[4]
        kind = goal[0]
        if kind not in KINDS:
            continue
        target = mapping[tuple(goal[1:3])] if kind == 5 else goal[1]
        reward, = r[7]
        rows.append([len(rows)+1, r[0], kind, target, reward, r[14]])
    return {"主线任务": rows}


def render(tables):
    rows = sorted(tables["主线任务"])
    pages, seen, files = {}, set(), {}
    require(rows, "主线任务为空")
    for n, (index, key, kind, target, reward, auto) in enumerate(rows, 1):
        require(index == n and key not in seen and kind in KINDS, f"任务顺序或类型错误 {key}")
        require(target > 0 and reward > 0 and auto in (0, 1), f"任务条件错误 {key}")
        seen.add(key)
        pages.setdefault((n-1)//1024+1, []).append(f"[{n}]={{{key},{kind},{target},{reward},{auto}}},")
    head = "-- 由 gen_hero_main_task.py 从 " + BOOK.name + " 导出，禁止手改。\nreturn {\n"
    index = []
    for part, lines in pages.items():
        module = f"hero_main_task_rows_{part:02d}"
        index.append(f'{{first={(part-1)*1024+1},last={min(part*1024,len(rows))},module="{module}"}},')
        files[OUT.with_name(module+".lua")] = head+"\n".join(lines)+"\n}\n"
    files[OUT] = head+"\n".join(index)+"\n}\n"
    return files


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), set(), snapshot, render)

