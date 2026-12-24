# ============================================================================
# gen_data.py  --  把 Luban 数据表还原为 scripts/data.lua（保持 gamedata 读取方式不变）
# ----------------------------------------------------------------------------
# 用法：
#   python gen_data.py                 # 读 Excel -> 还原 data.lua 并校验（不覆盖，除非 --apply）
#   python gen_data.py --from-seed     # 直接从 seed_data.py 还原（用于无 Excel 场景/自测）
#   python gen_data.py --apply         # 校验通过后把结果写回 scripts/data.lua（自动备份）
#   python gen_data.py --check         # 仅做等价校验，打印结果后退出
#
# 设计要点：
#   - 本文件是“打表流程”里连接 Luban 数据表与运行时 data.lua 的桥；
#     运行时不依赖 Luban 的 lua 产出，而是按 GDD 约定的 data.lua 结构重建，
#     因此 gamedata.lua 的读取代码（GD.global / GD.attributes.list ...）完全不动。
#   - Excel 为策划编辑源；技能效果从同工作簿的结构化工作表重建；其余 JSON 复杂列（mul/spine...）以字符串存放，
#     此处按 schema 识别为 json 并解析为 Lua table。
# ============================================================================

import argparse
import json
import os
import sys
import shutil
import re
from datetime import datetime
import gen_system_config

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)                      # D:\CodeProjects\KillToGrow
DATAS_DIR = os.path.join(HERE, "Datas")
OUT_LUA = os.path.join(ROOT, "scripts", "data.lua")

sys.path.insert(0, HERE)
import schema_def
import skill_effect_schema
import lua_table
from lua_table import parse_data_file, parse_lua_table, build_data_file


# ----------------------------- 读取 Excel -----------------------------

def _coerce(val, t):
    if val is None:
        return None
    if isinstance(val, str):
        val = val.strip()
        if val == "":
            return None
    if t == "json":
        return json.loads(val) if isinstance(val, str) else val
    if t in ("list", "pairs", "pairf"):
        # 已是容器（来自 seed 直读）则原样返回
        if isinstance(val, (list, tuple)):
            return list(val)
        s = str(val).strip().strip(";").strip(",")
        if not s:
            return []
        out = []
        for part in s.split(","):
            part = part.strip()
            if not part:
                continue
            bits = [b.strip() for b in part.split(";")]
            if t == "list":
                out.extend(int(b) for b in bits if b != "")
            else:
                if len(bits) < 2:
                    raise ValueError(f"数组列格式错误（应为 a;b, a;b）：{val!r}")
                num = int(bits[0]), float(bits[1]) if t == "pairf" else int(bits[1])
                out.append([num[0], num[1]])
        return out
    if t == "bool":
        if isinstance(val, bool):
            return val
        return str(val).strip().lower() == "true"
    if t == "int":
        return int(val)
    if t == "float":
        return float(val)
    return str(val)


def read_excel_table(path, tbl):
    import openpyxl
    wb = openpyxl.load_workbook(path, data_only=True, read_only=True)
    ws = wb[tbl["sheet"]] if tbl.get("sheet") else wb.active
    rows = list(ws.iter_rows(values_only=True))
    wb.close()
    if len(rows) < 3:
        return []
    # 布局（canonical）：
    #   第1行 ##var + 字段名；第2行 ##type + 类型；第3行 ##group + 列标记；第4行 ## + 中文；第5行起数据
    # 第3行是可选的策划参考标记行：标 "I" 的列仅 Excel 内留存，不打表 -> 此处一并跳过
    a3 = str(rows[2][0]).strip() if rows[2] and rows[2][0] else ""
    has_group_row = (a3 == "##group")
    data_head = 5 if has_group_row else 4   # 旧布局（无 ##group 行）数据从第4行起
    # 分组标记行：标 "I" 的列仅 Excel 内留存，不打表 -> 读表时跳过
    group_cells = list(rows[2][1:]) if has_group_row else []
    # 字段名按列位置取（与数据行偏移一致），备注列 index 单独记录后跳过
    fields, note_idx = [], set()
    for i, c in enumerate(rows[0][1:]):
        if c is None:
            continue
        fields.append(c)
        g = group_cells[i] if i < len(group_cells) else None
        if g is not None and str(g).strip().upper() == "I":
            note_idx.add(i)
    # 兜底：Excel 漏标时仍以 schema_def.NOTE_COLUMNS 为准
    for i, name in enumerate(fields):
        if name in schema_def.NOTE_COLUMNS.get(tbl["name"], set()):
            note_idx.add(i)
    type_map = {f[0]: f[2] for f in tbl["fields"]}
    out = []
    for r in rows[data_head - 1:]:
        if r is None:
            continue
        cells = list(r)
        if all(c is None for c in cells):
            continue
        d = {}
        for idx, fname in enumerate(fields):
            if idx in note_idx:
                continue
            val = cells[idx + 1] if idx + 1 < len(cells) else None
            d[fname] = _coerce(val, type_map.get(fname, "string"))
        out.append(d)
    return out


def load_tables_from_excel(datas_dir=DATAS_DIR):
    tables = {}
    missing = []
    for tbl in schema_def.TABLES:
        path = schema_def.table_file_path(tbl, datas_dir)
        if not os.path.exists(path):
            missing.append(path)
            tables[tbl["name"]] = []
            continue
        tables[tbl["name"]] = read_excel_table(path, tbl)
    if missing:
        raise FileNotFoundError("缺少 Excel 文件，禁止生成：\n" + "\n".join(missing))
    if tables.get("Skill"):
        if not tables.get("SkillEffect"):
            raise ValueError("技能效果工作表为空，不能导出技能数据")
        skill_effect_schema.decode_effect_rows(tables["SkillEffect"], tables["Skill"])
    return tables


def load_tables_from_seed():
    import seed_data
    return {k: [dict(r) for r in v] for k, v in seed_data.TABLE_DATA.items()}


# ----------------------------- 重建 data.lua 结构 -----------------------------

def _prune_none(o):
    """递归剔除值为 None 的键：Lua 中「键=nil」即不存在，与序列化输出保持一致。"""
    if isinstance(o, dict):
        return {k: _prune_none(v) for k, v in o.items() if v is not None}
    if isinstance(o, (list, tuple)):
        return [_prune_none(v) for v in o]
    return o


