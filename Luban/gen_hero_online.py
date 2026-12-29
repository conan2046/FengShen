"""单机在线奖励，按领取顺序导出各档的道具。"""
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua

BOOK = ROOT / "Luban/Datas/func/R-在线奖励_HeroOnline.xlsx"
OUT = ROOT / "scripts/hero_online_config.lua"
SCHEMA = {"在线奖励": "minutes stones coupons scrolls gold"}


def snapshot(_):
    return {"在线奖励": [[1, 50, 1, 0, 0], [5, 80, 1, 0, 0], [10, 100, 1, 0, 0],
                     [30, 120, 1, 0, 0], [60, 150, 1, 0, 0], [120, 200, 1, 0, 0],
                     [180, 300, 1, 1, 10]]}


def render(tables):
    rows = sorted(tables["在线奖励"])
    require([r[0] for r in rows] == [1, 5, 10, 30, 60, 120, 180], "档位变更须迁移领取记录")
    require(sum(r[1] for r in rows) == 1000, "每日封神石总量")
    tiers = []
    for minute, stones, coupons, scrolls, gold in rows:
        require(stones > 0 and coupons == 1, "封神石或广告券数量")
        require((scrolls, gold) == ((1, 10) if minute == 180 else (0, 0)), "末档额外奖励")
        grants = [{"itemId": item, "count": n} for item, n in
                  [(103, stones), (100, scrolls), (105, gold), (99800001, coupons)] if n]
        tiers.append({"minutes": minute, "grants": grants})
    return "-- gen_hero_online.py\nreturn " + compact_lua(tiers) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), set(), snapshot, render)
