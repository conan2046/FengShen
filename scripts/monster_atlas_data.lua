-- 图鉴 ID 和片位次序关系到存档，请勿随意改名或重排。
local system = require("system_config_data")
local lineup = require("monster_atlas_spine_catalog")
local rules = system.atlas
local config = {
    unlockLayer = system.featureUnlock.atlas,
    dropRounds = rules.dropRounds,
    text = rules.text,
    tiers = rules.tiers,
    difficultyWeights = rules.difficultyWeights,
    pieceGap = rules.pieceGap,
    entries = {},
}

local oldById, templateByTier = {}, {}
for _, entry in ipairs(rules.entries) do
    oldById[entry.id] = entry
    templateByTier[entry.tier] = templateByTier[entry.tier] or entry
end

for _, monster in ipairs(lineup) do
    local number, stem, name, oldId = table.unpack(monster)
    local old = oldId and oldById[oldId] or templateByTier[monster.tier]
    assert(old, "图鉴缺少碎片配置: " .. number)
    local folder = number .. "_" .. tonumber(number)
    config.entries[#config.entries + 1] = {
        id = oldId or ("spine_" .. number),
        name = name,
        spine = "sprites/" .. folder .. "/" .. stem .. ".json",
        image = monster.icon,
        displayImage = monster.display,
        poolWeight = old.poolWeight,
        tier = old.tier,
        pieces = old.pieces,
    }
end
return config