def reconstruct(tables):
    Data = {}

    # ---- 引用解析表：int id -> 运行时 code ----
    qcode = {r["id"]: r["code"] for r in (tables.get("Quality") or [])}
    mcode = {r["id"]: r["code"] for r in (tables.get("Monster") or [])}
    modecode = {r["id"]: r["code"] for r in (tables.get("Mode") or [])}
    apath = {r["id"]: r["path"] for r in (tables.get("Asset") or [])}
    textkey = {r["id"]: r["key"] for r in (tables.get("Text") or [])}
    attr_id_to_code = {r["id"]: r.get("code") for r in (tables.get("Attr") or [])}
    skcode = {r["id"]: r["code"] for r in (tables.get("Skill") or [])}

    def _asset(v):
        """资源引用解析：Asset.id -> 资源路径（支持单值与数组）"""
        if v is None:
            return None
        if isinstance(v, list):
            return [apath.get(x, x) for x in v]
        return apath.get(v, v)

    def _marr(v):
        """怪物 id 数组 -> 怪物 code 数组（Layer.pool / Config.eliteMons 等）"""
        if isinstance(v, list):
            return [mcode[x] if x in mcode else x for x in v]
        return v

    # ---- global（来自 Config 竖排表，按 key 逐行；重定向键分发到其它顶层） ----
    cfg_rows = tables.get("Config") or []
    g = {}
    redirected = {}  # {target_table: {field: value}}
    for row in cfg_rows:
        key = row["key"]
        v = row["value"]   # 已被 read_excel_table 按 value 列(json)解析
        if key == "spine" and isinstance(v, dict):
            v = dict(v)
            for sk in schema_def.ASSET_SPINE_SCALAR_KEYS:
                if sk in v:
                    v[sk] = _asset(v[sk])
            for ak in schema_def.ASSET_SPINE_ARRAY_KEYS:
                if ak in v:
                    v[ak] = _asset(v[ak])
        if key in schema_def.CONFIG_MONSTER_ARRAY_KEYS:
            v = _marr(v)
        if key in ("newPlayerGuide", "petUpgrade"):
            Data[key] = v
        elif key in schema_def.CONFIG_RELOC:
            tgt, tgtfield = schema_def.CONFIG_RELOC[key]
            redirected.setdefault(tgt, {})[tgtfield] = v
        else:
            g[key] = v
    Data["global"] = g

    # ---- attributes ----
    attr_rows = tables.get("Attr") or []
    attr_list = [{"id": r["code"], "name": r["name"], "icon": _asset(r["assetId"]),
                  "perPoint": r["perPoint"], "order": r["order"], "desc": r.get("desc")} for r in attr_rows]
    base_ordered = {r["code"]: r["base"] for r in sorted(attr_rows, key=lambda x: x["order"])}
    Data["attributes"] = {"list": attr_list, "base": base_ordered}

    # ---- quality / synth / unlock ----
    quality_list = [{"id": r["code"], "name": r["name"], "color": r["color"],
                     "frame": _asset(r["frameAssetId"]), "order": r["order"],
                     **({"exchangeCount": r["num"], "exchangePoints": r["ER"]}
                        if r.get("num") is not None and r.get("ER") is not None else {})}
                    for r in (tables.get("Quality") or [])]
    synth = [{"from": qcode[r["fromQualityId"]], "count": r["count"],
              "to": qcode[r["toQualityId"]], "unlockLayer": r["unlockLayer"]}
             for r in (tables.get("QualityRule") or [])]
    unlock = [{"maxLayer": r["maxLayer"], "maxQuality": qcode[r["maxQualityId"]]}
              for r in (tables.get("QualityUnlock") or [])]
    Data["quality"] = {"list": quality_list, "synth": synth, "qualityUnlockByLayer": unlock}

    # 宝石使用独立实体及掉落规则；品质合成门槛复用品质规则表。
    Data["gems"] = {
        "list": [{"id": r["code"], "kind": r["kind"], "name": r["name"],
                  "quality": qcode[r["qualityId"]], "power": r["power"],
                  "icon": _asset(r["assetId"]), "dropWeight": r["dropWeight"]}
                 for r in (tables.get("Gem") or [])],
        "drops": {r["tier"]: {"chance": r["chance"],
                                  "guaranteedThroughLayer": r["guaranteedThroughLayer"]}
                  for r in (tables.get("GemDrop") or [])},
        "settings": {k: v for k, v in (tables.get("GemSettings") or [{}])[0].items() if k != "id"},
    }

    # ---- texts / assets / audio ----
    Data["texts"] = {r["key"]: r["zh"] for r in (tables.get("Text") or [])}
    # 运行时 data.assets = 资源总表中 group=ui 的界面资源投影（key -> path）
    Data["assets"] = {r["key"]: r["path"] for r in (tables.get("Asset") or [])
                      if r.get("group") == "ui"}
    Data["audio"] = {
        r["code"]: {
            "path": r["path"],
            "category": r["category"],
            "volume": r["volume"],
            "loop": r["loop"],
            "mixer": r["mixer"],
            "enabled": r["enabled"],
        }
        for r in (tables.get("Audio") or [])
    }
    type_defs = {}
    type_code_by_id = {}
    for r in (tables.get("TypeDefine") or []):
        type_defs.setdefault(r["domain"], {})[r["code"]] = r["value"]
        type_code_by_id[r["id"]] = r["code"]
    Data["types"] = type_defs

    # ---- skills（重建 trigger 嵌套） ----
    skills = []
    for r in (tables.get("Skill") or []):
        trigger = {"type": r["trigger_type"]}
        if r.get("trigger_thresh") is not None:
            trigger["threshold"] = r["trigger_thresh"]
        if r.get("trigger_cd") is not None:
            trigger["cd"] = r["trigger_cd"] * 10000
        if r.get("trigger_count") is not None:
            trigger["count"] = r["trigger_count"]
        sk = {"id": r["code"], "name": r["name"], "quality": qcode[r["qualityId"]], "icon": _asset(r["assetId"]),
              "desc": r["desc"], "trigger": trigger, "target": r["target"], "effects": r["effects"],
              "familyId": r["familyId"],
              "buff1Id": r["buff1Id"], "buff1Value": r.get("buff1Value"),
              "buff2Id": r["buff2Id"], "buff2Value": r.get("buff2Value"),
              "bondId": r["bondId"], "bondValue": r.get("bondValue"),
              "executionStatus": r["executionStatus"]}
        if r.get("passive") is True:
            sk["passive"] = True
        skills.append(sk)
    Data["skills"] = {"list": skills, "byId": skcode}
    Data["skillFamilies"] = {r["id"]: {"name": r["name"]}
                             for r in (tables.get("SkillFamily") or [])}
    Data["skillBonds"] = {r["id"]: {"name": r["name"], "memberAId": r["memberAId"],
                                      "memberBId": r["memberBId"], "minQuality": qcode[r["minQualityId"]],
                                      "unit": r["unit"], "runtimeEffects": r.get("runtimeEffects") or []}
                          for r in (tables.get("SkillBond") or [])}

    # ---- monsters ----
    mon_list = []
    for r in (tables.get("Monster") or []):
        m = {"id": r["code"], "name": r["name"],
             "stats": {"hp": r["hp"], "atk": r["atk"], "def": r["def"], "spd": r["spd"],
                       "crit": r["crit"], "acc": r["acc"], "evasion": r["evasion"],
                       "counter": r.get("counter") or 0}}
        if r.get("ranged") is True:
            m["ranged"] = True
        mon_list.append(m)
    monsters = {"list": mon_list}
    # ---- 掉落箱（Drop 表：替换旧 DropGroup） ----
    #   按 BoxId 分组；每条 entry 含 type/prob/Reward[ItemId,count]/RandomBox[BoxId,min,max]
    #   type=1 单抽：箱内 Type=1 条目按 prob 加权抽 1 条；type=2 独立roll：每条按自身 prob 独立判定
    box_map = {}
    for r in (tables.get("Drop") or []):
        bid = r["BoxId"]
        e = {"num": r["Number"], "type": r["Type"], "prob": r["Probability"]}
        rw = r.get("Reward")
        if rw:
            e["reward"] = [int(rw[0]), int(rw[1])] if len(rw) >= 2 else [int(rw[0]), 1]
        rc = r.get("RewardRandomCount")
        if rc:
            e["randomBox"] = [int(rc[0]), int(rc[1]), int(rc[2])]
        unlock = r.get("DropUnlock")
        if unlock:
            e["unlock"] = {"type": int(unlock[0]), "param": int(unlock[1])}
        if r.get("MarqueeId") is not None:
            e["marqueeId"] = int(r["MarqueeId"])
        box_map.setdefault(bid, []).append(e)
    boxes = {}
    for bid, entries in box_map.items():
        es = sorted(entries, key=lambda x: x["num"])
        for e in es:
            e.pop("num", None)
        boxes[bid] = es
    monsters["boxes"] = boxes
    if "monsters" in redirected:
        monsters.update(redirected["monsters"])
    Data["monsters"] = monsters

    # ---- items（Drop 奖励解析目标：游戏内一切皆道具） ----
    items = {}
    for r in (tables.get("Item") or []):
        it = {"name": r["name"], "type": r["type"], "quality": qcode.get(r.get("quality"), r.get("quality")),
              "desc": r.get("desc"), "icon": _asset(r.get("HeadResources"))}
        if r.get("parameter") is not None:
            it["parameter"] = r["parameter"]
        ai = r.get("attributeIncome")
        if ai:
            it["attributeIncome"] = [{"attrId": attr_id_to_code.get(a[0], a[0]), "value": int(a[1])}
                                     for a in ai if len(a) >= 2]
        items[r["id"]] = it
    Data["items"] = items

    # ---- buffs（增益/控制效果） ----
    buffs = {}
    for r in (tables.get("Buff") or []):
        aid = r.get("AttrId")
        buffs[r["id"]] = {
            "type": r["BuffType"],
            "param1": r.get("Param1"),
            "param2": r.get("Param2"),
            "attrId": attr_id_to_code.get(aid, aid) if aid is not None else None,
            "value": r.get("BaseValue"),
            "maxlayer": r.get("Maxlayer"),
            "time": r.get("BuffTime"),
            "sustainEffect": r.get("SustainEffect"),
            "icon": _asset(r.get("Icon")),
            "familyId": r.get("familyId"),
            "sequence": r.get("sequence"),
            "minQuality": qcode.get(r.get("minQualityId")),
            "unit": r.get("unit"),
            "eventTypeId": r.get("eventTypeId"),
            "eventType": type_code_by_id.get(r.get("eventTypeId")),
            "countWindow": r.get("countWindow"),
            "eventCount": r.get("eventCount"),
            "minTargets": r.get("minTargets"),
            "selfHpMaxRate": r.get("selfHpMaxRate"),
            "targetStatusId": r.get("targetStatusId"),
            "targetTypeId": r.get("targetTypeId"),
            "triggerControlBuffId": r.get("triggerControlBuffId"),
            "controlTypeId": r.get("controlTypeId"),
            "investAttr1Id": r.get("investAttr1Id"),
            "investAttr2Id": r.get("investAttr2Id"),
            "investAttr1": attr_id_to_code.get(r.get("investAttr1Id")),
            "investAttr2": attr_id_to_code.get(r.get("investAttr2Id")),
            "investMinRate": r.get("investMinRate"),
            "effectTypeId": r.get("effectTypeId"),
            "effectType": type_code_by_id.get(r.get("effectTypeId")),
            "effectScope": r.get("effectScope"),
            "syncCurrentHp": r.get("syncCurrentHp"),
            "internalCooldownRounds": r.get("internalCooldownRounds"),
        }
    Data["buffs"] = buffs

    # ---- 波数：Wave 一行一波；setCode + slot 将公共波组编排为有序模板 ----
    #   mons    = [[怪物id, 数量], ...]  -> [{id=怪物code, count=n}, ...]
    #   核心属性独立列 + 其他属性 attrAdd -> {属性code: 万分比整数增量}
    #   dropBoxId -> Drop.BoxId（本波掉落箱，小怪波也能配）
    def _monster_add(row):
        add = {}
        for key in ("hp", "atk", "def", "spd"):
            delta = row.get(key + "Add")
            if delta:
                add[key] = delta
        for aid, delta in (row.get("attrAdd") or []):
            code = attr_id_to_code.get(aid)
            if code and delta:
                if code in ("hp", "atk", "def", "spd"):
                    raise ValueError(f"{row.get('id')}: 核心属性 {code} 请填写独立增量列，不得写入 attrAdd")
                if code in add:
                    raise ValueError(f"{row.get('id')}: 属性 {code} 重复配置")
                add[code] = delta
        return add

    def _wave_item(row):
        item = {}
        mons = []
        for mid, cnt in (row.get("mons") or []):
            code = mcode.get(mid, mid)
            if code and cnt:
                mons.append({"id": code, "count": int(cnt)})
        if mons:
            item["mons"] = mons
        item["type"] = row["waveType"]
        add = _monster_add(row)
        if add:
            item["add"] = add
        if row.get("dropBoxId") is not None:
            item["drop"] = row["dropBoxId"]
        return item

    wave_by_id = {w["id"]: _wave_item(w) for w in (tables.get("Wave") or [])}
    wave_sets = {}
    for row in (tables.get("Wave") or []):
        if row.get("setCode"):
            wave_sets.setdefault(row["setCode"], {})[row["slot"]] = row["id"]
    Data["waves"] = wave_by_id
    Data["waveSets"] = {code: [slots[i] for i in sorted(slots)] for code, slots in wave_sets.items()}

    # ---- Layer 基础区间与单层细调来自同一张表；实际层数据在运行时统一解析 ----
    layer_pools = {1: {"base": [], "tune": []}, 2: {"base": [], "tune": []}}
    for r in (tables.get("Layer") or []):
        ltype = r.get("type")
        if ltype not in layer_pools:
            raise KeyError(f"Layer[id={r.get('id')}].type 非法：{ltype!r}（应为 1=主线 / 2=极限）")
        ly = {"id": r["id"], "startLayer": r["startLayer"], "endLayer": r.get("endLayer"),
              "themeCodes": [s.strip() for s in r["themeCodes"].split(";") if s.strip()] if r.get("themeCodes") else None,
              "waveCount": r.get("waveCount"), "wavePick": r.get("wavePick"),
              "waveSwap": r.get("waveSwap") or None, "add": _monster_add(r),
              }
        for tier in ("normal", "elite", "strong", "boss"):
            for stat in ("Atk", "Hp", "Def"):
                field = tier + stat + "Multiplier"
                ly[field] = r.get(field)
        for key in ("hp", "atk", "def", "spd"):
            for suffix in ("Linear", "Quad10"):
                field = key + suffix
                if r.get(field) is not None:
                    ly[field] = r[field]
        layer_pools[ltype][r["ruleKind"]].append(_prune_none(ly))
    Data["layers"] = {"main": layer_pools[1], "trial": layer_pools[2]}

    # ---- modes ----
    modes = {}
    for r in (tables.get("Mode") or []):
        md = {"name": r["name"], "inheritAttrs": r["inheritAttrs"],
              "inheritSkills": r["inheritSkills"], "attrPermanent": r["attrPermanent"]}
        for opt in ("deathRestartWave", "deathEnds", "trialBasePoints", "trialBaseLayer", "unlockLayer", "backgroundWhileMain", "defaultSpeedCode"):
            if r.get(opt) is not None:
                md[opt] = r[opt]
        modes[r["code"]] = md
    Data["modes"] = modes

    # ---- speed / rank rules ----
    Data["speedRules"] = [
        _prune_none({
            "code": r["code"],
            "multiplier": r["multiplier"],
            "unlockLayer": r["unlockLayer"],
            "requiresAd": r["requiresAd"],
            "icon": _asset(r["assetId"]),
            "buffId": r.get("buffId"),
            "lockedText": textkey.get(r.get("lockedTextId")),
            "grantedText": textkey.get(r.get("grantedTextId")),
            "expiredText": textkey.get(r.get("expiredTextId")),
        })
        for r in sorted((tables.get("SpeedRule") or []), key=lambda x: x["id"])
    ]
    Data["rankRules"] = {
        modecode[r["modeId"]]: {
            "cloudKey": r["cloudKey"],
            "powerKey": r["powerKey"],
            "scoreBase": r["scoreBase"],
            "powerCap": r["powerCap"],
            "fetchLimit": r["fetchLimit"],
        }
        for r in (tables.get("RankRule") or [])
    }

    # ---- GM userId whitelist ----
    Data["gmWhitelist"] = [r["id"] for r in (tables.get("GM") or [])]

    # ---- bots ----
    bots = {}
    for r in (tables.get("Bot") or []):
        bots.setdefault(modecode[r["modeId"]], []).append(
            {"name": r["name"], "avatar": _asset(r.get("assetId")), "layer": r["layer"], "power": r["power"]})
    Data["bots"] = bots

    unlock = gen_system_config.read()['featureUnlock']
    Data['global']['autoSynthUnlockLayer'] = unlock['autoSynth']
    Data['modes']['trial']['unlockLayer'] = unlock['trial']
    return _prune_none(Data)


