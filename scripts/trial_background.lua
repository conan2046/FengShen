-- 仅托管离开极限页面后的本轮战斗；不创建第二份主线，不写入挑战运行态存档。
local GD = require("gamedata")
local M = {}

function M.Clear()
    M.battle = nil
    GD.session.backgroundTrialRun = nil
end

function M.Grow(battle)
    local run = battle.run
    GD.TryAutoSynthesize(run, "skill")
    GD.TryAutoSynthesize(run, "gem")
    local settings = GD.main and GD.main.autoBuildSettings
    if settings and settings.userSelected and settings.selectedBuildId ~= ""
        and GD.main.newPlayerGuideDone ~= false then
        GD.ApplyAutoBuild(run, settings.selectedBuildId)
    end
    battle:applyPassives()
    battle:syncUnlockedSkillStates()
    run.autoSynthDirty = nil
end

function M.Park(battle)
    if not GD.cfg.modes.trial.backgroundWhileMain then return false end
    if not battle or battle.run.mode ~= "trial" or battle.state == "dead" then return false end
    assert(not M.battle or M.battle == battle, "已有另一轮后台极限挑战")
    M.battle = battle
    GD.session.backgroundTrialRun = battle.run
    -- 丢弃前台回调和即将销毁的控件引用，伤害、冷却、动作和随机数保持原状态。
    for _, monster in ipairs(battle.monsters or {}) do
        monster._w, monster._spine, monster._lay, monster._deathVisual = nil, nil, nil, nil
    end
    local function grow() M.Grow(battle) end
    battle.events = {onKill = grow, onDrop = grow, onGemDrop = grow, onLayerClear = grow}
    M.Grow(battle)
    return true
end

function M.Take()
    local battle = M.battle
    if not battle then return nil end
    if not GD.cfg.modes.trial.backgroundWhileMain
        or GD.session.backgroundTrialRun ~= battle.run or battle.state == "dead" then
        M.Clear()
        return nil
    end
    M.Clear()
    return battle
end

function M.Update(dt)
    local battle = M.battle
    if not battle then return end
    if not GD.cfg.modes.trial.backgroundWhileMain
        or GD.session.backgroundTrialRun ~= battle.run then M.Clear(); return end
    assert(GD.session.mode ~= "trial" and GD.session.run ~= battle.run, "极限不能同时在前后台更新")
    local rule = GD.cfg.speedRules[battle.run.battleSpeedIndex]
        or GD.speedByCode[GD.cfg.modes.trial.defaultSpeedCode]
    assert(rule, "后台极限缺少倍速规则")
    if battle.state ~= "dead" then battle:Update(math.max(0, dt) * rule.multiplier) end
    if battle.state == "dead" then
        local result = {layer = battle.run.layer, wave = battle.wave, kills = battle.run.kills or 0,
            reward = battle.run.trialWheelReward}
        M.Clear() -- 死亡已由Battle结算纪录；不在后台自动重开。
        return result
    end
end

return M
