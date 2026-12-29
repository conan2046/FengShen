"""四卷任务独立于常驻图集奖。Excel 保留 Cocos 原任务 ID、条件参数与掉落组。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-绘卷任务_HeroScrollTasks.xlsx"
OUT = ROOT / "scripts/hero_scroll_tasks_config.lua"
SCHEMA = {"绘卷任务": "id volume activity series groupMission condition target packs reward"}
SIZES = (21, 25, 20, 15, 10, 5, 9)


def snapshot(folder):
    def read(part):
        return json.loads(gzip.decompress((folder / f"OfflineConfig/realm-{part}.bin").read_bytes()))

    base, patch = read("base")["lib"], read("patch")["data"]

    def table(name):
        fields = base[name]["key"]
        return {r[0]: {f["k"]: r[f["s"]] for f in fields}
                for r in base[name]["data"] + patch.get(name, [])}

    acts, tasks = table("cardPackDropAct"), table("tGTask")
    result = []
    for v in range(1, 5):
        act = acts[1000 + v]
        require(act["name"] == 179 and act["activityId"] == 1100 + v, "活动归属")
        for key in act["task"]:
            t = tasks[key]
            require(t["type"] == 59 and len(t["data"]) == len(t["rewardId"]) == 1, str(key))
            kind, n, arg = t["data"][0]
            if kind == 92:
                require(n == act["activityId"], "登录活动")
                series, target, packs = 1, arg, []
            elif kind == 178:
                series, target, packs = arg[0] % 1000 - 161, n, arg
            else:
                require(kind == 179 and arg == v, "主题卷")
                series, target, packs = 7, n, []
            result.append([key, v, act["activityId"], series, t["groupMission"],
                           kind, target, packs, t["rewardId"][0]])
    return {"绘卷任务": result}


def render(data):
    rows = data["绘卷任务"]
    require(len(rows) == len({r[0] for r in rows}) == 420, "任务数或重复 ID")
    out = ["-- 由 Luban/gen_hero_scroll_tasks.py 导出。按卷、任务组、目标递增排列。", "return {"]
    for v in range(1, 5):
        out.append(f"[{v}]={{")
        groups = set()
        for k, expected in enumerate(SIZES, 1):
            part = sorted((r for r in rows if r[1:4] == [v, 1100 + v, k]), key=lambda r: r[6])
            require(len(part) == len({r[6] for r in part}) == expected and part[0][6] > 0, "目标数量")
            if k in (1, 7):
                kind, packs = (92 if k == 1 else 179), []
                require([r[6] for r in part] == list(range(1, expected + 1)), "登录与收集目标")
            else:
                normal = 80900161 + (v - 1) * 1000 + k
                kind, packs = 178, [normal, normal + 6]
            group = part[0][4]
            require(group > 0 and group not in groups, "卷内重复分组")
            groups.add(group)
            require(all(r[4] == group and r[5] == kind and r[7] == packs and r[8] > 0
                        for r in part), "条件或奖励不一致")
            out.append("{packs={" + ",".join(map(str, packs)) + "},steps={")
            for row in part:
                key, target, reward = row[0], row[6], row[8]
                out.append(f"{{id={key},goal={target},reward={reward}}},")
            out.append("}},")
        out.append("},")
    return "\n".join(out + ["}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"packs"}, set(), snapshot, render)
