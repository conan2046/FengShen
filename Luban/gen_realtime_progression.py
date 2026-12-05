"""Generate realtime progression and candidate equipment rules from the workbook.

All numeric cells are integers. Fields ending in Bp use a 10000 denominator;
SecBp fields are seconds multiplied by 10000. This module exposes candidate
values only; active marks the candidate equipment integration, not balance acceptance.
"""
import argparse
import re
from collections import Counter
from pathlib import Path
from openpyxl import load_workbook
from lua_table import to_lua

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'Luban/Datas/func/R-即时制战斗养成配置_RealtimeProgression.xlsx'
OUTPUT = ROOT / 'scripts/realtime_progression_config.lua'
RULE_OUTPUT = ROOT / 'scripts/equipment_rules.lua'
SCHEMA = {
 'meta':'key value note',
 'growth':'level realmName realm gBp hpTarget atkTarget defTarget defBaseTarget',
 'anchors':'layer level petLevel',
 'slots':'id name hpWeightBp atkWeightBp skillLevel defWeightBp',
 'quality':'id name baseBp affixCount specialChanceBp confidence',
 'affixes':'id slot effect value unit kind status',
 'socketRules':'equipmentKind socketCount weightBp status',
 'runes':'id name effect value unit',
 'gems':'id name effect socketBudgetBp status quality extraEffect1 extraValue1 extraEffect2 extraValue2 extraEffect3 extraValue3',
 'runewords':'id name slot sequence effect value unit skill skillLevel',
 'pets':'id name unlockLayer attackIntervalSecBp skillIntervalSecBp effect skillValueBp',
 'petRules':'key value note',
 'monsters':'id hpCoefBp atkCoefBp defCoefBp attackIntervalSecBp skillIntervalSecBp skillAttackBp',
 'mainlineWaves':'maxWaves cycleLayers eliteLayer bossLayer',
 'enhance':'key value note',
 'drops':'enemy equipmentCount equipmentChanceBp runeCount runeChanceBp status',
 'dropQuality':'maxQuality q1 q2 q3 q4 q5 q6 q7 q8',
 'equipmentRules':'group key value note',
 'equipmentGemTypes':'id name attr first last',
 'skillPermanentRules':'key value note',
 'combatRules':'key value note',
}

GEM_POSITIVE_SCALARS = {
 'maxGemLevel','gemQualityLevels','gemUnlockEnhancementLevel','gemLevelsPerUpgrade','gemUpgradeEssence',
 'gemDropQuantity','gemEssenceDropQuantity','gemDismantleQuantity','gemDismantleEssence',
 'legacyBagGemUpgradeEssence','legacyGemQualityLevels','legacyGemMaxQuality',
}
DROP_RULE_GROUPS = ('qualityStoneDropBp','enhanceStoneDropBp','gemDropBp','gemEssenceDropBp')
RULE_SCALARS = {
 'version','bagCapacity','runeBaseQuality','runeBaseKind','affixKind','socketsMinQuality',
 'maxSockets','rollMinBp','rollMaxBp','defaultAffixWeight','defaultRuneWeight','defaultGemWeight',
 'growthEquipmentShareBp','growthRealmShareBp','minimumGrowthBp','growthCombatEnabled','legacyRealmMigration','realmExpBase','realmExpPerLevel',
 'meditationSeconds','meditationExp','majorBreakChanceBp','majorBreakFailKeepBp',
 'enhanceMaxLevel','enhanceCostBase','enhanceCostStep','enhanceSuccessBp','dismantleEnhanceStones',
 'socketUnlockCostBase','socketUnlockCostStep',
 'inheritEnabled','inheritCostPerLevel',
 'thornsCooldownMs','lowHpThresholdBp','gemPrimaryCurveBp',
} | GEM_POSITIVE_SCALARS
RULE_GROUPS = ('realmKillExp',*DROP_RULE_GROUPS,
 'qualityUpgradeCost','enabledAffixEffects','effectAttributes','combatEffects',
 'affixWeights','runeWeights','gemWeights')

