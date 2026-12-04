-- 封神项目配置适配器；其他项目可以只复用 equipment_core.lua。
local core = require('equipment_core')
local config = {}
for key,value in pairs(require('realtime_progression_config')) do config[key]=value end
config.affixes = {table.unpack(config.affixes)}
local rules = require('equipment_rules')
rules.attributeBalance = require('equipment_attribute_balance')
rules.enabledAffixEffects.evasion = true
rules.effectAttributes.evasion = 'evasion'
-- 若后续源表已配置闪避词条，直接使用源表项，避免重复进入候选池。
local hasEvasion = false
for _, affix in ipairs(config.affixes) do
    if affix.id == 'evasion' then
        assert(affix.effect == 'evasion' and affix.kind == 'ordinary' and affix.unit == 'point',
            '源表闪避词条定义冲突')
        hasEvasion = true
        break
    end
end
if not hasEvasion then
    config.affixes[#config.affixes+1] = {
        id='evasion',slot='*',effect='evasion',value=12,unit='point',kind='ordinary',
    }
end
-- 强化新版由独立配置接管上限；保留旧费用字段以正确迁移历史存档。
rules.enhanceMaxLevel = require('equipment_enhancement').maxLevel
local equipment = core.Create(config, rules)
equipment.enabled = false
for _, row in ipairs(config.meta) do
    if row.key == 'active' then equipment.enabled = row.value == 1; break end
end
equipment.Create = core.Create
return equipment
