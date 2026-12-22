-- 宠物升级与精华投放读取表格生成的配置。
-- icon 和 mascot 的历史路径由 ui_atlas_images 映射到灵宠图集。
local upgrade = assert(require("data").petUpgrade, "缺少宠物升级配置")
local system = require("system_config_data")
---@type any
local config = system.pet
config.unlockLayer = system.featureUnlock.pet
for _, key in ipairs({"upgradeItemId", "essenceDropChance", "essencePerDrop", "maxLevel", "upgradeBaseCost", "upgradeCostPerLevel"}) do
    config[key] = upgrade[key]
end
return config
