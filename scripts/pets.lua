-- 独立宠物状态和经济规则；数值及美术路径见 pet_config.lua。
-- 接入存档、战斗与 UI 前不应视为完整宠物功能。
local config = require("pet_config")
local M = {config=config}
local byId = {}
for _, def in ipairs(config.pets) do byId[def.id] = def end
M.byId = byId

local function uint(value)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then return 0 end
    return math.max(0, math.floor(n))
end

function M.Unlocked(bestLayer)
    return uint(bestLayer) >= config.unlockLayer
end

function M.NewState(saved)
    saved = type(saved) == "table" and saved or {}
    local savedScale = uint(saved.growthRemainderScale)
    if savedScale == 0 then savedScale = 1000 end -- 兼容旧存档的千分之一属性点
    local remainder = math.floor((uint(saved.growthRemainder) % savedScale) * config.growthScale / savedScale)
    local state = {essence=uint(saved.essence), equipped="", pets={}, growthRemainder=remainder, growthRemainderScale=config.growthScale}
    for _, def in ipairs(config.pets) do
        local old = type(saved.pets) == "table" and saved.pets[def.id] or nil
        old = type(old) == "table" and old or {}
        state.pets[def.id] = {owned=old.owned == true, level=math.max(1, math.min(config.maxLevel, uint(old.level))), spent=uint(old.spent)}
    end
    if state.pets[saved.equipped] and state.pets[saved.equipped].owned then state.equipped = saved.equipped end
    if type(saved.formation)=="table" then
        state.formation={}
        for i=1,3 do
            local uid=saved.formation[i]
            state.formation[i]=type(uid)=="string" and uid or ""
        end
    end
    return state
end

-- 达到指定主线层数时永久激活；支持一次跨过多个节点与旧存档补领。
function M.ActivateByLayer(state, bestLayer)
    local activated = {}
    for _, def in ipairs(config.pets) do
        local pet = state.pets[def.id]
        if not pet.owned and uint(bestLayer) >= def.unlockLayer then
            pet.owned = true
            activated[#activated + 1] = def.id
        end
    end
    return activated
end

function M.UpgradeCost(level)
    level = math.max(1, uint(level))
    if level >= config.maxLevel then return nil end
    return config.upgradeBaseCost + (level - 1) * config.upgradeCostPerLevel
end

function M.Effect(id, level)
    local def = byId[id]
    if not def then return nil end
    level = math.max(1, math.min(config.maxLevel, uint(level)))
    if id == "mouse" then return (def.growthBase + (level - 1) * def.growthStep) / config.growthScale end
    return def.base + (level - 1) * def.step
end

-- 属性加成统一从 10% 成长至 50%；招财鼠的属性点收益使用独立曲线。
function M.AttributeEffect(id, level)
    if not byId[id] then return nil end
    level = math.max(1, math.min(config.maxLevel, uint(level)))
    return config.attributeBase + (level - 1) * config.attributeGrowth / (config.maxLevel - 1)
end

function M.Equip(state, id)
    local pet = state and state.pets and state.pets[id]
    if not pet or not pet.owned then return false, "未拥有该宠物" end
    state.equipped = id
    if state.formation then
        state.formation={id,state.formation[2],state.formation[3]}
        for i=2,3 do if state.formation[i]==id then state.formation[i]="" end end
    end
    return true
end

function M.Unequip(state, id)
    if not state or state.equipped ~= id or id == '' then return false, "该宠物未上阵" end
    state.equipped = ''
    if state.formation then state.formation={"",state.formation[2],state.formation[3]} end
    return true
end

function M.Upgrade(state, id)
    local pet = state and state.pets and state.pets[id]
    if not pet or not pet.owned then return false, "未拥有该宠物" end
    local cost = M.UpgradeCost(pet.level)
    if not cost then return false, "已满级" end
    if state.essence < cost then return false, "基础精华不足" end
    state.essence, pet.spent, pet.level = state.essence - cost, pet.spent + cost, pet.level + 1
    return true, cost
end

function M.Rebirth(state, id)
    local pet = state and state.pets and state.pets[id]
    if not pet or not pet.owned then return false, "未拥有该宠物" end
    local refund = pet.spent
    state.essence, pet.spent, pet.level = state.essence + refund, 0, 1
    return true, refund
end

-- 结算快照应在本层开始时生成；同一 attempt 对象至多结算一次。
function M.BeginAttempt(state)
    local id = state and state.equipped or ""
    local pet = state and state.pets and state.pets[id]
    local rate = id == "mouse" and pet and pet.owned and
        (byId.mouse.growthBase + (pet.level - 1) * byId.mouse.growthStep) or 0
    return {kills=0, growthRate=rate, settled=false}
end

function M.RecordKill(attempt)
    if attempt and not attempt.settled then attempt.kills = attempt.kills + 1 end
end

function M.SettleAttempt(state, attempt)
    if not state or not attempt or attempt.settled then return 0 end
    attempt.settled = true
    local units = state.growthRemainder + attempt.kills * attempt.growthRate
    local points = math.floor(units / config.growthScale)
    state.growthRemainder = units % config.growthScale
    return points
end

return M
