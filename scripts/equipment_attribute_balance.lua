-- 装备属性预算与宝石成长。宝石数值由即时制养成源表导出。
local rules = require('equipment_rules')
local gemTypes = require('realtime_progression_config').equipmentGemTypes
local M = {}

M.primary = {
    hp = {cap=140000000, realm=20000000, base=20000000, affix=10000000, enhancement=40000000, skill=10000000, pet=60000000},
    atk = {cap=14000000, realm=2000000, base=2000000, affix=1000000, enhancement=4000000, skill=1000000, pet=6000000},
    def = {cap=35000000, realm=5000000, base=5000000, affix=2500000, enhancement=10000000, skill=2500000, pet=15000000},
}
M.ratings = {
    spd = {cap=50000, toLegacy=1/200, affix=2000, skill=2000, base={boots=3600,bracer=2400},
        enhancement={boots=3000,bracer=2000}},
    crit = {cap=50000, affix=4000, skill=4000, base={ring=2400,weapon=1600},
        enhancement={ring=2400,weapon=1600}},
    acc = {cap=50000, toLegacy=0.018, affix=3000, skill=2000, base={weapon=2400,bracer=1600},
        enhancement={weapon=2400,bracer=1600}},
    evasion = {cap=50000, toLegacy=0.008, affix=3000, skill=3000, base={chest=3000,boots=2000},
        enhancement={chest=3000,boots=2000}},
    lifesteal = {cap=10000, affix=800, skill=1000, base={amulet=480,ring=320},
        enhancement={amulet=360,ring=240}},
}
M.petAccuracy = 40000
M.maxGemLevel = rules.maxGemLevel
M.gemQualityLevels = rules.gemQualityLevels
M.attributes = {'atk','hp','def','spd','crit','acc','evasion','lifesteal'}
M.names = {atk='攻击',hp='生命',def='防御',spd='速度',crit='暴击值',
    acc='命中值',evasion='闪避值',lifesteal='吸血值'}

M.gems = gemTypes
M.gemUnlockEnhancementLevel = rules.gemUnlockEnhancementLevel
M.gemLevelsPerUpgrade = rules.gemLevelsPerUpgrade
M.gemUpgradeEssence = rules.gemUpgradeEssence
M.legacyBagGemUpgradeEssence = rules.legacyBagGemUpgradeEssence
M.gemDropQuantity = rules.gemDropQuantity
M.gemEssenceDropQuantity = rules.gemEssenceDropQuantity
M.gemEssenceDropBp = rules.gemEssenceDropBp
M.gemDismantleQuantity = rules.gemDismantleQuantity
M.gemDismantleEssence = rules.gemDismantleEssence
M.gemDismantleYield = M.gemDismantleQuantity*M.gemDismantleEssence
local primaryCurve = rules.gemPrimaryCurveBp/10000
local gemsById = {}
local gemCache = {}
for _, row in ipairs(M.gems) do gemsById[row.id] = row end

function M.GemId(kind, level)
    return level == 1 and kind or kind..'_l'..level
end

function M.GemUpgrade(level)
    local nextLevel=math.min(level+M.gemLevelsPerUpgrade,M.maxGemLevel)
    return nextLevel,(nextLevel-level)*M.gemUpgradeEssence
end

function M.GemUnlockHint()
    return '任意装备栏强化至 +'..M.gemUnlockEnhancementLevel..' 后开启宝石养成'
end

function M.Gem(id)
    if type(id) ~= 'string' then return nil end
    if gemCache[id] then return gemCache[id] end
    local kind, level = id:match('^(%a+)_l(%d+)$')
    if level then
        level = tonumber(level)
        if not level or level<2 or level>M.maxGemLevel or M.GemId(kind,level)~=id then return nil end
    else
        -- 旧七品质宝石转到该品质的首级，保留既有数量与镶嵌位置。
        local qualityText
        kind,qualityText=id:match('^(%a+)_q(%d+)$')
        if qualityText then
            local quality=tonumber(qualityText)
            if not quality or tostring(quality)~=qualityText or quality<2 or quality>rules.legacyGemMaxQuality then return nil end
            level=(quality-1)*rules.legacyGemQualityLevels+1
        else
            kind,level=id,1
        end
    end
    local gem = gemsById[kind]
    if not gem then return nil end
    local p=(level-1)/(M.maxGemLevel-1)
    local value=gem.first+(gem.last-gem.first)*p
    if M.primary[gem.attr] then
        value=gem.first*(gem.last/gem.first)^(p*(1+primaryCurve*(1-p)))
    end
    local result={id=M.GemId(kind,level),kind=kind,level=level,quality=math.floor((level-1)/M.gemQualityLevels)+1,
        name=gem.name,attr=gem.attr,value=math.floor(value+0.5)}
    gemCache[id]=result
    return result
end

function M.SpecialBase(slot, level, topLevel, qualityRatio, rollRatio)
    local result={}
    local factor=(0.01+0.99*(level-1)/math.max(1,topLevel-1))*qualityRatio*rollRatio
    for key, spec in pairs(M.ratings) do
        result[key]=math.floor((spec.base[slot] or 0)*factor+0.5)
    end
    return result
end

function M.SpecialEnhancement(slot, level, topLevel)
    local result={}
    local factor=(level/topLevel)^1.4
    for key, spec in pairs(M.ratings) do
        result[key]=math.floor((spec.enhancement[slot] or 0)*factor+0.5)
    end
    return result
end

function M.OddsRating(key, legacy, base)
    local v=math.max(0,legacy or 0)
    -- 旧技能/加点在无装备时保持原有概率，合并进新点数曲线。
    return M.ratings[key].cap*v/(v+2*base)
end

function M.RatingChance(key, rating, cap)
    local max=M.ratings[key].cap
    local points=math.max(0,math.min(max,rating))
    return 2*cap*points/(max+points)
end

return M
