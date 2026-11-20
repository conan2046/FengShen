-- 极限逐层积累转盘，死亡时使用现有32格奖池统一结算到主线。
local GD = require("gamedata")
local WheelRules = require("wheel_rules")
local M = {pending = {}, retryTimer = 0}

local function ownsRun(run)
    return run and run.mode == "trial" and GD.session
        and (GD.session.run == run or GD.session.backgroundTrialRun == run)
end

function M.Earn(run, layer)
    local rule = GD.cfg.trialBalance.wheelReward
    if not ownsRun(run) or not rule.enabled then return false end
    local reward = run.trialWheelReward or {spins = 0, layers = {}}
    run.trialWheelReward = reward
    if reward.layers[layer] or reward.settled then return false end
    reward.layers[layer] = true
    reward.spins = reward.spins + rule.spinsPerLayer
    return true
end

function M.Settle(run, rng)
    if not ownsRun(run) and not M.pending[run] then return false, 0 end
    local reward = run.trialWheelReward
    if not reward or reward.spins == 0 then return true, 0 end
    if reward.settled then return true, reward.points end
    if not GD.main then return false, 0 end
    if reward.points == nil then
        local slots = GD.cfg.global.crazyTime.slots
        assert(#slots == 32, "极限转盘结算缺少32格奖池")
        reward.points = 0
        for _ = 1, reward.spins do
            local index = WheelRules.Choose(rng)
            reward.points = reward.points + assert(slots[index], "极限转盘奖励不存在")
        end
    end
    -- 保存失败时原数回滚并保留本轮已抽结果；重试不会重新抽奖或重复入账。
    M.pending[run] = true
    local mainRun = GD.session.mode == "main" and GD.session.run
    local oldTotal, oldUpdated = GD.main.totalFree, GD.main.saveUpdatedAt
    local oldFree = mainRun and mainRun.free
    if mainRun then mainRun.free = mainRun.free + reward.points
    else GD.main.totalFree = GD.main.totalFree + reward.points end
    if not GD.SaveNow() then
        if mainRun then mainRun.free = oldFree end
        GD.main.totalFree, GD.main.saveUpdatedAt = oldTotal, oldUpdated
        return false, reward.points
    end
    reward.settled = true
    M.pending[run] = nil
    return true, reward.points
end

function M.Retry(dt)
    M.retryTimer = M.retryTimer + math.max(0, dt)
    if M.retryTimer < 1 then return 0 end
    M.retryTimer = 0
    local paid = 0
    for run in pairs(M.pending) do
        local ok, points = M.Settle(run)
        if ok then paid = paid + points end
    end
    return paid
end

function M.Reset()
    M.pending, M.retryTimer = {}, 0
end

return M