# ----------------------------- 外键完整性校验 -----------------------------

def atlas_frame_exists(asset_root, path):
    """已合图资源保留旧路径作为帧标识，校验图集元数据和实际页面。"""
    folder = os.path.join(asset_root, 'image', 'ui_atlases')
    try:
        with open(os.path.join(folder, 'common.json'), encoding='utf-8') as source:
            common = json.load(source)
        image = common['meta']['image']
        if (path.removesuffix('.png').replace('/', '__') in common['frames']
                and isinstance(image, str) and os.path.basename(image) == image
                and os.path.isfile(os.path.join(folder, image))):
            return True
    except (OSError, ValueError, KeyError, TypeError):
        pass
    # 旧技能逻辑路径由运行时的神通宫格映射接管。缺少映射时仍须拒绝导出。
    skill = re.fullmatch(r'image/skill_icons/(\w+)\.png', path)
    if skill:
        try:
            with open(os.path.join(asset_root, '..', 'scripts', 'ui_atlas_images.lua'), encoding='utf-8') as source:
                cells = source.read().split('local skillCells={', 1)[1].split('}', 1)[0]
            cell = re.search(r'\b' + re.escape(skill[1]) + r'\s*=\s*(\d+)\b', cells)
            return bool(cell and 1 <= int(cell[1]) <= 64 and os.path.isfile(os.path.join(folder, 'hero_skills.png')))
        except (OSError, IndexError):
            return False
    patterns = (
        (r'^image/fengshen_ui/(nav_.+_(?:normal|selected))\.png$', 'nav', ''),
        (r'^image/combat_power/glyphs/([^/]+)\.png$', 'glyphs', ''),
        (r'^image/Skill_Gen_([1-6])\.png$', 'hero_gems', 'item_30'),
        (r'^image/ui_dikuang_icon_0([1-8])\.png$', 'hero_equipment', 'equip_quality_'),
    )
    for pattern, group, prefix in patterns:
        match = re.fullmatch(pattern, path)
        if not match:
            continue
        folder = os.path.join(asset_root, 'image', 'ui_atlases')
        try:
            with open(os.path.join(folder, group + '.json'), encoding='utf-8') as source:
                atlas = json.load(source)
            image = atlas['meta']['image']
            suffix = {'hero_gems': '001', 'hero_equipment': '_helmet'}.get(group, '')
            return (prefix + match.group(1) + suffix in atlas['frames'] and isinstance(image, str)
                    and os.path.basename(image) == image and os.path.isfile(os.path.join(folder, image)))
        except (OSError, ValueError, KeyError, TypeError):
            return False
    return False


