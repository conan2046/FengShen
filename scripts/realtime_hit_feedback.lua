-- 独立于战斗坐标的受击表现：真实时间推进，重叠命中从头播放。
local M = { duration = 0.20, flashDuration = 0.14 }

-- spine_white_sources 中的双色派生骨架暗色初值全黑、无暗色轨道。
-- 普通色只有以下两个槽存在非白 RGB，其余动画只改透明度或附件。
-- 新增骨架时同步核对 slots 和 animations；普通资源始终走逐槽保存路径。
local whiteSources = require("spine_white_sources")
local colored = {
    ["sprites/017_17/hero_2302.json"] = "weapon2",
    ["sprites/034_34/hero_3305.json"] = "jiaodao4",
}
local namesBySource = {}

function M.PrepareSlots(spine)
    local instance = spine.spineInstance_
    if not instance or not instance:IsLoaded() then return end
    local src = spine._boundsSrc
    local white = src and whiteSources[src] and whiteSources[src] == spine.props.src
    local names = white and namesBySource[src]
    if not names then
        names = {}
        for _, name in ipairs(spine:GetSlotNames() or {}) do
            if not name:lower():find("shadow", 1, true) then names[#names+1] = name end
        end
        if white then namesBySource[src] = names end
    end
    -- 只共享名字，槽句柄随当前实例持有，不能给下一只怪复用。
    local slots = { instance = instance, strength = 0, dynamic = {} }
    for _, name in ipairs(names) do
        local slot = instance:FindSlot(name)
        if slot and slot:IsValid() then
            if white and name ~= colored[src] then
                slots[#slots+1] = slot
            else
                slots.dynamic[#slots.dynamic+1] = {slot = slot}
            end
        end
    end
    spine._whiteFlashSlots = slots
    return slots
end

local function setDark(slots, strength)
    if slots.strength == strength then return end
    for i = 1, #slots do slots[i]:SetDarkColor(strength, strength, strength) end
    slots.strength = strength
end

-- 动画可能读取上一帧的普通色，应用下一帧姿势之前必须恢复。
function M.RestoreAnimated(spine)
    if not spine._whiteFlashNeedsRestore then return end
    spine._whiteFlashNeedsRestore = false
    local slots = spine._whiteFlashSlots
    if slots.instance ~= spine.spineInstance_ then return end
    for _, entry in ipairs(slots.dynamic) do
        if entry.changed then entry.slot:SetColor(entry.r, entry.g, entry.b, entry.a) end
        entry.slot:SetDarkColor(entry.dr, entry.dg, entry.db)
    end
end

function M.RestoreFlashColors(spine)
    M.RestoreAnimated(spine)
    local slots = spine._whiteFlashSlots
    if slots and slots.instance == spine.spineInstance_ then setDark(slots, 0) end
end

function M.ApplyFlash(spine, strength)
    local slots = spine._whiteFlashSlots
    if not slots or slots.instance ~= spine.spineInstance_ then
        slots = M.PrepareSlots(spine)
        if not slots then return end
    end
    -- 黑底直接写本帧强度，闪白结束再清零。停帧时相同强度无需重复写入。
    setDark(slots, strength)
    if #slots.dynamic == 0 then return end
    M.RestoreAnimated(spine)
    for _, entry in ipairs(slots.dynamic) do
        local slot = entry.slot
        local r, g, b, a = slot:GetColor()
        local dr, dg, db = slot:GetDarkColor()
        dr, dg, db = dr or 0, dg or 0, db or 0
        entry.r, entry.g, entry.b, entry.a = r, g, b, a
        entry.dr, entry.dg, entry.db = dr, dg, db
        entry.changed = r ~= 1 or g ~= 1 or b ~= 1
        if entry.changed then
            local light = spine._neutralHurt and 1 or strength
            slot:SetColor(r+(1-r)*light, g+(1-g)*light, b+(1-b)*light, a)
        end
        slot:SetDarkColor(dr+(1-dr)*strength, dg+(1-dg)*strength, db+(1-db)*strength)
    end
    spine._whiteFlashNeedsRestore = true
end

function M.Start(critical)
    return { elapsed = 0, power = critical and 1.25 or 1 }
end

function M.Update(state, dt, held)
    if not state then return nil end
    if not held then state.elapsed = state.elapsed + math.max(0, dt or 0) end
    if state.elapsed >= M.duration then return nil end
    return state
end

function M.Sample(state, direction)
    if not state then return 1, 1, 0 end
    local t = math.min(1, math.max(0, state.elapsed / M.duration))
    local pulse = math.sin(math.pi * t) * (1 - t) * state.power
    return 1 + 0.24 * pulse, 1 - 0.20 * pulse, (direction or 1) * 18 * pulse
end

return M
