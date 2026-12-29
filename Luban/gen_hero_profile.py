"""个人外观。首次导入名称与参考属性，后续由封神工作簿独立配置。"""
import gzip
import json
import os
from pathlib import Path
import openpyxl
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-个人外观_HeroProfile.xlsx"
OUT = ROOT / "scripts/hero_profile_config.lua"
SCHEMA = {name: "id nameCN icon cleared sourceId hurt hurtDef" for name in ("面具", "头像框", "称号")}
SCHEMA["称号"] += " price"
TITLE_PRICES = {25:10, 50:20, 100:40, 125:50, 150:60, 175:70, 200:80, 225:90, 250:100}
KINDS = (("mask", "Mask", "headIcon", 27), ("frame", "AvatarFrame", "headIconFrame", 11),
         ("title", "Title", "personalTitle", 19))


def snapshot(folder):
    def load(part):
        with gzip.open(folder / "OfflineConfig" / f"realm-{part}.bin") as src:
            return json.load(src)
    base, patch = load("base")["lib"], load("patch")["data"]
    path = Path(os.getenv("FENGSHEN_AVATAR_BOOK", "H:/xiuxian/DataConfig/Datas/y_衣阁个性化装扮_AvatarConfig.xlsx"))
    wb = openpyxl.load_workbook(path, read_only=True, data_only=True)
    names = {row[11]: row[3] for row in wb["AvatarConfig"].values if row[11]}
    wb.close()
    names.update(AvatarFrame_007="金秋南瓜", AvatarFrame_008="碧海游鱼", AvatarFrame_009="清荷竹简")
    # 首三件在 1、3、5 关获得。其余三类按各自数量交错，随关卡进度拉长间隔。
    order = sorted((i / n, k, i) for k, (_, _, _, n) in enumerate(KINDS) for i in range(1, n))
    stages = {(k, 0): 1 + 2*k for k in range(3)}
    for j, (_, k, i) in enumerate(order, 1):
        stages[k, i] = 5 + 3*j + round((4988-5-3*len(order))*(j/len(order))**2.5)
    result = {}
    for k, (sheet, (_, art, table, count)) in enumerate(zip(SCHEMA, KINDS)):
        config = base[table]
        keys = {c["k"]: c["s"] for c in config["key"]}
        rows = {r[0]: r for r in config["data"] + patch.get(table, [])}
        rows = [r for _, r in sorted(rows.items()) if not r[keys["hide"]] and r[keys["unlock"]] and r[keys["attr"]]]
        result[sheet] = []
        for i in range(count):
            r = rows[i]
            attrs = r[keys["attr"]]
            require([a[0] for a in attrs] == [47, 48] and all(a[1][:3] == [0, 0, 0] for a in attrs), table)
            name = names[f"{art}_{i+1:03}"]
            result[sheet].append([i+1, name, i+1, stages[k, i], r[0], attrs[0][1][3], attrs[1][1][3]])
            if sheet == "称号":
                result[sheet][-1].append(TITLE_PRICES[attrs[0][1][3]])
    return result


def render(data):
    out = ["-- 由 Luban/gen_hero_profile.py 从 R-个人外观_HeroProfile.xlsx 导出。", "return {"]
    for sheet, (key, _, _, count) in zip(SCHEMA, KINDS):
        rows = sorted(data[sheet])
        require(len(rows) == count and sorted(r[2] for r in rows) == list(range(1, count+1)), sheet)
        out.append(key + "={")
        for i, r in enumerate(rows, 1):
            require(r[0] == i and r[1] and 1 <= r[3] <= 4988 and min(r[4:]) > 0, f"{sheet} {i}")
            if key == "title":
                require(r[7] > 0, f"称号 {i} 广告券价")
            fields = zip(SCHEMA[sheet].split(), r, strict=True)
            out.append("{" + ",".join(f"{k}={json.dumps(v, ensure_ascii=False)}" for k,v in fields) + "},")
        out.append("},")
    return "\n".join(out + ["}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), {"nameCN"}, snapshot, render)
