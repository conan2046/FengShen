"""主线装备。首次只读导入，后续从 Excel 生成，掉落候选复用 HeroDrops。"""
import gzip
import json
from hero_workbook import ROOT, MAIN_JOB, generate, require
from gen_hero_art import SLOTS

BOOK = ROOT / "Luban/Datas/func/R-主线装备_HeroGear.xlsx"
OUTPUT = ROOT / "scripts/hero_gear_config.lua"
SCHEMA = {
    "初始": "world",
    "世界": "level dropId time cost",
    "怪物": "id type",
    "装备": "id type quality wearLevel baseAttribute mainAttribute professions",
    "属性": "id attributeNum attribute levelInterval legendAttribute",
    "首通": "index chapter sort firstReward",
}
ARRAYS = set("dropId cost professions attributeNum attribute levelInterval legendAttribute firstReward".split())


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf8") as f:
            return json.load(f)

    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    def table(key, name):
        data = base[name]
        idx = {c["k"]: c["s"] for c in data["key"]}
        result = {}
        for row in data["data"] + patch.get(name, []):
            values = [row[idx[k]] for k in SCHEMA[key].split()]
            result[values[0]] = values
        return result

    worlds = table("世界", "worldUpgrade")
    roles = table("怪物", "role")
    equipment = table("装备", "equipConfig")
    attrs = table("属性", "equipAttribute")
    cfg = base["tGlobalConfig"]["data"]
    ids = {r["equipId"] for r in cfg["initialEquipment"]}
    drops = read("drop-base")["lib"]["warFalling"]
    fields = {c["k"]: c["s"] for c in drops["key"]}
    groups = {r[fields["id"]]: r for r in drops["data"] + read("drop-patch")["data"].get("warFalling", [])}
    for _, mappings, *_ in worlds.values():
        for _, group_ids in mappings:
            for gid in group_ids:
                for job, suffix in [(2, ""), (4, "Wizard"), (7, "DemonHunter")]:
                    for entry in groups[gid][fields["randomFalling" + suffix]]:
                        kind, weight, item, amount, offsets, *other = entry
                        require(kind == 4 and weight > 0 and amount == 1 and offsets and not any(other), gid)
                        # 职业 7 的主线候选引用职业 2 的配置，职业筛选以掉落组为准。
                        require(job in equipment[item][-1] or (job == 7 and equipment[item][-1] == [2]), item)
                        ids.add(item)
    used = {v for k in ids for v in equipment[k][4:6]}
    war = read("war-config")["lib"]["warLevel"]
    rewards = [[i, r[0], r[1], r[next(c["s"] for c in war["key"] if c["k"] == "firstReward")]]
               for i, r in enumerate(war["data"], 1)]
    return {"初始": [[cfg["initWorldLevel"]]], "世界": list(worlds.values()),
            "怪物": [r for r in roles.values() if r[1] in (1, 2, 3)],
            "装备": [equipment[i] for i in sorted(ids)], "属性": [attrs[i] for i in sorted(used)],
            "首通": rewards}


def render(tables):
    def array(v):
        if isinstance(v, list):
            return "{" + ",".join(map(array, v)) + "}"
        require(type(v) is int, v)
        return str(v)

    header = "-- 由 gen_hero_gear.py 从 " + BOOK.name + " 导出，禁止手改。\nreturn {\n"
    files = {}
    start, = tables["初始"]
    lines = ["initial=" + str(start[0]) + ",", "worlds={"]
    require(sorted(r[0] for r in tables["世界"]) == list(range(1, 101)) and start == [1], "世界范围")
    for level, mappings, time, cost in sorted(tables["世界"]):
        require(sorted(k for k, _ in mappings) == [1, 2, 3] and all(ids for _, ids in mappings), level)
        groups = ",".join(f"[{kind}]={array(ids)}" for kind, ids in mappings)
        lines.append(f"[{level}]={{groups={{{groups}}},time={time},cost={array(cost)}}},")
    lines.append("},monsters={")
    for mid, kind in sorted(tables["怪物"]):
        require(mid > 0 and kind in (1, 2, 3), mid)
        lines.append(f"[{mid}]={kind},")
    lines.append("},attributes={")
    # 按职业外键筛选，不按武器名或掉落组后缀删除。职业 7 也会引用主线装备。
    gear = [row for row in tables["装备"] if MAIN_JOB in row[-1]]
    require(len(gear) == 1345, "单机主线装备覆盖数变化")
    used = {gid for row in gear for gid in row[4:6]}
    groups = set()
    for gid, counts, attrs, scales, legend in sorted(tables["属性"]):
        require(not any(legend) and counts and len(counts) % 2 == 0 and
                all(0 <= n <= len(attrs) for n in counts[::2]) and min(counts[1::2]) > 0, gid)
        require(len(set(r[0] for r in attrs)) == len(attrs), gid)
        for key, weight, coeff, variation in attrs:
            require(key > 0 and weight > 0 and len(coeff) == 4 and variation >= 0, gid)
            require(sum(abs(n)*3001**(3-j) for j,n in enumerate(coeff)) < 2**63, gid)
        for _, levels, factors in scales:
            require(len(levels) == len(factors) and levels == sorted(levels) and
                    all(0 <= n <= 10**9 for n in factors), gid)
        groups.add(gid)
        if gid not in used:
            continue
        lines.append(f"[{gid}]={{counts={array(counts)},rows={array(attrs)},scales={array(scales)}}},")
    lines.append("},pages={")
    for name, key in [("装备", "items"), ("首通", "stages")]:
        rows = sorted(gear if key == "items" else tables[name])
        if key == "stages":
            lines.append("},stages={")
        for offset in range(0, len(rows), 512):
            part = rows[offset:offset+512]
            module = f"hero_gear_{key}_{offset//512+1:02}"
            body = []
            for index, row in enumerate(part, offset+1):
                if key == "items":
                    cid, slot, quality, level, base, main, jobs = row
                    require(0 < slot < len(SLOTS) and 0 <= quality <= 104 and level == 1 and
                            base in groups and main in groups and jobs, cid)
                    body.append(f'[{cid}]={{slot="{SLOTS[slot]}",quality={quality},base={base},main={main},jobs={array(jobs)}}},')
                else:
                    idx, chapter, sort, first = row
                    require(idx == index and chapter > 0 and sort > 0 and first, idx)
                    body.append(f"[{idx}]={{chapter={chapter},sort={sort},first={array(first)}}},")
            files[OUTPUT.with_name(module+".lua")] = header + "\n".join(body) + "\n}\n"
            lines.append(f'{{first={part[0][0]},last={part[-1][0]},module="{module}"}},')
    files[OUTPUT] = header + "\n".join(lines) + "\n}}\n"
    # 从同一首通表反向索引。连续关卡合并，物品途径不必加载所有关卡分片。
    sources = {}
    for stage, _, _, rewards in sorted(tables["首通"]):
        for group in set(rewards):
            spans = sources.setdefault(group, [])
            if spans and spans[-1] == stage - 1:
                spans[-1] = stage
            else:
                spans.extend([stage, stage])
    entries = [f"[{group}]={array(spans)}," for group,spans in sorted(sources.items())]
    files[OUTPUT.with_name("hero_gear_sources.lua")] = header + "\n".join(entries) + "\n}\n"
    return files


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, ARRAYS, set(), snapshot, render)