def validate_refs(tables):
    """依据 schema_def.FIELD_REFS / CONFIG_FK 校验每个外键 id 是否真实存在。
    返回错误串列表；空列表表示全部合法。"""
    errs = []
    exchange = gen_system_config.read()['exchange']
    quality_codes = {row.get('code') for row in (tables.get('Quality') or [])}
    for code in [exchange['unlockQuality'], *exchange['allowedQualities']]:
        if code not in quality_codes: errs.append(f'兑换规则品质不存在: {code}')
    quality_rows = {row.get('code'): row for row in (tables.get('Quality') or [])}
    for code in exchange['allowedQualities']:
        row = quality_rows.get(code, {})
        if not isinstance(row.get('num'), int) or not isinstance(row.get('ER'), int) or row['num'] < 1 or row['ER'] < 1:
            errs.append(f'允许兑换的品质缺少有效数量或奖励: {code}')
    cfg_by_key = {r.get("key"): r.get("value") for r in (tables.get("Config") or [])}
    pet = cfg_by_key.get("petUpgrade")
    if not isinstance(pet, dict):
        errs.append("Config.petUpgrade 必须为 JSON 对象")
    else:
        item_ids = {r.get("id") for r in (tables.get("Item") or [])}
        if pet.get("upgradeItemId") not in item_ids:
            errs.append("Config.petUpgrade.upgradeItemId 必须引用有效道具")
        chance = pet.get("essenceDropChance")
        if isinstance(chance, bool) or not isinstance(chance, (int, float)) or not 0 <= chance <= 1:
            errs.append("Config.petUpgrade.essenceDropChance 必须介于 0 和 1")
        for key in ("essencePerDrop", "maxLevel", "upgradeBaseCost", "upgradeCostPerLevel"):
            value = pet.get(key)
            if isinstance(value, bool) or not isinstance(value, int) or value < 1:
                errs.append(f"Config.petUpgrade.{key} 必须为正整数")
    for row in tables.get("Attr") or []:
        if not row.get("desc"):
            errs.append(f"Attr.{row.get('code')}: 缺少属性说明")
    for row in tables.get("Quality") or []:
        count, points = row.get("num"), row.get("ER")
        if row.get("code") in exchange['allowedQualities']:
            if not isinstance(count, int) or not isinstance(points, int) or count <= 0 or points <= 0:
                errs.append(f"Quality.{row.get('code')}: 兑换数量和属性点必须为正整数")
        elif count is not None or points is not None:
            errs.append(f"Quality.{row.get('code')}: 该品质不可配置兑换")
    targets = {"Asset", "Quality", "Monster", "Mode"}
    for cols in schema_def.FIELD_REFS.values():
        targets |= set(cols.values())
    for cols in schema_def.ARRAY_FIELD_REFS.values():
        targets |= {target for target, _ in cols.values()}
    id_sets = {n: {r["id"] for r in (tables.get(n) or [])} for n in targets}

    def check(label, val, target):
        if val is None:
            return
        vals = val if isinstance(val, list) else [val]
        for x in vals:
            if x not in id_sets.get(target, set()):
                errs.append(f"{label} = {x!r}，但 {target} 表中无此 id（有效 id：{sorted(id_sets.get(target, set()))}）")

    # 表内标量 / 数组外键
    for tname, cols in schema_def.FIELD_REFS.items():
        for r in (tables.get(tname) or []):
            for col, target in cols.items():
                value = r.get(col)
                if tname == "Buff" and col in ("targetStatusId", "triggerControlBuffId", "controlTypeId") and value == 0:
                    continue  # 0 表示该项不配置；其余值必须引用 Buff.id
                check(f"{tname}[id={r.get('id')}].{col}", value, target)

    # Config 竖排 value 列中的外键
    for r in (tables.get("Config") or []):
        key = r.get("key")
        spec = schema_def.CONFIG_FK.get(key)
        if not spec:
            continue
        target, _ = spec
        v = r.get("value")
        if key == "spine" and isinstance(v, dict):
            for sk in schema_def.ASSET_SPINE_SCALAR_KEYS:
                if sk in v:
                    check(f"Config.spine.{sk}", v[sk], target)
            for ak in schema_def.ASSET_SPINE_ARRAY_KEYS:
                if ak in v:
                    check(f"Config.spine.{ak}[]", v[ak], target)
        else:
            check(f"Config[{key}]", v, target)

    # 数组列内部的嵌套外键（如 Wave.mons = [[怪物id, 数量], ...]）
    for tname, cols in schema_def.ARRAY_FIELD_REFS.items():
        for r in (tables.get(tname) or []):
            for col, (target, idx) in cols.items():
                for pair in (r.get(col) or []):
                    if isinstance(pair, (list, tuple)) and len(pair) > idx:
                        check(f"{tname}[id={r.get('id')}].{col}[{pair[0]}]", pair[idx], target)

    # ------------------------------------------------------------------
    # 自定义嵌套 / 多态外键（Field_REFS 无法表达的部分）
    # ------------------------------------------------------------------
    drop_box_ids = {r["BoxId"] for r in (tables.get("Drop") or [])}
    item_ids = {r["id"] for r in (tables.get("Item") or [])}
    skill_ids = {r["id"] for r in (tables.get("Skill") or [])}
    buff_ids = {r["id"] for r in (tables.get("Buff") or [])}
    attr_ids = {r["id"] for r in (tables.get("Attr") or [])}

    # 主键与业务键唯一性（避免 dict 投影时后行静默覆盖前行）
    unique_fields = {
        "Attr": "code", "Quality": "code", "Text": "key", "Asset": "key",
        "Audio": "code", "Skill": "code", "Monster": "code", "Mode": "code", "Layer": "code",
        "SpeedRule": "code", "Config": "key", "Gem": "code", "GemDrop": "tier",
    }
    for tbl in schema_def.TABLES:
        rows = tables.get(tbl["name"]) or []
        ids = [r.get("id") for r in rows]
        if len(ids) != len(set(ids)):
            errs.append(f"{tbl['name']}.id 存在重复：{ids}")
        key_name = unique_fields.get(tbl["name"])
        if key_name:
            values = [r.get(key_name) for r in rows if r.get(key_name) is not None]
            if len(values) != len(set(values)):
                errs.append(f"{tbl['name']}.{key_name} 存在重复：{values}")

    gem_rows = tables.get("Gem") or []
    seen_gems = set()
    gem_kinds = {"zhuixing", "lianzhan", "pojia", "shouhu", "shisheng", "lieshou"}
    for r in gem_rows:
        key = (r.get("kind"), r.get("qualityId"))
        if key in seen_gems:
            errs.append(f"Gem 类型及品质重复: {key}")
        seen_gems.add(key)
        if r.get("kind") not in gem_kinds or (r.get("power") or 0) <= 0 or (r.get("dropWeight") or 0) < 0:
            errs.append(f"Gem[id={r.get('id')}] 类型、效果或权重非法")
    expected_gems = {(kind, row["id"]) for kind in gem_kinds for row in (tables.get("Quality") or [])}
    if seen_gems != expected_gems:
        errs.append(f"Gem 类型与品质组合不完整或多余: 缺少 {sorted(expected_gems - seen_gems)}")
    if not gem_rows or sum(r.get("dropWeight") or 0 for r in gem_rows) <= 0:
        errs.append("Gem 缺少有效掉落池")
    drops = tables.get("GemDrop") or []
    if {r.get("tier") for r in drops} != {"normal", "elite", "strong", "boss"}:
        errs.append("GemDrop 必须覆盖四种怪物类型")
    for r in drops:
        if not 0 <= (r.get("chance") or 0) <= 10000 or (r.get("guaranteedThroughLayer") or 0) < 0:
            errs.append(f"GemDrop[id={r.get('id')}] 概率或保底层数非法")
    settings = tables.get("GemSettings") or []
    if len(settings) != 1 or any((settings[0].get(k) or 0) <= 0 for k in ("unlockLayer", "bagCapacity", "secondSocketLayer", "thirdSocketLayer", "fourthSocketLayer")) or not (settings[0]["secondSocketLayer"] <= settings[0]["thirdSocketLayer"] <= settings[0]["fourthSocketLayer"]):
        errs.append("GemSettings 必须有一条有效容量与孔位配置")

    # 四项核心增量各有独立列；其他属性仅在 attrAdd 中填写。
    core_ids = {1, 2, 3, 4}
    for table_name in ("Layer", "Wave"):
        for r in (tables.get(table_name) or []):
            for key in ("hpAdd", "atkAdd", "defAdd", "spdAdd"):
                value = r.get(key)
                if value is not None and value < -9999:
                    errs.append(f"{table_name}[id={r.get('id')}].{key} 不得低于 -9999")
            seen = set()
            for aid, delta in (r.get("attrAdd") or []):
                if aid in core_ids:
                    errs.append(f"{table_name}[id={r.get('id')}].attrAdd 核心属性 {aid} 应填独立列")
                if aid in seen:
                    errs.append(f"{table_name}[id={r.get('id')}].attrAdd 属性 {aid} 重复")
                if delta < -9999:
                    errs.append(f"{table_name}[id={r.get('id')}].attrAdd 属性 {aid} 不得低于 -9999")
                seen.add(aid)
    for r in (tables.get("Wave") or []):
        if r.get("waveType") not in {"normal", "elite", "strong", "boss"}:
            errs.append(f"Wave[id={r.get('id')}].waveType 非法：{r.get('waveType')!r}")

    # 同一套规则覆盖所有层；区间不能有缺口或重叠，末段必须开放上限。
    wave_sets = {}
    wave_ids = {r["id"] for r in (tables.get("Wave") or [])}
    for r in (tables.get("Wave") or []):
        code, slot = r.get("setCode"), r.get("slot")
        if (code is None) != (slot is None):
            errs.append(f"Wave[id={r['id']}] setCode 和 slot 必须同时填写或同时留空")
        if code:
            if not isinstance(slot, int) or slot < 1:
                errs.append(f"Wave[id={r['id']}] slot 必须从 1 开始")
            elif slot in wave_sets.setdefault(code, {}):
                errs.append(f"Wave[{code}] slot={slot} 重复")
            else:
                wave_sets[code][slot] = r
    for code, slots in wave_sets.items():
        if sorted(slots) != list(range(1, len(slots) + 1)):
            errs.append(f"Wave[{code}] slot 必须从 1 连续编号")

    for mode in (1, 2):
        rows = [r for r in (tables.get("Layer") or []) if r.get("type") == mode]
        bases = sorted((r for r in rows if r.get("ruleKind") == "base"), key=lambda r: r.get("startLayer") or 0)
        tunes = [r for r in rows if r.get("ruleKind") == "tune"]
        if not bases or bases[0].get("startLayer") != 1:
            errs.append(f"Layer[{mode}] base 区间必须从第 1 层开始")
        expected_start = 1
        for i, r in enumerate(bases):
            start, end = r.get("startLayer"), r.get("endLayer")
            if start != expected_start:
                errs.append(f"Layer[id={r['id']}] base 起始层应为 {expected_start}，当前为 {start}")
            if end is None:
                if i != len(bases) - 1:
                    errs.append(f"Layer[id={r['id']}] 只有末段允许无上限")
            elif not isinstance(start, int) or end < start:
                errs.append(f"Layer[id={r['id']}] 终止层必须 >= 起始层")
            else:
                expected_start = end + 1
            for key in ("hp", "atk", "def", "spd"):
                for suffix in ("Linear", "Quad10"):
                    if r.get(key + suffix) is None:
                        errs.append(f"Layer[id={r['id']}].{key + suffix} base 必填")
        if bases and bases[-1].get("endLayer") is not None:
            errs.append(f"Layer[{mode}] 最后一段 base 必须开放上限")
        tune_layers = set()
        for r in tunes:
            floor = r.get("startLayer")
            if not isinstance(floor, int) or floor < 1 or r.get("endLayer") != floor:
                errs.append(f"Layer[id={r['id']}] tune 只能覆盖一个有效层")
            if floor in tune_layers:
                errs.append(f"Layer[{mode}] 第 {floor} 层 tune 重复")
            tune_layers.add(floor)
            if any(r.get(k + suffix) is not None for k in ("hp", "atk", "def", "spd") for suffix in ("Linear", "Quad10")):
                errs.append(f"Layer[id={r['id']}] tune 不允许改成长曲线系数，请用细调增量")
            base = next((b for b in bases if isinstance(floor, int) and b.get("startLayer", 0) <= floor and
                         (b.get("endLayer") is None or floor <= b["endLayer"])), None)
            if base:
                effective_codes = [s.strip() for s in (r.get("themeCodes") or base.get("themeCodes") or "").split(";") if s.strip()]
                effective_count = r.get("waveCount") or base.get("waveCount")
                effective_pick = r.get("wavePick") or base.get("wavePick")
                for code in effective_codes:
                    if code in wave_sets and effective_count:
                        eligible = [w for w in wave_sets[code].values() if effective_pick != "normal" or w.get("waveType") == "normal"]
                        if len(eligible) < effective_count:
                            errs.append(f"Layer[id={r['id']}] 覆写后主题 {code} 可用波数不足 {effective_count}")
                for index, _ in (base.get("waveSwap") or []) + (r.get("waveSwap") or []):
                    if effective_count and index > effective_count:
                        errs.append(f"Layer[id={r['id']}].waveSwap 波序超过覆写后波数")
        for r in rows:
            kind = r.get("ruleKind")
            if kind not in ("base", "tune"):
                errs.append(f"Layer[id={r['id']}].ruleKind 非法：{kind!r}")
                continue
            codes = [s.strip() for s in (r.get("themeCodes") or "").split(";") if s.strip()]
            if kind == "base" and (not codes or not r.get("waveCount") or not r.get("wavePick")):
                errs.append(f"Layer[id={r['id']}] base 必须配置主题、波数和选波方式")
            if r.get("wavePick") not in (None, "all", "normal"):
                errs.append(f"Layer[id={r['id']}].wavePick 非法")
            for code in codes:
                if code not in wave_sets:
                    errs.append(f"Layer[id={r['id']}] 主题 {code} 不存在")
                elif r.get("waveCount"):
                    eligible = [w for w in wave_sets[code].values() if r.get("wavePick") != "normal" or w.get("waveType") == "normal"]
                    if len(eligible) < r["waveCount"]:
                        errs.append(f"Layer[id={r['id']}] 主题 {code} 可用波数不足 {r['waveCount']}")
            if r.get("waveCount") is not None and r["waveCount"] < 1:
                errs.append(f"Layer[id={r['id']}].waveCount 必须 >= 1")
            seen_swap = set()
            for index, wid in (r.get("waveSwap") or []):
                if wid not in wave_ids or index < 1:
                    errs.append(f"Layer[id={r['id']}].waveSwap 无效：{index};{wid}")
                if index in seen_swap:
                    errs.append(f"Layer[id={r['id']}].waveSwap 波序 {index} 重复")
                seen_swap.add(index)
                if r.get("waveCount") and index > r["waveCount"]:
                    errs.append(f"Layer[id={r['id']}].waveSwap 波序超过本规则波数")

    config_rows = tables.get("Config") or []
    config = {r["key"]: r.get("value") for r in config_rows}

    # Wave 单波怪物数不得超过运行时布局上限
    on_screen_max = config.get("onScreenMax")
    if on_screen_max is not None:
        for r in (tables.get("Wave") or []):
            total = sum(int(pair[1]) for pair in (r.get("mons") or []))
            if total > on_screen_max:
                errs.append(f"Wave[id={r.get('id')}] 怪物数 {total} 超过 Config.onScreenMax={on_screen_max}")

    # Skill 触发条件必填，禁止运行时用业务默认值兜底
    required_by_trigger = {
        "cooldown": ("trigger_cd",),
        "on_attack_count": ("trigger_count",),
        "on_hit_taken": ("trigger_count",),
        "hp_below": ("trigger_cd", "trigger_thresh"),
        "on_kill": ("trigger_cd",),
        "on_crit": ("trigger_count",),
        "on_basic_crit_extra": ("trigger_count",),
        "on_dodge": ("trigger_count",),
        "on_shield_break": ("trigger_count",),
    }
    for r in (tables.get("Skill") or []):
        for field in required_by_trigger.get(r.get("trigger_type"), ()):
            if r.get(field) is None:
                errs.append(f"Skill[id={r.get('id')}].{field} 为必填（trigger_type={r.get('trigger_type')}）")
        for effect in (r.get("effects") or []):
            if effect.get("type") == "shield" and effect.get("duration") is None:
                errs.append(f"Skill[id={r.get('id')}] shield 效果缺少 duration")

    # 20 原型 × 8 品质、两条条件增益与一条双技能羁绊必须完整且逐档不倒退。
    families = tables.get("SkillFamily") or []
    skill_rows = tables.get("Skill") or []
    buff_rows = [r for r in (tables.get("Buff") or []) if r.get("familyId") is not None]
    bond_rows = tables.get("SkillBond") or []
    quality_ids = {r["id"] for r in (tables.get("Quality") or [])}
    if len(families) != 20 or len(skill_rows) != 160 or len(buff_rows) != 40 or len(bond_rows) != 10:
        errs.append(f"技能规模必须为 20 原型/160 技能/现有 Buff 表内 40 条条件增益/10 羁绊，当前为 {len(families)}/{len(skill_rows)}/{len(buff_rows)}/{len(bond_rows)}")
    family_names = {r["id"]: r["name"] for r in families}
    buff_by_id = {r["id"]: r for r in buff_rows}
    bond_by_id = {r["id"]: r for r in bond_rows}
    type_rows_for_buff = tables.get("TypeDefine") or []
    event_defs = {r["id"]: r for r in type_rows_for_buff if r["domain"] == "buff_event"}
    effect_defs = {r["id"]: r for r in type_rows_for_buff if r["domain"] == "buff_effect"}
    control_buff_types = {r["value"] for r in type_rows_for_buff
                          if r["domain"] == "buff" and r["code"] in ("stun", "silence", "confuse")}
    all_buff_by_id = {r["id"]: r for r in (tables.get("Buff") or [])}
    for buff in buff_rows:
        label = f"Buff[id={buff['id']}]"
        if buff.get("unit") not in (0, 1):
            errs.append(f"{label}.unit 必须是 0=点数或 1=万分比")
        event_def = event_defs.get(buff.get("eventTypeId"))
        effect_def = effect_defs.get(buff.get("effectTypeId"))
        if event_def is None or effect_def is None:
            errs.append(f"{label} eventTypeId/effectTypeId 必须引用对应域的 TypeDefine.id")
        event_code = event_def["value"] if event_def else None
        effect_code = effect_def["value"] if effect_def else None
        if buff.get("targetStatusId") is None:
            errs.append(f"{label}.targetStatusId 须填 0 或目标持续 Buff.id")
        for field in ("triggerControlBuffId", "controlTypeId"):
            control_buff_id = buff.get(field)
            if control_buff_id is None:
                errs.append(f"{label}.{field} 须填 0 或控制 Buff.id")
            elif control_buff_id != 0:
                control_buff = all_buff_by_id.get(control_buff_id)
                if control_buff and control_buff.get("BuffType") not in control_buff_types:
                    errs.append(f"{label}.{field} 必须引用眩晕、沉默或混乱 Buff.id")
        for field, allowed in (("countWindow", (0, 1, 2, 3, 4)),
                               ("targetTypeId", (0, 1)),
                               ("effectScope", (0, 1, 2)),
                               ("syncCurrentHp", (0, 1))):
            if buff.get(field) not in allowed:
                errs.append(f"{label}.{field} 枚举值无效")
        for field, maximum in (("minTargets", 99), ("selfHpMaxRate", 10000),
                               ("investMinRate", 10000)):
            value = buff.get(field)
            if type(value) is not int or not 0 <= value <= maximum:
                errs.append(f"{label}.{field} 必须是 0～{maximum} 的整数")
        count = buff.get("eventCount")
        if type(count) is not int or count < 1 or (buff.get("countWindow") == 0 and count != 1):
            errs.append(f"{label}.eventCount 与计数窗口不匹配")
        if buff.get("investMinRate", 0) > 0 and buff.get("investAttr1Id") is None:
            errs.append(f"{label} 有加点比例门槛但缺少投入属性")
        if buff.get("investMinRate") == 0 and any(buff.get(f) is not None for f in ("investAttr1Id", "investAttr2Id")):
            errs.append(f"{label} 没有加点比例门槛却填写了投入属性")
        if effect_code == 1 and buff.get("AttrId") is None:
            errs.append(f"{label} 属性增益缺少 AttrId")
        if effect_code != 1 and buff.get("AttrId") is not None:
            errs.append(f"{label} 非属性增益不应填写 AttrId")
        if buff.get("syncCurrentHp") == 1 and (effect_code, buff.get("AttrId")) != (1, 1):
            errs.append(f"{label} 仅最大生命增益可同步当前生命")
        if buff.get("triggerControlBuffId") and event_code != 9:
            errs.append(f"{label} 触发控制 Buff 筛选只能用于控制成功事件")
        if buff.get("countWindow") == 4 and event_code != 4:
            errs.append(f"{label} 单次护盾窗口只能用于护盾受击")
        if buff.get("BaseValue") is not None:
            errs.append(f"{label}.BaseValue 与 Skill 逐品质强度重复，技能条件增益应留空")
        if type(buff.get("internalCooldownRounds")) is not int or buff["internalCooldownRounds"] < 0:
            errs.append(f"{label}.internalCooldownRounds 必须是非负整数")
    for bond in bond_rows:
        if bond.get("unit") not in (0, 1):
            errs.append(f"SkillBond[id={bond['id']}].unit 必须是 0=点数或 1=万分比")
        rules = bond.get("runtimeEffects") or []
        if not isinstance(rules, list) or not rules or any(
            not isinstance(rule, dict) or not rule.get("event") or not rule.get("type") for rule in rules
        ):
            errs.append(f"SkillBond[id={bond['id']}].runtimeEffects 必须含 event/type 完整的运行规则")
    for family_id, family_name in family_names.items():
        variants = sorted((r for r in skill_rows if r.get("familyId") == family_id), key=lambda r: r["qualityId"])
        if {r["qualityId"] for r in variants} != quality_ids or len(variants) != len(quality_ids):
            errs.append(f"SkillFamily[id={family_id}] 必须每品质恰好一本技能书")
        for sequence in (1, 2):
            matches = [r for r in buff_rows if r.get("familyId") == family_id and r.get("sequence") == sequence]
            if len(matches) != 1 or matches[0].get("minQualityId") != (3 if sequence == 1 else 5):
                errs.append(f"SkillFamily[id={family_id}] 第 {sequence} 条增益缺失或开放品质不符")
        if sum(family_id in (r.get("memberAId"), r.get("memberBId")) for r in bond_rows) != 1:
            errs.append(f"SkillFamily[id={family_id}] 必须恰属一条羁绊")
        for r in variants:
            qid = r["qualityId"]
            if r["name"] != family_name:
                errs.append(f"Skill[id={r['id']}] 名称与原型不符")
            for sequence in (1, 2):
                buff = buff_by_id.get(r.get(f"buff{sequence}Id"))
                value = r.get(f"buff{sequence}Value")
                if buff is None or buff["familyId"] != family_id or buff["sequence"] != sequence or buff.get("BuffType") != 401:
                    errs.append(f"Skill[id={r['id']}] 第 {sequence} 条增益引用错误")
                elif (value is None) == (qid >= buff["minQualityId"]):
                    errs.append(f"Skill[id={r['id']}] 第 {sequence} 条增益开放值错误")
                elif value is not None and (type(value) is not int or value <= 0):
                    errs.append(f"Skill[id={r['id']}] 第 {sequence} 条增益强度必须是正整数")
            bond = bond_by_id.get(r.get("bondId"))
            if bond is None or family_id not in (bond["memberAId"], bond["memberBId"]):
                errs.append(f"Skill[id={r['id']}] 羁绊引用错误")
            elif (r.get("bondValue") is None) == (qid >= bond["minQualityId"]):
                errs.append(f"Skill[id={r['id']}] 羁绊开放值错误")
            elif r.get("bondValue") is not None and (type(r["bondValue"]) is not int or r["bondValue"] <= 0):
                errs.append(f"Skill[id={r['id']}] 羁绊强度必须是正整数")
        for field in ("buff1Value", "buff2Value", "bondValue"):
            values = [r[field] for r in variants if r.get(field) is not None]
            if any(b < a for a, b in zip(values, values[1:])):
                errs.append(f"SkillFamily[id={family_id}] {field} 强度倒退")

    # 每条合成规则的目标品质必须至少有一个技能，否则会消耗材料却无法产出。
    skill_quality_ids = {r.get("qualityId") for r in (tables.get("Skill") or [])}
    for r in (tables.get("QualityRule") or []):
        if r.get("toQualityId") not in skill_quality_ids:
            errs.append(
                f"QualityRule[id={r.get('id')}].toQualityId={r.get('toQualityId')} 没有对应技能池"
            )

    # 技能槽按 Config 数组下标从 1 连续编号；数组长度即槽位数量
    config_values = {r.get("key"): r.get("value") for r in (tables.get("Config") or [])}
    crazy_time = config_values.get("crazyTime")
    if crazy_time is not None:
        if not isinstance(crazy_time, dict) or not isinstance(crazy_time.get("enabled"), bool):
            errs.append("Config.crazyTime.enabled 必须是布尔值")
        else:
            slots = crazy_time.get("slots")
            if not isinstance(slots, list) or len(slots) != 32 or any(
                isinstance(value, bool) or not isinstance(value, int) or value < 1 for value in slots
            ):
                errs.append("Config.crazyTime.slots 必须有32格，且每格奖励须为大于等于1的整数")
            for key in ("turns", "spinSeconds"):
                value = crazy_time.get(key)
                if isinstance(value, bool) or not isinstance(value, int) or value < 1:
                    errs.append(f"Config.crazyTime.{key} 必须为正整数")
    slot_unlocks = config_values.get("skillSlotUnlockLayers")
    if not isinstance(slot_unlocks, list) or not slot_unlocks:
        errs.append("Config.skillSlotUnlockLayers 必须是非空数组")
    else:
        for i, layer in enumerate(slot_unlocks, 1):
            if isinstance(layer, bool) or not isinstance(layer, int) or layer < 0:
                errs.append(f"Config.skillSlotUnlockLayers[{i}] 必须是大于等于 0 的整数，当前为 {layer!r}")
        if all(isinstance(v, int) and not isinstance(v, bool) for v in slot_unlocks):
            if any(slot_unlocks[i] < slot_unlocks[i - 1] for i in range(1, len(slot_unlocks))):
                errs.append(f"Config.skillSlotUnlockLayers 必须按解锁层非递减排列，当前为 {slot_unlocks}")

    # 排行榜 score 的 power 区间必须小于层编码基数
    for r in (tables.get("RankRule") or []):
        if r.get("powerCap", 0) >= r.get("scoreBase", 0):
            errs.append(f"RankRule[id={r.get('id')}] powerCap 必须小于 scoreBase")

    # 类型码在同一 domain 内语义键和值都唯一
    type_rows = tables.get("TypeDefine") or []
    for domain in {r.get("domain") for r in type_rows}:
        rows = [r for r in type_rows if r.get("domain") == domain]
        codes = [r.get("code") for r in rows]
        values = [r.get("value") for r in rows]
        if len(codes) != len(set(codes)) or len(values) != len(set(values)):
            errs.append(f"TypeDefine[{domain}] code/value 必须唯一")

    # 表内正式资源路径必须真实存在
    asset_root = os.path.join(ROOT, "assets")
    for table_name, rows, field in (
        ("Asset", tables.get("Asset") or [], "path"),
        ("Audio", tables.get("Audio") or [], "path"),
    ):
        for r in rows:
            path = r.get(field)
            if path and not os.path.isfile(os.path.join(asset_root, *path.split("/"))) and not atlas_frame_exists(asset_root, path):
                errs.append(f"{table_name}[id={r.get('id')}].{field} 文件不存在：{path}")

    # Wave.dropBoxId -> Drop.BoxId（非主键，按运行时箱键校验）
    for r in (tables.get("Wave") or []):
        v = r.get("dropBoxId")
        if v is not None and v not in drop_box_ids:
            errs.append(f"Wave[id={r.get('id')}].dropBoxId = {v!r}，但 Drop 表中无此 BoxId（有效 BoxId：{sorted(drop_box_ids)}）")

    # Item.parameter 多态外键：类型码来自 TypeDefine
    item_types = {r["code"]: r["value"] for r in type_rows if r.get("domain") == "item"}
    param_target = {
        item_types.get("skill_book"): ("Skill", skill_ids),
        item_types.get("drop_box"): ("Drop.BoxId", drop_box_ids),
        item_types.get("buff"): ("Buff", buff_ids),
    }
    param_target.pop(None, None)
    for r in (tables.get("Item") or []):
        t, p = r.get("type"), r.get("parameter")
        if p is not None and t in param_target:
            tname, idset = param_target[t]
            if p not in idset:
                errs.append(f"Item[id={r.get('id')}].parameter = {p!r}（type={t}），但 {tname} 中无此 id")
        # Item.attributeIncome 内 attrId -> Attr
        for a in (r.get("attributeIncome") or []):
            if len(a) >= 1 and a[0] not in attr_ids:
                errs.append(f"Item[id={r.get('id')}].attributeIncome attrId = {a[0]!r}，但 Attr 表中无此 id")

    # 每个品质技能恰有一本同品质技能书；道具 id 与技能 id 使用固定偏移。
    skills_by_id = {r["id"]: r for r in (tables.get("Skill") or [])}
    skill_book_type = item_types.get("skill_book")
    books = [r for r in (tables.get("Item") or []) if r.get("type") == skill_book_type]
    book_targets = [r.get("parameter") for r in books]
    if len(books) != len(skills_by_id) or len(book_targets) != len(set(book_targets)):
        errs.append("Item 技能书必须与 Skill 一一对应，且每个 Skill 只对应一本书")
    for book in books:
        skill = skills_by_id.get(book.get("parameter"))
        if skill and book.get("quality") != skill.get("qualityId"):
            errs.append(f"Item[id={book['id']}] 品质与 Skill[id={skill['id']}] 不一致")
        if skill and book["id"] != 2000 + skill["id"]:
            errs.append(f"Item[id={book['id']}] 必须等于 2000 + Skill[id={skill['id']}]")
    if {r["id"] for r in books} != set(range(2001, 2161)):
        errs.append("Item 技能书编号必须连续为 2001～2160")

    # Drop.Reward 内 ItemId -> Item；RewardRandomCount 内 BoxId -> Drop.BoxId（自引用）
    for r in (tables.get("Drop") or []):
        rw = r.get("Reward")
        if rw and len(rw) >= 1 and rw[0] not in item_ids:
            errs.append(f"Drop[id={r.get('id')}].Reward ItemId = {rw[0]!r}，但 Item 表中无此 id")
        rc = r.get("RewardRandomCount")
        if rc and len(rc) >= 1 and rc[0] not in drop_box_ids:
            errs.append(f"Drop[id={r.get('id')}].RewardRandomCount BoxId = {rc[0]!r}，但 Drop 表中无此 BoxId")
        unlock = r.get("DropUnlock")
        if unlock:
            if len(unlock) != 2:
                errs.append(f"Drop[id={r.get('id')}].DropUnlock 必须为 [条件类型,参数]，当前为 {unlock!r}")
            elif unlock[0] != 1:
                errs.append(f"Drop[id={r.get('id')}].DropUnlock 条件类型仅支持 1（历史最高层），当前为 {unlock[0]!r}")
            elif unlock[1] < 1:
                errs.append(f"Drop[id={r.get('id')}].DropUnlock 层数必须 >= 1，当前为 {unlock[1]!r}")

    # 两类战斗掉落箱均覆盖 160 本技能书；开放层仍由 DropUnlock 逐条控制。
    quality_unlocks = sorted(tables.get("QualityUnlock") or [], key=lambda r: r["maxLayer"])
    first_quality_layer = {}
    for quality in range(1, 9):
        for i, rule in enumerate(quality_unlocks):
            if rule["maxQualityId"] >= quality:
                first_quality_layer[quality] = 1 if i == 0 else quality_unlocks[i - 1]["maxLayer"] + 1
                break
    book_by_id = {r["id"]: r for r in books}
    for box_id in (1001, 1002):
        entries = [r for r in (tables.get("Drop") or []) if r["BoxId"] == box_id
                   and r.get("Reward") and r["Reward"][0] in book_by_id]
        rewards = [r["Reward"][0] for r in entries]
        if len(entries) != 160 or set(rewards) != set(book_by_id) or len(set(rewards)) != 160:
            errs.append(f"Drop.BoxId={box_id} 必须恰好覆盖 160 本技能书，每本一次")
        for entry in entries:
            item = book_by_id[entry["Reward"][0]]
            unlock = entry.get("DropUnlock")
            required = first_quality_layer.get(item["quality"])
            if not unlock or len(unlock) != 2 or unlock[0] != 1 or required is None or unlock[1] < required:
                errs.append(f"Drop[id={entry['id']}] 技能书开放层不得早于品质开放层 {required}")

    return errs