def equipment_rules(rows):
    result = {key:{} for key in RULE_GROUPS}
    for row in rows:
        group, key, value = row['group'], str(row['key']), row['value']
        if group == 'scalar':
            if key not in RULE_SCALARS or key in result: raise ValueError(f'装备规则重复或未知: {key}')
            result[key] = value
        else:
            if group not in RULE_GROUPS: raise ValueError(f'装备规则组未知: {group}')
            if group == 'qualityUpgradeCost':
                try: key = int(key)
                except ValueError: raise ValueError('品质消耗键必须为整数')
            if key in result[group]: raise ValueError(f'装备规则重复: {group}.{key}')
            if group in ('enabledAffixEffects','combatEffects'):
                if value not in (0,1): raise ValueError(f'{group}.{key}: 必须为0或1')
                value = bool(value)
            result[group][key] = value
    if not RULE_SCALARS <= result.keys(): raise ValueError('装备标量规则缺失')
    for key in RULE_SCALARS - {'runeBaseKind','affixKind'}:
        if not isinstance(result[key], int) or result[key] < 0: raise ValueError(f'{key}: 必须为非负整数')
    for group in ('realmKillExp',*DROP_RULE_GROUPS):
        if set(result[group]) != {'normal','elite','boss'}: raise ValueError(f'{group}: 怪物类型不完整')
    if sorted(result['qualityUpgradeCost']) != list(range(1,8)): raise ValueError('品质升级消耗不完整')
    for group in ('realmKillExp',*DROP_RULE_GROUPS,
                  'qualityUpgradeCost','affixWeights','runeWeights','gemWeights'):
        if any(not isinstance(v,int) or v < 0 for v in result[group].values()): raise ValueError(f'{group}: 数值无效')
    for group in DROP_RULE_GROUPS:
        if any(v > 10000 for v in result[group].values()): raise ValueError(f'{group}: 掉率超出范围')
    if any(result[key] < 1 for key in GEM_POSITIVE_SCALARS):
        raise ValueError('装备宝石等级、消耗及产出必须为正整数')
    max_gem_level = result['maxGemLevel']
    if (max_gem_level < 2 or (max_gem_level-1)//result['gemQualityLevels']+1 > 8
        or result['gemPrimaryCurveBp'] > 10000 or result['legacyGemMaxQuality'] < 2
        or (result['legacyGemMaxQuality']-1)*result['legacyGemQualityLevels']+1 > max_gem_level):
        raise ValueError('装备宝石品质、等级或成长系数无效')
    for key in ('majorBreakChanceBp','majorBreakFailKeepBp','enhanceSuccessBp'):
        if result[key] > 10000: raise ValueError(f'{key}: 概率超出范围')
    if not 1 <= result['runeBaseQuality'] <= 8 or not 1 <= result['socketsMinQuality'] <= 8:
        raise ValueError('装备品质范围无效')
    if not 1 <= result['maxSockets'] <= 4 or result['rollMinBp'] > result['rollMaxBp']:
        raise ValueError('装备孔数或掷值范围无效')
    if not result['bagCapacity'] or not result['meditationSeconds']:
        raise ValueError('背包容量和打坐周期必须大于0')
    if result['growthCombatEnabled'] not in (0,1): raise ValueError('成长战斗模型状态无效')
    if result['legacyRealmMigration'] not in (0,1): raise ValueError('旧档境界迁移状态无效')
    if result['inheritEnabled'] not in (0,1): raise ValueError('强化继承状态无效')
    if not result['thornsCooldownMs']: raise ValueError('反伤触发间隔必须大于0')
    if not 1 <= result['lowHpThresholdBp'] <= 10000: raise ValueError('低血量阈值超出范围')
    return result

def read():
    book = load_workbook(SOURCE, read_only=True, data_only=True)
    data = {}
    try:
        for sheet_name, columns in SCHEMA.items():
            expected = columns.split()
            rows = book[sheet_name].iter_rows(values_only=True)
            header = list(next(rows))
            if header != expected:
                raise ValueError(f'{sheet_name}: 字段不匹配 {header!r}')
            entries = []
            for row_no, row in enumerate(rows, 2):
                if all(v is None for v in row): continue
                if len(row) != len(expected) or any(v is None for v in row):
                    raise ValueError(f'{sheet_name}:{row_no}: 存在空字段')
                for v in row:
                    if isinstance(v, bool) or not isinstance(v, (int, float, str)):
                        raise ValueError(f'{sheet_name}:{row_no}: 不支持的值 {v!r}')
                    if isinstance(v, float) and (not v.is_integer()):
                        raise ValueError(f'{sheet_name}:{row_no}: 不允许小数 {v!r}')
                entries.append(dict(zip(expected, (int(v) if isinstance(v,float) else v for v in row))))
            data[sheet_name] = entries
    finally:
        book.close()
    validate(data)
    return data

