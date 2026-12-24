"""仅投影初始角色的数值来源，不导出账号、昵称、设备、服务器标识或协议原文。"""
import gzip
import hashlib
import json
import struct

from hero_workbook import ROOT, MAIN_JOB, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-初始角色_HeroOrigin.xlsx"
OUTPUT = ROOT / "scripts/hero_origin_config.lua"
SCHEMA = {"初始角色": "profession role level experience title power attributes items gear",
          "角色升级": "key role level exp atk hp power agl iq",
          "称号": "level cap attributes goals", "版本": "file sha256"}
FILES = ["OfflineConfig/" + n for n in ("character-seeds.json", "realm-base.bin", "realm-patch.bin")]


def fields(data):
    """OfflineProto 的无符号整数、双精度、字节段与 fixed32。重复字段按出现顺序保留。"""
    stream = iter(data)

    def varint(first):
        n = first & 127
        shift = 7
        while first & 128:
            require(shift < 70, "角色种子 varint 溢出")
            first = next(stream)
            n |= (first & 127) << shift
            shift += 7
        return n

    result = {}
    for first in stream:
        tag, wire = divmod(varint(first), 8)
        require(tag > 0 and wire in (0, 1, 2, 5), f"种子字段 {tag} wire={wire}")
        if wire == 0:
            value = varint(next(stream))
        else:
            size = varint(next(stream)) if wire == 2 else (8 if wire == 1 else 4)
            require(size <= len(data), f"种子字段 {tag} 长度越界")
            value = bytes(next(stream) for _ in range(size))
            if wire == 1:
                value = struct.unpack("<d", value)[0]
        result.setdefault(tag, []).append(value)
    return result


def one(data, key, default=None):
    values = data.get(key, [default])
    require(len(values) == 1 and values[0] is not None, f"种子字段 {key} 缺失或重复")
    return values[0]


def pairs(data, key, a, b):
    rows = [[one(v, a), one(v, b, 0)] for v in map(fields, data[key])]
    require(len({k for k, v in rows}) == len(rows), f"种子列表 {key} 编号重复")
    return rows


def snapshot(resources):
    paths = [resources / p for p in FILES]
    source = json.loads(paths[0].read_text(encoding="utf-8"))
    require(source["version"] == 1, "初始角色种子版本变化")
    base, patch = [json.loads(gzip.decompress(p.read_bytes()))[key]
                   for p, key in zip(paths[1:], ("lib", "data"))]

    def merged(name):
        return base[name]["data"] + patch.get(name, [])

    roles = {r[0]: r[5] for r in merged("professionInfo")}
    origin = []
    for key, info in source["professions"].items():
        sync, = [row for row in info["loginPushes"] if row[0] + 256 * row[1] == 10010]
        role = fields(one(fields(sync[2:]), 1))
        require(one(role, 8) == one(role, 87), f"职业 {key} 两个战力值不同")
        title = one(fields(info["queries"]["11028"][0][2:]), 1)
        gear = [[one(v, 2), one(v, 3), one(v, 4), one(v, 5, 0), pairs(v, 7, 1, 2)]
                for v in map(fields, role[11])]
        origin.append([int(key), roles[int(key)], one(role, 5), one(role, 6, 0), title, one(role, 8),
                       pairs(role, 9, 1, 2), pairs(role, 10, 2, 3), gear])
    upgrades = {(r[0], r[1]): r for r in merged("roleUpgrade")}
    return {"初始角色": origin, "角色升级": [[f"{a}/{b}", *row] for (a, b), row in upgrades.items()],
            "称号": [[r[0], r[5], r[6], r[7]] for r in merged("tGTitle")],
            "版本": [[name, hashlib.sha256(path.read_bytes()).hexdigest().upper()]
                   for name, path in zip(FILES, paths)]}


def render(tables):
    def index(sheet):
        return {r[0]: dict(zip(SCHEMA[sheet].split(), r, strict=True)) for r in tables[sheet]}

    origins, titles = index("初始角色"), index("称号")
    require(set(origins) == {2, 4, 7} and set(titles) == set(range(1, 53)), "职业或称号缺失")
    limits = {}
    for key, role, level, exp, *stats in tables["角色升级"]:
        require(key == f"{role}/{level}" and exp > 0 and not any(stats), f"升级行 {key} 存在未解析成长")
        limits.setdefault(role, {})[level] = exp
    require(set(limits) == {v["role"] for v in origins.values()}, "升级职业不一致")
    for row in titles.values():
        require(row["cap"] > 0 and all(len(v) == 5 and v[2:] == [0, 0, 0] for v in row["attributes"]),
                f"称号 {row['level']} 未支持的属性")
    for job, row in origins.items():
        require(set(limits[row["role"]]) == set(range(1, 3001)), f"职业 {job} 经验缺失")
        require(0 < row["level"] <= titles[row["title"]]["cap"] and row["experience"] >= 0,
                f"职业 {job} 初始进度无效")
        slots = set()
        for gear in row["gear"]:
            require(len(gear) == 5 and gear[1] not in slots, f"职业 {job} 初始装备重复")
            slots.add(gear[1])
        for entries in [row["items"], row["attributes"], *[g[4] for g in row["gear"]]]:
            require(entries and all(len(x) == 2 and all(type(n) is int and 0 <= n < 2**53 for n in x)
                                    for x in entries) and len(dict(entries)) == len(entries), f"职业 {job} 数据无效")
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES), "版本指纹缺失")
    seed = origins[MAIN_JOB]
    role = seed["role"]
    data = dict(origins={MAIN_JOB: seed}, titles=titles, versions=versions,
                limits={role: [limits[role][n] for n in sorted(limits[role])]})
    return "-- 由 Luban/gen_hero_origin.py 生成，禁止手改。\nreturn " + to_lua(data) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, {"attributes", "goals", "items", "gear"},
             {"key", "file", "sha256"}, snapshot, render)
