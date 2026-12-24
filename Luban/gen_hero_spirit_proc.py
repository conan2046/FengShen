"""从同一份非赛季职业表追溯被动依赖，保留原编号及万分制。"""
import gzip
import json
from hero_workbook import ROOT, generate, require
from gen_hero_spirit import snapshot as base
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-器灵触发_HeroSpiritProc.xlsx"
OUT = ROOT / "scripts/hero_spirit_proc_config.lua"
SCHEMA = {"效果": "id odds cd duration interval stacks mods params", "范围": "id radius period times"}
ARRAYS = {"mods", "params"}


def snapshot(resources):
    war = json.loads(gzip.decompress((resources / "OfflineConfig/war-config.bin").read_bytes()))["lib"]

    def index(k):
        return {r[0]: r for r in war[k]["data"]}

    buffs, effects, zones, bullets = map(index, ("gSkillBuff", "gSkillEffect", "gSkillContinue", "gBullet"))
    keys = {k for _, _, buff, _ in base(resources)["被动"] for k in buff}
    ops = {k: r[14] for k, r in effects.items()}
    params = {
        15230: [ops[152300][0][6][3], ops[152300][0][17]],
        16000: [ops[160000][0][2][3]],
        16020: [x[1] for x in buffs[16020][15]],
        16030: buffs[16030][16][0][8][2::2],
        16050: [x[1][3] for x in zones[160500][19]],
        16120: [buffs[16120][22][0][6][3]],
        16130: [ops[161301][0][2][3]],
        16160: [buffs[16160][15][0][2][3]],
        16180: [ops[161801][0][2][3], bullets[161800][10][3]],
        16191: [buffs[16191][18][5][3]],
        16200: [buffs[16200][15][0][2][3]],
        16210: [effects[162101][2][0][5][-1]],
        16230: [ops[162302][0][2][3], bullets[162300][10][3], bullets[162300][8]],
        16250: [ops[162500][0][3]],
        16290: [ops[162900][0][2][3], buffs[10422][9][0]],
        16300: [x[9][3] for x in buffs[16300][22]],
        16350: [ops[163501][0][2][3]],
        16360: [ops[k][0][3] for k in (163600, 163601, 163602)],
        16370: [ops[163700][0][4][3]] + [r[3] for r in ops[163700]],
        16380: [ops[163800][0][4][3]],
        16400: [x[1] for x in buffs[16400][15]],
        16430: [ops[164300][0][4][3], buffs[16431][18][5][3]],
        16440: [ops[164400][1][8][3]],
        16530: [effects[165300][2][0][5][-1]],
        16560: [ops[165600][0][7][3], ops[165600][1][8][3]],
        16650: [buffs[16650][15][0][2][3]],
        16660: [ops[166601][0][3]],
        18600: effects[186000][2][0][5][2:] + [ops[186002][1][2][3]],
        18610: [buffs[18610][14][0][4]],
        18620: [ops[186201][0][7][3], ops[186202][0][2][3]],
        18630: [ops[186300][1][7][3]],
    }
    result = []
    for k, b in sorted(buffs.items()):
        if k - k % 10 not in keys:
            continue
        chance = next((row[1] for row in b[14] if row[0] == 1), 10000)
        cd = next((row[3] for row in b[16] if row[0] not in (1, 46)), 0)
        period = next((row[5] for row in b[16] if row[0] == 1), 0)
        mods = [[v[0], v[1][3], v[4]] for v in b[21]]
        result.append([k, chance, cd, b[9][0], period, b[17][1], mods, params.get(k, [])])
    areas = [[k, v[11][2], v[17][0][1] if v[17] else 0, v[17][0][2] if v[17] else 0]
             for k, v in sorted(zones.items()) if k // 10 in keys]
    return {"效果": result, "范围": areas}


def render(tables):
    data = {}
    for name in SCHEMA:
        for row in tables[name]:
            k = row[0]
            require(k not in data, k)
            d = dict(zip(SCHEMA[name].split(), row, strict=True))
            if name == "效果":
                require(0 <= d["odds"] <= 10000 and min(row[2:6]) >= 0, k)
            data[k] = {f: v for f, v in d.items() if f != "id" and v != []}
    require(all(isinstance(v, (int, float)) for r in data.values() for v in r.get("params", [])), "数值参数")
    require(all(data[k]["interval"] > 0 for k in (16170, 16210, 16250)), "周期")
    return "-- 由 gen_hero_spirit_proc.py 导出。\nreturn " + to_lua(data, 0) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, set(), snapshot, render)
