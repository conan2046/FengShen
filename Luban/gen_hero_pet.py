"""封神灵宠，首次导入后以工作簿为准。"""
import gzip
import json
import struct
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-灵宠_HeroPet.xlsx"
OUT = ROOT / "scripts/hero_pet_config.lua"
ATLAS = ROOT / "assets/image/ui_atlases/hero_pets.json"
SCHEMA = {"灵宠": "item key name q duty art growth inherit skills chances price pool season place halo",
          "图鉴": "id name members rewards sort", "招募": "id refresh limit normal low free ads pity high perk",
          "图鉴升级": "id group level stars quality count attack defense hp damage guard",
          "天赋": "id weight attrs"}
ARRAYS = set("growth inherit skills chances price halo members rewards refresh normal low high attrs".split())
TEXT = {"name", "art", "key"}
OLD = {6002: ("rhino", "巨角犀"), 6004: ("falcon", "疾风隼"), 6005: ("turtle", "玄甲龟"),
       6006: ("deer", "回春鹿"), 6008: ("fox", "赤瞳狐"), 6011: ("beast", "裂甲兽"), 6012: ("mouse", "招财鼠")}
NEW = {6001: "磐石獾",
       6003: "逐风兔",
       6007: "焰尾貂",
       6009: "云角羊",
       6010: "铁背熊",
       6013: "霜翎鹤",
       6014: "鸣雷猫",
       6015: "青兕",
       6016: "赤翎鸾",
       6017: "驮山象",
       6018: "金睛猊",
       6019: "玄水鲤",
       6020: "墨麒麟",
       6021: "白额虎",
       6022: "夔牛",
       6023: "朱雀",
       6024: "哮天犬",
       6025: "九尾灵狐",
       6026: "金翅鹏",
       6027: "玄冰螭",
       6028: "毕方",
       6029: "玄武",
       6030: "青龙",
       6031: "谛听",
       6033: "三足金乌",
       6034: "四不像"}
GROUPS = "三方镇岳 风雷双鸣 浮生三相 四灵守山 云雷山石 水陆同行 林间三友 瑞兽呈祥 追风逐焰 麟鸾和鸣 听风辨邪 冰火相济 日御昆仑".split()


def snapshot(resources):
    def read(name):
        return json.loads(gzip.decompress((resources / "OfflineConfig" / (name + ".bin")).read_bytes()).decode("utf-8-sig"))

    def tables(name):
        base, patch = read(name + "-base")["lib"], read(name + "-patch")["data"]
        return lambda k: {r[0]: r for r in base[k]["data"] + patch.get(k, [])}

    realm = tables("realm")
    drops = tables("drop")("warFalling")
    war = read("war-config")["lib"]
    passive = {r[0]: r[7] for r in war["gPassSkill"]["data"]}
    effects = {r[0]: r[19] for r in war["gSkillContinue"]["data"]}
    pets = []
    for i, r in sorted(realm("tAttendant").items()):
        key, name = OLD[i] if i in OLD else ("p" + str(i), NEW[i])
        file = "fengshen_ui/pet_" + key
        halo = [[b, a[0], a[1][2]] for b in passive.get(r[22], []) for a in effects[b] if a[0] and a[1][2]]
        pets.append([i, key, name, r[3], r[7], "image/" + file + ".png", r[8:11], r[14:19], r[19:23],
                     r[23], r[30], *r[31:34], halo])
    books = [[r[0], GROUPS[r[0]-1], r[1], r[3], r[9]] for r in realm("tAttendantBook").values()]
    traits = [[r[0], r[4], r[6]] for r in realm("tAttendantSkillData").values() if r[2] == 1]
    pool = realm("attendantCardPool")[1]
    def weights(k):
        return [[r[2], r[1]] for r in drops[k][9]]
    key = "illustrationUpgrade"
    levels = {}
    for group, lv, attrs, need, cost, other, _ in (read("realm-base")["lib"][key]["data"]
                                                   + read("realm-patch")["data"].get(key, [])):
        values = {i: (up, scale) for i, up, scale, _, _ in attrs}
        require(not other and len(cost)==1 and len(need)==1, str((group, lv)))
        amounts = [values[i][1 if i<=6 else 0] for i in (4,5,6,47,48)]
        levels[group,lv]=[group*1000+lv,group,lv,need[0],*cost[0],*amounts]
    return {"灵宠": pets, "图鉴": sorted(books, key=lambda r: r[-1]),
            "招募": [[1, pool[5], pool[4], weights(pool[1]), weights(pool[8]),
                     pool[2], pool[3], pool[7][0], weights(pool[9]), 6]],
            "图鉴升级": [levels[k] for k in sorted(levels)], "天赋": traits}


