-- 背包兑换：按品质统计与消耗独立实例，技能锁定项始终保留。
local M = {}
local config = require("system_config_data").exchange
local allowed = {}
for _, quality in ipairs(config.allowedQualities) do allowed[quality] = true end
function M.isAllowed(quality) return allowed[quality] == true end

function M.count(run, kind, quality, skills, gems, includeLocked)
    local bag = kind == "skill" and run.bag or kind == "gem" and run.gemBag
    if not bag then return 0 end
    local count = 0
    for _, entry in ipairs(bag) do
        local item = kind == "skill" and skills[entry.skillId] or gems[entry.gemId]
        if item and item.quality == quality and (includeLocked or (not entry.locked
            and (kind ~= "skill" or not (run.locked and run.locked[entry.skillId])))) then count = count + 1 end
    end
    return count
end

function M.unlocked(run, skills, gems, qualityOrder)
    local threshold = assert(qualityOrder and qualityOrder[config.unlockQuality], "兑换解锁品质配置无效")
    local function enough(bag, definitions, idKey)
        local count = 0
        for _, entry in ipairs(bag or {}) do
            local item = definitions[entry[idKey]]
            if item and (qualityOrder[item.quality] or 0) >= threshold then
                count = count + 1
                if count >= config.unlockCount then return true end
            end
        end
        return false
    end
    return enough(run.bag, skills, "skillId") or enough(run.gemBag, gems, "gemId")
end

function M.redeem(run, kind, quality, qualities, skills, gems)
    local q = allowed[quality] and qualities[quality]
    if not q or (kind ~= "skill" and kind ~= "gem") then return false, "该品质无法兑换" end
    local required, points = q.exchangeCount, q.exchangePoints
    if type(required) ~= "number" or type(points) ~= "number" or required < 1 or points < 1
        or required ~= math.floor(required) or points ~= math.floor(points) then
        return false, "兑换配置无效"
    end
    if M.count(run, kind, quality, skills, gems, false) < required then return false, "可兑换数量不足" end
    local bag = kind == "skill" and run.bag or run.gemBag
    local removed = 0
    for i = #bag, 1, -1 do
        local entry = bag[i]
        local item = kind == "skill" and skills[entry.skillId] or gems[entry.gemId]
        if item and item.quality == quality and not entry.locked
            and (kind ~= "skill" or not (run.locked and run.locked[entry.skillId])) then
            table.remove(bag, i)
            removed = removed + 1
            if removed == required then break end
        end
    end
    run.free = run.free + points
    return true, points
end

return M
