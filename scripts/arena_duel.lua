--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
-- 本地竞技场：两个独立玩家战斗上下文共用一场对决，不访问主线存档。
local GD = require("gamedata")
local Battle = require("battle")

local M = {}
local Duel = {}
Duel.__index = Duel

local function emit(duel, name, ...)
    local fn = duel.events[name]
    if fn then fn(...) end
end

-- 每个玩家上下文将对面看作可选目标；属性和生命始终从对方玩家读取。
local function makeTarget(opponent)
    local fields = { __isMonster = true, slot = 1, tier = "normal", name = "镜像对手",
        statuses = {}, adv = 0 }
    return setmetatable(fields, {
        __index = function(_, key)
            local player = opponent.player
            if key == "alive" then return player.hp > 0 end
            if key == "hp" or key == "maxHp" or key == "hitFlash" then return player[key] end
            if GD.baseAttrs and GD.baseAttrs[key] ~= nil then return opponent:playerStats()[key] end
            return nil
        end,
        __newindex = function(t, key, value)
            if key == "hp" or key == "maxHp" or key == "hitFlash" then
                opponent.player[key] = value
            elseif key ~= "alive" then
                rawset(t, key, value)
            end
        end,
    })
end

function M.new(leftRun, rightRun)
    local duel = setmetatable({ events = {}, state = "fighting", wave = 1,
        waveType = "normal", round = 0, waveRound = 0, turn = 0,
        waiting = 0, damageDepth = 0 }, Duel)
    local left, right = Battle.new(leftRun), Battle.new(rightRun)
    duel.left, duel.right = left, right
    for _, side in ipairs({left, right}) do
        side:applyPassives()
        side:setup()
        side.state, side.wave, side.waveType = "fighting", 1, "normal"
    end
    left.monsters, right.monsters = { makeTarget(right) }, { makeTarget(left) }
    duel.player, duel.monsters = left.player, left.monsters
    duel.run, duel.playerBuff, duel.skillState = left.run, left.playerBuff, left.skillState

    local function bindSide(side, other, index)
        side._arenaIncoming = other.monsters[1]
        local inheritedStats = side.playerStats
        side.playerStats = function(self)
            local stats = inheritedStats(self)
            local incoming = self._arenaIncoming
            stats.atk = stats.atk * (1 - (incoming.attackDown or 0))
            stats.acc = math.max(0, stats.acc - (incoming.accDebuff or 0))
            return stats
        end
        local inheritedStatus = side.applyMonsterStatus
        side.applyMonsterStatus = function(self, target, buffId, duration, value, metadata)
            local def = GD.cfg.buffs[buffId]
            local types = GD.cfg.types.buff
            if target == self.monsters[1] and def and (def.type == types.stun or def.type == types.silence) then
                local shield = other.player.shieldSourceSkill
                local block = other:shieldEffect(shield, "blockControlOnce")
                if (other.player.shield or 0) > 0 and block and not other.player.shieldControlBlocked then
                    other.player.shieldControlBlocked = true
                    other:emit("onBattleEvent", "shield_blocked_control", {buffId = buffId})
                    return false
                end
            end
            local applied = inheritedStatus(self, target, buffId, duration, value, metadata)
            if applied and target == self.monsters[1] then
                if def and def.type == GD.cfg.types.buff.silence then
                    other.player.silenceExpiresAfterRound = math.max(other.player.silenceExpiresAfterRound or 0,
                        (other.round or 0) + (duration or 1))
                end
            end
            return applied
        end
        local inheritedDamage = side.applyDamage
        side.applyDamage = function(self, target, damage, source, isPlayer, sourceUnit)
            if target ~= self.monsters[1] then
                return inheritedDamage(self, target, damage, source, isPlayer, sourceUnit)
            end
            if other.player.hp <= 0 then return end
            duel.damageDepth = duel.damageDepth + 1
            -- Counterattacks must not recurse between the two combat contexts.
            local oldReflection = other.processingDamageReflection
            if duel.damageDepth > 1 then other.processingDamageReflection = true end
            local ok, err = pcall(other.applyDamage, other, other.player, damage, source,
                false, other.monsters[1])
            other.processingDamageReflection = oldReflection
            duel.damageDepth = duel.damageDepth - 1
            if not ok then error(err) end
        end
        side.events.onPlayerHurt = function(damage, source)
            emit(duel, "onHurt", index, damage, source)
        end
        side.events.onPlayerHeal = function(amount) emit(duel, "onHeal", index, amount) end
        side.events.onPlayerDead = function() duel:finish(index == 1 and 2 or 1) end
        side.events.onSkillCast = function(slot, skill) emit(duel, "onSkill", index, slot, skill) end
        side.events.onUnitAttackStart = function() emit(duel, "onAttack", index) end
        side.events.onUnitCastStart = function() emit(duel, "onCast", index) end
        side.events.onUnitDodge = function(target)
            if target == side.monsters[1] then
                other:checkSkillTriggers("on_dodge", other.monsters[1])
                emit(duel, "onDodge", index == 1 and 2 or 1)
            elseif target == side.player then
                side:checkSkillTriggers("on_dodge", side.monsters[1])
                emit(duel, "onDodge", index)
            end
        end
        side.events.onBattleEvent = function(name, data) emit(duel, "onBattleEvent", index, name, data) end
    end
    bindSide(left, right, 1)
    bindSide(right, left, 2)
    return duel