def validate(d):
    combat_rules = {r['key']:r['value'] for r in d['combatRules']}
    if (len(combat_rules) != len(d['combatRules']) or set(combat_rules) != {'iceShieldPowerBp'}
        or not isinstance(combat_rules['iceShieldPowerBp'], int)
        or not 1 <= combat_rules['iceShieldPowerBp'] <= 30000):
        raise ValueError('即时制战斗规则缺失、重复或数值无效')
    skill_rules = {r['key']:r['value'] for r in d['skillPermanentRules']}
    expected_skill_rules = {'skillSlots','gemSlotsPerSkill','maxQuality','skillShareBp','gemShareBp'}
    if len(skill_rules) != len(d['skillPermanentRules']) or set(skill_rules) != expected_skill_rules:
        raise ValueError('技能常驻属性配置缺失、重复或含未知项')
    if any(not isinstance(v,int) or v <= 0 for v in skill_rules.values()):
        raise ValueError('技能常驻属性配置必须为正整数')
    if (skill_rules['skillShareBp'] + skill_rules['gemShareBp'] != 10000
        or skill_rules['skillSlots'] != 7 or skill_rules['gemSlotsPerSkill'] != 4
        or skill_rules['maxQuality'] != 8):
        raise ValueError('技能常驻属性份额或槽位配置无效')
    for name, key in [('meta','key'),('growth','level'),('anchors','layer'),('slots','id'),('quality','id'),('affixes','id'),('runes','id'),('gems','id'),('runewords','id'),('pets','id'),('petRules','key'),('monsters','id'),('enhance','key'),('drops','enemy'),('dropQuality','maxQuality')]:
        values = [x[key] for x in d[name]]
        if len(values) != len(set(values)): raise ValueError(f'{name}: 重复 {key}')
    if len(d['mainlineWaves']) != 1:
        raise ValueError('即时制主线必须配置一行波次循环规则')
    wave_rule = d['mainlineWaves'][0]
    if (any(not isinstance(value, int) for value in wave_rule.values())
        or not 1 <= wave_rule['maxWaves'] <= 10
        or not 1 <= wave_rule['eliteLayer'] < wave_rule['bossLayer'] <= wave_rule['cycleLayers']):
        raise ValueError('即时制主线波数或精英、首领层配置无效')
    gem_types = d['equipmentGemTypes']
    gem_attrs = {'atk','hp','def','spd','crit','acc','evasion','lifesteal'}
    if (len(gem_types) != len(gem_attrs) or {r['attr'] for r in gem_types} != gem_attrs
        or len({r['id'] for r in gem_types}) != len(gem_types)):
        raise ValueError('装备宝石类型必须覆盖八种属性且 ID 唯一')
    for row in gem_types:
        if (not isinstance(row['id'],str) or not re.fullmatch('[a-z]+',row['id']) or not row['name']
            or not isinstance(row['first'],int) or not isinstance(row['last'],int) or not 0 < row['first'] <= row['last']):
            raise ValueError(f"装备宝石类型或属性区间无效: {row['id']}")
    pet_rules = {r['key']:r['value'] for r in d['petRules']}
    required_pet_rules = ('startAttackBp','endAttackBp','startAuraBp','endAuraBp','petHpBp','petTargetChanceBp',
        'reviveDelaySecBp','reviveHpBp','breakDurationSecBp','shieldDurationSecBp','attackGrowthMaxLevel')
    if any(not isinstance(pet_rules.get(k),int) or pet_rules[k] <= 0 for k in required_pet_rules):
        raise ValueError('宠物主动战斗规则缺失或无效')
    if pet_rules['petTargetChanceBp'] > 10000 or pet_rules['reviveHpBp'] > 10000 or pet_rules['attackGrowthMaxLevel'] < 2:
        raise ValueError('宠物概率、复活比例或成长上限无效')
    if pet_rules['startAttackBp'] > pet_rules['endAttackBp']:
        raise ValueError('宠物攻击成长不能下降')
    if pet_rules['startAuraBp'] > pet_rules['endAuraBp']:
        raise ValueError('宠物光环成长不能下降')
    for pet in d['pets']:
        if pet['effect'] not in ('enemyDefenseDown','extraPetAttack','playerMaxHpShield',
                                 'playerMaxHpHeal','doublePetAttack','petMaxHpHeal','enemyAttackDown') or any(
            not isinstance(pet[k],int) or pet[k] <= 0 for k in ('attackIntervalSecBp','skillIntervalSecBp','skillValueBp','unlockLayer')):
            raise ValueError('宠物主动技能或间隔无效')
        if pet['effect'] in ('enemyDefenseDown','playerMaxHpShield','playerMaxHpHeal',
                             'doublePetAttack','petMaxHpHeal','enemyAttackDown') and pet['skillValueBp'] > 10000:
            raise ValueError('宠物主动技能比例超出范围')
    meta = {r['key']:r['value'] for r in d['meta']}
    if meta.get('basis') != 10000 or meta.get('active') not in (0,1): raise ValueError('配置分母或启用状态无效')
    if not isinstance(meta.get('whiteBaseBp'),int) or meta['whiteBaseBp']<=0 or not isinstance(meta.get('baseScale'),int) or meta['baseScale']<=0:
        raise ValueError('装备白色基准或基础属性倍率无效')
    if sum(meta[k] for k in ('equipmentBudgetBp','petBudgetBp','realmBudgetBp')) != 10000: raise ValueError('成长预算不平')
    if sum(meta[k] for k in ('baseShareBp','affixShareBp','enhanceShareBp','socketShareBp')) != 10000: raise ValueError('装备预算不平')
    if [x['level'] for x in d['growth']] != list(range(1,551)): raise ValueError('境界必须包含1至550阶')
    if not d['anchors'] or d['anchors'][0]['layer'] != 1 or d['anchors'][0]['level'] != 1:
        raise ValueError('成长锚点必须从第一层第一阶开始')
    for previous, current in zip(d['anchors'], d['anchors'][1:]):
        if current['layer'] <= previous['layer'] or current['level'] < previous['level'] or current['level'] > 550:
            raise ValueError('成长锚点层数或境界无效')
    if {row['id'] for row in d['monsters']} != {'normal','elite','boss'}:
        raise ValueError('候选怪物阶级不完整')
    for row in d['monsters']:
        if any(not isinstance(row[key],int) or row[key] < 0 for key in ('hpCoefBp','atkCoefBp','defCoefBp','attackIntervalSecBp','skillIntervalSecBp','skillAttackBp')) or row['hpCoefBp'] == 0:
            raise ValueError('候选怪物参数无效')
        if bool(row['skillIntervalSecBp']) != bool(row['skillAttackBp']):
            raise ValueError('怪物技能间隔与伤害必须同时启用')
    for r in d['growth']:
        if r['realm'] != (r['level'] - 1) // 10 + 1 or not r['realmName']:
            raise ValueError(f"growth:{r['level']}: 境界编号或名称无效")
        if any(not isinstance(r[k], int) or r[k] <= 0 for k in ('gBp','hpTarget','atkTarget','defTarget','defBaseTarget')):
            raise ValueError(f"growth:{r['level']}: 成长数值必须为正整数")
    for previous, current in zip(d['growth'], d['growth'][1:]):
        if any(current[k] < previous[k] for k in ('gBp','hpTarget','atkTarget','defTarget','defBaseTarget')):
            raise ValueError(f"growth:{current['level']}: 成长数值不能下降")
    if [x['id'] for x in d['quality']] != list(range(1,9)): raise ValueError('品质必须包含1至8')
    if len(d['slots']) != 8 or any(sum(r[k] for r in d['slots']) != 10000 for k in ('hpWeightBp','atkWeightBp','defWeightBp')): raise ValueError('部位权重错误')
    for row in d['slots']:
        weights=[row[k] for k in ('hpWeightBp','atkWeightBp','defWeightBp')]
        if any(not isinstance(v,int) or v<0 for v in weights) or sum(v>0 for v in weights)!=2:
            raise ValueError(f"{row['id']}: 必须配置两条非零基础属性")
    for r in d['quality']:
        if not 0 <= r['specialChanceBp'] <= 10000 or r['baseBp'] <= 0 or r['affixCount'] < 0:
            raise ValueError('品质参数超出范围')
    if d['quality'][0]['baseBp'] != 10000 or any(a['baseBp']>=b['baseBp'] for a,b in zip(d['quality'],d['quality'][1:])):
        raise ValueError('品质倍率必须以白色为10000且逐档递增')
    slots = {r['id'] for r in d['slots']}; runes = {r['id'] for r in d['runes']}
    for r in d['affixes']:
        if r['slot'] != '*' and r['slot'] not in slots: raise ValueError('词条部位无效')
        if r['kind'] not in ('ordinary', 'special') or r['status'] not in ('tested', 'candidate', 'extrapolated'):
            raise ValueError('词条类型或状态无效')
        if r['unit'] not in ('bp', 'point', 'level') or r['value'] < 0:
            raise ValueError('词条单位或数值无效')
    recipe_keys = set()
    for r in d['runewords']:
        seq = r['sequence'].split(',')
        if r['slot'] not in slots or len(seq) != 3 or not set(seq) <= runes: raise ValueError('符文配方无效')
        key = (r['slot'], tuple(seq))
        if key in recipe_keys: raise ValueError('同部位符文配方重复')
        recipe_keys.add(key)
    socket_sums = Counter()
    socket_keys = set()
    for r in d['socketRules']:
        key = (r['equipmentKind'], r['socketCount'])
        if key in socket_keys: raise ValueError('孔数配置重复')
        socket_keys.add(key)
        if not 0 <= r['weightBp'] <= 10000 or not 0 <= r['socketCount'] <= 4: raise ValueError('孔数权重无效')
        socket_sums[r['equipmentKind']] += r['weightBp']
    if set(socket_sums) != {'affix_q3plus','runeBase_q2'} or any(v != 10000 for v in socket_sums.values()): raise ValueError('孔数权重不平')
    if [r['maxQuality'] for r in d['dropQuality']] != list(range(1,9)): raise ValueError('品质掉落档位不完整')
    for r in d['dropQuality']:
        weights=[r[f'q{i}'] for i in range(1,9)]
        if any(w < 0 for w in weights) or sum(weights) != 10000 or any(weights[r['maxQuality']:]): raise ValueError('品质权重无效')
        if r['maxQuality'] >= 2 and r['q2'] <= 0: raise ValueError('品质提升后仍需保留灵品符文底材产出')
    for r in d['drops']:
        if not all(0 <= r[k] <= 10000 for k in ('equipmentChanceBp','runeChanceBp')) or any(r[k] < 0 for k in ('equipmentCount','runeCount')): raise ValueError('掉落概率或数量无效')
    if {r['enemy'] for r in d['drops']} != {'normal','elite','boss'}: raise ValueError('掉落对象不完整')
    rules = equipment_rules(d['equipmentRules'])
    if rules['runeBaseKind'] not in socket_sums or rules['affixKind'] not in socket_sums:
        raise ValueError('装备底材缺少孔位规则')
    for group, source in [('affixWeights','affixes'),('runeWeights','runes'),('gemWeights','gems')]:
        if not set(rules[group]) <= {row['id'] for row in d[source]}: raise ValueError(f'{group}: 外键无效')

