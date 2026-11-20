"""技能表策划字段与运行时技能效果字段的对应关系。"""

TRIGGERS = {
    "cooldown": "冷却触发", "on_attack_count": "普攻次数触发",
    "on_hit_taken": "受击次数触发", "hp_below": "生命低于阈值触发",
    "on_kill": "击杀触发", "on_crit": "暴击次数触发", "on_basic_crit_extra": "普攻暴击追加", "on_dodge": "闪避触发",
    "on_shield_break": "护盾破裂触发",
}
TARGETS = {"current": "当前目标", "self": "自身", "all": "所有敌人", "attacker": "攻击者"}
EFFECT_TYPES = {
    "direct_damage": "直接伤害", "lifesteal_damage": "吸血伤害", "heal": "治疗",
    "shield": "护盾", "thorns": "反伤", "buff_attr": "属性增益", "missing_hp_amp": "损血增伤",
    "armor_break": "破甲", "cooldown_reduce": "冷却减少", "apply_control": "施加控制", "reduce_acc": "降低命中",
}
VALUE_MAPS = {"attr": {"hp": "生命", "atk": "攻击", "def": "防御", "spd": "速度", "crit": "暴击", "acc": "命中", "evasion": "闪避", "effectHit": "效果命中", "controlResist": "控制抵抗", "lifesteal": "吸血", "combo": "连击", "counter": "反击"},
              "control": {"confuse": "混乱", "stun": "眩晕", "silence": "沉默"},
              "cooldownKillLimit": {"round": "每回合"},
              "extendTargetStatusOnCrit.onceKey": {"armor_break_crit_extend": "破甲暴击延长"}}

