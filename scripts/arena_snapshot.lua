--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
-- 竞技场只传递防守构筑，不传背包、货币或玩家存档。
local M = {}
local GemSlots = require("gem_slots")

local function finiteNonnegative(value)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge or n < 0 then return nil end
    return math.floor(n)
end

-- 使用字符串槽位键，避免 JSON 对稀疏 Lua 数组的处理丢失空槽。
function M.capture(run, gd)
    assert(run and gd, "竞技场快照缺少构筑或配置")
    local snapshot = { version = 1, bestLayer = finiteNonnegative(run.bestLayer) or 0,
        alloc = {}, equip = {}, gemSlots = {} }
    for _, attr in ipairs(gd.attrList) do
        snapshot.alloc[attr.id] = finiteNonnegative((run.alloc or {})[attr.id]) or 0
    end
    for slot = 1, gd.skillSlotCount() do
        local skill = (run.equip or {})[slot]
        if gd.isSlotUnlocked(run, slot) and skill and skill ~= "" and gd.skillsById[skill] then
            local key = tostring(slot)
            snapshot.equip[key] = skill
            local gems = {}
            for _, entry in ipairs((run.gemSlots or {})[key] or {}) do
                local gem = GemSlots.gemId(entry)
                if gd.gemsById[gem] then gems[#gems + 1] = gem end
            end
            snapshot.gemSlots[key] = gems
        end
    end
    return snapshot
end

-- 创建独立运行态；不保留输入表引用，也不带防守方背包和临时增益。
function M.toRun(snapshot, gd)
    if type(snapshot) ~= "table" or snapshot.version ~= 1
        or type(snapshot.alloc) ~= "table" or type(snapshot.equip) ~= "table"
        or type(snapshot.gemSlots) ~= "table" then return nil, "防守快照格式无效" end
    local bestLayer = finiteNonnegative(snapshot.bestLayer)
    if not bestLayer then return nil, "防守快照层数无效" end
    local run = { mode = "main_sim", layer = math.max(1, bestLayer), bestLayer = bestLayer,
        bestWave = 0, startWave = 1, free = 0, alloc = {}, equip = {}, gemSlots = {},
        bag = {}, gemBag = {}, locked = {}, dex = {}, kills = 0 }
    for _, attr in ipairs(gd.attrList) do
        local value = finiteNonnegative(snapshot.alloc[attr.id])
        if not value then return nil, "防守快照属性无效" end
        run.alloc[attr.id] = value
    end
    local used = {}
    for slot = 1, gd.skillSlotCount() do
        local key = tostring(slot)
        local skill = snapshot.equip[key]
        run.equip[slot] = ""
        if skill ~= nil then
            if type(skill) ~= "string" or not gd.skillsById[skill] or used[skill]
                or not gd.isSlotUnlocked(run, slot) then return nil, "防守快照技能无效" end
            used[skill], run.equip[slot] = true, skill
            local sockets = snapshot.gemSlots[key] or {}
            if type(sockets) ~= "table" then return nil, "防守快照宝石无效" end
            local gems = {}
            for _, gem in ipairs(sockets) do
                local ok = GemSlots.canInsert(true, bestLayer, gems, gem,
                    gd.gemsById, gd.cfg.gems.settings)
                if not ok then return nil, "防守快照宝石无效" end
                gems[#gems + 1] = gem
            end
            run.gemSlots[key] = gems
        end
    end
    return run
end

return M
]====]
-- 模块暂时停用；主入口不再加载。
return {}
