-- 任务进度属于主线存档；配置数据来自 Luban Task 表。
local M = {}
local GemSlots = require("gem_slots")

function M.newState(saved)
    saved = type(saved) == "table" and saved or {}
    return { active = type(saved.active) == "string" and saved.active or nil,
        kills = math.max(0, tonumber(saved.kills) or 0),
        skillOwned = tonumber(saved.skillOwned) or 0, gemOwned = tonumber(saved.gemOwned) or 0,
        skillEquipped = tonumber(saved.skillEquipped) or 0, gemEquipped = tonumber(saved.gemEquipped) or 0,
        claimed = type(saved.claimed) == "table" and saved.claimed or {} }
end

function M.sync(state, run, skills, gems, order)
    if not run then return end
    state.skillAvailable, state.gemAvailable = 0, 0
    local function quality(defs, id)
        local def = defs[id]
        return def and (order[def.quality] or 0) or 0
    end
    for _, entry in ipairs(run.bag or {}) do
        state.skillOwned = math.max(state.skillOwned, quality(skills, entry.skillId))
        state.skillAvailable = math.max(state.skillAvailable, quality(skills, entry.skillId))
    end
    for _, id in ipairs(run.equip or {}) do
        local q = quality(skills, id)
        state.skillOwned = math.max(state.skillOwned, q)
        state.skillAvailable = math.max(state.skillAvailable, q)
        state.skillEquipped = math.max(state.skillEquipped, q)
    end
    for _, entry in ipairs(run.gemBag or {}) do
        state.gemOwned = math.max(state.gemOwned, quality(gems, entry.gemId))
        state.gemAvailable = math.max(state.gemAvailable, quality(gems, entry.gemId))
    end
    for _, slots in pairs(run.gemSlots or {}) do
        for _, entry in ipairs(slots) do
            local q = quality(gems, GemSlots.gemId(entry))
            state.gemOwned = math.max(state.gemOwned, q)
            state.gemAvailable = math.max(state.gemAvailable, q)
            state.gemEquipped = math.max(state.gemEquipped, q)
        end
    end
end

function M.progress(task, state, bestLayer)
    if task.kind == "layer" then return math.min(bestLayer or 1, task.target), task.target end
    if task.kind == "kill" then return math.min(state.kills, task.target), task.target end
    local achieved = task.kind == "skill" and state.skillEquipped or state.gemEquipped
    return achieved >= task.target and 1 or 0, 1
end

function M.visible(tasks, state, bestLayer)
    local active
    if state.active and not state.claimed[state.active] then
        for _, task in ipairs(tasks) do
            if task.code == state.active then active = task; break end
        end
    end
    if not active then
        state.active = nil
        for _, task in ipairs(tasks) do
          if not state.claimed[task.code] then
            local unlocked = task.kind == "layer" or task.kind == "kill"
                or (task.kind == "skill" and math.max(state.skillAvailable or 0, state.skillEquipped) >= task.target)
                or (task.kind == "gem" and math.max(state.gemAvailable or 0, state.gemEquipped) >= task.target)
            if unlocked then
                active = task
                state.active = task.code
                break
            end
          end
        end
    end
    if not active then return {} end
    local current, total = M.progress(active, state, bestLayer)
    if active.kind=="layer" then
        local suffix=active.code=="MAIN_024" and " 解锁图鉴" or active.code=="MAIN_028" and " 解锁灵宠" or ""
        local display={}
        for key,value in pairs(active) do display[key]=value end
        display.description="达到 "..require("hero_campaign").label(active.target)..suffix
        active=display
    end
    return {{ task = active, current = current, total = total, complete = current >= total }}
end

return M