# 路径代表重建的运行时字段；名称用于表头与字段说明。
PARAMS = {
    "power.atk": "攻击系数", "power.hp": "最大生命系数", "power.def": "防御系数", "power.spd": "速度系数",
    "power.acc": "命中系数", "power.fixed": "固定数值", "critPower.atk": "暴击额外攻击系数",
    "type": "效果类型", "attr": "增益属性", "control": "控制类型", "duration": "持续回合",
    "canCrit": "可暴击", "trueHit": "必定命中", "trueDamage": "真实伤害", "trueHpDamage": "生命系数真实伤害", "permanent": "永久生效",
    "targetHpBelow": "目标生命比例阈值", "bonusMultiplier": "阈值伤害倍率", "lifesteal": "吸血比例",
    "ratio": "破甲比例", "rounds": "减少冷却回合", "value": "效果固定值（如降命中）", "scale": "损血增伤系数", "baseChance": "基础触发概率", "effectScale": "效果命中对控制概率的系数",
    "roundCapTargetHpRate": "每回合反伤目标生命上限比例", "nextBasicFireRate": "下次普攻追加火焰比例",
    "nextBasicSpeedRate": "下次普攻速度系数比例", "allowComboFire": "连击可触发追加火焰",
    "playerHpBelowBonus.threshold": "自身生命比例阈值", "playerHpBelowBonus.rate": "低血额外吸血比例",
    "blockControlOnce": "抵挡一次控制", "shieldAbsorbBonusRate": "护盾吸收反伤加成比例",
    "refundNextHitRate": "治疗后下次受击返还比例", "overhealToShield": "溢出治疗转护盾开关",
    "shieldCapHpRate": "护盾生命上限比例", "absorbHealRate": "吸收伤害治疗比例", "absorbHealCapHpRate": "吸收治疗生命上限比例",
    "killShieldPower.def": "击杀护盾防御系数", "killShieldDuration": "击杀护盾持续回合",
    "healToShield": "治疗转护盾比例", "expireHealRate": "护盾到期治疗比例", "breakRecastRate": "护盾破裂重施比例",
    "eliteBossAllowed": "对精英首领生效", "eliteBossKillHealRate": "精英首领补偿治疗比例",
    "secondaryLowestHpRate": "次目标最低生命伤害比例", "damageOnControlFailRate": "控制失败追加伤害比例",
    "bossFailRate": "首领控制失败补偿比例", "bossFailCapHpRate": "首领补偿生命上限比例",
    "minHitTargets": "最少命中目标数", "markedKillSplashRate": "标记击杀溅射比例", "markedStatusId": "标记Buff编号",
    "burnKillSplash": "灼烧击杀溅射", "burnEveryNthHit": "每N次命中施加灼烧", "burnDuration": "灼烧持续回合", "burnRate": "灼烧伤害比例",
    "cooldownReduceOnKill": "击杀减少冷却回合", "cooldownKillLimit": "击杀减冷却次数周期",
    "attackDownEveryNthReflect": "每N次反伤降低攻击", "attackDownRate": "降低攻击比例", "attackDownDuration": "降低攻击持续回合",
    "lethalSaveOnce": "一次致命保护", "firstCritAttackPower": "首次暴击额外攻击系数", "freeNextActiveAfterConsecutiveKills": "连续击杀免冷却门槛",
    "killSplashRate": "击杀溅射比例", "debuffedTargetMaxHpRate": "负面状态目标生命伤害比例", "bossCapMaxHpRate": "首领生命伤害上限比例",
    "godBossNextCritRate": "首领下次暴击率加成", "ownCritReducesNextTriggerCount": "自身暴击减少下次触发次数",
    "markConsumableByOtherExecuteSkills": "标记可由其他斩杀技能消耗",
    "applyCritVulnerability.buffId": "暴击易伤Buff编号", "applyCritVulnerability.duration": "暴击易伤持续回合", "applyCritVulnerability.rate": "暴击易伤比例",
    "nextCastPowerRateOnMultiHit.minTargets": "多目标下次施法加成门槛", "nextCastPowerRateOnMultiHit.rate": "多目标下次施法加成比例",
    "lowestHpExtraPowerOnMultiHit.minTargets": "最低生命追加门槛目标数", "lowestHpExtraPowerOnMultiHit.power.atk": "最低生命追加攻击系数",
    "primaryExtraPowerOnMultiHit.minTargets": "主目标追加门槛目标数", "primaryExtraPowerOnMultiHit.power.spd": "主目标追加速度系数",
    "markOnExecute.buffId": "斩杀标记Buff编号", "markOnExecute.duration": "斩杀标记持续回合",
    "sameSkillMarkBonus.buffId": "同技能标记Buff编号", "sameSkillMarkBonus.rate": "同技能标记加成比例",
    "targetStatusDamageBonus.buffId": "目标状态增伤Buff编号", "targetStatusDamageBonus.rate": "目标状态增伤比例",
    "extendConfuseOnHit.buffId": "命中延长混乱Buff编号", "extendConfuseOnHit.rounds": "命中延长混乱回合", "extendConfuseOnHit.oncePerTarget": "每目标限一次延长混乱",
    "consecutiveTargetSpeedBonus.power.spd": "连续目标追加速度系数",
    "targetMarkExtraPower.buffId": "目标标记追加Buff编号", "targetMarkExtraPower.power.atk": "目标标记追加攻击系数", "targetMarkExtraPower.consume": "追加时消耗标记",
    "extendTargetStatusOnCrit.buffId": "暴击延长状态Buff编号", "extendTargetStatusOnCrit.rounds": "暴击延长状态回合", "extendTargetStatusOnCrit.onceKey": "暴击延长唯一标记",
}

