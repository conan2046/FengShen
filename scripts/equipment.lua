-- 封神项目配置适配器；其他项目可以只复用 equipment_core.lua。
local core = require('equipment_core')
local config = require('realtime_progression_config')
local equipment = core.Create(config, require('equipment_rules'))
equipment.enabled = false
for _, row in ipairs(config.meta) do
    if row.key == 'active' then equipment.enabled = row.value == 1; break end
end
equipment.Create = core.Create
return equipment
