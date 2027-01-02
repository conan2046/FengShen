"""主线战斗侧表。掉落、首次通关和角色基础属性沿用各自的工作簿。"""
import gzip
import json
from collections import defaultdict
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-主线敌方战斗_HeroCampaignCombat.xlsx"
OUT = ROOT / "scripts/hero_campaign_combat_config.lua"
SCHEMA = {
    "房间": "stage child boss rooms",
    "怪组": "id spawns",
    "角色": "id type mass ignore skills",
    "技能": "id cd start reach frames",
    "效果": "id hitBack damages",
    "被动": "id buff attrs protection state triggers",
    "规则": "id minMassPercent",
}
ARRAYS = {"rooms", "spawns", "skills", "frames", "hitBack", "damages", "attrs", "protection", "state", "triggers"}


def snapshot(resources):
    def read(file):
        with gzip.open(resources / "OfflineConfig" / (file + ".bin")) as src:
            return json.load(src)
    base = read("realm-base")["lib"]
    patch = read("realm-patch")["data"]
    war = read("war-config")["lib"]

    def rows(key):
        t = war[key] if key in war else base[key]
        for r in t["data"] + patch.get(key, []):
            yield {c["k"]: r[c["s"]] for c in t["key"]}

    def index(key):
        return {r["id"]: r for r in rows(key)}

    children = defaultdict(list)
    for r in rows("warLevelChild"):
        children[r["id"]].append(r)
    stages, groups, passives = [], set(), set()
    for i, level in enumerate(rows("warLevel"), 1):
        child, boss = level["child"], level["bossLevel"]
        require(len(children[boss]) == 1 and children[child], i)
        seq = []
        for r in children[child] + children[boss]:
            require(not r["rageTime"], i)
            pools = [[], [], []]
            for t in r["template"]:
                kind = t[0]
                if kind == 8:  # 单机事件仍按同房普通怪承接
                    continue
                require(kind in (0, 1, 6), t)
                pool = [t[2]] if kind == 6 else t[2]
                at = 2 if kind == 6 else kind
                require(t[1] > 0, t)
                pools[at].append([t[1],pool])
                groups.update(pool)
            for cond in r["initPass"]:
                require(cond[0] == 2 and cond[2] == -1, cond)
                passives.update(cond[3])
            # 大数存数组 JSON，避免 Excel 单元格 15 位有效数字上限。按 JS 浮点读取。
            scales = [float(r[k]) for k in ("atkScale", "defScale", "hpScale")]
            seq.append([*scales, r["warTime"], *pools, r["initAtrs"], r["initPass"]])
        stages.append([i, child, boss, seq])

    # 前七关按原出生点分队。不能用列表序号推断位置，10001 只有 1、3 号点。
    opening_groups = {gid for stage in stages[:7] for room in stage[3][:-1]
                      for _, ids in room[4] + room[5] for gid in ids}
    group_rows, roles = [], set()
    for r in rows("warMonsterGroup"):
        if r["id"] not in groups:
            continue
        spawns = []
        for kind, pos, amount, choices in r["list"]:
            require(kind == 0 and len(choices) % 3 == 0, r)
            pool = [[rid, weight] for rid, weight in zip(choices[::3], choices[2::3])]
            spawns.append([*amount, pool])
            if r["id"] in opening_groups:
                require(len(pos) == 1 and pos[0] in (1, 2, 3), r)
                spawns[-1].append(pos[0])
            roles.update(choices[::3])
        group_rows.append([r["id"], spawns])
    require(len(group_rows) == len(groups), "怪组存在多条分支")
    roles.add(next(r["role"] for r in rows("professionInfo") if r["id"] == 2))
    entities, skills = [], set()
    for r in rows("role"):
        if r["id"] not in roles:
            continue
        ids = [x[0] for x in r["skill"]] if r["type"] in (1, 2, 3, 4) else []
        entities.append([r["id"], r["type"], r["mass"], r["ignoreHitBack"], ids])
        skills.update(ids)
    require(len(entities) == len(roles), "角色缺失")
    fx, bullets, actions = map(index, ("gSkillEffect", "gBullet", "gSkillAction"))
    used = {i for i, r in fx.items() if r["hitBack"][0]}
    moves = []
    for r in rows("gSkill"):
        if r["id"] not in skills:
            continue
        frames = []
        for act in r["actionList"]:
            motion = actions[act[2]]
            hits = []
            for node in motion["time"]:
                tag, ref = node[3][:2]
                ids = [ref] if tag == 0 else bullets[ref]["effectHit"] if tag == 1 and ref in bullets else []
                for eid in ids:
                    if eid in fx:
                        used.add(eid)
                        hits.append([node[0], eid])
            frames.append([act[0], motion["timeSkill"], hits])
        moves.append([r["id"], r["cd"], r["cdStart"], r["range"][1], frames])
    buffs, passive = index("gSkillBuff"), index("gPassSkill")
    init = []
    for pid in sorted(passives):
        bid, = passive[pid]["buff"]
        r = buffs[bid]
        for trigger in r["trigger"]:
            if trigger[0] == 1:
                used.update(trigger[2])
        init.append([pid, bid, r["atr"], r["hpProtection"], r["state"], r["trigger"]])
    effects = []
    for eid in sorted(used):
        r = fx[eid]
        dmg = [[e[0], e[2], e[3]] for e in r["effect"] if e[0] in (3, 5)]
        effects.append([eid, r["hitBack"], dmg])
    return {"房间": stages, "怪组": group_rows, "角色": entities, "技能": moves,
            "效果": effects, "被动": init, "规则": [[1, war["warConfig"]["data"]["skillMoveMaxDel"]]]}


def lua(v):
    if isinstance(v, list):
        return "{" + ",".join(map(lua, v)) + "}"
    if isinstance(v, float) and v.is_integer() and abs(v) < 1e15:
        return str(int(v))
    return json.dumps(v, ensure_ascii=False)


def render(t):
    header = "-- 由 gen_hero_campaign_combat.py 从 " + BOOK.name + " 导出。\nreturn {\n"
    cfg = [header]
    for tab, key in zip(list(SCHEMA)[1:], ("groups", "roles", "skills", "effects", "passives", "rules")):
        cfg.append(key + "={")
        for rid, *values in sorted(t[tab]):
            fields = [k+"="+lua(v) for k,v in zip(SCHEMA[tab].split()[1:], values, strict=True)]
            cfg.append(f"[{rid}]={{" + ",".join(fields) + "},")
        cfg.append("},")
    cfg.append("pages={")
    pages, outputs = defaultdict(list), {}
    groups = {r[0] for r in t["怪组"]}
    for n, (stage, child, boss, seq) in enumerate(sorted(t["房间"]), 1):
        require(stage == n and len(seq) >= 2 and child != boss, stage)
        for j, room in enumerate(seq, 1):
            require(len(room) == 9 and min(room[:3]) > 0, stage)
            final = j == len(seq)
            require(room[3] == (45 if final else 0) and bool(room[6]) == final, stage)
            ids = [k for w, pool in room[4]+room[5]+room[6] for k in pool]
            require(ids and set(ids) <= groups, stage)
        pages[(n-1)//256+1].append(f"[{stage}]="+lua(seq)+",")
    for p, lines in pages.items():
        name = f"hero_campaign_combat_{p:02d}"
        first = (p-1)*256+1
        cfg.append(f'{{first={first},last={first+len(lines)-1},module="{name}"}},')
        outputs[OUT.with_name(name+".lua")] = header + "\n".join(lines) + "\n}\n"
    outputs[OUT] = "\n".join(cfg) + "\n}}\n"
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, set(), snapshot, render)
