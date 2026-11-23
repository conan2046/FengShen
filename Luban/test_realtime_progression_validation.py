"""Regression checks for the candidate workbook's structural validation."""
from copy import deepcopy
import unittest

import gen_realtime_progression as progression


class ProgressionValidationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = progression.read()

    def rejects(self, mutate, message):
        data = deepcopy(self.data)
        mutate(data)
        with self.assertRaisesRegex(ValueError, message):
            progression.validate(data)

    def test_realm_boundary(self):
        self.rejects(lambda d: d['growth'][10].update(realm=1), '境界编号')

    def test_growth_must_not_decrease(self):
        self.rejects(lambda d: d['growth'][549].update(gBp=1), '不能下降')

    def test_invalid_affix_state(self):
        self.rejects(lambda d: d['affixes'][0].update(status='ready'), '词条类型或状态')

    def test_duplicate_socket_weight(self):
        self.rejects(lambda d: d['socketRules'].append(dict(d['socketRules'][0])), '孔数配置重复')

    def test_duplicate_runeword(self):
        def mutate(d):
            duplicate = dict(d['runewords'][0])
            duplicate['id'] = 'other'
            d['runewords'].append(duplicate)
        self.rejects(mutate, '符文配方重复')

    def test_invalid_drop_quantity(self):
        self.rejects(lambda d: d['drops'][0].update(equipmentCount=-1), '掉落概率或数量')

    def test_equipment_probability_range(self):
        def mutate(d):
            row = next(r for r in d['equipmentRules'] if r['key'] == 'majorBreakChanceBp')
            row['value'] = 10001
        self.rejects(mutate, '概率超出范围')

    def test_equipment_duplicate_cost(self):
        def mutate(d):
            row = next(r for r in d['equipmentRules'] if r['group'] == 'qualityUpgradeCost')
            d['equipmentRules'].append(dict(row))
        self.rejects(mutate, '装备规则重复')

    def test_equipment_weight_foreign_key(self):
        def mutate(d):
            d['equipmentRules'].append({'group':'runeWeights','key':'unknown','value':1,'note':'test'})
        self.rejects(mutate, '外键无效')

    def test_pet_interval(self):
        self.rejects(lambda d: d['pets'][0].update(attackIntervalSecBp=0), '宠物主动技能或间隔')

    def test_pet_target_chance(self):
        def mutate(d):
            next(row for row in d['petRules'] if row['key']=='petTargetChanceBp')['value']=10001
        self.rejects(mutate, '宠物概率')

    def test_pet_growth_cap(self):
        def mutate(d):
            next(row for row in d['petRules'] if row['key']=='attackGrowthMaxLevel')['value']=1
        self.rejects(mutate, '成长上限')

    def test_pet_aura_growth(self):
        def mutate(d):
            next(row for row in d['petRules'] if row['key']=='endAuraBp')['value']=1
        self.rejects(mutate, '光环成长不能下降')

    def test_boss_skill_requires_interval_and_damage(self):
        def mutate(d):
            next(row for row in d['monsters'] if row['id']=='boss')['skillIntervalSecBp']=0
        self.rejects(mutate, '怪物技能间隔')


if __name__ == '__main__':
    unittest.main()
