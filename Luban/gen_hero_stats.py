"""显式导入初版，日常只读 Excel 打表。沿用 gen_realtime_progression 独立打表模式。"""
import gzip
import hashlib
import json

from hero_workbook import ROOT, MAIN_JOB, generate, require, battle_text
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-统一属性_HeroStats.xlsx"
OUTPUT = ROOT / "scripts/hero_stats_config.lua"
SCHEMA = {
    "属性字典": "key atrType name note skillAtrType definition def rule type viewType isView useOwner nameCN definitionCN",
    "属性分组": "stage sources",
    "战斗参数": "key value",
    "弹道击回": "id struType count sameMax",
    "流血": "id time bleed",
    "职业": "id role",
    "角色": "id propId",
    "属性模板": "id atrs speedMin rangeGuard rangeView",
    "版本": "file sha256",
}
TEXT = set("key name note definition nameCN definitionCN file sha256".split())
ARRAY = {"rule", "sources", "atrs", "time", "bleed"}
TEXT.add("struType")
PARAMS = ("hurtMin hurtMax defMin damageFormulaParameterA fastToSpeed stateHpMin "
          "injurePercent injureTotalTime injureTime bleedPercent bleedBuffId").split() + [
              "forceFormulaParameter" + c for c in "ABCDEFGHIJKLMNOPQZ"]
FILES = [f"OfflineConfig/{k}.bin" for k in
         ("realm-base", "realm-patch", "war-config", "drop-base", "drop-patch")]
FILES.append("RecoveredBattleRuntime/hot-main-sample.bin")


def snapshot(resources):
    manifest = []
    for path in FILES:
        digest = hashlib.sha256((resources / path).read_bytes()).hexdigest().upper()
        manifest.append([path, digest])

    def read(index):
        with gzip.open(resources / FILES[index], "rt", encoding="utf-8") as src:
            return json.load(src)

    base, patch, combat = read(0)["lib"], read(1)["data"], read(2)["lib"]
    war = combat["warConfig"]["data"]

    def combat_rows(key):
        fields = [f["k"] for f in combat[key]["key"]]
        for row in combat[key]["data"]:
            yield dict(zip(fields, row, strict=True))

    bullets = []
    hit = next(x for x in combat["gBullet"]["key"] if x["k"] == "hitVamp")
    for row in combat_rows("gBullet"):
        mode, *params = row["hitVamp"]
        name = hit["c"][mode]["k"]
        bullets.append([row["id"], name, *(params if name == "Times" else [0, 0])])

    def merged(key):
        # 仅供这些首列唯一的表。复合键、有序行不能复用此索引。
        fields = [f["k"] for f in base[key]["key"]]
        rows = {}
        for row in base[key]["data"] + patch.get(key, []):
            rows[row[0]] = dict(zip(fields, row, strict=True))
        return rows

    names = merged("languageText")
    notes = merged("warConfigNote")
    for row in notes.values():
        for k in ("name", "definition"):
            row[k + "CN"] = battle_text(names.get(row[k], {}).get("cn", ""))
        row["note"] = battle_text(row["note"])
        row["definition"] = battle_text(row["definition"])

    def project(sheet, data):
        return [[row[k] for k in SCHEMA[sheet].split()] for row in data.values()]

    return {
        "属性字典": project("属性字典", notes),
        "属性分组": [[i, group] for i, group in enumerate(war["atrGroup"], 1)],
        "战斗参数": [[key, war[key]] for key in PARAMS],
        "弹道击回": bullets,
        "流血": [[r["id"], r["time"], r["bleed"]] for r in combat_rows("gSkillBuff")
                if r["bleed"][0] != 0],
        "职业": project("职业", merged("professionInfo")),
        "角色": project("角色", merged("role")),
        "属性模板": project("属性模板", merged("gRoleProp")),
        "版本": manifest,
    }


def render(tables):
    def rows(sheet):
        return [dict(zip(SCHEMA[sheet].split(), row, strict=True)) for row in tables[sheet]]

    attr = rows("属性字典")
    ids = {r["atrType"] for r in attr}
    require(len(attr) == 195 and ids == set(range(185)) and
            sum(r["atrType"] == 0 for r in attr) == 11, "属性编号不完整或重复")
    require(sum(r["isView"] for r in attr) == 57, "可见属性数量")
    for r in attr:
        rule = r["rule"]
        require(len(rule) == 6 and all(type(n) is int for n in rule) and
                rule[0] in (0, 1) and rule[2] in (0, 1) and 0 <= rule[4] <= 15 and
                not (rule[0] and rule[2] and rule[1] > rule[3]), f"rule {r['key']}")
        require(r["skillAtrType"] in range(5) and r["useOwner"] in (0, 1) and
                r["isView"] in (0, 1) and (not r["isView"] or r["nameCN"]), r["key"])
    groups = dict(tables["属性分组"])
    require(sorted(groups) == [1, 2, 3, 4], "atrGroup")
    sources = [s for group in groups.values() for s in group]
    require(all(isinstance(s, str) and s for s in sources) and len(set(sources)) == len(sources),
            "atrGroup 来源无效或重复")
    war = dict(tables["战斗参数"])
    require(set(war) == set(PARAMS) and min(war.values()) >= 0 and
            war["hurtMin"] <= war["hurtMax"], "warConfig")
    templates = {r["id"]: r for r in rows("属性模板")}
    bullets = {r["id"]: r for r in rows("弹道击回")}
    bleeds = {r["id"]: r for r in rows("流血")}
    require(len(bullets) == 205 and len(bleeds) == 8 and war["bleedBuffId"] in bleeds,
            "弹道或流血配置缺失")
    for row in bullets.values():
        require(row["struType"] in ("Times", "No") and min(row["count"], row["sameMax"]) >= 0,
                f"hitVamp {row['id']}")
    for row in bleeds.values():
        b = row["bleed"]
        require(len(b) in (2, 7) and type(b[1]) is int and b[1] > 0 and
                ((len(b) == 2 and b[0] == 3) or
                 (len(b) == 7 and b[:1] == [2] and b[2:5] == [4, 0, 0])),
                f"未支持的流血分支 {row['id']}")
        for poly in [row["time"], *b[5:]]:
            require(isinstance(poly, list) and len(poly) <= 4 and all(type(x) is int for x in poly),
                    f"流血系数 {row['id']}")
    for key, row in templates.items():
        for item in row["atrs"]:
            require(len(item) == 3 and all(type(x) is int and abs(x) < 2**53 for x in item)
                    and item[0] in ids and item[0] > 0, f"gRoleProp {key} {item}")
    roles, professions = dict(tables["角色"]), dict(tables["职业"])
    require(len(roles) == 461 and len(templates) == 444 and len(professions) == 7,
            "角色、属性模板或职业缺失")
    for key, prop in roles.items():
        require(prop in templates, f"role {key} 缺 gRoleProp {prop}")
    for key, role in professions.items():
        require(role in roles, f"professionInfo {key} 缺 role {role}")
    versions = dict(tables["版本"])
    require(set(versions) == set(FILES), "版本表缺失")
    # 职业入口只保留当前武将。角色表还供怪物、战斗模板查询。
    payload = dict(attributes=attr, groups=groups, war=war, professions={MAIN_JOB: professions[MAIN_JOB]},
                   roles=roles, templates=templates, versions=versions, bullets=bullets, bleeds=bleeds)
    return "-- 由 Luban/gen_hero_stats.py 从 " + BOOK.name + " 生成，禁止手改。\nreturn " + to_lua(payload) + "\n"


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, ARRAY, TEXT, snapshot, render)