end

function Duel:finish(winner)
    if self.state ~= "fighting" then return end
    self.state = "finished"
    self.winner = winner
    emit(self, "onFinish", winner)
end

function Duel:applyPassives() self.left:applyPassives(); self.playerBuff = self.left.playerBuff end
function Duel:syncUnlockedSkillStates() self.left:syncUnlockedSkillStates() end

function Duel:startRound()
    self.round = self.round + 1
    self.waveRound = self.round
    for _, side in ipairs({self.left, self.right}) do
        side.player.spd = side:playerStats().spd
        side:rebuildTurnQueue()
        if self.state ~= "fighting" then return end
    end
    local first = self.left.player.spd >= self.right.player.spd and 1 or 2
    self.order = {first, first == 1 and 2 or 1}
    self.turn = 1
end

function Duel:Update(dt)
    -- The normal Battle update owns flash decay; the arena drives each side directly.
    for _, side in ipairs({self.left, self.right}) do
        side.player.hitFlash = math.max(0, (side.player.hitFlash or 0) - dt)
    end
    if self.state ~= "fighting" then return end
    if not self.order then self:startRound() end
    if self.state ~= "fighting" then return end
    local side = self.order[self.turn] == 1 and self.left or self.right
    self.playerBuff, self.skillState = self.left.playerBuff, self.left.skillState
    self.waiting = math.max(0, self.waiting - dt)
    if side.action then
        side:updateAction(dt)
    elseif side.pendingCast then
        side:updateCast(dt)
    elseif self.waiting <= 0 then
        local queued = side.castQueue and side.castQueue[1]
        if queued and (not queued.deferUntilRound or queued.deferUntilRound <= side.round) then
            side:beginCast()
        elseif not side._arenaChecked then
            side._arenaChecked = true
            side:checkSkillTriggers("cooldown")
            side:checkHpTrigger()
        else
            local unit
            repeat
                unit = side.turnQueue and side.turnQueue[side.turnIdx]
                side.turnIdx = (side.turnIdx or 1) + 1
            until not unit or unit == side.player
            if unit and side.player.hp > 0 and side.playerSkillActionRound ~= side.round
                and not GD.hasBuff(side.run, GD.cfg.types.buff.stun)
                and (side.player.stunExpiresAfterRound or 0) < side.round
                and (side._arenaIncoming.stunRounds or 0) <= 0 then
                side.playerActionsTakenThisRound = (side.playerActionsTakenThisRound or 0) + 1
                side:beginAction(side.player, side:playerStats())
            else
                side._arenaChecked = nil
                self.turn = self.turn + 1
                self.waiting = self.left.g.roundGapSec or 0.1
                if self.turn > #self.order then self.order = nil end
            end
        end
    end
    local active = self.order and (self.order[self.turn] == 1 and self.left or self.right)
    if active and active.action then
        local action = active.action
        self.action = { who = active == self.left and self.player or self.monsters[1],
            target = active == self.left and self.monsters[1] or self.player }
        self.action.who.adv = action.who.adv
    else self.action = nil end
    if self.left.player.hp <= 0 then self:finish(2)
    elseif self.right.player.hp <= 0 then self:finish(1) end
end

return M
]====]
-- 模块暂时停用；主入口不再加载。
return {}
