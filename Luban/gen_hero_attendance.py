"""七日签到。活动期与每日组独立核对，按活动号和日序合并补丁。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-七日签到_HeroAttendance.xlsx"
OUT = ROOT / "scripts/hero_attendance_config.lua"
SCHEMA = {"周期": "id startDay days repeatable", "每日": "id period day rewardId", "补签": "itemID count"}


def snapshot(resources):
    with gzip.open(resources / "OfflineConfig/realm-base.bin") as f:
        base = json.load(f)["lib"]
    with gzip.open(resources / "OfflineConfig/realm-patch.bin") as f:
        patch = json.load(f)["data"]

    def entries(name):
        fields = [c["k"] for c in base[name]["key"]]
        return [dict(zip(fields, r, strict=True)) for r in base[name]["data"] + patch.get(name, [])]

    periods = {r["id"]: r for r in entries("activityTable")}
    groups = {(r["id"], r["type"]): r["rewardId"] for r in entries("signInReward")}
    cost = patch.get("tGlobalConfig", {}).get("SignInSupplement", base["tGlobalConfig"]["data"]["SignInSupplement"])
    result = {"周期": [], "每日": [], "补签": [[cost["itemID"], cost["count"]]]}
    for pid in range(1, 4):
        r = periods[pid]
        condition, = r["beginCondition"]
        require(r["featID"] == 31 and r["isOpen"] == 1 and condition[0] == 1, "签到条件")
        result["周期"].append([pid, condition[1], r["param1"], r["param2"]])
        for d in range(1, r["param1"] + 1):
            result["每日"].append([(pid-1)*7+d, pid, d, groups[pid, d]])
    return result


def render(tables):
    require(sorted(tables["周期"]) == [[1, 1, 7, 0], [2, 8, 7, 0], [3, 15, 7, 1]], "签到周期")
    groups = []
    for index, (key, pid, day, group) in enumerate(sorted(tables["每日"]), 1):
        require(index == key == (pid-1)*7+day and 1 <= day <= 7 and group > 0, "日序")
        groups.append(group)
    (item, cost), = tables["补签"]
    require(len(groups) == 21 and item == 105 and cost > 0, "签到表不完整")
    return "-- 由 R-七日签到_HeroAttendance.xlsx 生成。\nreturn " + to_lua(
        dict(days=7, periods=3, itemId=item, cost=cost, groups=groups)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), set(), snapshot, render)
