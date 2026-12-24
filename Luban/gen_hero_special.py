"""从源表关系生成职业符文、威能掉落和词条索引。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, MAIN_JOB, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-特殊奖励_HeroSpecial.xlsx"
OUTPUT = ROOT / "scripts/hero_special_config.lua"
SCHEMA = {"符文": "id profession variant quality itemQuality fragment hunter",
          "威能": "id profession slot quality base groups season hunter",
          "词条组": "id entries", "词条": "id effect", "版本": "file sha256"}
FILES = ["OfflineConfig/realm-base.bin", "OfflineConfig/realm-patch.bin"]


def runes(rows):
    items = {r[0]: r for r in rows("tItem") if r[2] == 6}
    fragments = {r[0]: r[1] for r in rows("itemFragment")}
    jobs = {}
    for r in rows("sKillModel"):
        if r[1] == 0:
            for skill in r[4]:
                for v in skill[3]:
                    require(v not in jobs, f"符文 {v} 重复关联")
                    jobs[v] = r[0]
    costs = {}
    maximum = {}
    for row in rows("skillVariantQualityUp"):
        v, q, pair = row[0], row[1], row[6]
        require((v, q) not in costs and pair[1] == 1 and items[pair[0]][4] == v, f"符文 {v}/{q} 消耗异常")
        costs[v, q] = pair[0]
        maximum[v] = max(q, maximum.get(v, 0))
    result = []
    for (v, q), item in costs.items():
        job = jobs[v]
        fragment = fragments[item] if q < maximum[v] else []
        hunter = 0
        if job in (2, 7):
            # OfflineDropCatalog.hunterRuneItem
            other = v + 8000 if job == 2 else v
            hunter = costs[other, q]
            require(jobs[other] == 7 and maximum[other] == maximum[v] and items[hunter][7] == items[item][7]
                    and (not fragment or fragments[hunter][1] == fragment[1]), f"职业符文 {item} 关系不匹配")
        result.append([item, job, v, q, items[item][7], fragment, hunter])
    return result


def powers(rows):
    data = {r[0]: r for r in rows("tGEquipPower")}
    result = []
    for key, r in data.items():
        # OfflinePower.resolveOfflinePowerDrop。同型缺对应项时原服务拒绝。
        seasonal = r[17] and 2000000 <= key < 2002000
        other = data.get(key + (2000 if seasonal else 200000))
        hunter = 0
        if (r[2] == 2 and (seasonal or 10000000 <= key < 10200000) and other and
                other[2] == 7 and r[3:6] == other[3:6] and r[17] == other[17]):
            hunter = other[0]
        result.append([key, *r[2:7], r[17], hunter])
    return result


def snapshot(resources):
    base, patch = [json.loads(gzip.decompress((resources / f).read_bytes()))[key]
                   for f, key in zip(FILES, ("lib", "data"))]

    def rows(name):
        return base[name]["data"] + patch.get(name, [])

    return {"符文": runes(rows), "威能": powers(rows),
            "词条组": [[r[0], r[1]] for r in rows("tGEquipPowerEntryGroup")],
            "词条": [[r[0], r[2][0]] for r in rows("tGEquipPowerEntry")],
            "版本": [[p, hashlib.sha256((resources / p).read_bytes()).hexdigest().upper()] for p in FILES]}


def render(tables):
    data = {}
    for sheet, name, count in [("符文", "runes", 432), ("威能", "powers", 1875),
                                ("词条组", "groups", 409), ("词条", "entries", 3022)]:
        data[name] = {row[0]: dict(zip(SCHEMA[sheet].split(), row, strict=True)) for row in tables[sheet]}
        require(len(data[name]) == count, sheet + " 行数变化")
    for row in data["runes"].values():
        if row["hunter"]:
            target = data["runes"][row["hunter"]]
            require(target["profession"] == 7 and target["quality"] == row["quality"]
                    and target["itemQuality"] == row["itemQuality"], f"符文 {row['id']}")
    for row in data["powers"].values():
        require(all(k in data["groups"] for k in row["groups"]), f"威能组引用 {row['id']}")
        require(all(len(v) == 3 and len(v[1]) == 8 and all(type(n) is int and n >= 0 for n in v[1])
                    for v in row["base"]), f"威能多项式 {row['id']}")
        if row["hunter"]:
            target = data["powers"][row["hunter"]]
            require(target["profession"] == 7 and all(row[k] == target[k] for k in
                    ("base", "season", "slot", "quality")), f"威能职业 {row['id']}")
    for row in data["groups"].values():
        require(all(k in data["entries"] and weight > 0 for k, weight in row["entries"]),
                f"威能词条组 {row['id']}")
    for row in data["entries"].values():
        e = row["effect"]
        require(len(e) >= 6 and e[0] > 0 and 0 <= e[5] <= 10000 and all(
            not v or len(v) == 2 and 0 <= v[0] <= v[1] for v in e[1:3]), f"威能词条 {row['id']}")
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES), "版本缺失")
    # 先验证全量跨职业关系，再保留当前职业从所有赛季可达的器灵、词条及符文。
    for name in ("runes", "powers"):
        data[name] = {k: v for k, v in data[name].items() if v["profession"] == MAIN_JOB}
        for row in data[name].values():
            del row["hunter"]
    groups = {k for row in data["powers"].values() for k in row["groups"]}
    data["groups"] = {k: data["groups"][k] for k in groups}
    entries = {k for row in data["groups"].values() for k, _ in row["entries"]}
    data["entries"] = {k: data["entries"][k] for k in entries}
    require(all(data.values()), "单机特殊掉落缺失")
    header = "-- 由 Luban/gen_hero_special.py 生成，禁止手改。\nreturn "
    index, outputs = {"versions": versions}, {}
    for name, values in data.items():
        pages = index[name] = []
        ids = sorted(values)
        for start in range(0, len(ids), 512):
            page = ids[start:start+512]
            module = f"hero_special_{name}_{len(pages)+1:02d}"
            pages.append(dict(first=page[0], last=page[-1], module=module))
            outputs[OUTPUT.with_name(module+".lua")] = header + to_lua({k: values[k] for k in page}) + "\n"
    outputs[OUTPUT] = header + to_lua(index) + "\n"
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, {"base", "groups", "entries", "effect", "fragment"},
             {"file", "sha256"}, snapshot, render)
