"""技能树机制成长源表校验和导出；只替换规则文件中的生成区。"""
import argparse
from pathlib import Path
from openpyxl import load_workbook

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'Luban/Datas/func/J-技能树成长_SkillTreeGrowth.xlsx'
TARGET = ROOT / 'scripts/skill_tree_rules.lua'
START = '-- BEGIN GENERATED SKILL TREE GROWTH'
END = '-- END GENERATED SKILL TREE GROWTH'
KINDS = {'execute_threshold', 'execute_multiplier', 'boss_threshold', 'stun_nonboss',
         'sword_pierce', 'heal_threshold', 'armor_duration', 'shield_duration',
         'thorns_cap', 'secondary_target', 'low_hp_lifesteal', 'burn_rate',
         'shield_damage', 'missing_hp_cap', 'basic_crit_mark', 'basic_speed_charge'}
FAMILIES = {'execute_threshold': {1}, 'execute_multiplier': {16}, 'boss_threshold': {10, 11, 20},
            'stun_nonboss': {14}, 'sword_pierce': {5}, 'heal_threshold': {7}, 'armor_duration': {19},
            'shield_duration': {4}, 'thorns_cap': {6}, 'secondary_target': {8, 12, 17},
            'low_hp_lifesteal': {3}, 'burn_rate': {2}, 'shield_damage': {13}, 'missing_hp_cap': {18},
            'basic_crit_mark': {9}, 'basic_speed_charge': {15}}


def block():
    book = load_workbook(SOURCE, read_only=True, data_only=True)
    try:
        rows = list(book['机制成长'].iter_rows(min_row=2, values_only=True))
    finally:
        book.close()
    entries = {}
    for family, name, kind, step, cap, status, *_ in rows:
        if family is None:
            continue
        if type(family) is not int or family < 1 or family in entries or kind not in KINDS:
            raise ValueError(f'技能家族或机制非法: {family}, {kind}')
        if family not in FAMILIES[kind]:
            raise ValueError(f'技能 {family} 不支持机制 {kind}')
        if not name or not status or type(step) is not int or not 0 <= step <= 10000:
            raise ValueError(f'技能 {family} 配置不完整')
        max_cap = 40000 if kind in ('sword_pierce', 'armor_duration', 'shield_duration') else 10000
        if type(cap) is not int or not 0 <= cap <= max_cap:
            raise ValueError(f'技能 {family} 上限非法')
        if kind in ('execute_threshold', 'boss_threshold', 'stun_nonboss',
                    'sword_pierce', 'heal_threshold', 'armor_duration', 'shield_duration',
                    'thorns_cap', 'secondary_target', 'low_hp_lifesteal', 'burn_rate',
                    'shield_damage', 'missing_hp_cap', 'basic_crit_mark', 'basic_speed_charge') and cap <= 0:
            raise ValueError(f'技能 {family} 缺少机制上限')
        if kind in ('sword_pierce', 'armor_duration', 'shield_duration') and (step % 10000 or cap % 10000):
            raise ValueError(f'技能 {family} 的次数与回合须为整数')
        entries[family] = (kind, step, cap)
    if not entries:
        raise ValueError('技能树成长配置为空')
    lines = [START, 'M.mechanics = {']
    for family, (kind, step, cap) in sorted(entries.items()):
        lines.append(f"    [{family}] = {{kind='{kind}', stepBp={step}, capBp={cap}}},")
    return '\n'.join(lines + ['}', END])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    text = TARGET.read_text(encoding='utf-8')
    if text.count(START) != 1 or text.count(END) != 1:
        raise ValueError('技能树规则生成区缺失或重复')
    begin, end = text.index(START), text.index(END) + len(END)
    result = text[:begin] + block() + text[end:]
    if args.apply:
        TARGET.write_text(result, encoding='utf-8', newline='\n')
        print('技能树成长配置已导出')
    elif result != text:
        raise SystemExit('技能树成长源表与生成区不一致')
    else:
        print('技能树成长源表与生成区一致')


if __name__ == '__main__':
    main()