def render(data):
    def rows(name):
        return [dict(zip(SCHEMA[name].split(), row, strict=True)) for row in data[name]]
    species = rows("灵宠")
    for p in species:
        p["id"] = p.pop("key")
    pets = {r["item"]: r for r in species}
    books, pool, talents = rows("图鉴"), rows("招募")[0], rows("天赋")
    require(len(pets) == len({p["id"] for p in species}) == len({p["art"] for p in species}) == 33, "物种或贴图重复")
    require(set(pets) == {i for g in books for i in g["members"]}, "图鉴未覆盖全部物种")
    sheet = json.loads(ATLAS.read_text(encoding="utf-8"))
    frames = sheet["frames"]
    ui_frames = {
        "pet_deployed": (52, 48), "pet_assist": (52, 48),
        "cw_ys_04": (104, 104), "cw_ys_03": (78, 28), "qc_ys_18_1": (157, 34),
    }
    require(set(frames) == {"pet_" + p["id"] for p in species} | set(ui_frames), "灵宠图集帧与配置不符")
    with ATLAS.with_suffix(".png").open("rb") as f:
        header = f.read(24)
    w, h = struct.unpack(">II", header[16:])
    require(header[:4] == b"\x89PNG" and sheet["meta"]["size"] == dict(w=w, h=h), "灵宠图集尺寸")
    for key, size in ui_frames.items():
        rect = frames[key]["frame"]
        require((rect["w"], rect["h"]) == size and
                0 <= rect["x"] <= w - rect["w"] and 0 <= rect["y"] <= h - rect["h"], key)
    for p in species:
        key = "pet_" + p["id"]
        require(p["art"] == f"image/fengshen_ui/{key}.png", p["name"])
        rect = frames[key]["frame"]
        p["w"], p["h"] = rect["w"], rect["h"]
        require(0 <= rect["x"] <= w - p["w"] and 0 <= rect["y"] <= h - p["h"], p["name"])
        require(p["price"][0] == 106 and p["price"][1] > 0 and all(0 <= v <= 100 for v in p["chances"]), p["name"])
    for k in ("normal", "low"):
        require(all(i in pets and v > 0 and (k == "normal" or pets[i]["q"] < 5) for i, v in pool[k]), k)
    require(all(r["weight"] > 0 for r in talents), "天赋权重")
    require(pool["pity"]>0 and pool["ads"]>=0 and pool["free"]>=0 and pool["high"]
            and all(pets[i]["q"]==5 and v>0 for i,v in pool["high"]), "保底池")
    groups = {r["id"]: r for r in books}
    for key,group,lv,stars,q,n,*values in sorted(data["图鉴升级"]):
        levels=groups[group].setdefault("levels", [])
        require(lv==len(levels)+1 and key==group*1000+lv and 1<=q<=5 and n>0 and stars>=0, str(key))
        levels.append([stars,q,n,*values])
    require(all(len(g["levels"])==100 for g in books), "图鉴等级数")
    return "-- 由 R-灵宠_HeroPet.xlsx 生成。\nreturn " + to_lua(dict(species=species, books=books, pool=pool, talents=talents)) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, TEXT, snapshot, render)