# ----------------------------- 等价校验 -----------------------------

def _diff(a, b, path, out, limit=30):
    if len(out) >= limit:
        return
    # 空容器视为等价（Lua 中 {} 既可能是空数组也可能是空表）
    if isinstance(a, (list, dict)) and isinstance(b, (list, dict)) and len(a) == 0 and len(b) == 0:
        return
    if type(a) != type(b):
        # 数字 int/float 视为可比
        if isinstance(a, (int, float)) and isinstance(b, (int, float)):
            if a != b:
                out.append(f"{path}: 数值不等 {a!r} != {b!r}")
            return
        out.append(f"{path}: 类型不同 {type(a).__name__} != {type(b).__name__}")
        return
    if isinstance(a, dict):
        ka, kb = set(a), set(b)
        for k in ka - kb:
            out.append(f"{path}.{k}: 仅存在于原表")
        for k in kb - ka:
            out.append(f"{path}.{k}: 仅存在于新表")
        for k in ka & kb:
            _diff(a[k], b[k], f"{path}.{k}", out, limit)
    elif isinstance(a, list):
        if len(a) != len(b):
            out.append(f"{path}: 数组长度 {len(a)} != {len(b)}")
        for i in range(min(len(a), len(b))):
            _diff(a[i], b[i], f"{path}[{i}]", out, limit)
    else:
        if a != b:
            out.append(f"{path}: 值不等 {a!r} != {b!r}")


