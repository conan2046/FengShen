"""常规任务保持原序号。教学任务按前置源 ID 接续，独立于旧档游标。"""
import gzip
import json
from hero_workbook import ROOT, generate, require, read_book
import gen_hero_campaign as campaign

BOOK = ROOT / "Luban/Datas/func/R-主线任务_HeroMainTask.xlsx"
OUT = ROOT / "scripts/hero_main_task_config.lua"
SCHEMA = {"主线任务": "order sourceId kind target rewardGroup autoTask",
          "教学任务": "sourceId afterId kind target quality rewardGroup autoTask guideId"}
KINDS = {2, 5, 7, 8, 9}
LESSONS = {1008: 1, 1016: 4, 1030: 11, 1052: 27, 1057: 17,
           1666: 17, 1667: 18, 1668: 12, 1669: 13, 1670: 14, 1671: 15}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / f"OfflineConfig/{name}.bin") as f:
            return json.load(f)
    data = read("realm-base")["lib"]["tGTask"]["data"] + read("realm-patch")["data"]["tGTask"]
    tasks = {r[0]: r for r in data if isinstance(r, list)}
    stages = read_book(campaign.BOOK, campaign.SCHEMA, {"rooms"}, {"power"})["关卡"]
    mapping = {(r[1], r[2]-1): r[0] for r in stages}
    key, previous, seen, rows, lessons = 1001, 0, set(), [], []
    cleared = 0
    while key:
        require(key not in seen and tasks[key][1] == 0, f"主线链断裂 {key}")
        seen.add(key)
        r = tasks[key]
        after, previous, key = previous, key, r[8]
        goal, = r[4]
        kind = goal[0]
        if r[0] in LESSONS:
            # 现版羽翼由 1061 解锁。其余教学任务沿用原 nextMission 顺序。
            if r[0] == 1057:
                after = 1061
            reward, = r[7]
            lessons.append([r[0], after, kind, goal[-1], goal[1] if kind == 11 else 0,
                            reward, r[14], r[10]])
            continue
        if kind not in KINDS:
            continue
        target = mapping[tuple(goal[1:3])] if kind == 5 else goal[1]
        # 按链上的通关节点划分新手期，重刷或超前推关不改变已接任务。
        if kind == 5:
            cleared = target
        elif kind == 8 and cleared >= 7:
            target = {5: 48, 10: 96, 35: 336}[target]
        elif kind == 9:
            # 按单倍征战可分解的件数折算，扩编怪不增加装备掉落。
            target = {5: 1, 10: 2, 30: 6}[target]
        # 任务串行累计。60 关起每组可能有七条增量任务，89 关起常规三次击杀。
        # 按整组占用的战斗时间定量，留出掉落波动、领取和切房时间。
        if cleared >= 59 and kind in (7, 8, 9):
            if cleared < 88:
                target = {7: 16, 8: target // 2, 9: 1}[kind]
            else:
                target = {7: 8, 8: 24, 9: 1}[kind]
        reward, = r[7]
        rows.append([len(rows)+1, r[0], kind, target, reward, r[14]])
    require(seen == {r[1] for r in rows} | set(LESSONS) | {1062, 1206, 1207, 1238},
            "主线链中有未处理的任务")
    return {"主线任务": rows, "教学任务": lessons}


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
    index.append("lessons={")
    links = {}
    for key, after, kind, target, quality, reward, auto, guide in tables["教学任务"]:
        require(LESSONS.get(key) == kind and key not in seen and after in seen and after not in links,
                f"教学任务前置或类型错误 {key}")
        require(target > 0 and reward > 0 and guide > 0 and auto in (0, 1)
                and (quality > 0 if kind == 11 else quality == 0), f"教学任务配置错误 {key}")
        links[after] = key
        seen.add(key)
        index.append(f"[{key}]={{{key},{kind},{target},{reward},{auto},after={after},guide={guide},quality={quality}}},")
    require(set(links.values()) == set(LESSONS) and links.get(1061) == 1057, "教学任务缺失或羽翼未开放")
    files[OUT] = head+"\n".join(index)+"\n},\n}\n"
    return files


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), set(), snapshot, render)

