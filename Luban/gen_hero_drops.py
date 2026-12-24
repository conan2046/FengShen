"""warFalling、tWarFallingContent 完整列，保持职业、顺序、空数组与重复候选。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, compact_rows, generate, require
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


def snapshot(resources):
    def read(index):
        with gzip.open(resources / FILES[index], "rt", encoding="utf-8") as f:
            return json.load(f)

    def merged(index, table, sheet):
        base = read(index)["lib"][table]
        require(base["type"] == "array" and [f["k"] for f in base["key"]] == SCHEMA[sheet].split(),
                f"{table} 结构变化")
        return list({r[0]: r for r in base["data"] + read(index + 1)["data"][table]}.values())

    return {"掉落组": merged(0, "warFalling", "掉落组"),
            "掉落内容": merged(2, "tWarFallingContent", "掉落内容"),
            "版本": [[p, hashlib.sha256((resources / p).read_bytes()).hexdigest().upper()] for p in FILES]}


def numeric_array(values):
    # 验证后仅含整数和数组，按紧凑 Lua 语法写出。预防非法数据、NaN、字符串进入源代码。
    if isinstance(values, list):
        return "{" + ",".join(numeric_array(v) for v in values) + "}"
    require(type(values) is int and abs(values) < 2**53, "掉落数组含无效数值")
    return to_lua(values)


def render(tables):
    header = "-- 由 Luban/gen_hero_drops.py 从 " + BOOK.name + " 生成，禁止手改。\n"
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES), "版本表缺失")
    outputs, index = {}, {"versions": versions}
    for sheet, prefix, size in (("掉落组", "groups", 19058), ("掉落内容", "contents", 1972)):
        fields = SCHEMA[sheet].split()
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
                parts = [str(row[0])]
                for key, value in zip(fields[1:], row[1:], strict=True):
                    if key in ARRAYS:
                        text = numeric_array(value)
                        token = f"a[{arrays.setdefault(text, len(arrays) + 1)}]"
                    else:
                        token = to_lua(value)
                    parts.append(token)
                lines.append(parts)
            outputs[OUTPUT.with_name(name + ".lua")] = (
                header + "---@type table[][]\nlocal a={\n" + ",\n".join(arrays) + "\n}\n"
                + "\n".join(compact_rows(fields, lines, include_id=False)) + "\nreturn rows\n")
    outputs[OUTPUT] = header + "return " + to_lua(index) + "\n"
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, ARRAYS, {"file", "sha256"}, snapshot, render)