def verify(orig_text, new_data):
    # 现 data.lua 为单表格式（local Data = { ... }），用 parse_lua_table 取首个顶层表；
    # parse_data_file 仅兼容旧的 Data.xxx = {} 多段写法，已不适用。
    orig = parse_lua_table(orig_text)
    diffs = []
    _diff(orig, new_data, "Data", diffs)
    return (len(diffs) == 0), diffs


# ----------------------------- 主流程 -----------------------------

def main():
    ap = argparse.ArgumentParser(description="Luban 数据表 -> data.lua 生成器")
    ap.add_argument("--from-seed", action="store_true", help="直接从 seed_data.py 还原")
    ap.add_argument("--datas-dir", default=DATAS_DIR, help="Excel 数据目录")
    ap.add_argument("--out", default=OUT_LUA, help="输出 data.lua 路径")
    ap.add_argument("--apply", action="store_true", help="校验通过后写回 data.lua（自动备份）")
    ap.add_argument("--check", action="store_true", help="仅校验，不写文件")
    ap.add_argument("--allow-change", action="store_true", help="确认检查过差异后允许写入变更")
    ap.add_argument("--only", nargs="+", help="仅导出指定顶层配置；其他部分沿用现有 data.lua")
    args = ap.parse_args()

    system_text = gen_system_config.build()
    if not gen_system_config.OUTPUT.exists() or gen_system_config.OUTPUT.read_text(encoding='utf8') != system_text:
        raise SystemExit('扩展系统 Lua 与源表不一致；核对后先运行 py -3 Luban/gen_system_config.py --apply --allow-change')

    if args.from_seed:
        tables = load_tables_from_seed()
        src = "seed_data.py"
    else:
        tables = load_tables_from_excel(args.datas_dir)
        src = args.datas_dir

    new_data = reconstruct(tables)

    if args.only:
        if not os.path.exists(args.out):
            raise SystemExit('--only 需要已有 data.lua 以保留其他配置')
        unknown = set(args.only) - set(new_data)
        if unknown:
            raise SystemExit('--only 包含未知配置: ' + ', '.join(sorted(unknown)))
        with open(args.out, 'r', encoding='utf-8') as source:
            existing = parse_lua_table(source.read())
        for key in args.only:
            existing[key] = new_data[key]
        new_data = existing
        print('[范围] 仅重新生成: ' + ', '.join(args.only))

    if not os.path.exists(args.out):
        print(f"[skip] 未找到原 data.lua（{args.out}），跳过等价校验")
        equivalent = True
        diffs = []
    else:
        with open(args.out, "r", encoding="utf-8") as f:
            orig_text = f.read()
        equivalent, diffs = verify(orig_text, new_data)

    ref_errs = validate_refs(tables)
    if ref_errs:
        print(f"[外键校验] 发现 {len(ref_errs)} 处无效引用：")
        for e in ref_errs[:20]:
            print("   -", e)
    else:
        print("[外键校验] 全部外键 id 合法 ✓")

    print(f"数据源        : {src}")
    print(f"重建顶层键    : {', '.join(sorted(new_data.keys()))}")
    if equivalent:
        print(f"[校验] 与现有 {args.out} 完全等价 ✓")
    else:
        print(f"[校验] 存在差异（共 {len(diffs)} 处，显示前 {min(len(diffs),30)} 处）：")
        for d in diffs[:30]:
            print("   -", d)

    # 外键/业务合法性与“是否和旧 data.lua 等价”是两件事：
    # --apply 只允许写入预期的数据变更，绝不能绕过非法引用。
    if ref_errs:
        print("[中止] 配置合法性校验未通过，禁止写入 data.lua。")
        sys.exit(1)

    if args.apply and os.path.abspath(args.out) == os.path.abspath(OUT_LUA):
        pending = [r for r in (tables.get("Skill") or []) if r.get("executionStatus") != "ready"]
        if pending:
            print(f"[中止] {len(pending)} 个技能尚未标记为 ready；请先验证技能品质、条件增益与羁绊可由正式运行时执行，再生成正式 data.lua。")
            sys.exit(1)

    if args.check:
        sys.exit(0 if equivalent else 1)

    if args.apply and os.path.exists(args.out) and not equivalent and not args.allow_change:
        print("[中止] 存在差异；核对差异后使用 --apply --allow-change。")
        sys.exit(1)

    if not equivalent and not args.apply:
        print("[中止] 等价校验未通过，未写入 data.lua。请先修复重建逻辑或加 --apply 强制。")
        sys.exit(1)

    content = build_data_file(new_data)
    if os.path.exists(args.out):
        source = open(args.out, "r", encoding="utf-8").read()
        pattern = r"(?m)(--\[(=+)\[.*?\]\2\]\r?\n)([^\r\n]+)"
        for match in re.finditer(pattern, source, re.S | re.M):
            block, anchor = match.group(1), match.group(3)
            if content.count(anchor) != 1:
                raise ValueError("无法唯一恢复保留注释位置: " + anchor)
            content = content.replace(anchor, block + anchor, 1)
    if args.apply:
        if os.path.exists(args.out):
            backup_dir = os.path.join(ROOT, ".local", "data-table-backups")
            os.makedirs(backup_dir, exist_ok=True)
            bak = os.path.join(backup_dir, "data-" + datetime.now().strftime("%Y%m%d-%H%M%S-%f") + ".lua")
            shutil.copy2(args.out, bak)
            print(f"[备份] 原文件已备份到 {bak}")
        with open(args.out, "w", encoding="utf-8") as f:
            f.write(content)
        print(f"[写入] 已生成 {args.out}")
    else:
        print("[信息] 未使用 --apply，未覆盖 data.lua（当前 data.lua 保持不变）。")


if __name__ == "__main__":
    main()
