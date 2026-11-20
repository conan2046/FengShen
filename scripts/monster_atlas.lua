-- 怪物图鉴纯逻辑；不使用战斗或宝石的随机数发生器。
local A = { config = require("monster_atlas_data") }
local C = A.config
local byId = {}
for _, entry in ipairs(C.entries) do
    assert(not byId[entry.id] and C.tiers[entry.tier], "无效或重复的图鉴配置: " .. tostring(entry.id))
    assert(#entry.pieces > 0 and entry.poolWeight >= 0, "无效图鉴碎片或掉落权重")
    for _, difficulty in ipairs(entry.pieces) do assert((C.difficultyWeights[difficulty] or 0) > 0, "无效碎片权重") end
    for _, reward in ipairs(C.tiers[entry.tier].rewards) do
        assert(reward.pieces <= #entry.pieces and reward.points >= 0, "无效图鉴奖励")
    end
    byId[entry.id] = entry
end
A.byId = byId

function A.Unlocked(bestLayer)
    return (tonumber(bestLayer) or 0) >= C.unlockLayer
end

local function complete(p, entry)
    for i = 1, #entry.pieces do if not p.pieces[i] then return false end end
    for i in ipairs(C.tiers[entry.tier].rewards) do if not p.claimed[i] then return false end end
    return true
end

function A.NewState(saved, seed)
    saved = type(saved) == "table" and saved or {}
    local state = { rng = math.floor(tonumber(saved.rng) or tonumber(seed) or 1) % 2147483647, entries = {} }
    local remaining = tonumber(saved.dropRemaining)
    local maxRemaining = 1200 -- 兼容旧版最多 1200 秒的存档
    for _, round in ipairs(C.dropRounds) do maxRemaining = math.max(maxRemaining, round.maxSeconds) end
    if type(saved.dropTier) == "string" and C.tiers[saved.dropTier] and remaining and remaining == remaining and remaining >= 0 and remaining <= maxRemaining then
        state.dropTier, state.dropRemaining = saved.dropTier, remaining
    end
    if state.rng <= 0 then state.rng = 1 end
    local old = type(saved.entries) == "table" and saved.entries or {}
    for id, value in pairs(old) do
        local entry = byId[id]
        if entry and type(value) == "table" then
            local p = { pieces = {}, claimed = {}, activated = value.activated == true }
            for i = 1, #entry.pieces do p.pieces[i] = type(value.pieces) == "table" and value.pieces[i] == true or false end
            for i = 1, #C.tiers[entry.tier].rewards do p.claimed[i] = type(value.claimed) == "table" and value.claimed[i] == true or false end
            p.activated = complete(p, entry)
            state.entries[id] = p
        elseif not entry and type(value) == "table" then
            -- 暂时移出配置的条目也保留，避免后续重新上架时丢失玩家进度。
            state.entries[id] = value
        end
    end
    return state
end

function A.Progress(state, entry)
    local p = state.entries[entry.id]
    if not p then
        p = { pieces = {}, claimed = {}, activated = false }
        for i = 1, #entry.pieces do p.pieces[i] = false end
        for i = 1, #C.tiers[entry.tier].rewards do p.claimed[i] = false end
        state.entries[entry.id] = p
    end
    return p
end

function A.Count(p, entry)
    local count = 0
    for i = 1, #entry.pieces do if p.pieces[i] then count = count + 1 end end
    return count
end

function A.LatestClaimable(p, entry)
    local count, latest = A.Count(p, entry), nil
    for i, reward in ipairs(C.tiers[entry.tier].rewards) do
        if count >= reward.pieces and not p.claimed[i] then latest = i end
    end
    return latest
end

local function randomInt(state, n)
    state.rng = (state.rng * 48271) % 2147483647
    return (state.rng % n) + 1
end

local function poolWeight(tier)
    local total = 0
    for _, entry in ipairs(C.entries) do if entry.tier == tier then total = total + entry.poolWeight end end
    return total
end

function A.StartRound(state)
    local total = 0
    for _, round in ipairs(C.dropRounds) do if poolWeight(round.tier) > 0 then total = total + round.weight end end
    if total <= 0 then state.dropTier, state.dropRemaining = nil, nil; return false end
    local pick = randomInt(state, total)
    for _, round in ipairs(C.dropRounds) do
        if poolWeight(round.tier) > 0 then
            pick = pick - round.weight
            if pick <= 0 then
                state.dropTier = round.tier
                state.dropRemaining = round.minSeconds + randomInt(state, round.maxSeconds - round.minSeconds + 1) - 1
                return true
            end
        end
    end
end

function A.Tick(state, dt)
    if not state.dropTier or poolWeight(state.dropTier) <= 0 then if not A.StartRound(state) then return end end
    dt = tonumber(dt) or 0
    if dt ~= dt or dt == math.huge then return end
    state.dropRemaining = math.max(0, state.dropRemaining - math.max(0, dt))
end

function A.Drop(state)
    if not state.dropTier or state.dropRemaining == nil or state.dropRemaining > 0 then return end
    local tier = state.dropTier
    local total = 0
    for _, entry in ipairs(C.entries) do if entry.tier == tier then total = total + entry.poolWeight end end
    if total <= 0 then A.StartRound(state); return end
    local pick, chosen = randomInt(state, total), nil
    for _, entry in ipairs(C.entries) do
        if entry.tier == tier then
            pick = pick - entry.poolWeight
            if pick <= 0 then chosen = entry; break end
        end
    end
    total = 0
    for _, difficulty in ipairs(chosen.pieces) do total = total + C.difficultyWeights[difficulty] end
    pick = randomInt(state, total)
    for index, difficulty in ipairs(chosen.pieces) do
        pick = pick - C.difficultyWeights[difficulty]
        if pick <= 0 then
            local progress = A.Progress(state, chosen)
            local isNew = not progress.pieces[index]
            progress.pieces[index] = true
            A.StartRound(state)
            return chosen, index, isNew
        end
    end
end

-- 返回回滚函数，调用方必须在保存失败时执行，确保属性点不重复领取。
function A.Claim(state, entry, index, run)
    local p, rewards = A.Progress(state, entry), C.tiers[entry.tier].rewards
    local reward = rewards[index]
    if not reward or p.claimed[index] or A.Count(p, entry) < reward.pieces then return false end
    local oldFree, oldActivated = run.free, p.activated
    p.claimed[index], run.free = true, run.free + reward.points
    if complete(p, entry) then p.activated = true end
    return true, reward.points, function() p.claimed[index], p.activated, run.free = false, oldActivated, oldFree end
end

function A.Activate(state, entry)
    local p = A.Progress(state, entry)
    if p.activated or A.Count(p, entry) < #entry.pieces then return false end
    for i in ipairs(C.tiers[entry.tier].rewards) do if not p.claimed[i] then return false end end
    p.activated = true
    return true, function() p.activated = false end
end

function A.Order(state)
    local ordered = {}
    for i, entry in ipairs(C.entries) do
        ordered[#ordered + 1] = { entry = entry, index = i, ready = A.LatestClaimable(A.Progress(state, entry), entry) ~= nil }
    end
    table.sort(ordered, function(a, b)
        if a.ready ~= b.ready then return a.ready end
        local ar, br = C.tiers[a.entry.tier].sortRank, C.tiers[b.entry.tier].sortRank
        if ar ~= br then return a.ready and ar > br or not a.ready and ar < br end
        return a.index < b.index
    end)
    return ordered
end
return A
