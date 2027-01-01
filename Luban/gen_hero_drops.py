"""全量校验 warFalling、tWarFallingContent，仅导出单机职业与公共候选。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, compact_rows, generate, read_book, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-掉落组_HeroDrops.xlsx"
OUTPUT = ROOT / "scripts/hero_drop_config.lua"
FALLING = "commonFixedFalling fixedFalling fixedFallingWizard fixedFallingDemonHunter"
RANDOM = "commonRandomFalling randomFalling randomFallingWizard randomFallingDemonHunter"
SCHEMA = {
    "掉落组": f"id probability fortuneProbability {FALLING} randomType {RANDOM} fallingContent "
              "repeatFalling fallCD showReward repeatFallingWizard fallCDWizard showRewardWizard",
    "掉落内容": f"id {FALLING} {RANDOM}",
    "版本": "file sha256",
}
ARRAYS = set(SCHEMA["掉落组"].split()) - set(
    "id probability fortuneProbability fallingContent fallCD fallCDWizard".split())
FILES = [f"OfflineConfig/{p}-{s}.bin" for p in ("drop", "realm") for s in ("base", "patch")]


def arena_stones(rows):
    """单机周榜补充天阙、绝巅和无相，逐条继承论剑的档位、数量与赛季。"""
    for row in rows:
        if 5201 <= row[0] <= 5206:
            fixed = row[3]
            stones = [v for v in fixed if v[1] == 400101]
            require(sorted(v[4] for v in stones) == [0, 1] and
                    not any(v[1] in (400100, 400102, 400103) for v in fixed),
                    f"擂台周奖神石来源变化 {row[0]}")
            row[3] = [item for v in fixed for item in
                      ([v, [v[0], 400102, *v[2:]], [v[0], 400103, *v[2:]], [v[0], 400100, *v[2:]]]
                       if v[1] == 400101 else [v])]
    return rows


def rift_mythic(rows):
    # 蚀梦 256 层起的独立加抽组。只补抽数，不改变组概率、候选和其他空抽数表。
    for row in rows:
        if 395001 <= row[0] <= 395011 and not row[7]:
            row[7] = [[1, 100]]
    return rows


def trial_gold(rows):
    # 两个试炼金箱池都不发放堕天翼及残羽包。其余奖项保留原始权重。
    for row in rows:
        if row[0] in (298, 302):
            for field in RANDOM.split():
                i = SCHEMA["掉落组"].split().index(field)
                row[i] = [v for v in row[i] if v[2] not in (620001, 620002)]
    return rows


def snapshot(resources):
    def read(index):
        with gzip.open(resources / FILES[index], "rt", encoding="utf-8") as f:
            return json.load(f)

    def merged(index, table, sheet):
        base = read(index)["lib"][table]
        require(base["type"] == "array" and [f["k"] for f in base["key"]] == SCHEMA[sheet].split(),
                f"{table} 结构变化")
        return list({r[0]: r for r in base["data"] + read(index + 1)["data"][table]}.values())

    return {"掉落组": trial_gold(rift_mythic(arena_stones(merged(0, "warFalling", "掉落组")))),
            "掉落内容": merged(2, "tWarFallingContent", "掉落内容"),
            "版本": [[p, hashlib.sha256((resources / p).read_bytes()).hexdigest().upper()] for p in FILES]}


def numeric_array(values):
    # 验证后仅含整数和数组，按紧凑 Lua 语法写出。预防非法数据、NaN、字符串进入源代码。
    if isinstance(values, list):
        return "{" + ",".join(numeric_array(v) for v in values) + "}"
    require(type(values) is int and abs(values) < 2**53, "掉落数组含无效数值")
    return to_lua(values)


def unavailable_rewards(rows, positions, excluded):
    """按单机玩法筛选，旧道具定义仍用于读档。只沿礼包的 content 追溯，不假设组号等于物品号。"""
    import gen_hero_gifts as gifts
    import gen_hero_resources as resources

    items = read_book(resources.BOOK, {"物品": resources.SCHEMA["物品"]}, set(), {"name", "nameCN"})["物品"]
    blocked = {
        140, 141, 168, 179,  # 矿洞、更名、仙盟次数
        178, 227, 308, 343, 429, 430, 445, 1907,  # 旧付费券、限时活动及回归礼
        7903, 7904,  # 灵宝没有凝星露兑换入口
        400221,  # 旧纪念外观
    }
    # 霓裳、旧羽翼和宠物皮肤。现版羽翼靠进阶切换，仙乘阁和仙师信物不属于这三类。
    blocked.update(i for i, _, kind, *_ in items if kind in (18, 24, 28) and i not in excluded)
    raw = read_book(gifts.BOOK, {"礼包": gifts.SCHEMA["礼包"]}, gifts.ARRAYS | {"Theme_mark"}, set())
    packs = [dict(zip(gifts.SCHEMA["礼包"].split(), row, strict=True)) for row in raw["礼包"]
             if row[1] in (3, 22) and row[0] not in excluded]
    groups = {r[0]: r for r in rows}
    fields = SCHEMA["掉落组"].split()
    cols = [(fields.index(k), pos) for k, pos in positions.items()]
    pools = {}
    for pack in packs:
        group = groups.get(pack["content"])
        if group and not group[12]:
            candidates = {v[pos] for col, pos in cols for v in group[col]} - excluded
            if candidates:
                pools[pack["id"]] = candidates
    while True:
        empty = {i for i, pool in pools.items() if i not in blocked and pool <= blocked}
        if not empty:
            break
        blocked.update(empty)
    for pack in packs:
        require(pack["guaranteeitem"] not in blocked and pack["reGuaranteeItem"] not in blocked,
                f"礼包 {pack['id']} 仍有无效保底")
    return blocked


def render(tables):
    extra = {r[0]: r for r in tables["掉落组"] if 395001 <= r[0] <= 395011}
    require(len(extra) == 11 and all(r[7] == [[1, 100]] and r[12] for r in extra.values()),
            "蚀梦额外神话铭印缺少单抽或候选组")
    from hero_single_job import GIFT_GROUPS, excluded_items
    excluded = excluded_items()
    # 仅这四列包含物品，位置分别为固定项第二列和随机项第三列。
    positions = {"commonFixedFalling": 1, "fixedFalling": 1,
                 "commonRandomFalling": 2, "randomFalling": 2}
    blocked = unavailable_rewards(tables["掉落组"], positions, excluded)
    removed = excluded | blocked
    retired = {}
    header = "-- 由 Luban/gen_hero_drops.py 从 " + BOOK.name + " 生成，禁止手改。\n"
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES), "版本表缺失")
    outputs, index = {}, {"versions": versions, "unavailable": dict.fromkeys(sorted(blocked), True)}
    for sheet, prefix, size in (("掉落组", "groups", 19058), ("掉落内容", "contents", 1972)):
        fields = SCHEMA[sheet].split()
        # 职业 2 使用公共列与无后缀列。单独保留原表的固定奖励校验条件，避免把
        # 只含其他职业候选的随机组误当成可直接发放的公共奖励。
        columns = [(i, key) for i, key in enumerate(fields) if not key.endswith(("Wizard", "DemonHunter"))]
        export = [key for _, key in columns]
        if prefix == "groups":
            export += ["hasJobFixed", "hasRandom"]
        rows = sorted(tables[sheet], key=lambda x: x[0])
        require(len(rows) == size, f"{sheet} 行数变化")
        pages = index[prefix] = []
        for start in range(0, size, 512):
            chunk = rows[start:start + 512]
            name = f"hero_drop_{prefix}_{len(pages) + 1:02d}"
            pages.append(dict(first=chunk[0][0], last=chunk[-1][0], module=name))
            arrays, lines = {}, []
            for row in chunk:
                require(row[0] > 0 and len(row) == len(fields), f"{sheet} {row[0]}")
                if prefix == "groups":
                    require(0 <= row[1] <= 10000 and min(row[2], row[12], row[14], row[17]) >= 0,
                            f"掉落概率或冷却无效 {row[0]}")
                filtered = {}
                for i, key in columns:
                    if key in positions:
                        pos = positions[key]
                        filtered[i] = [entry for entry in row[i] if entry[pos] not in removed]
                if not any(filtered.values()) and any(row[i] for i in filtered):
                    require(prefix == "groups" and not row[12] and not row[13], f"请复核空掉落池 {row[0]}")
                    retired[row[0]] = True
                    continue
                parts = [str(row[0])]
                for i, key in columns[1:]:
                    value = filtered.get(i, row[i])
                    if key in ARRAYS:
                        text = numeric_array(value)
                        token = f"a[{arrays.setdefault(text, len(arrays) + 1)}]"
                    else:
                        token = to_lua(value)
                    parts.append(token)
                if prefix == "groups":
                    require(not row[16] and not row[17], f"存在额外职业冷却或重复奖励 {row[0]}")
                    parts.extend(("1" if any(row[4:7]) else "0", "1" if any(row[8:12]) else "0"))
                lines.append(parts)
            outputs[OUTPUT.with_name(name + ".lua")] = (
                header + "---@type table[][]\nlocal a={\n" + ",\n".join(arrays) + "\n}\n"
                + "\n".join(compact_rows(export, lines, include_id=False)) + "\nreturn rows\n")
    require(set(GIFT_GROUPS.values()) <= retired.keys(), "已下架礼包新增可用奖励，请复核")
    index["retired"] = retired
    outputs[OUTPUT] = header + "return " + to_lua(index) + "\n"
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, ARRAYS, {"file", "sha256"}, snapshot, render)
