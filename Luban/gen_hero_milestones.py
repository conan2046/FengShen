"""永久功课。用主线房间表映射章关，奖励只引用 HeroDrops 固定组。"""
import gzip
import json
from openpyxl import load_workbook
from hero_workbook import ROOT, generate, require
from gen_hero_campaign import BOOK as CAMPAIGN
from gen_hero_drops import BOOK as DROPS

BOOK = ROOT / "Luban/Datas/func/R-封神之路与秘境挑战_HeroMilestones.xlsx"
OUT = ROOT / "scripts/hero_milestones_config.lua"
SCHEMA = {"封神之路": "id chapter sort rewardId", "秘境挑战": "id adventureId floor rewardId"}


def snapshot(resources):
    def read(part):
        with gzip.open(resources / f"OfflineConfig/realm-{part}.bin") as f:
            return json.load(f)
    tasks = read("base")["lib"]["tGTask"]["data"]
    tasks.extend(read("patch")["data"].get("tGTask", []))
    out = {name: [] for name in SCHEMA}
    for key, row in sorted({row[0]: row for row in tasks}.items()):
        if row[1] not in (5, 7):
            continue
        (kind, target, n, extra), = row[4]
        reward, = row[7]
        chapter = row[1] == 5
        require(kind == (5 if chapter else 10) and not extra and not row[6]
                and not row[8] and not row[11] and not row[12], f"任务条件变化 {key}")
        out["封神之路" if chapter else "秘境挑战"].append([key, target, n + int(chapter), reward])
    return out


def reference_rows(book, name, fields, keys):
    wb = load_workbook(book, read_only=True)
    try:
        rows = wb[name].values
        header = next(rows)
        columns = [header.index(field) for field in fields.split()]
        for row in rows:
            if row[columns[0]] in keys:
                yield tuple(row[i] for i in columns)
    finally:
        wb.close()


def render(tables):
    chapters = {row[1] for row in tables["封神之路"]}
    stages = {}
    for chapter, sort, stage in reference_rows(CAMPAIGN, "关卡", "chapter sort stage", chapters):
        require((chapter, sort) not in stages, f"重复章关 {chapter}-{sort}")
        stages[chapter, sort] = stage
    groups = {row[3] for rows in tables.values() for row in rows}
    valid = set()
    for key, chance, fixed, random, content in reference_rows(
            DROPS, "掉落组", "id probability commonFixedFalling randomType fallingContent", groups):
        items = json.loads(fixed)
        require(chance == 10000 and not json.loads(random) and content == 0
                and 1 <= len(items) <= 3 and all(kind == a == b == 0 and n > 0
                and item in (100, 103, 105, 116) for kind, item, n, a, b in items), f"奖励组 {key}")
        valid.add(key)
    require(groups == valid, f"缺少固定奖励 {groups - valid}")
    lines = ["-- 由 R-封神之路与秘境挑战_HeroMilestones.xlsx 导出，禁止手改。", "return {"]
    for sheet, kind, first, count in [("封神之路", 5, 5001, 47), ("秘境挑战", 7, 7001, 33)]:
        rows = sorted(tables[sheet])
        require([r[0] for r in rows] == list(range(first, first + count)), sheet + "任务编号不完整")
        lines.append(f"    [{kind}]={{")
        prev = 0
        for key, source, n, group in rows:
            if kind == 7:
                require(source == 3001 and n <= 240, f"普通秘境目标 {key}")
                target = n
            else:
                target = stages.get((source, n), 0)
            require(target > prev, f"任务 {key} 目标无效或未递增")
            lines.append(f"        {{id={key},target={target},reward={group}}},")
            prev = target
        lines.append("    },")
    return "\n".join(lines + ["}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), set(), snapshot, render)