BOOL_PATHS = {"canCrit", "trueHit", "trueDamage", "trueHpDamage", "permanent", "allowComboFire", "blockControlOnce", "eliteBossAllowed", "markConsumableByOtherExecuteSkills", "burnKillSplash", "lethalSaveOnce", "extendConfuseOnHit.oncePerTarget", "targetMarkExtraPower.consume"}
TEXT_PATHS = {"attr", "control", "cooldownKillLimit", "extendTargetStatusOnCrit.onceKey"}
INT_PATHS = {"duration", "rounds", "value", "power.fixed", "overhealToShield", "killShieldDuration", "ownCritReducesNextTriggerCount", "burnEveryNthHit", "burnDuration", "minHitTargets", "markedStatusId", "cooldownReduceOnKill", "attackDownEveryNthReflect", "attackDownDuration", "freeNextActiveAfterConsecutiveKills", "applyCritVulnerability.buffId", "applyCritVulnerability.duration", "nextCastPowerRateOnMultiHit.minTargets", "lowestHpExtraPowerOnMultiHit.minTargets", "primaryExtraPowerOnMultiHit.minTargets", "markOnExecute.buffId", "markOnExecute.duration", "sameSkillMarkBonus.buffId", "targetStatusDamageBonus.buffId", "extendConfuseOnHit.buffId", "extendConfuseOnHit.rounds", "targetMarkExtraPower.buffId", "extendTargetStatusOnCrit.buffId", "extendTargetStatusOnCrit.rounds"}

def field_name(path):
    return "param_" + path.replace(".", "__")

def field_type(path):
    return "int" if path in BOOL_PATHS else "string" if path in TEXT_PATHS else "int" if path in INT_PATHS else "float"

def decode_value(value, mapping, field):
    inverse = {label: key for key, label in mapping.items()}
    if value not in inverse:
        raise ValueError(f"{field} 无效：{value!r}；请参照技能表的字段说明")
    return inverse[value]

def flatten_effect(value, prefix=""):
    result = {}
    for key, item in value.items():
        path = f"{prefix}.{key}" if prefix else key
        if isinstance(item, dict):
            result.update(flatten_effect(item, path))
        else:
            if path not in PARAMS:
                raise ValueError(f"技能效果未登记字段：{path}")
            result[path] = item
    return result

def encode_effect_rows(skill_id, effects):
    rows = []
    for order, effect in enumerate(effects, 1):
        flat = flatten_effect(effect)
        item = {"id": skill_id * 100 + order, "skillId": skill_id, "effectOrder": order,
                "effectType": EFFECT_TYPES[flat.pop("type")]}
        for path, value in flat.items():
            if path in VALUE_MAPS:
                value = VALUE_MAPS[path][value]
            elif path in BOOL_PATHS:
                value = int(value)
            item[field_name(path)] = value
        rows.append(item)
    return rows

def decode_effect_rows(rows, skill_rows):
    grouped = {}
    for row in rows:
        skill_id, order = row["skillId"], row["effectOrder"]
        if not isinstance(order, int) or order < 1:
            raise ValueError(f"技能效果[id={row.get('id')}] 的效果顺序必须从1开始")
        effect = {"type": decode_value(row.get("effectType"), EFFECT_TYPES, "效果类型")}
        for path in PARAMS:
            if path == "type":
                continue
            value = row.get(field_name(path))
            if value is None:
                continue
            if path in VALUE_MAPS:
                value = decode_value(value, VALUE_MAPS[path], PARAMS[path])
            elif path in BOOL_PATHS:
                if value not in (0, 1):
                    raise ValueError(f"{PARAMS[path]} 必须填0或1，当前为 {value!r}")
                value = value == 1
            target = effect
            components = path.split(".")
            for key in components[:-1]:
                target = target.setdefault(key, {})
            target[components[-1]] = value
        group = grouped.setdefault(skill_id, {})
        if order in group:
            raise ValueError(f"技能 {skill_id} 的效果顺序 {order} 重复")
        group[order] = effect
    for skill in skill_rows:
        skill_id = skill["id"]
        group = grouped.get(skill_id, {})
        count = skill.get("effectCount")
        if count is None or count < 1 or sorted(group) != list(range(1, count + 1)):
            raise ValueError(f"技能 {skill_id} 的效果段数和技能效果表不一致")
        skill["effects"] = [group[i] for i in range(1, count + 1)]
        skill["trigger_type"] = decode_value(skill["trigger_type"], TRIGGERS, "触发类型")
        skill["target"] = decode_value(skill["target"], TARGETS, "目标选择")
