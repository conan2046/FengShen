"""从 Cocos 整表导入礼包规则。奖励仍由正式掉落组按职业 2 解析。"""
import gzip
import json
from hero_workbook import ROOT, compact_rows, generate, require
from lua_table import compact_lua

BOOK = ROOT / "Luban/Datas/func/R-仓库礼包_HeroGifts.xlsx"
OUT = ROOT / "scripts/hero_gift_config.lua"
SCHEMA = {"使用": "id giftPackOpenMaxNum assistantProgress",
          "旧装映射": "id replacement",
          "期限奖励": "id card days",
          "周年奖励": "id name",
          "物品确认": "id type target",
          "礼包": "id itemType type content consumeitem guarantee guaranteeitem usemaxnum professions giftmaxnum "
                "personalizationdroptype PersonalizationDropFactor mail secondaryconfirmation openDay "
                "Theme_mark mounttrinketcheck reGuarantee reGuaranteeItem"}
ARRAYS = {"consumeitem", "professions", "personalizationdroptype", "PersonalizationDropFactor"}
REMOVED_PITY = {282: 283, 298: 620001, 1924: 1937, 2007009: 2007016}


def clear_obsolete_pity(gifts):
    # 外观箱不再参与首轮或循环保底。298 的前 20 次个性化掉落仍按开箱次数切换。
    for key, target in REMOVED_PITY.items():
        g = gifts[key]
        require(g["guaranteeitem"] in (0, target) and g["reGuaranteeItem"] in (0, target),
                f"礼包 {key} 保底目标变化，请重新确认")
        g.update(guarantee=0, guaranteeitem=0, reGuarantee=0, reGuaranteeItem=0)


def snapshot(resources):
    def load(name, key):
        with gzip.open(resources / ("OfflineConfig/realm-" + name + ".bin")) as f:
            return json.load(f)[key]
    base, patch = load("base", "lib"), load("patch", "data")

    def merged(key):
        fields = {v["k"]: v["s"] for v in base[key]["key"]}
        return {v[0]: {k: v[i] for k, i in fields.items()} for v in base[key]["data"] + patch.get(key, [])}

    items = merged("tItem")
    gifts = merged("giftPack")
    clear_obsolete_pity(gifts)
    goal = merged("OpenFeat")[41]
    condition = next(v for v in goal.values() if isinstance(v, list) and v and isinstance(v[0], list) and v[0][0] == 23)
    require(len(condition) == 1, "小助手条件变化")
    rules = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    return {"使用": [[1, rules["giftPackOpenMaxNum"], condition[0][1]]],
            "旧装映射": [[91001+i,109000+slot] for i,slot in enumerate((1,2,4,6,7,8,9))],
            "期限奖励": [[452,1,items[452]["parameter"]]],
            "周年奖励": [[i,items[i]["name"]] for i in
                     (1934,1942,1943,1949,*range(1956,1968),1969,1970,1971,*range(1975,1981))],
            "物品确认": [[i, *v["twiceConfirm"]] for i, v in items.items() if v["twiceConfirm"][0]],
            "礼包": [[i, items[i]["type"], *(g[k] if k != "Theme_mark" else [g[k]]
                   for k in SCHEMA["礼包"].split()[2:])] for i, g in gifts.items()]}


def render(tables):
    _, limit, target = tables["使用"][0]
    require(limit > 0 and target > 0 and len(tables["使用"]) == 1, "批量使用与助手")
    fields = SCHEMA["礼包"].split()
    rows = []
    for raw in tables["礼包"]:
        v = dict(zip(fields, raw, strict=True))
        if v["id"] in REMOVED_PITY:
            require(not any(v[k] for k in ("guarantee", "guaranteeitem", "reGuarantee", "reGuaranteeItem")),
                    f"礼包 {v['id']} 仍有已取消的保底")
        require(v["type"] in (1, 2, 3) and v["content"] >= 0, "礼包类型")
        require(all(len(x) == 2 and min(x) > 0 for x in v["consumeitem"]), "礼包消耗")
        require(v["openDay"] >= 0 and v["usemaxnum"] >= 0 and v["secondaryconfirmation"] in (0, 1), "礼包限制")
        rows.append([compact_lua(x) for x in raw])
    lines = compact_rows(fields, rows)
    confirm = {i: [kind, target] for i, kind, target in tables["物品确认"]}
    gear = dict(tables["旧装映射"])
    cards = {i: [card,days] for i,card,days in tables["期限奖励"]}
    names = dict(tables["周年奖励"])
    require(len(names) == 25 and all(names.values()),"周年金箱奖励名称")
    require(len(set(gear.values()))==7 and cards[452][1]>0,"装备与期限奖励")
    return ("-- 由 R-仓库礼包_HeroGifts.xlsx 生成。\n" + "\n".join(lines)
            + f"\nreturn {{limit={limit},assistant={target},gear={compact_lua(gear)},cards={compact_lua(cards)},"
              f"names={compact_lua(names)},items=rows,confirm={compact_lua(confirm)},"
              f"legacyUses={compact_lua(dict.fromkeys(REMOVED_PITY, True))}}}\n")


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS | {"Theme_mark"}, {"name"}, snapshot, render)