def main():
    parser=argparse.ArgumentParser()
    choice=parser.add_mutually_exclusive_group(required=True)
    choice.add_argument('--check',action='store_true')
    choice.add_argument('--apply',action='store_true')
    args=parser.parse_args()
    data=read()
    text='-- 由 Luban/gen_realtime_progression.py 生成；编辑源表，不要手改。\n-- 万分比为整数；候选数值尚待实战验证。\nreturn '+to_lua(data)+'\n'
    rule_text='-- 由 Luban/gen_realtime_progression.py 从 equipmentRules 生成；编辑源表，不要手改。\nreturn '+to_lua(equipment_rules(data['equipmentRules']))+'\n'
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding='utf-8') != text:
            raise SystemExit('即时制养成配置与源表不一致；执行 --apply 后检查')
        if not RULE_OUTPUT.exists() or RULE_OUTPUT.read_text(encoding='utf-8') != rule_text:
            raise SystemExit('装备规则与源表不一致；执行 --apply 后检查')
        print('即时制养成配置与源表一致，校验通过')
    else:
        OUTPUT.write_text(text,encoding='utf-8',newline='\n')
        RULE_OUTPUT.write_text(rule_text,encoding='utf-8',newline='\n')
        print(f'已生成 {OUTPUT.relative_to(ROOT)}')

if __name__ == '__main__': main()
