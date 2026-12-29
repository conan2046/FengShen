"""封神擂台。本服规则与机器人构筑，复用现有装备和掉落组。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-封神擂台_HeroArena.xlsx"
OUT = ROOT / "scripts/hero_arena_config.lua"
SCHEMA = {
    "规则": "id unlockTask quickTask quickDays ticket limit refreshItem refreshCost baseScore logLimit multiple seconds sweepTask sweepWins",
    "首件": "id kind target reward",
    "名次": "id daily weekly win lose rivals",
    "守擂池": "id team score job level title passives equipment skills attendant head",
}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin")) as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]

    def table(name):
        return {row[0]: row for row in [*base[name]["data"], *patch.get(name, [])]}

    g = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    feats, tasks = table("OpenFeat"), table("tGTask")
    gate, quick, sweep = feats[18], feats[184], feats[55]
    require(not gate[5] and not quick[5] and len(gate[4]) == 1 and
            [r[0] for r in quick[4]] == [23, 24] and gate[4][0][0] == 23, "擂台条件变化")
    require(not sweep[5] and len(sweep[4]) == 1 and sweep[4][0][0] == 23, "扫荡条件变化")
    task, chain = 1001, []
    while task in tasks and len(chain) < max(gate[4][0][1], quick[4][0][1], sweep[4][0][1]):
        require(task not in chain, "固定任务循环")
        chain.append(task)
        task = tasks[task][8]
    unlock, triple = chain[gate[4][0][1]-1], chain[quick[4][0][1]-1]
    first = tasks[tasks[unlock][8]]
    require(len(first[4]) == len(first[7]) == 1, "首件配置变化")
    cost = g["pvpRefreshRrice"]
    return {
        "规则": [[18, unlock, triple, quick[4][1][1], g["pvpTicketItemId"], g["pvpTicketLimit"],
                cost["itemID"], cost["count"], g["pvpBaseScore"], g["pvpFightLogLimit"],
                g["PvpQuickFight"], table("tPVPMap")[1][3],
                chain[sweep[4][0][1]-1], g["pvpWipeoutFightCount"]]],
        "首件": [[first[0], *first[4][0], first[7][0]]],
        "名次": sorted(table("tArena").values()),
        "守擂池": sorted([[r[0], r[2], r[3], *r[4], *r[5:9]] for r in table("tArenaRobot").values()]),
    }


def render(data):
    require(len(data["规则"]) == len(data["首件"]) == 1, "本服规则必须唯一")
    rule, first = data["规则"][0], data["首件"][0]
    require(rule[:2] == [18, 1051] and all(v > 0 for v in rule) and rule[4] != rule[6]
            and rule[10] == 3 and first[:3] == [1052, 27, 1] and first[3] > 0, "规则或任务异常")
    ranks = sorted(data["名次"])
    require(ranks and ranks[0][0] == 1, "缺少首档")
    result = ["-- 由 Luban/gen_hero_arena.py 导出，请改 R-封神擂台_HeroArena.xlsx。", "local config={"]
    for key, name, row in [("rule", "规则", rule), ("task", "首件", first)]:
        result.append(key + "={" + ",".join(f"{k}={v}" for k, v in zip(SCHEMA[name].split(), row, strict=True)) + "},")
    result.append("ranks={")
    for rank, daily, weekly, win, lose, rivals in ranks:
        require(min(rank, daily, weekly, win, lose) > 0 and len(rivals) == 5, f"名次 {rank}")
        result.append(f"{{rank={rank},daily={daily},weekly={weekly},win={win},lose={lose},slots={{")
        for i, (position, (high, low), gain, loss) in enumerate(rivals, 1):
            require(all(type(v) is int for v in (position, high, low, gain, loss))
                    and position == i and high >= low and gain >= 0 and loss >= 0, f"名次 {rank} 位置 {i}")
            result.append(f"{{high={high},low={low},gain={gain},loss={loss}}},")
        result.append("}},")
    result.append("}}")
    require(len(data["守擂池"]) >= 5, "守擂池不足")
    def check_vector(values):
        require(all(type(x) is int and x >= 0 for x in values), "机器人构筑错误")
    for uid, team, score, job, lv, title, pas, gear, skills, pet, head in sorted(data["守擂池"]):
        require(min(uid, team, lv, title) > 0 and score >= 0 and job == 2 and len(gear) == 12
                and len(skills) == 4 and all(len(s) == 3 for s in skills), "守擂池字段异常")
        for values in [pas, gear, pet, *skills]:
            check_vector(values)
    from hero_config_pack import package
    # 守擂池的首列只作索引，不改原行结构。入口与结算名次始终本地可查。
    fields = "_ team score job level title passives equipment skills attendant head"
    return package(OUT, "arena", "\n".join(result), [("bots", fields, sorted(data["守擂池"]))])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, {"rivals", "passives", "equipment", "skills", "attendant"}, set(), snapshot, render)
