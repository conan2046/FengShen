-- ============================================================================
-- battle.lua  战斗核心：种子随机 / 波次推进 / 回合制行动队列 / 技能触发 / 结算顺序
-- 公式与倍率来自注入的数据 provider（构造参数 data）：
--   回合制 M.new(run) 缺省读 gamedata 原表；
--   即时制 M.new(run, require("battle_realtime_data")) 读独立玩法表物理副本。
--   两侧数值互不污染；本文件是两种模式唯一共享的结算内核，不存在第二份拷贝。
-- 方法体内一律 self.data.<api>，不得新增直接引用 gamedata 的结算路径。
-- 回合制规则：双方按速度降序轮流行动；速度相同我方先出手；
--   同阵营速度相同按占位（slot）先后出手
-- 结算顺序遵循设计文档 6.21：目标→命中闪避→原始伤害→减伤→乘区→暴击→
--   最终伤害→先扣盾→再扣血→吸血/触发→死亡判定→击杀奖励→掉落
-- ============================================================================
local GD = require("gamedata")
local Evolution = require("evolution")
local SkillTree = require("skill_tree_rules")
local MonsterAtlas = require("monster_atlas")
local Pets = require("pets")

local M = {}

local function hasSkillEffectFlag(skill, field)
    for _, effect in ipairs(skill and skill.effects or {}) do
        if effect[field] then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- 可复现随机数（LCG，整数域）
-- ---------------------------------------------------------------------------
local Rng = {}
Rng.__index = Rng
function Rng.new(seed)
    return setmetatable({ s = (seed or 12345) & 0x7FFFFFFF }, Rng)
end
function Rng:next()
    self.s = (self.s * 1103515245 + 12345) & 0x7FFFFFFF
    return self.s
end
function Rng:range(a, b)
    if b <= a then return a end
    return a + (self:next() % (b - a + 1))
end
function Rng:float()
    return self:next() / 0x7FFFFFFF
end

local function makeSeed()
    local ok, t = pcall(function() return time:GetElapsedTime() end)
    if ok and t then return math.floor(t * 1000) % 0x7FFFFFFF end
    return 987654321
end

-- ---------------------------------------------------------------------------
-- Battle 类
-- ---------------------------------------------------------------------------
local Battle = {}
Battle.__index = Battle

--- 创建战斗
---@param run table 会话运行态（含 alloc/equip/layer/bestLayer）
---@param data any
function M.new(run, data)
    local b = setmetatable({}, Battle)
    b.run = run
    -- 数值 provider：回合制传 gamedata（缺省），即时制传 battle_realtime_data 副本。
    b.data = data or GD
    -- 允许无画面模拟器注入固定种子；正式游戏未传入时仍使用运行时种子。
    b.seed = run.simSeed or makeSeed()
    b.rng = Rng.new(b.seed)
    -- 宝石掉落使用独立随机流，不改变战斗判定及原技能书掉落随机序列。
    b.gemRng = Rng.new((b.seed ~ 0x5A17BEEF) & 0x7FFFFFFF)
    b.skillDropRng = Rng.new((b.seed ~ 0x2186D347) & 0x7FFFFFFF)
    b.gemProcRng = Rng.new((b.seed ~ 0x31C7A5E9) & 0x7FFFFFFF)
    b.trialRewardRng = Rng.new((b.seed ~ 0x126A7D39) & 0x7FFFFFFF)
    b.petRng = Rng.new((b.seed ~ 0x4D327AC1) & 0x7FFFFFFF)
    b.activePetRng = Rng.new((b.seed ~ 0x78A49C5D) & 0x7FFFFFFF)
    b.equipmentRng = Rng.new((b.seed ~ 0x24B7A193) & 0x7FFFFFFF)
    -- 分批出怪只用独立随机流打乱各列移速，不额外消耗命中、技能或掉落的随机数。
    b.crowdRng = Rng.new((b.seed ~ 0x3B57C215) & 0x7FFFFFFF)
    b.g = b.data.cfg.global
    b.time = 0
    b.layer = run.layer
    b.wave = (run.startWave or 1) - 1
    b.waveType = ""
    b.state = "idle"      -- idle | fighting | break | layerClear | dead
    b.events = {}         -- UI 回调：onWave/onWaveClear/onLayerClear/onDrop/onPlayerDead/onSkillCast/onPlayerHurt/onMonsterHurt/onKill
    b.playerBuff = {}     -- 永久属性 buff（被动技能）
    b.evolutionSnapshot = Evolution.NewState(run.skillEvolution)
    b.skillTreeSnapshot = SkillTree.Snapshot(run.skillTree)
    b.evolvedSkills = {}
    b:beginPetAttempt()
    b:emit("onLog", b.data.TXT("battle_log_seed", b.seed, b.layer))
    return b
end

function Battle:beginPetAttempt()
    local state = Pets.Unlocked(self.run.bestLayer) and self.run.petState or nil
    self.petAttempt = state and Pets.BeginAttempt(state) or nil
    local id = state and state.equipped or ""
    local pet = state and state.pets[id]
    self.petId = pet and pet.owned and id or ""
    self.petLevel = self.petId ~= "" and pet.level or nil
    self.petRate = self.petLevel and Pets.Effect(id, self.petLevel) or 0
    self.evolvedSkills = {}
    self.skillBondsCacheSig = nil   -- 宠物/技能快照变化，绑定缓存立即作废
end

function Battle:settlePetAttempt()
    if not self.petAttempt then return end
    local points = Pets.SettleAttempt(self.run.petState, self.petAttempt)
    self.run.free = self.run.free + points
end

function Battle:emit(ev, a, b, c, d)
    local f = self.events[ev]
    if f then f(a, b, c, d) end
end

-- ---------------------------------------------------------------------------
-- 玩家最终属性（含被动技能 buff）
-- ---------------------------------------------------------------------------
function Battle:skill(id)
    if not id then return nil end
    local base=self.data.skillsById[id]
    if not base then return nil end
    if not self.evolvedSkills[id]then
        local effective = Evolution.Effective(self.run,base,self.evolutionSnapshot)
        local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
        local familyNames = {[1]='slash',[2]='flame',[3]='blood',[4]='shield',[7]='heal'}
        local extra = equipment and equipment.skillLevels[familyNames[base.familyId]] or 0
        if extra and extra > 0 then
            local skill = {}; for k,v in pairs(effective) do skill[k]=v end
            skill.effects = {}
            local progress = Evolution.Unlocked(self.run) and Evolution.Progress(self.evolutionSnapshot,base) or {level=1}
            local current = progress.level or 1
            local increase = math.max(0, math.min(extra, Evolution.config.maxLevel-current))
            local ratio = (1+Evolution.config.perLevel*(current+increase-1)) / (1+Evolution.config.perLevel*(current-1))
            for i,effect in ipairs(effective.effects or {}) do
                local out={}; for k,v in pairs(effect) do out[k]=v end
                for _,field in ipairs({'power','critPower'}) do
                    if effect[field] then
                        out[field]={}; for k,v in pairs(effect[field]) do out[field][k]=v*ratio end
                    end
                end
                skill.effects[i]=out
            end
            effective = skill
        end
        local family = effective.familyId
        local modify = (self.petId == "fox" and family == 9)
            or (self.petId == "falcon" and family == 12)
            or (self.petId == "rhino" and family == 13)
            or (self.petId == "beast" and family == 19)
        if modify then
            local function clone(t)
                if type(t) ~= "table" then return t end
                local copy = {}; for k,v in pairs(t) do copy[k] = clone(v) end; return copy
            end
            effective = clone(effective)
            for _, effect in ipairs(effective.effects or {}) do
                if self.petId == "fox" and effect.type == "buff_attr" and effect.attr == "crit" and effect.power then
                    for k,v in pairs(effect.power) do effect.power[k] = v * (1 + self.petRate) end
                elseif self.petId == "falcon" and effect.type == "direct_damage" and effect.power and effect.power.spd then
                    effect.power.spd = effect.power.spd * (1 + self.petRate)
                elseif self.petId == "rhino" and effect.type == "direct_damage" and effect.power and effect.power.hp then
                    effect.power.hp = effect.power.hp * (1 + self.petRate)
                elseif self.petId == "beast" and effect.type == "armor_break" then
                    effect.ratio = math.min(1, (effect.ratio or 0) * (1 + self.petRate))
                end
            end
        end
        effective = SkillTree.ApplyMechanics(effective, self.skillTreeSnapshot)
        self.evolvedSkills[id] = effective
    end
    return self.evolvedSkills[id]
end

function Battle:playerStats()
    local stats = self.data.computeBattleFinals(self.run, self.playerBuff, self.petId, self.petLevel)
    local petAttrs = {turtle={"counter"}, deer={"lifesteal"}, falcon={"spd", "combo"},
        fox={"crit", "evasion"}, rhino={"hp"}, beast={"atk"}, mouse={"def"}}
    for _, attr in ipairs(petAttrs[self.petId] or {}) do
        -- 招财鼠的属性点成长上限为 30%，防御加成独立成长至 50%。
        local rate = self.petId == "mouse" and Pets.AttributeEffect(self.petId, self.petLevel) or self.petRate
        if not (stats.equipmentOdds and
            (attr=="crit" or attr=="evasion" or attr=="spd" or attr=="lifesteal"
                or attr=="hp" or attr=="atk" or attr=="def")) then
            stats[attr] = (stats[attr] or 0) * (1 + rate)
        end
    end
    local flatAdds, rateAdds = {}, {}
    for id, state in pairs(self.conditionState or {}) do
        local buff = self.data.cfg.buffs[id]
        if state.activeUntil and self.round <= state.activeUntil and buff
            and buff.effectType == "attr_add" and buff.attrId then
            local amount = state.value * (buff.unit == 1 and 0.0001 or 1)
            if buff.unit == 1 then
                rateAdds[buff.attrId] = (rateAdds[buff.attrId] or 0) + amount
            else
                flatAdds[buff.attrId] = (flatAdds[buff.attrId] or 0) + amount
            end
        end
    end
    for attr, amount in pairs(rateAdds) do
        stats[attr] = (stats[attr] or 0) * (1 + amount) + (flatAdds[attr] or 0)
    end
    for attr, amount in pairs(flatAdds) do
        if rateAdds[attr] == nil then stats[attr] = (stats[attr] or 0) + amount end
    end
    local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    if self:hasPlayerShield() and equipment then
        stats.spd = (stats.spd or 0) + (equipment.speedWhileShielded or 0)
    end
    if self.run and self.run.mode == "main" then
        if self.data.AdBuffSeconds("defense") > 0 then stats.def = (stats.def or 0) * 1.5 end
        if self.data.AdBuffSeconds("health") > 0 then stats.hp = (stats.hp or 0) * 1.5 end
    end
    if self.data.FinalizeEquipmentRatings then self.data.FinalizeEquipmentRatings(stats,rateAdds) end
    return stats
end

-- 怪物状态以 Buff.id 保存，回合到期后统一失效；旧字段仍给行动和界面读取。
function Battle:hasMonsterStatus(monster, buffId)
    local state = monster and monster.statuses and monster.statuses[buffId]
    return state ~= nil and ((self.round or 0) <= state.expiresAfterRound
        or (state.burnBonusEnd and (self.time or 0) < state.burnBonusEnd)) or false
end

function Battle:extendMonsterStatus(monster, buffId, rounds)
    local state = monster and monster.statuses and monster.statuses[buffId]
    if not state or not self:hasMonsterStatus(monster, buffId) then return false end
    local extension = math.max(0, math.floor(rounds or 0))
    state.expiresAfterRound = state.expiresAfterRound + extension
    local seconds = state.burnBonusSeconds
    if seconds then
        state.burnBonusBase = state.burnBonusBase + extension * seconds
        state.burnBonusEnd = state.burnBonusEnd + extension * seconds
        state.burnBonusPaidUntil = state.burnBonusPaidUntil + extension * seconds
    end
    local def = self.data.cfg.buffs[buffId] --[[@as any]]
    if def and def.type == self.data.cfg.types.buff.armor_break then
        monster.armorBreak = math.max(monster.armorBreak or 0, state.value or 0)
        monster.armorBreakRounds = math.max(monster.armorBreakRounds or 0,
            state.expiresAfterRound - (self.round or 0) + 1)
    end
    return true
end

-- 延长灼烧按完整间隔跳伤；不足一个间隔的尾段在到期时按比例结算。
function Battle:extendEquipmentBurn(monster, buffId, duration)
    local seconds = self.data.EquipmentRoundSeconds and self.data.EquipmentRoundSeconds(self.run)
    local effects = seconds and self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    local state = monster.statuses and monster.statuses[buffId]
    if not state or not effects or (effects.flameDuration or 0) <= 0 then return end
    local base = ((self.round or 0) + duration + 1) * seconds
    local finish = base + duration * seconds * effects.flameDuration / 10000
    if not state.burnBonusEnd or finish > state.burnBonusEnd then
        state.burnBonusBase, state.burnBonusEnd = base, finish
        state.burnBonusPaidUntil, state.burnBonusSeconds = base, seconds
        self.hasExtendedBurn = true
    end
end

function Battle:claimMonsterQualityUse(monster, key)
    if not monster then return false end
    monster.qualityClaims = monster.qualityClaims or {}
    if monster.qualityClaims[key] then return false end
    monster.qualityClaims[key] = true
    return true
end

function Battle:shieldEffect(skill, field)
    for _, effect in ipairs(skill and skill.effects or {}) do
        if effect.type == "shield" and effect[field] ~= nil then return effect end
    end
end

function Battle:hasPlayerShield()
    local p=self.player
    local petShield=p and p.petShield
    local ice=p and p.iceShield
    return p and ((p.shield or 0)>0 or (ice and ice.amount>0)
        or (petShield and petShield.amount>0 and (self.time or 0)<petShield.expiresAt)) or false
end

-- 持盾治疗增益只作用于战斗中的治疗，不影响生命上限同步和关卡恢复。
function Battle:healingAmount(amount)
    if self.player.petBlessTo and self.time<self.player.petBlessTo then
        amount=amount*(1+self.player.petHealing)
    end
    local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    if self:hasPlayerShield() and equipment then
        return amount * (1 + (equipment.healWhileShielded or 0) / 10000)
    end
    return amount
end

function Battle:healPlayer(amount, sourceSkill, eventName)
    local p = self.player
    local before = p.hp
    p.hp = math.min(p.maxHp, p.hp + math.max(0, math.floor(self:healingAmount(amount or 0))))
    local actual = p.hp - before
    if actual > 0 then
        self:emit("onPlayerHeal", actual)
        self:emit("onBattleEvent", eventName or "player_heal", {amount = actual, sourceSkill = sourceSkill})
    end
    return actual
end

function Battle:setShieldDuration(duration)
    local p = self.player
    duration = math.max(1, duration or 1)
    p.shieldDurationRounds = duration
    p.shieldExpiresAfterRound = (self.round or 0) + duration - 1
    p.shieldBonusExpiresAt = nil
    local seconds = self.data.EquipmentRoundSeconds and self.data.EquipmentRoundSeconds(self.run)
    local effects = seconds and self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    if effects and (effects.shieldDuration or 0) > 0 then
        p.shieldBonusExpiresAt = (p.shieldExpiresAfterRound + 1) * seconds
            + duration * seconds * effects.shieldDuration / 10000
    end
end

function Battle:expirePlayerShield()
    local p = self.player
    if not p then return false end
    local expired=false
    local ice=p.iceShield
    if ice and ((ice.bonusExpiresAt and (self.time or 0)>=ice.bonusExpiresAt)
        or (not ice.bonusExpiresAt and (self.round or 0)>ice.expiresAfterRound)) then
        p.iceShield=nil
        local ef=self:shieldEffect(ice.sourceSkill,'expireHealRate')
        if ef then self:healPlayer(math.floor(ice.amount*ef.expireHealRate),ice.sourceSkill,'shield_expired_heal') end
        self:emit('onBattleEvent','shield_expired',{amount=ice.amount,sourceSkill=ice.sourceSkill})
        expired=true
    end
    if (p.shield or 0) <= 0 or not p.shieldExpiresAfterRound then return expired end
    if p.shieldBonusExpiresAt then
        if (self.time or 0) < p.shieldBonusExpiresAt then return expired end
    elseif (self.round or 0) <= p.shieldExpiresAfterRound then return expired end
    local remaining, sourceSkill = p.shield, p.shieldSourceSkill
    local expireEffect = self:shieldEffect(sourceSkill, "expireHealRate")
    p.shield, p.shieldSourceSkill, p.shieldExpiresAfterRound, p.shieldBonusExpiresAt = 0, nil, nil, nil
    p.shieldOriginalAmount, p.shieldRecastUsed = 0, false
    if expireEffect then
        self:healPlayer(math.floor(remaining * expireEffect.expireHealRate), sourceSkill, "shield_expired_heal")
    end
    self:emit("onBattleEvent", "shield_expired", {amount = remaining, sourceSkill = sourceSkill})
    return true
end

function Battle:applyPlayerControl(buffId, duration, source)
    local p = self.player
    if not p then return false end
    local buff = self.data.cfg.buffs[buffId] --[[@as any]]
    local buffTypes = self.data.cfg.types.buff --[[@as any]]
    if not buff or (buff.type ~= buffTypes.stun and buff.type ~= buffTypes.silence) then return false end
    local art=self.heroGear and self.heroGear.art
    if art and (art.spirit and require("hero_spirit_proc").immune(art,self.time or 0) or (art.immune or 0)>(self.time or 0)
        or buff.type==buffTypes.stun and (art.stunResist or 0)>(self.time or 0)) then
        self:emit("onBattleEvent", "player_resisted_control", {buffId = buffId, source = source})
        return false
    end
    local stats=self:playerStats()
    if buff.type==buffTypes.stun and stats.heroPanel and not require("hero_timing").stunAllowed(
        type(source)=="table" and source.heroPanel,stats.heroPanel,function() return self.rng:float() end) then
        self:emit("onBattleEvent", "player_resisted_control", {buffId = buffId, source = source})
        return false
    end
    local resist = self.data.controlResistRate(stats.controlResist or 0)
    if resist > 0 and self.rng:float() < resist then
        self:emit("onBattleEvent", "player_resisted_control", {buffId = buffId, source = source})
        return false
    end
    local ice=p.iceShield
    local iceBlock=ice and self:shieldEffect(ice.sourceSkill,'blockControlOnce')
    if ice and ice.amount>0 and iceBlock and not ice.controlBlocked then
        ice.controlBlocked=true
        self:emit('onBattleEvent','shield_blocked_control',{buffId=buffId,source=source})
        return false
    end
    local shieldSkill = p.shieldSourceSkill
    local blockEffect = self:shieldEffect(shieldSkill, "blockControlOnce")
    if (p.shield or 0) > 0 and blockEffect and not p.shieldControlBlocked then
        p.shieldControlBlocked = true
        self:emit("onBattleEvent", "shield_blocked_control", {buffId = buffId, source = source})
        return false
    end
    if buff.type == buffTypes.stun then
        if art and art.spirit then require("hero_spirit_proc").control(self,art) end
        if art and art.spirit and art.spirit.season and require("hero_rift_battle").control(self,art) then return false end
        p.stunExpiresAfterRound = math.max(p.stunExpiresAfterRound or 0,
            (self.round or 0) + (duration or buff.param2 or 1))
    elseif buff.type == buffTypes.silence then
        p.silenceExpiresAfterRound = math.max(p.silenceExpiresAfterRound or 0,
            (self.round or 0) + (duration or buff.param2 or 1))
    end
    self:emit("onPlayerControlApplied", buffId, duration or buff.param2 or 1, source)
    return true
end

function Battle:statusBuffId(statusType)
    local typeId = self.data.cfg.types.buff[statusType]
    for id, buff in pairs(self.data.cfg.buffs) do
        ---@cast buff any
        if buff.type == typeId then return id end
    end
    -- 旧 20 技能正式包尚无 303/304 行，保留其原有控制行为直至 160 技能发布。
    return ({stun = 301, confuse = 304, armor_break = 303})[statusType]
end

function Battle:applyMonsterStatus(monster, buffId, duration, value, metadata)
    local def = self.data.cfg.buffs[buffId] --[[@as any]]
    if not (monster and monster.alive and buffId) then return false end
    duration = math.max(1, duration or (def and def.param2) or 1)
    monster.statuses = monster.statuses or {}
    local expires = (self.round or 0) + duration
    local state = monster.statuses[buffId] or {}
    state.expiresAfterRound = math.max(state.expiresAfterRound or 0, expires)
    state.value = math.max(state.value or 0, value or 0)
    if metadata then
        for key, metaValue in pairs(metadata) do state[key] = metaValue end
    end
    monster.statuses[buffId] = state
    local types = self.data.cfg.types.buff --[[@as any]]
    local kind = def and def.type or buffId
    if kind == types.stun or kind == 301 then monster.stunRounds = duration
    elseif kind == types.confuse or kind == 304 then monster.confuseRounds = duration
    elseif kind == types.armor_break or kind == 303 then
        monster.armorBreak = math.max(monster.armorBreak or 0, value or 0)
        monster.armorBreakRounds = duration
    elseif kind == types.attack_down or kind == 307 then
        monster.attackDown = math.max(monster.attackDown or 0, value or 0)
        monster.attackDownRounds = math.max(monster.attackDownRounds or 0, duration)
    end
    self:emit("onStatusApplied", buffId, monster, duration)
    return true
end

function Battle:advanceMonsterStatuses()
    local burnTicks = {}
    for _, monster in ipairs(self.monsters or {}) do
        for id, state in pairs(monster.statuses or {}) do
            if self.round > state.expiresAfterRound and not state.burnBonusEnd then monster.statuses[id] = nil end
        end
        monster.stunRounds, monster.confuseRounds = 0, 0
        monster.armorBreak, monster.armorBreakRounds = 0, 0
        monster.attackDown = 0
        for id, state in pairs(monster.statuses or {}) do
            local def = self.data.cfg.buffs[id]
            local left = state.expiresAfterRound - self.round + 1
            local kind = def and def.type or id
            if kind == self.data.cfg.types.buff.stun or kind == 301 then monster.stunRounds = math.max(monster.stunRounds, left)
            elseif kind == self.data.cfg.types.buff.confuse or kind == 304 then monster.confuseRounds = math.max(monster.confuseRounds, left)
            elseif kind == self.data.cfg.types.buff.armor_break or kind == 303 then
                monster.armorBreak = math.max(monster.armorBreak, state.value or 0)
                monster.armorBreakRounds = math.max(monster.armorBreakRounds, left)
            elseif kind == self.data.cfg.types.buff.attack_down or kind == 307 then
                monster.attackDown = math.max(monster.attackDown, state.value or 0)
                monster.attackDownRounds = math.max(monster.attackDownRounds or 0, left)
            elseif (kind == self.data.cfg.types.buff.burn or kind == 305) and self.round <= state.expiresAfterRound then
                burnTicks[#burnTicks + 1] = {target = monster, damage = state.value or 0,
                    sourceGemSlot = state.sourceGemSlot, sourceSkillId = state.sourceSkillId}
            end
        end
        self:refreshGemArmor(monster)
        if (monster.accDebuffRounds or 0) > 0 then
            monster.accDebuffRounds = monster.accDebuffRounds - 1
            if monster.accDebuffRounds <= 0 then monster.accDebuff = 0 end
        end
    end
    for _, tick in ipairs(burnTicks) do self:applyBurnTick(tick) end
end

function Battle:applyBurnTick(tick)
        if tick.target.alive and tick.damage > 0 then
            local previousSlot, previousSkill = self.gemSourceSlot, self.gemSourceSkill
            if tick.sourceGemSlot and self.run.equip[tick.sourceGemSlot] == tick.sourceSkillId
                and self.data.isSlotUnlocked(self.run, tick.sourceGemSlot) then
                self.gemSourceSlot, self.gemSourceSkill = tick.sourceGemSlot, self:skill(tick.sourceSkillId)
            else
                self.gemSourceSlot, self.gemSourceSkill = nil, nil
            end
            self:applyDamage(tick.target, tick.damage, "灼烧", true)
            self.gemSourceSlot, self.gemSourceSkill = previousSlot, previousSkill
            self:emit("onBattleEvent", "burn_tick", {target = tick.target, damage = tick.damage, round = self.round})
        end
end

function Battle:advanceExtendedBurns()
    if not self.hasExtendedBurn then return end
    local pending, remaining = {}, false
    local now = self.time or 0
    for _, monster in ipairs(self.monsters or {}) do
        for id, state in pairs(monster.statuses or {}) do
            if state.burnBonusEnd then
                if monster.alive then
                    local last, seconds, finish = state.burnBonusPaidUntil, state.burnBonusSeconds, state.burnBonusEnd
                    while last + seconds <= math.min(now, finish) do
                        last = last + seconds
                        pending[#pending+1] = {target=monster, damage=state.value or 0,
                            sourceGemSlot=state.sourceGemSlot, sourceSkillId=state.sourceSkillId}
                    end
                    state.burnBonusPaidUntil = last
                    if now >= finish and finish > last then
                        pending[#pending+1] = {target=monster, damage=math.floor((state.value or 0)*(finish-last)/seconds),
                            sourceGemSlot=state.sourceGemSlot, sourceSkillId=state.sourceSkillId}
                    end
                end
                if not monster.alive or now >= state.burnBonusEnd then
                    state.burnBonusBase, state.burnBonusEnd, state.burnBonusPaidUntil, state.burnBonusSeconds = nil, nil, nil, nil
                    if not monster.alive or self.round > state.expiresAfterRound then monster.statuses[id] = nil end
                else remaining = true end
            end
        end
    end
    self.hasExtendedBurn = remaining
    for _, tick in ipairs(pending) do self:applyBurnTick(tick) end
end

--- 技能的条件 buff 按事件类型建索引（首次访问时构建，挂在只读的 skill 表上）。
--- 多目标命中时 conditionEvent 会以每目标×每事件被调用，绝大多数调用没有匹配 buff，
--- 索引让无匹配路径直接返回，免去 buff 查表、skillConditionEvent 和临时表分配。
local function conditionBuffsForEvent(data, skill, eventType)
    local index = skill._condByEvent
    if not index then
        index = {}
        for _, entry in ipairs({ { skill.buff1Id, skill.buff1Value }, { skill.buff2Id, skill.buff2Value } }) do
            local id, value = entry[1], entry[2]
            local buff = id and data.cfg.buffs[id]
            if buff and value then
                local et = data.skillConditionEvent(id, buff)
                if et then
                    local list = index[et]
                    if not list then list = {}; index[et] = list end
                    list[#list + 1] = { id = id, buff = buff, value = value }
                end
            end
        end
        skill._condByEvent = index
    end
    return index[eventType]
end

-- 技能条件增益只读 Buff/Skill 的可执行字段；一个 ID 一份冷却、计数与待兑现状态。
function Battle:conditionEvent(skill, eventType, ctx)
    if not skill then return end
    local entries = conditionBuffsForEvent(self.data, skill, eventType)
    if not entries then return end
    ctx = ctx or {}
    self.conditionState = self.conditionState or {}
    for _, entry in ipairs(entries) do
        local id, buff, value = entry.id, entry.buff, entry.value
        do
            local state = self.conditionState[id] or {}
            local ready = (self.round or 0) >= (state.readyRound or 0)
            -- 条件顺序按成本升序：ctx 字段最便宜，investMinRate 需要遍历属性点分配，
            -- 最后才取玩家血量；全部短路后才调用 hasMonsterStatus。
            local valid = ready
                and ((buff.minTargets or 0) == 0 or (ctx.hitTargets or 0) >= buff.minTargets)
                and ((buff.targetTypeId or 0) == 0 or (ctx.target and ctx.target.tier == "boss"))
                and ((buff.triggerControlBuffId or 0) == 0 or ctx.controlBuffId == buff.triggerControlBuffId)
            local investMin = buff.investMinRate or 0
            if valid and investMin > 0 then
                local alloc = self.run.alloc or {}
                local total = 0
                for _, points in pairs(alloc) do total = total + math.max(0, points or 0) end
                local invested = (buff.investAttr1 and alloc[buff.investAttr1] or 0)
                    + (buff.investAttr2 and alloc[buff.investAttr2] or 0)
                valid = total > 0 and invested / total >= investMin / 10000
            end
            if valid and (buff.selfHpMaxRate or 0) > 0 then
                local hpRate = self.player and self.player.hp / self.player.maxHp or 1
                valid = hpRate <= buff.selfHpMaxRate / 10000
            end
            if valid and (buff.targetStatusId or 0) > 0 then
                valid = self:hasMonsterStatus(ctx.target, buff.targetStatusId)
            end
            if valid then
                local window = buff.countWindow or 0
                if window == 2 and state.countRound ~= self.round then state.count = 0 end
                if window == 3 and state.lastEventRound
                    and self.round > state.lastEventRound + 1 then state.count = 0 end
                if window == 4 then
                    local generation = ctx.shieldGeneration
                    if generation and state.shieldGeneration == generation then
                        valid = false
                    elseif generation then
                        state.shieldGeneration = generation
                    end
                end
                if valid then
                    state.countRound = self.round
                    state.count = (state.count or 0) + 1
                    state.lastEventRound = self.round
                    if state.count >= (buff.eventCount or 1) then
                        state.count = 0
                        state.readyRound = (self.round or 0) + (buff.internalCooldownRounds or 0)
                        state.value = value
                        if buff.effectScope == 0 then
                            state.activeUntil = (self.round or 0) + math.max(1, buff.param2 or 1) - 1
                            if buff.syncCurrentHp == 1 and buff.attrId == "hp" then
                                local oldMax = self.player.maxHp
                                self:syncPlayerMaxHp(self:playerStats())
                                local gain = math.max(0, self.player.maxHp - oldMax)
                                self.player.hp = math.min(self.player.maxHp, self.player.hp + gain)
                            end
                        else
                            state.pending = true
                            state.pendingSkillId = buff.effectScope == 2 and skill.id or nil
                            state.pendingUntil = (buff.param2 or 0) > 0
                                and ((self.round or 0) + buff.param2 - 1) or nil
                        end
                        self.conditionState[id] = state
                        self:emit("onConditionBuff", id, skill, value)
                        if buff.effectType == "damage_to_shield" and ctx.damage then
                            self:addShield(math.floor(ctx.damage * value / 10000))
                        end
                    else
                        self.conditionState[id] = state
                    end
                end
            end
        end
    end
end

-- 监听玩家侧事件的条件 Buff 属于已装备技能；事件由 Battle 统一广播，Buff 自己仍按技能品质门槛决定是否生效。
function Battle:conditionEventForEquipped(eventType, ctx)
    self:syncUnlockedSkillStates()
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        if sid and sid ~= "" and self.data.isSlotUnlocked(self.run, slot) then
            local skill = self:skill(sid)
            if skill then self:conditionEvent(skill, eventType, ctx) end
        end
    end
end

function Battle:resolveBurnDeathSplash(monster)
    if self.processingBurnDeathSplash or not monster then return end
    local burnId = self:statusBuffId("burn")
    local burn = burnId and monster.statuses and monster.statuses[burnId]
    local remainingRounds = burn and math.max(0, burn.expiresAfterRound - (self.round or 0)) or 0
    if not burn or remainingRounds <= 0 or (burn.value or 0) <= 0 then return end
    self:syncUnlockedSkillStates()
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        local skill = sid and self:skill(sid)
        local hasSplash = false
        for _, effect in ipairs(skill and skill.effects or {}) do
            if effect.burnKillSplash then hasSplash = true break end
        end
        if hasSplash and self.data.isSlotUnlocked(self.run, slot)
            and self:claimMonsterQualityUse(monster,
                "burnKillSplash:" .. skill.id .. ":" .. tostring(self.round or 0)) then
            local target
            for _, candidate in ipairs(self.monsters or {}) do
                if candidate.alive and candidate ~= monster
                    and (not target or candidate.hp / candidate.maxHp < target.hp / target.maxHp) then
                    target = candidate
                end
            end
            if target then
                local damage = math.floor(burn.value * remainingRounds)
                self.processingBurnDeathSplash = true
                local previousSlot, previousSkill = self.gemSourceSlot, self.gemSourceSkill
                self.gemSourceSlot, self.gemSourceSkill = slot, skill
                self:applyDamage(target, damage, skill.name .. "·灼烧溅射", true)
                self.gemSourceSlot, self.gemSourceSkill = previousSlot, previousSkill
                self.processingBurnDeathSplash = false
                self:emit("onBattleEvent", "burn_death_splash", {
                    source = monster, target = target, damage = damage, sourceSkill = skill,
                })
            end
        end
    end
end

---@param effectType string
---@param skillId string?
---@return number
---@return integer[]
function Battle:consumeCondition(effectType, skillId)
    local total = 0
    local controls = {}
    for id, state in pairs(self.conditionState or {}) do
        local buff = self.data.cfg.buffs[id]
        if state.pending and buff and buff.effectType == effectType
            and (not state.pendingSkillId or state.pendingSkillId == skillId)
            and (not state.pendingUntil or (self.round or 0) <= state.pendingUntil) then
            total = total + state.value / (buff.unit == 1 and 10000 or 1)
            state.pending = false
            if (buff.controlTypeId or 0) > 0 then controls[#controls + 1] = buff.controlTypeId end
            self:emit("onConditionConsumed", id, skillId, state.value)
        end
    end
    return total, controls
end

function Battle:addShield(amount, cap)
    amount = math.max(0, math.floor(amount * (1 + self:consumeCondition("shield_power_amp"))))
    if cap then amount = math.min(amount, cap) end
    self.player.shield = (self.player.shield or 0) + amount
    if amount > 0 then
        self.player.shieldGeneration = (self.player.shieldGeneration or 0) + 1
        self:emit("onShield", amount)
        self:emit("onBattleEvent", "shield_gained", {amount = amount, generation = self.player.shieldGeneration})
    end
    return amount
end

-- 即时制主线的玄冰盾独立记录，重复施放取余额与新盾较大值并刷新时间。
function Battle:refreshIceShield(amount, skill, duration, isRecast)
    local p=self.player
    -- 施法与回合推进可能发生在同一帧，不能把已经到期的余额续期。
    self:expirePlayerShield()
    amount=math.max(0,math.floor(amount*(1+self:consumeCondition('shield_power_amp'))))
    local previous=p.iceShield
    local old=previous and previous.amount or 0
    local selected=math.max(old,amount)
    if selected<=0 then return 0 end
    local ice={amount=selected,sourceSkill=skill,
        originalAmount=(previous and old>=amount) and previous.originalAmount or amount,
        recastUsed=isRecast==true,controlBlocked=false}
    duration=math.max(1,duration or 1)
    ice.durationRounds=duration
    ice.expiresAfterRound=(self.round or 0)+duration-1
    local seconds=self.data.EquipmentRoundSeconds and self.data.EquipmentRoundSeconds(self.run)
    local effects=seconds and self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    if effects and (effects.shieldDuration or 0)>0 then
        ice.bonusExpiresAt=(ice.expiresAfterRound+1)*seconds+duration*seconds*effects.shieldDuration/10000
    end
    p.shieldGeneration=(p.shieldGeneration or 0)+1
    ice.generation=p.shieldGeneration
    p.iceShield=ice
    local gained=selected-old
    if gained>0 then
        self:emit('onShield',gained)
        self:emit('onBattleEvent','shield_gained',{amount=gained,generation=ice.generation})
    end
    return selected
end

-- 宝石触发状态按技能槽分别维护，同一槽的额外追击不再次触发宝石。
function Battle:gemStateFor(slot)
    self.gemState = self.gemState or {}
    self.gemState[slot] = self.gemState[slot] or {}
    return self.gemState[slot]
end

function Battle:gemSkillKill(slot, skill, eventName)
    local power = self.data.gemBonus(self.run, slot, "shisheng")
    if power <= 0 or not self.player or self.player.hp <= 0 then return end
    local state, round = self:gemStateFor(slot), self.round or 0
    if round < (state.healReadyRound or 0) then return end
    state.healReadyRound = round + self.data.cfg.skillRules.gemSupport.healCooldown
    self:healPlayer(self.player.maxHp * power, skill, eventName or "gem_kill_heal")
end

function Battle:gemOnReactiveSkill(slot, skill)
    if not skill.trigger or skill.trigger.type ~= "on_hit_taken" then return end
    self:gemAdvanceGuard(slot, skill)
end

function Battle:gemAdvanceGuard(slot, skill)
    local power = self.data.gemBonus(self.run, slot, "shouhu")
    if power <= 0 then return end
    local state = self:gemStateFor(slot)
    state.guardCount = (state.guardCount or 0) + 1
    if state.guardCount < self.data.cfg.skillRules.gemSupport.guardCount then return end
    state.guardCount = 0
    local amount = math.floor(self.player.maxHp * power)
    if amount <= 0 then return end
    self.player.gemShields = self.player.gemShields or {}
    table.insert(self.player.gemShields, {amount = amount,
        expiresAfterRound = (self.round or 0) + self.data.cfg.skillRules.gemSupport.guardDuration - 1})
    self:emit("onShield", amount)
    self:emit("onBattleEvent", "gem_shield_gained", {slot = slot, amount = amount})
end

function Battle:refreshGemArmor(monster)
    local total = 0
    for slot, entry in pairs(monster.gemArmor or {}) do
        if (self.round or 0) > entry.expiresAfterRound then monster.gemArmor[slot] = nil
        else total = total + entry.value end
    end
    monster.armorBreak = math.max(monster.armorBreak or 0, math.min(1, total))
end

function Battle:gemApplyArmor(slot, monster)
    local state, round = self:gemStateFor(slot), self.round or 0
    local armor = self.data.gemBonus(self.run, slot, "pojia")
    if armor > 0 and monster and monster.alive and state.armorRound ~= round then
        state.armorRound = round
        monster.gemArmor = monster.gemArmor or {}
        monster.gemArmor[slot] = {value = armor, expiresAfterRound = round + self.data.cfg.skillRules.gemSupport.armorDuration - 1}
        self:refreshGemArmor(monster)
        self:emit("onBattleEvent", "gem_armor_break", {slot = slot, target = monster, value = armor})
        return true
    end
    return false
end

function Battle:gemFollowup(slot, skill, monster, kind, power, stats)
    if power <= 0 or not monster or not monster.alive then return end
    local previousSlot, previousSkill = self.gemSourceSlot, self.gemSourceSkill
    self.gemSourceSlot, self.gemSourceSkill = slot, skill
    local hit = self:resolveHit(stats or self:playerStats(), monster, self.layer, {atk = power},
        {trueHit = true, canCrit = false}, self.rng, true)
    self:applyDamage(monster, hit.dmg, skill.name .. "·宝石追击", true)
    self.gemSourceSlot, self.gemSourceSkill = previousSlot, previousSkill
    self:emit("onBattleEvent", kind, {slot = slot, target = monster, damage = hit.dmg})
end

function Battle:gemSkillHit(slot, skill, monster, critical, stats)
    local state, round = self:gemStateFor(slot), self.round or 0
    self:gemApplyArmor(slot, monster)
    local chain = self.data.gemBonus(self.run, slot, "lianzhan")
    local need = self.data.cfg.skillRules.gemSupport.chainCount
    if chain > 0 then state.hitCount = math.min(need, (state.hitCount or 0) + 1) end
    local star = self.data.gemBonus(self.run, slot, "zhuixing")
    if critical and star > 0 and monster.alive and state.starRound ~= round then
        state.starRound = round
        self:gemFollowup(slot, skill, monster, "gem_critical_followup", star, stats)
    end
    if chain > 0 and state.hitCount >= need and monster.alive and state.chainRound ~= round then
        state.hitCount, state.chainRound = 0, round
        self:gemFollowup(slot, skill, monster, "gem_hit_followup", chain, stats)
    end
end

function Battle:gemUtilityStar(slot, skill, target)
    local power = self.data.gemBonus(self.run, slot, "zhuixing")
    local state, round = self:gemStateFor(slot), self.round or 0
    if power <= 0 or not target or not target.alive or state.starRound == round then return end
    local stats = self:playerStats()
    if self.gemProcRng:float() < self.data.critRate(stats.crit or 0,stats.equipmentRatings and stats.equipmentRatings.crit) then
        state.starRound = round
        self:gemFollowup(slot, skill, target, "gem_critical_followup", power, stats)
    end
end

function Battle:gemOnSupportResolved(slot, skill, succeeded)
    if not succeeded then return end
    local role = self.data.skillGemRole(skill)
    if role ~= "passive" and role ~= "reactive" then self:gemAdvanceGuard(slot, skill) end
    if role ~= "heal" then return end
    local state, round = self:gemStateFor(slot), self.round or 0
    if self.data.gemBonus(self.run, slot, "pojia") > 0 then state.supportArmorReady = true end
    local target = self:pickTargets("current")[1]
    self:gemUtilityStar(slot, skill, target)
    local chain = self.data.gemBonus(self.run, slot, "lianzhan")
    if chain > 0 then
        local need = self.data.cfg.skillRules.gemSupport.chainCount
        state.hitCount = math.min(need, (state.hitCount or 0) + 1)
        if state.hitCount >= need and target and target.alive and state.chainRound ~= round then
            state.hitCount, state.chainRound = 0, round
            self:gemFollowup(slot, skill, target, "gem_hit_followup", chain)
        end
    end
    if self.player.hp < self.player.maxHp then self:gemSkillKill(slot, skill, "gem_support_heal") end
end

function Battle:gemSupportMultiplier(slot, skill)
    local role = self.data.skillGemRole(skill)
    if role ~= "heal" and role ~= "shield" then return 1 end
    for _, monster in ipairs(self.monsters or {}) do
        if monster.alive and (monster.tier == "strong" or monster.tier == "elite" or monster.tier == "boss") then
            return 1 + self.data.gemBonus(self.run, slot, "lieshou")
        end
    end
    return 1
end

function Battle:gemOnBasicHit(target, critical, stats)
    for slot = 1, self.data.skillSlotCount() do
        local skill = self:skill(self.run.equip[slot])
        if skill and self.data.isSlotUnlocked(self.run, slot) then
            if skill.passive then
                self:gemSkillHit(slot, skill, target, critical, stats)
            elseif self:gemStateFor(slot).supportArmorReady and self:gemApplyArmor(slot, target) then
                self:gemStateFor(slot).supportArmorReady = nil
            end
        end
    end
end

function Battle:gemOnPlayerKill()
    for slot = 1, self.data.skillSlotCount() do
        local skill = self:skill(self.run.equip[slot])
        if skill and skill.passive and self.data.isSlotUnlocked(self.run, slot) then self:gemSkillKill(slot, skill) end
    end
end

function Battle:gemPassiveHunterBonus(target)
    if target.tier ~= "strong" and target.tier ~= "elite" and target.tier ~= "boss" then return 0 end
    local total = 0
    for slot = 1, self.data.skillSlotCount() do
        local skill = self:skill(self.run.equip[slot])
        if skill and skill.passive and self.data.isSlotUnlocked(self.run, slot) then
            total = total + self.data.gemBonus(self.run, slot, "lieshou")
        end
    end
    return total
end

function Battle:gemOnShieldAbsorbed(skill, target)
    if not skill or self.data.skillGemRole(skill) ~= "shield" then return end
    for slot = 1, self.data.skillSlotCount() do
        if self.run.equip[slot] == skill.id and self.data.isSlotUnlocked(self.run, slot) then
            self:gemApplyArmor(slot, target)
            self:gemUtilityStar(slot, skill, target)
            return
        end
    end
end

function Battle:claimQualityUse(skillId, key, window)
    self.qualityEffectState = self.qualityEffectState or {}
    local bySkill = self.qualityEffectState[skillId] or {}
    self.qualityEffectState[skillId] = bySkill
    local state = bySkill[key] or {}
    bySkill[key] = state
    local current = window == "round" and (self.round or 0) or (self.wave or 0)
    if state.lastWindow == current then return false end
    state.lastWindow = current
    return true
end

function Battle:activeSkillBonds()
    -- 每次施法会被调用 15+ 次；web/手机的 Lua 无 JIT，全量重算（槽位扫描+品质 string.match）
    -- 会放大成可感卡顿。按输入签名缓存：装备、解锁层、进化快照、宠物任一变化即自动重算。
    local run = self.run
    local sig = tostring(self.evolutionSnapshot) .. "|" .. tostring(run.bestLayer or 0) .. "|" .. tostring(self.petId)
    for slot = 1, self.data.skillSlotCount() do sig = sig .. "|" .. (self.run.equip[slot] or "") end
    if self.skillBondsCacheSig == sig then return self.skillBondsCache end
    local equipped, duplicateFamily = {}, {}
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        local skill = sid and sid ~= "" and self:skill(sid)
        if skill and skill.familyId and self.data.isSlotUnlocked(run, slot) then
            if equipped[skill.familyId] then duplicateFamily[skill.familyId] = true
            else equipped[skill.familyId] = skill end
        end
    end
    local active = {}
    for bondId, def in pairs(self.data.cfg.skillBonds or {}) do
        local a, b = equipped[def.memberAId], equipped[def.memberBId]
        local aq = a and tonumber(string.match(a.quality or "", "q(%d+)")) or 0
        local bq = b and tonumber(string.match(b.quality or "", "q(%d+)")) or 0
        local minimum = tonumber(string.match(def.minQuality or "", "q(%d+)")) or math.huge
        if a and b and not duplicateFamily[def.memberAId] and not duplicateFamily[def.memberBId]
            and aq >= minimum and bq >= minimum then
            local lower = aq <= bq and a or b
            if lower.bondValue then
                active[#active + 1] = {id = bondId, def = def, a = a, b = b,
                    strength = lower.bondValue / (def.unit == 0 and 1 or 10000),
                    familyA = def.memberAId, familyB = def.memberBId}
            end
        end
    end
    self.skillBondsCacheSig = sig
    self.skillBondsCache = active
    return active
end

function Battle:bondState(bondId)
    self.skillBondState = self.skillBondState or {}
    local state = self.skillBondState[bondId] or {}
    self.skillBondState[bondId] = state
    return state
end

function Battle:skillBondDamageBonus(skill, target, effect)
    local multiplier, extra, consumeMark, consumeHeal = 1, 0, false, nil
    if not skill or not target then return multiplier, extra, consumeMark, consumeHeal end
    for _, bond in ipairs(self:activeSkillBonds()) do
        for _, rule in ipairs(bond.def.runtimeEffects or {}) do
            if rule.event == "skill_hit" then
                if rule.type == "marked_target_damage" and target.statuses and target.statuses[rule.statusId]
                    and ((skill.familyId == bond.familyA and target.statuses[rule.statusId].sourceFamilyId == bond.familyB)
                        or (skill.familyId == bond.familyB and target.statuses[rule.statusId].sourceFamilyId == bond.familyA))
                    and self:claimMonsterQualityUse(target, "bond_mark_" .. bond.id .. "_" .. tostring(self.round or 0)) then
                    multiplier = multiplier * (1 + bond.strength)
                    consumeMark = rule.consume == true
                elseif rule.type == "cyclone_speed_and_basic_count" and skill.familyId == rule.memberFamily then
                    extra = extra + (self:playerStats().spd or 0) * ((effect and effect.power and effect.power.spd) or 0) * bond.strength
                elseif rule.type == "cross_member_max_hp_damage"
                    and (skill.familyId == bond.familyA or skill.familyId == bond.familyB) then
                    target.bondPairHits = target.bondPairHits or {}
                    local previous = target.bondPairHits[bond.id] or {}
                    local otherFamily = skill.familyId == bond.familyA and bond.familyB or bond.familyA
                    target.bondPairUsed = target.bondPairUsed or {}
                    if not target.bondPairUsed[bond.id] and previous[otherFamily]
                        and (self.round or 0) - previous[otherFamily] <= rule.windowRounds then
                        local rawExtra = (target.maxHp or 0) * bond.strength
                        if target.tier == "boss" then rawExtra = rawExtra * (rule.bossRate or 1) end
                        if rule.bossCapHpRate and target.tier == "boss" then
                            rawExtra = math.min(rawExtra, (target.maxHp or 0) * rule.bossCapHpRate)
                        end
                        extra = extra + math.floor(rawExtra)
                        target.bondPairUsed[bond.id] = true
                    end
                    previous[skill.familyId] = self.round or 0
                    target.bondPairHits[bond.id] = previous
                end
            elseif rule.type == "heal_to_next_hit" and skill.familyId == rule.targetFamily then
                local state = self:bondState(bond.id)
                if (state.healToNextHit or 0) > 0 then
                    extra = extra + state.healToNextHit
                    consumeHeal = state
                end
            end
        end
    end
    return multiplier, extra, consumeMark, consumeHeal
end

function Battle:applySkillBondPostHit(skill, target)
    if not skill or not target or not target.alive then return end
    for _, bond in ipairs(self:activeSkillBonds()) do
        for _, rule in ipairs(bond.def.runtimeEffects or {}) do
            if rule.type == "shadow_hit_armor_break" and skill.familyId == rule.memberFamily then
                self:applyMonsterStatus(target, self:statusBuffId("armor_break"), rule.duration, bond.strength)
            end
        end
    end
end

function Battle:recordSkillBondBasicAttack()
    for _, bond in ipairs(self:activeSkillBonds()) do
        for _, rule in ipairs(bond.def.runtimeEffects or {}) do
            if rule.event == "normal_attack" and rule.type == "charge_member_skill_damage" then
                local state = self:bondState(bond.id)
                state.basicCount = (state.basicCount or 0) + 1
                if state.basicCount >= rule.threshold then
                    state.basicCount = 0
                    state.memberSkillDamageReady = true
                end
            end
        end
    end
end

function Battle:consumeSkillBondCastBonus(skill)
    local rate = 0
    for _, bond in ipairs(self:activeSkillBonds()) do
        local state = self:bondState(bond.id)
        for _, rule in ipairs(bond.def.runtimeEffects or {}) do
            if rule.type == "charge_member_skill_damage" and state.memberSkillDamageReady
                and (skill.familyId == rule.memberFamilies[1] or skill.familyId == rule.memberFamilies[2]) then
                rate = rate + bond.strength
                state.memberSkillDamageReady = false
            end
        end
    end
    return rate
end

function Battle:recordSkillBondHit(skill, hitTargets)
    for _, bond in ipairs(self:activeSkillBonds()) do
        for _, rule in ipairs(bond.def.runtimeEffects or {}) do
            if rule.type == "cyclone_speed_and_basic_count" and skill.familyId == rule.memberFamily
                and hitTargets >= rule.minTargets then
                local state = self:bondState(bond.id)
                if state.basicCountGrantRound ~= self.round then
                    state.basicCountGrantRound = self.round
                    self.pendingBondBasicCount = true
                end
            end
        end
    end
end

--- 将最终生命同步到战斗实体：提高上限不赠送当前生命，降低上限时截断溢出生命。
---@param stats table|nil
function Battle:syncPlayerMaxHp(stats)
    if not self.player then return end
    local finalStats = stats or self:playerStats()
    local newMaxHp = math.max(1, math.floor(finalStats.hp))
    self.player.maxHp = newMaxHp
    self.player.hp = math.min(self.player.hp, newMaxHp)
    finalStats.maxHp = newMaxHp
end

-- ---------------------------------------------------------------------------
-- 波次类型随 Wave 配置，短层不会按全局波号错判精英或首领。
-- ---------------------------------------------------------------------------
function Battle:waveTypeOf(wave)
    local def = assert(self:waveDef(wave), "Layer 解析结果缺少 Wave 定义") --[[@as table<string, any>]]
    return assert(def.type, "Wave 缺少 waveType")
end

--- 当前层由 Layer 区间规则与指定层细调统一解析。
function Battle:theme()
    if self.heroGear and self.heroGear.plan then return self.heroGear.plan end
    return self.data.resolveLayer((self.run and self.run.mode) or "main", self.layer)
end

--- 本层第 n 波的波定义：解析后的 waveIds 引用共享 Wave 池。
function Battle:waveDef(theWave)
    local ids = self:theme().waveIds
    local wid = ids and ids[theWave]
    return wid and self.data.cfg.waves[wid] or nil
end

-- ---------------------------------------------------------------------------
-- 怪物生成（6.10 层成长 × 6.11 波成长 × 模板 × 阶级倍率 × 主题倍率）
-- ---------------------------------------------------------------------------
function Battle:usesMainlineMonsterRules()
    return self.run.mode == "main" or self.run.mode == "main_sim"
        or (self.run.mode == "trial" and self.data.cfg.trialBalance.inheritMainline == true)
end

function Battle:mainlineWaveReference(wave, tier)
    local layer = self.data.resolveLayer("main", self.layer, true)
    local reference = self.data.cfg.waves[layer.waveIds[wave]] --[[@as any]]
    if reference and reference.type == tier then return reference end
    for _, id in ipairs(layer.waveIds) do
        reference = self.data.cfg.waves[id]
        if reference.type == tier then return reference end
    end
    -- 主线新手层尚无精英/Boss时，仍保留极限该阶级的波次加成。
    return self:waveDef(wave)
end

function Battle:makeMonster(mid, wave, tier, slotIdx)
    local tmpl = self.data.monstersById[mid]
    local theme = self:theme()
    local mainline = self:usesMainlineMonsterRules()
    -- 极限保留原波次/出怪，只把血攻防基准改为最新主线层成长与强化。
    local statTheme = self.run.mode == "trial" and mainline and self.data.resolveLayer("main", self.layer, true) or theme
    -- 属性加成两处来源，乘算叠加：Wave.attrAdd（本波）× Layer.attrAdd（层间）
    -- 均为放大 10000 倍的整数增量（1000 = +10%，即 值/10000）
    local wv = self:waveDef(wave)
    local wadd = wv and wv.add or nil
    local statWave = self.run.mode == "trial" and mainline and self:mainlineWaveReference(wave, tier) or wv
    local statWadd = statWave and statWave.add or nil
    local ladd = statTheme.add or nil
    local baseStats = tmpl.stats
    if mainline then
        -- 主线各阶级共用统一基础模板；模板额外属性仍保留怪物表的个体差异。
        local shared = assert(self.g.mainlineMonsterBaseStats, "Config 缺少 mainlineMonsterBaseStats") --[[@as table<string, number>]]
        baseStats = {}
        for k, v in pairs(tmpl.stats) do baseStats[k] = v end
        for k, v in pairs(shared) do
            if self.run.mode ~= "trial" or k == "hp" or k == "atk" or k == "def" then baseStats[k] = v end
        end
    end
    local s = {}
    for k, base in pairs(baseStats) do
        local v = base
        local scaledStat = k == "hp" or k == "atk" or k == "def"
        local waveAdd, layerAdd = wadd, theme.add
        if scaledStat then waveAdd, layerAdd = statWadd, ladd end
        if waveAdd and waveAdd[k] then v = v * (1 + waveAdd[k] / 10000) end
        if layerAdd and layerAdd[k] then v = v * (1 + layerAdd[k] / 10000) end
        s[k] = math.max(0, math.floor(v + 0.5))
    end
    if mainline then
        -- 两种模式共用主线最终血攻防公式，极限在此之后追加独立倍率。
        local hpMultiplier = statTheme[tier .. "HpMultiplier"]
        if hpMultiplier then
            s.hp = math.max(1, math.floor(s.hp * hpMultiplier / 10000 + 0.5))
        end
        local defMultiplier = statTheme[tier .. "DefMultiplier"]
        if defMultiplier then
            s.def = math.max(0, math.floor(s.def * defMultiplier / 10000 + 0.5))
        end
        local atkMultiplier = statTheme[tier .. "AtkMultiplier"]
        if atkMultiplier then
            s.atk = math.max(0, math.floor(s.atk * atkMultiplier / 10000 + 0.5))
        end
        local multipliers, referenceAdds = self.data.MainlineMonsterTuning(self.layer, tier)
        if multipliers then
            for _, stat in ipairs({"hp", "atk", "def"}) do
                local reference = baseStats[stat] * (1 + ((referenceAdds or {})[stat] or 0) / 10000)
                    * (1 + ((ladd or {})[stat] or 0) / 10000)
                reference = math.floor(reference + 0.5)
                local suffix = stat:sub(1, 1):upper() .. stat:sub(2)
                reference = math.floor(reference * (statTheme[tier .. suffix .. "Multiplier"] or 10000) / 10000 + 0.5)
                s[stat] = math.max(s[stat], math.floor(reference * multipliers[stat] + 0.5))
            end
        end
    end
    if self.run.mode == "trial" and mainline then
        local multiplier = self.data.TrialMonsterMultiplier(self.layer)
        for _, stat in ipairs(self.data.cfg.trialBalance.multipliedStats) do
            s[stat] = math.floor(s[stat] * multiplier + 0.5)
        end
    end
    local growthStats = self.data.CandidateMonsterStats and self.data.CandidateMonsterStats(self.run, self.layer, tier)
    if growthStats then s.hp, s.atk, s.def = growthStats.hp, growthStats.atk, growthStats.def end
    return {
        tid = mid, name = tmpl.name, tier = tier, slot = slotIdx,
        ranged = tmpl.ranged or false,
        __isMonster = true, equipmentGrowthModel = growthStats ~= nil,
        hp = s.hp, maxHp = s.hp, atk = s.atk, def = s.def, spd = s.spd,
        crit = s.crit, acc = s.acc, evasion = s.evasion,
        effectHit = s.effectHit or 0, controlResist = s.controlResist or 0,
        lifesteal = s.lifesteal or 0, combo = s.combo or 0, counter = s.counter or 0,
        alive = true, hitFlash = 0,
        adv = 0,   -- 出手位移进度 0=原位 1=目标身前（由回合编排驱动，UI 读取映射坐标）
    }
end

--- 开始下一波：生成怪物并回调 UI
--- 每波开局把所有技能冷却清零，把每一波当作一次独立战斗。
--- 只重置 cdLeft，不动 on_attack_count / on_crit 等触发计数器——那些是「攒进度」，
--- 攒到一半跨波保留是合理的；冷却则是「还要等多久」，跨波顺延会让高波次明显吃亏。
function Battle:resetSkillCooldowns()
    for _, st in pairs(self.skillState or {}) do
        st.cdLeft = 0
    end
end

function Battle:startNextWave()
    -- 进化只在新波生效；当前波的技能快照、冷却与生命不受点击升级影响。
    self.evolutionSnapshot=Evolution.NewState(self.run.skillEvolution)
    self.skillTreeSnapshot=SkillTree.Snapshot(self.run.skillTree)
    self.evolvedSkills={}
    self.skillBondsCacheSig=nil   -- 进化快照重建，绑定缓存立即作废
    self:applyPassives()
    local theme = self:theme()
    -- 本层波数由统一层规则解析（界面「第 x/N 波」同源于此）。
    local waveCount = assert(theme.waveCount, "Layer 缺少实际波数")
    if self.wave >= waveCount then
        if self.heroGear then return end
        self:clearLayer()
        return
    end
    self.wave = self.wave + 1
    for _, state in pairs(self.gemState or {}) do state.hitCount = 0 end
    -- 新波次开局：冷却全部就绪（第一波也经此路径，因此不再有「开局预置一半冷却」）
    self:resetSkillCooldowns()
    -- waveRound 只供界面显示；round 保持整场逻辑计数，避免影响回合队列和技能时序。
    self.waveRound = 0
    self.waveStartedAt = self.time
    -- 回到旧层刷装备时不能覆盖最高层的波次纪录。
    local equipmentMode = self.data.UsesEquipmentProgression and self.data.UsesEquipmentProgression(self.run)
    if not equipmentMode then
        self.run.bestWave = self.wave
        if self.run.mode=='main' then self.data.main.bestWave=self.wave end
    elseif self.run.layer >= (self.run.bestLayer or 1) then
        self.run.bestWave = math.max(self.run.bestWave or 0,self.wave)
        self.data.main.bestWave = self.run.bestWave
    end
    local tier = self:waveTypeOf(self.wave)
    self.waveType = tier
    self.monsters = {}
    -- 本波出什么怪、各几只：完全由 Wave 表这一行的 mons 决定（确定性，不再随机抽）
    local wv = self:waveDef(self.wave)
    local slot = 0
    for _, m in ipairs((wv and wv.mons) or {}) do
        for _ = 1, m.count do
            slot = slot + 1
            assert(slot <= self.g.onScreenMax, "Wave 怪物数超过 Config.onScreenMax")
            table.insert(self.monsters, self:makeMonster(m.id, self.wave, tier, slot))
        end
    end
    if self.data.ConfigureWave then self.data.ConfigureWave(self,self.monsters) end
    self.state = "fighting"
    self.turnQueue = nil   -- 新波次 → 下一帧重建行动队列
    self:emit("onWave", self.wave, tier, self.monsters)
    self:emit("onLog", self.data.TXT("battle_log_wave", self.wave, self.data.waveTypeLabel(tier)))
end

-- ---------------------------------------------------------------------------
-- 伤害结算（设计文档 6.3 / 6.7 / 6.21）
-- ---------------------------------------------------------------------------
--- atkStats 攻击方最终属性，defStats 防守方最终属性，powerTable 技能威力表（nil=普攻）
function Battle:resolveHit(atkStats, defStats, defLayer, powerTable, opts, rng, attackerIsPlayer)
    opts = opts or {}
    local g = self.g
    -- 2/3 命中与闪避判定
    if not opts.trueHit then
        local hitRate = self.data.hitRate(defStats.evasion or 0, atkStats.acc or 0)
        if rng:float() >= hitRate then
            return { dodged = true }
        end
    end
    -- 5 原始伤害 / 技能威力（多属性系数线性组合）
    local raw = 0
    if powerTable then
        for attr, coef in pairs(powerTable) do
            if attr == "fixed" then
                raw = raw + coef
            elseif attr == "hp" then
                raw = raw + (atkStats.maxHp or atkStats.hp or 0) * coef
            else
                raw = raw + (atkStats[attr] or 0) * coef
            end
        end
    else
        raw = atkStats.atk * g.normalAtkCoef
    end
    local critRaw = 0
    if opts.critPower then
        for attr, coef in pairs(opts.critPower) do
            if attr == "fixed" then
                critRaw = critRaw + coef
            elseif attr == "hp" then
                critRaw = critRaw + (atkStats.maxHp or atkStats.hp or 0) * coef
            else
                critRaw = critRaw + (atkStats[attr] or 0) * coef
            end
        end
    end
    if opts.extra then raw = raw + opts.extra end
    -- 6 减伤
    local red = 0
    if not opts.trueDamage then
        local effectiveDef = (defStats.def or 0) * (1 - (defStats.armorBreak or 0))
        red = self.data.defReduction(effectiveDef, defLayer)
        red = math.min(red, g.dmgReductionCap)
    end
    -- 7 乘区（普攻与技能同区相加，独立乘区另乘）
    local dmg = raw * (1 - red) + (opts.trueExtra or 0)
    local equipment = attackerIsPlayer and self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    if equipment then
        dmg = dmg * (1 + (equipment.damage or 0)/10000)
        if not powerTable then
            dmg = dmg * (1 + (equipment.basicDamage or 0)/10000)
            if (equipment.basicDamageVsBurning or 0)>0 and self:hasMonsterStatus(defStats,self:statusBuffId('burn')) then
                dmg = dmg * (1 + equipment.basicDamageVsBurning/10000)
            end
        end
    end
    if attackerIsPlayer and self.dealtBonus then dmg = dmg * self.dealtBonus end
    if attackerIsPlayer and (self.missingHpAmp or 0) > 0 and self.player and self.player.maxHp > 0 then
        local missing = math.max(0, 1 - math.max(0, self.player.hp) / self.player.maxHp)
        local bonus = 0
        for _, source in ipairs(self.missingHpAmpSources or {}) do
            local value = missing * source.scale
            bonus = bonus + (source.cap and math.min(value, source.cap) or value)
        end
        if not self.missingHpAmpSources then bonus = missing * self.missingHpAmp end
        dmg = dmg * (1 + bonus)
    end
    if (not attackerIsPlayer) and not opts.petAttacker and not opts.petTarget and self.takenBonus then dmg = dmg * self.takenBonus end
    if opts.independent then dmg = dmg * opts.independent end
    -- 8/9 暴击
    local crit = false
    if opts.canCrit or critRaw > 0 then
        local rating=atkStats.equipmentRatings and atkStats.equipmentRatings.crit
        local cr = math.min(1, self.data.critRate(atkStats.crit or 0,rating) + (opts.critRateBonus or 0))
        if rng:float() < cr then
            crit = true
            local critMultiplier = g.critDmgBase + (self.critDmgBonus or 0) + (equipment and (equipment.critDamage or 0)/10000 or 0)
            if critRaw > 0 and raw > 0 then
                -- 混合伤害可指定仅部分属性参与暴击，其余伤害仍按普通伤害结算。
                dmg = dmg * (1 + math.min(1, critRaw / raw) * (critMultiplier - 1))
            else
                dmg = dmg * critMultiplier
            end
        end
    end
    dmg = math.max(g.minDamage, math.floor(dmg + 0))
    ---@type integer
    local finalDmg = dmg
    return { dmg = finalDmg, crit = crit,critMultiplier=crit and (g.critDmgBase+(self.critDmgBonus or 0)) or nil }
end

--- 把伤害打到一个单位（含护盾→生命→死亡→击杀奖励→掉落）
-- critical 只透传给受伤显示事件；伤害已由 resolveHit 结算完成。
function Battle:applyDamage(target, dmg, srcName, srcIsPlayer, srcMon, critical, context)
    if not target.alive and not target.__isPlayer then return end
    -- 上一批遗留的持续伤害和灵宠追击不能击杀尚未跑进战场的增援。
    if target.rt and target.rt.entering then return end
    local horse=self.heroGear and self.heroGear.horse
    if horse and dmg>0 and (srcIsPlayer or srcMon) then
        local ride=require("hero_trinket_battle")
        local at=math.floor(self.time*1000+.5)
        if not context or context.kind~="Mount" then
            dmg=math.floor(dmg*ride.factor(horse,srcIsPlayer,at)+.5)
            if srcIsPlayer then ride.record(horse,target,at,math.min(dmg,target.hp)) end
        end
        if dmg<=0 then return end
    end
    if target.__isPlayer then
        local mainline = self:usesMainlineMonsterRules()
        local balance = self.data.cfg.mainlineBalance
        local growth = mainline and srcMon and balance.outgoingDamageGrowthByTier[srcMon.tier]
        if srcMon and srcMon.equipmentGrowthModel then growth = nil end
        local outgoingRate = growth and math.min(growth.maxMultiplier,
            1 + math.max(0, self.layer - growth.baseLayer) / growth.layersPerUnit) or 1
        local lateBonus = growth and math.max(0, self.layer - growth.lateGrowthStartLayer)
            * growth.lateGrowthPerLayer or 0
        local finalRate = growth and math.min(growth.maxTotalMultiplier, outgoingRate + lateBonus) or 1
        dmg = math.max(0, math.floor(dmg * finalRate))
        if dmg > 0 then self:conditionEventForEquipped("damage_taken", {damage = dmg, target = srcMon}) end
        -- 宝石护盾独立于技能护盾，优先消耗且不会触发技能护盾的破盾效果。
        local gemShields = self.player.gemShields or {}
        for i = #gemShields, 1, -1 do
            local shield = gemShields[i]
            if (self.round or 0) > shield.expiresAfterRound then
                table.remove(gemShields, i)
            elseif dmg > 0 then
                local absorbed = math.min(dmg, shield.amount)
                shield.amount, dmg = shield.amount - absorbed, dmg - absorbed
                if shield.amount <= 0 then table.remove(gemShields, i) end
            end
        end
        if self.player.petShield then
            dmg=require("hero_health").takePetShield(self.player,self.time or 0,dmg)
        end
        -- 护盾
        local ice=self.player.iceShield
        local shieldBefore = (self.player.shield or 0)+(ice and ice.amount or 0)
        local shieldAbsorbed, shieldWasUp = 0, shieldBefore > 0
        if ice and ice.amount>0 and dmg>0 then
            local absorb=math.min(ice.amount,dmg)
            ice.amount=ice.amount-absorb
            dmg=dmg-absorb
            shieldAbsorbed=shieldAbsorbed+absorb
            local ctx={damage=absorb,target=srcMon,shieldGeneration=ice.generation}
            self:conditionEvent(ice.sourceSkill,'shield_hit',ctx)
            self:gemOnShieldAbsorbed(ice.sourceSkill, srcMon)
            local heal=self:shieldEffect(ice.sourceSkill,'absorbHealRate')
            if heal then
                if self.player.shieldRecoveryRound~=self.round then
                    self.player.shieldRecoveryRound,self.player.shieldRecoveryThisRound=self.round,0
                end
                local cap=math.floor(self.player.maxHp*(heal.absorbHealCapHpRate or 1))
                local planned=math.floor(absorb*heal.absorbHealRate)
                local allowed=math.min(planned,math.max(0,cap-(self.player.shieldRecoveryThisRound or 0)))
                local actual=self:healPlayer(allowed,ice.sourceSkill,'shield_absorb_heal')
                self.player.shieldRecoveryThisRound=(self.player.shieldRecoveryThisRound or 0)+actual
            end
            if ice.amount<=0 then
                self:conditionEvent(ice.sourceSkill,'shield_break',ctx)
                local recast=self:shieldEffect(ice.sourceSkill,'breakRecastRate')
                self.player.iceShield=nil
                if recast and not ice.recastUsed then
                    local amount=math.floor((ice.originalAmount or 0)*recast.breakRecastRate)
                    self:refreshIceShield(amount,ice.sourceSkill,recast.duration,true)
                    local renewed=self.player.iceShield
                    if renewed and dmg>0 then
                        local second=math.min(renewed.amount,dmg)
                        renewed.amount=renewed.amount-second
                        dmg=dmg-second
                        shieldAbsorbed=shieldAbsorbed+second
                        if second>0 then
                            local again={damage=second,target=srcMon,shieldGeneration=renewed.generation}
                            self:conditionEvent(renewed.sourceSkill,'shield_hit',again)
                            if renewed.amount<=0 then self:conditionEvent(renewed.sourceSkill,'shield_break',again) end
                        end
                        if renewed.amount<=0 then self.player.iceShield=nil end
                    end
                end
            end
        end
        if (self.player.shield or 0) > 0 then
            local absorb = math.min(self.player.shield, dmg)
            shieldAbsorbed = shieldAbsorbed + absorb
            self.player.shield = self.player.shield - absorb
            dmg = dmg - absorb
            local shieldSkill = self.player.shieldSourceSkill
            if absorb > 0 and shieldSkill then
                local ctx = {damage = absorb, target = srcMon, shieldGeneration = self.player.shieldGeneration}
                self:conditionEvent(shieldSkill, "shield_hit", ctx)
                self:gemOnShieldAbsorbed(shieldSkill, srcMon)
                local absorbHeal = self:shieldEffect(shieldSkill, "absorbHealRate")
                if absorbHeal then
                    if self.player.shieldRecoveryRound ~= self.round then
                        self.player.shieldRecoveryRound, self.player.shieldRecoveryThisRound = self.round, 0
                    end
                    local cap = math.floor(self.player.maxHp * (absorbHeal.absorbHealCapHpRate or 1))
                    local planned = math.floor(absorb * absorbHeal.absorbHealRate)
                    local allowed = math.min(planned, math.max(0, cap - (self.player.shieldRecoveryThisRound or 0)))
                    local actualHeal = self:healPlayer(allowed, shieldSkill, "shield_absorb_heal")
                    self.player.shieldRecoveryThisRound = (self.player.shieldRecoveryThisRound or 0) + actualHeal
                end
                if (self.player.shield or 0) <= 0 then self:conditionEvent(shieldSkill, "shield_break", ctx) end
                if (self.player.shield or 0) <= 0 then
                    local recast = self:shieldEffect(shieldSkill, "breakRecastRate")
                    if recast and not self.player.shieldRecastUsed then
                        self.player.shieldRecastUsed = true
                        local amount = math.floor((self.player.shieldOriginalAmount or 0) * recast.breakRecastRate)
                        self:addShield(amount)
                        if amount > 0 then
                            self.player.shieldSourceSkill = shieldSkill
                            self:setShieldDuration(recast.duration)
                        end
                    end
                end
                -- 盾破时立即生成的二次护盾同样承接本次攻击的剩余伤害。
                if (self.player.shield or 0) > 0 and dmg > 0 then
                    local secondAbsorb = math.min(self.player.shield, dmg)
                    shieldAbsorbed = shieldAbsorbed + secondAbsorb
                    self.player.shield = self.player.shield - secondAbsorb
                    dmg = dmg - secondAbsorb
                    if secondAbsorb > 0 then
                        local secondCtx = {damage = secondAbsorb, target = srcMon,
                            shieldGeneration = self.player.shieldGeneration}
                        self:conditionEvent(shieldSkill, "shield_hit", secondCtx)
                        if (self.player.shield or 0) <= 0 then self:conditionEvent(shieldSkill, "shield_break", secondCtx) end
                    end
                end
            end
        end
        if shieldAbsorbed > 0 and srcMon and srcMon.alive and not self.processingBondReflect then
            for _, bond in ipairs(self:activeSkillBonds()) do
                for _, rule in ipairs(bond.def.runtimeEffects or {}) do
                    if rule.type == "absorb_to_reflect" then
                        local state = self:bondState(bond.id)
                        if state.reflectRound ~= self.round then
                            state.reflectRound, state.reflectDamage = self.round, 0
                        end
                        local cap = math.floor((srcMon.maxHp or srcMon.hp or 0) * rule.perRoundCapHpRate)
                        local reflect = math.min(math.floor(shieldAbsorbed * bond.strength),
                            math.max(0, cap - (state.reflectDamage or 0)))
                        if reflect > 0 then
                            state.reflectDamage = (state.reflectDamage or 0) + reflect
                            self.processingBondReflect = true
                            self.processingDamageReflection = true
                            self:applyDamage(srcMon, reflect, bond.def.name, true)
                            self.processingDamageReflection = false
                            self.processingBondReflect = false
                            self:emit("onBattleEvent", "bond_absorb_reflect", {
                                bondId = bond.id, target = srcMon, damage = reflect, absorbed = shieldAbsorbed,
                            })
                        end
                    end
                end
            end
        end
        local art=self.heroGear and self.heroGear.art
        if art and art.spirit and art.spirit.season then dmg=require("hero_rift_battle").guard(self,art,dmg) end
        local incomingHpDamage = dmg
        local lethalSave = self.player.lethalSaveOnce
        if lethalSave and dmg >= self.player.hp and self.player.hp > 0 then
            dmg = math.max(0, self.player.hp - 1)
            self.player.lethalSaveOnce = nil
            self:emit("onBattleEvent", "lethal_save", {sourceSkill = lethalSave.sourceSkill, prevented = incomingHpDamage - dmg})
        end
        if self.towerFx and self.towerFx.rescue then dmg=self.towerFx.rescue(dmg) end
        self.player.hp = self.player.hp - dmg
        if art and art.spirit and dmg>0 then
            local panel=require("hero_spirit_battle").panel(self,art,require("hero_gear_battle").panel(self))
            require("hero_spirit_proc").loss(self,art,dmg,panel,require("hero_spirit_attacks").zone)
            if art.spirit.season then require("hero_rift_battle").loss(self,art,panel) end
        end
        local refund = self.player.healRefund
        if refund and refund.pending and (self.round or 0) <= refund.expiresRound then
            refund.pending = false
            local amount = math.floor(self:healingAmount(dmg * refund.rate))
            local beforeHeal = self.player.hp
            self.player.hp = math.min(self.player.maxHp, self.player.hp + amount)
            local healed = self.player.hp - beforeHeal
            if healed > 0 then
                self:emit("onPlayerHeal", healed)
                self:emit("onBattleEvent", "player_heal", {amount = healed, sourceSkill = refund.sourceSkill})
            end
            self.player.healRefund = nil
        elseif refund and (self.round or 0) > refund.expiresRound then
            self.player.healRefund = nil
        end
        self.player.hitFlash = self.g.hitFlashSec
        if self.realtimePosition then self.realtimePosition:knockback(target, dmg, context, srcMon) end
        self:emit("onPlayerHurt", math.floor(dmg), srcName, critical == true)
        if srcMon then
            srcMon.playerShieldAbsorbed = shieldAbsorbed
            srcMon.playerShieldWasUp = shieldWasUp
        end
        if shieldBefore > 0 and (self.player.shield or 0) <= 0
            and not (self.player.iceShield and self.player.iceShield.amount>0) then
            self:checkSkillTriggers("on_shield_break", srcMon)
        end
        self:afterPlayerHit(srcMon)
        -- 受击者当场判反击并直接攻击来袭者，不进入回合队列。
        if srcMon and not self.processingDamageReflection then self:tryCounter(self.player, srcMon) end
    else
        if srcIsPlayer and self.run and self.run.mode == "main" and self.data.AdBuffSeconds("damage") > 0 then
            dmg = math.floor(dmg * 1.5)
        end
        if target.campaign then dmg=require("hero_campaign_combat").limitDamage(target,dmg,self.time) end
        target.hp = target.hp - dmg
        target.hitFlash = self.g.hitFlashSec
        if self.realtimePosition then self.realtimePosition:knockback(target, dmg, context, srcMon) end
        self:emit("onDamage", target, math.floor(dmg), srcName, srcIsPlayer == true)
        self:emit("onMonsterHurt", target, math.floor(dmg), srcName, critical == true)
        if target.hp <= 0 then
            target.hp = 0
            target.alive = false
            if srcIsPlayer and self.heroGear then require("hero_skill_battle").onKill(self) end
            if srcIsPlayer and self.gemSourceSlot then self:gemSkillKill(self.gemSourceSlot, self.gemSourceSkill) end
            if srcIsPlayer then self:conditionEventForEquipped("player_kill", {target = target, damage = dmg}) end
            self:afterKill(target)
        elseif srcIsPlayer then
            self:checkBossHpTriggers()
        end
        -- 怪物也可按自身反击属性即时还击；死亡单位不反击。
        if srcIsPlayer and target.alive and not self.processingDamageReflection then self:tryCounter(target, self.player) end
    end
end

-- 反击是受击后的即时追加攻击。双方都读取各自的反击属性，且反击伤害不会递归触发反击。
function Battle:tryCounter(counterUnit, attacker)
    if self.countering or not counterUnit or not attacker or self.player.hp <= 0 then return end
    if attacker.__isPlayer then
        if attacker.hp <= 0 then return end
    elseif not attacker.alive then
        return
    end
    if counterUnit.__isPlayer then
        if counterUnit.hp <= 0 then return end
    elseif not counterUnit.alive then
        return
    end
    local counterStats = counterUnit.__isPlayer and self:playerStats() or {
        atk = counterUnit.atk, def = counterUnit.def, crit = counterUnit.crit,
        acc = counterUnit.acc, evasion = counterUnit.evasion,
        counter = counterUnit.counter or 0,
    }
    if self.rng:float() >= self.data.counterRate(counterStats.counter or counterUnit.counter or 0) then return end
    local attackerStats = attacker.__isPlayer and self:playerStats() or {
        atk = attacker.atk, def = attacker.def, crit = attacker.crit,
        acc = attacker.acc, evasion = attacker.evasion,
    }
    self.countering = true
    local heroCounter=attacker.__isPlayer and self.heroGear and self.heroGear.art
    local result = self:resolveHit(counterStats, attackerStats, self.layer, nil,
        { canCrit = true,trueHit=not not heroCounter }, self.rng, counterUnit.__isPlayer == true)
    if not result.dodged and (heroCounter or (attacker.__isPlayer and self.heroGear and attackerStats.heroPanel)) then
        result.dmg=require("hero_skill_battle").receive(self,counterUnit,result.dmg,result)
    end
    if result.dodged then
        self:emit("onUnitDodge", attacker)
    else
        if result.crit then self:emit("onCritical", counterUnit, attacker, result.dmg) end
        if attacker.__isPlayer then
            self:applyDamage({ __isPlayer = true }, result.dmg,
                counterUnit.name or self.data.TXT("attack_normal"), false, counterUnit.__isPlayer and nil or counterUnit, result.crit)
        else
            self:applyDamage(attacker, result.dmg, self.data.TXT("attack_normal"), true, nil, result.crit)
        end
        self:emit("onCounter", counterUnit, attacker, result.dmg)
        self:emit("onAttackImpact", counterUnit, attacker, result.crit)
        self:emit("onBattleEvent", "counter_hit", {attacker = counterUnit, target = attacker, damage = result.dmg})
    end
    self.countering = false
end

--- 击杀奖励：属性点 + 可能掉落（6.21 步骤 15）
function Battle:afterKill(mon)
    self:resolveBurnDeathSplash(mon)
    local run = self.run
    if self.heroGear then
        require("hero_gear_battle").kill(self,mon)
    elseif run.mode == "main" and self.data.main and self.data.main.tasks then
        self.data.RecordTaskKill(run)
    end
    if mon._crowdExtra then
        -- 扩编怪参与征战任务和击杀效果，资源仍沿用原编制。
        self:gemOnPlayerKill()
        self:emit('onKill',mon,0)
        self:checkSkillTriggers('on_kill',mon)
        local allDead=true
        for _,m in ipairs(self.monsters) do if m.alive then allDead=false;break end end
        if allDead then self.pendingWaveClear=true end
        return
    end
    if not self.heroGear and self.data.EquipmentKill then
        local beforeEquipment = self.events.onEquipmentDrop and self:playerStats()
        local equipmentDrop = self.data.EquipmentKill(run, mon, self.equipmentRng)
        if equipmentDrop and equipmentDrop.autoEquipped then
            self.evolvedSkills = {}
            self:applyPassives()
        end
        if equipmentDrop then
            local afterEquipment = equipmentDrop.autoEquipped and self:playerStats() or nil
            self:emit('onEquipmentDrop', equipmentDrop, mon, beforeEquipment, afterEquipment)
        end
    end
    local equipmentMode = self.data.UsesEquipmentProgression and self.data.UsesEquipmentProgression(run)
    local reward = equipmentMode and 0 or self.data.KillRewardAttrPoints(mon.tier)
    run.free = run.free + reward
    run.killRewardAttrPoints = (run.killRewardAttrPoints or 0) + reward
    run.kills = (run.kills or 0) + 1
    if self.petAttempt then
        Pets.RecordKill(self.petAttempt)
        if self.petRng:float() < Pets.config.essenceDropChance then
            local granted = {}
            self.data.grantItem(run, Pets.config.upgradeItemId, Pets.config.essencePerDrop, self.petRng, 0, granted)
            if #granted > 0 then
                if self.data.session.mode == "main" and self.data.session.run == run then self.data.RequestCombatSave(run) end
                self:emit("onPetEssence", granted[1].count)
            end
        end
    end
    if run.mode == "main" and self.data.session.mode == "main" and self.data.session.run == run and self.data.main and self.data.main.monsterAtlas
        and MonsterAtlas.Unlocked(self.data.main.bestLayer) then
        local entry, index, isNew = MonsterAtlas.Drop(self.data.main.monsterAtlas)
        if entry then self.data.RequestCombatSave(run) end
        if isNew then self:emit("onMonsterAtlasDrop", entry, index) end
    end
    local granted,firstUnlock
    if self.data.GrantBossSkillPoint then granted,firstUnlock=self.data.GrantBossSkillPoint(run,mon) end
    if granted then
        self:emit('onSkillPoint',1,mon,firstUnlock)
    end
    local session = self.data.session --[[@as {mode: string, run: table|nil, backgroundTrialRun: table|nil}]]
    local liveMain = run.mode == "main" and session.mode == "main" and session.run == run
    local liveTrial = run.mode == "trial" and (session.run == run or session.backgroundTrialRun == run)
    if (liveMain or liveTrial) and not mon.skillGemRewarded then
        mon.skillGemRewarded = true
        local dropped, gemIdOrReason = self.data.rollGemDrop(run, mon.tier, self.layer, self.gemRng)
        if dropped then
            if liveMain then self.data.RequestCombatSave(run) end
            self:emit("onGemDrop", gemIdOrReason, mon)
        elseif gemIdOrReason then
            self:emit("onGemDropFailed", gemIdOrReason)
        end
    end
    self:gemOnPlayerKill()
    self:emit("onKill", mon, reward)
    self:checkSkillTriggers("on_kill", mon)
    -- 最后一击触发的施法仍属于本波；等施法队列结算完再换波。
    local allDead = true
    for _, m in ipairs(self.monsters) do if m.alive then allDead = false break end end
    if allDead then self.pendingWaveClear = true end
end

function Battle:completeWaveClear()
    self.pendingWaveClear = nil
    self:emit("onWaveClear", self.wave)
    local theme = self:theme()
    local waveCount = assert(theme.waveCount, "Layer 缺少实际波数")
    -- 每波（含最终 Boss 波）清空后先结算该波配置的掉落箱。
    local wv = self:waveDef(self.wave)
    local monsterDrop = self.data.cfg.skillRules.monsterDrop --[[@as any]]
    if wv and wv.drop and (not monsterDrop or self.layer < monsterDrop.fromLayer) then self:rollDrop(wv.drop) end
    if self.wave >= waveCount then
        self:clearLayer()
    else
        self:waveBreak()
    end
end

function Battle:waveBreak()
    self.state = "break"
    self.breakTimer = self.g.waveBreakSec
    local p = self.player
    if p.hp > 0 then
        p.hp = math.min(p.maxHp, p.hp + math.floor(p.maxHp * self.g.waveHealPct))
    end
end

function Battle:rollDrop(boxId)
    if not boxId then return end
    local granted = self.data.rollDropBox(self.rng, self.run, boxId, 0, true)
    for _, g in ipairs(granted) do
        self:emit("onDrop", g.itemId, g.count, g.marqueeId)
        if g.marqueeId then self:emit("onMarquee", g.marqueeId, g.itemId, g.count) end
    end
end

function Battle:clearLayer()
    local run = self.run
    self:settlePetAttempt()
    self.state = "layerClear"
    run.layer = run.layer + 1
    -- 同一场战斗继续推图时，主题、波次和怪物成长必须跟随运行态层数。
    self.layer = run.layer
    if run.layer > run.bestLayer then
        run.bestLayer = run.layer
        if self.data.UsesEquipmentProgression and self.data.UsesEquipmentProgression(run) then run.bestWave = 0 end
    end
    if run.mode == "main" then
        self.data.main.curLayer = run.layer
        self.data.main.bestLayer = run.bestLayer
        if run.petState then Pets.ActivateByLayer(run.petState, run.bestLayer) end
        self.data.RequestCombatSave(run)
        self.data.UploadRank("main")   -- 主线推进 → 上传主线榜分数
    elseif run.mode == "trial" then
        -- 与主线统一：通关后按已到达的下一层记榜；新层尚未开战，波次记0。
        self.data.RecordTrialProgress(run, run.layer, 0)
    end
    if run.petState then self:beginPetAttempt(); self:applyPassives() end
    local p = self.player
    p.hp = math.min(p.maxHp, p.hp + math.floor(p.maxHp * self.g.layerHealPct))
    self:emit("onLayerClear", run.layer)
    self:emit("onLog", self.data.TXT("battle_log_clear", run.layer))
    self.breakTimer = self.g.layerBreakSec
end

function Battle:afterPlayerHit(srcMon)
    self.hitTaken = (self.hitTaken or 0) + 1
    if srcMon and self.player.hp > 0 then
        for slot = 1, self.data.skillSlotCount() do
            local skill = self:skill(self.run.equip[slot])
            if skill and skill.passive and self.data.isSlotUnlocked(self.run, slot) then self:gemAdvanceGuard(slot, skill) end
        end
    end
    self:checkSkillTriggers("on_hit_taken", srcMon)
    local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    if equipment and (equipment.thornsDamage or 0)>0 and srcMon and srcMon.alive and self.player.hp>0
        and not self.processingDamageReflection then
        local now = self.time or 0
        local cooldown = self.data.EquipmentThornsCooldown()
        if now >= (self.equipmentThornsNextTime or 0) then
            self.equipmentThornsNextTime = now + cooldown
            local result = self:resolveHit(self:playerStats(),srcMon,self.layer,
                {atk=equipment.thornsDamage/10000},{trueHit=true,canCrit=false},self.rng,true)
            self.processingDamageReflection = true
            local ok, err = pcall(self.applyDamage,self,srcMon,result.dmg,'装备·反伤',true)
            self.processingDamageReflection = false
            if not ok then error(err,0) end
            self:emit('onBattleEvent','equipment_thorns',{target=srcMon,damage=result.dmg})
        end
    end
    if self.player.hp <= 0 then
        self.player.hp = 0
        self:playerDead()
    end
end

function Battle:playerDead()
    if self.state == "dead" then return end
    self.state = "dead"
    if self.heroGear and self.heroGear.plan then
        self.heroGear.willRecover=require("hero_gear_battle").onDefeat(self)
    end
    if self.heroGear and self.heroGear.automatic then
        table.insert(self.heroGear.queue,{action="autoFail"})
        require("hero_gear_battle").flush(self)
    end
    local run = self.run
    self:settlePetAttempt()
    if run.petState and self.data.session.mode == "main" and self.data.session.run == run then self.data.RequestCombatSave(run) end
    if run.mode == "trial" then
        local t = self.data.trial
        t.runs = (t.runs or 0) + 1
        -- 通关时已记榜；死亡仍补记同层更高波次及对应战力。
        self.data.RecordTrialProgress(run, run.layer, self.wave)
    end
    self:emit("onPlayerDead", self.wave)
    self:emit("onLog", self.data.TXT("battle_log_dead"))
end

-- ---------------------------------------------------------------------------
-- 技能系统（组件化触发：效果类型 + 触发类型 + 目标选择，全部读配置）
-- ---------------------------------------------------------------------------
function Battle:applyPassives()
    self.playerBuff = {}
    self.critDmgBonus = 0
    self.missingHpAmp = 0
    self.missingHpAmpSources = {}
    local baseStats = self.data.computeFinals(self.run.alloc, nil)
    for _, sid in ipairs(self.run.equip) do
        if sid and sid ~= "" then
            local sk = self:skill(sid)
            if sk and sk.passive then
                for _, ef in ipairs(sk.effects) do
                    if ef.type == "buff_attr" and ef.permanent then
                        local amount = ef.power.fixed or 0
                        for source, coef in pairs(ef.power) do
                            if source ~= "fixed" then
                                amount = amount + (baseStats[source] or 0) * coef
                            end
                        end
                        self.playerBuff[ef.attr] = (self.playerBuff[ef.attr] or 0) + amount
                    elseif ef.type == "missing_hp_amp" and ef.permanent then
                        self.missingHpAmp = self.missingHpAmp + (ef.scale or 0)
                        self.missingHpAmpSources[#self.missingHpAmpSources + 1] = {
                            scale = ef.scale or 0, cap = self.data.skillMissingHpAmpCap(sk),
                        }
                    end
                end
            end
        end
    end
    self:syncPlayerMaxHp(self:playerStats())
end

-- 技能槽可能在一场连续模拟中途解锁；开战时锁定的槽位需在首次检查时补建状态。
function Battle:syncUnlockedSkillStates()
    self.skillState = self.skillState or {}
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        if sid and sid ~= "" and self.data.isSlotUnlocked(self.run, slot) and not self.skillState[slot] then
            local sk = self:skill(sid)
            if sk and sk.trigger and not sk.passive then
                -- cd 单位为回合（表内以 ×10000 整数存储）。
                -- 冷却由 startNextWave 每波清零，这里只建立槽位状态。
                local cd = math.floor((sk.trigger.cd or 0) / 10000)
                self.skillState[slot] = { cdLeft = 0, cdMax = cd }
            end
        end
    end
end

function Battle:hasFreeActiveSkillCast()
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        local source = sid and self:skill(sid)
        local state = source and self.qualityEffectState and self.qualityEffectState[source.id]
        if source and not source.passive and state and state.freeActiveReady then return true end
    end
    return false
end

function Battle:claimFreeActiveSkillCast(skill)
    if not skill or skill.passive then return false end
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        local source = sid and self:skill(sid)
        local hasRule = false
        for _, effect in ipairs(source and source.effects or {}) do
            if effect.freeNextActiveAfterConsecutiveKills then hasRule = true break end
        end
        local state = source and self.qualityEffectState and self.qualityEffectState[source.id]
        if hasRule and state and state.freeActiveReady then
            state.freeActiveReady = false
            return true
        end
    end
    return false
end

function Battle:applyFreeCastCooldown(slot, skillState)
    if self.freeActiveCastSlots and self.freeActiveCastSlots[slot] then
        skillState.cdLeft = 0
        self.freeActiveCastSlots[slot] = nil
    end
end

-- 等待每波首个完整回合结束；独立于冷却，免冷却效果也不跳过入波等待。
function Battle:skillWaveDelayLeft(skill)
    local delay = self.data.skillRule(skill).waveDelayRounds or 0
    return math.max(0, delay - math.max(0, (self.waveRound or 0) - 1))
end

-- 详情只读战斗上下文，显示当前目标的反伤封顶与本回合剩余额度。
function Battle:skillDescriptionContext(skill)
    local hasThorns = false
    for _, effect in ipairs(skill.effects or {}) do if effect.type == "thorns" then hasThorns = true; break end end
    if not hasThorns then return nil end
    local target
    for _, monster in ipairs(self.monsters or {}) do if monster.alive then target = monster; break end end
    local state = self.qualityEffectState and self.qualityEffectState[skill.id]
    local used = target and state and state.reflectRound == self.round and state.reflectDamageByTarget
        and state.reflectDamageByTarget[target] or 0
    return {stats = self:playerStats(), target = target, thornsDamageUsed = used}
end

function Battle:applyTreeBasicCritMark(target)
    if not target or not target.alive then return end
    local best,source=0,nil
    for slot=1,self.data.skillSlotCount() do
        local sid=self.run.equip[slot]
        if sid and sid~='' and self.data.isSlotUnlocked(self.run,slot) then
            local skill=self:skill(sid)
            if skill and skill.passive and (skill.treeBasicCritMark or 0)>best then
                best,source=skill.treeBasicCritMark,skill
            end
        end
    end
    if source then
        self:applyMonsterStatus(target,self:statusBuffId('crit_vulnerability'),1,best,
            {sourceSkillId=source.id,sourceFamilyId=source.familyId})
    end
end

-- 真实普攻命中计数，不把其他技能提供的额外触发计数当作一次命中。
function Battle:recordTreeBasicHit()
    local best,source=0,nil
    for slot=1,self.data.skillSlotCount() do
        local sid=self.run.equip[slot]
        if sid and sid~='' and self.data.isSlotUnlocked(self.run,slot) then
            local skill=self:skill(sid)
            if skill and skill.passive and (skill.treeBasicSpeedCharge or 0)>best then
                best,source=skill.treeBasicSpeedCharge,skill.id
            end
        end
    end
    if source~=self.treeBasicHitSource then self.treeBasicHitSource,self.treeBasicHitCount=source,0 end
    if not source then return end
    self.treeBasicHitCount=(self.treeBasicHitCount or 0)+1
    if self.treeBasicHitCount>=3 then
        self.treeBasicHitCount=0
        self.pendingBasicSpeedRate=(self.pendingBasicSpeedRate or 0)+best
    end
end

function Battle:checkSkillTriggers(triggerType, ctx)
    if triggerType=='on_basic_crit_extra' then self:applyTreeBasicCritMark(ctx) end
    if self.data.hasBuff(self.run, self.data.cfg.types.buff.silence)
        or (self.player.silenceExpiresAfterRound or 0) >= (self.round or 0) then return end
    self:syncUnlockedSkillStates()
    -- 同一时刻按槽位 1→6 顺序（未解锁槽位的残留装备不参与释放）
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        if sid and sid ~= "" and self.data.isSlotUnlocked(self.run, slot) then
            local sk = self:skill(sid)
            local tg = sk and sk.trigger
            if tg and tg.type == triggerType and not sk.passive then
                local st = self.skillState[slot]
                if triggerType == "cooldown" then
                    if st and self:skillWaveDelayLeft(sk) == 0 and (st.cdLeft <= 0 or self:hasFreeActiveSkillCast()) then
                        if self:castSkill(slot, sk) then
                            st.cdLeft = math.floor(assert(tg.cd, sk.id .. " 缺少 trigger_cd") / 10000); st.cdMax = st.cdLeft
                            self:applyFreeCastCooldown(slot, st)
                        end
                    end
                elseif triggerType == "on_attack_count" then
                    -- 每个技能独立计数：达到触发所需普攻次数即触发（本回合已放过技能则不消耗计数）
                    if st then
                        st.cnt = (st.cnt or 0) + 1
                        if st.cnt >= assert(tg.count, sk.id .. " 缺少 trigger_count") then
                            if sk.familyId == 2 then
                                -- 焚天诀是普攻命中后的追加攻击，不消耗角色的下一次行动。
                                local targets = self:pickTargets(sk.target)
                                if self.state == "fighting" and #targets > 0 then
                                    st.cnt = 0
                                    self:emit("onSkillCast", slot, sk)
                                    self:doCastEffects(slot, sk, nil, self.wave)
                                end
                            elseif self:castSkill(slot, sk) then
                                st.cnt = 0
                            end
                        end
                    end
                elseif triggerType == "on_hit_taken" then
                    local isThorns = false
                    for _, effect in ipairs(sk.effects or {}) do
                        if effect.type == "thorns" then isThorns = true break end
                    end
                    if isThorns and ctx and ctx.__isMonster then
                        -- 荆棘护体每次受击即时结算，不占用主动施法队列或本回合施法次数。
                        self:doCastEffects(slot, sk, ctx, self.wave)
                    elseif not isThorns and self.hitTaken and self.hitTaken >= assert(tg.count, sk.id .. " 缺少 trigger_count") then
                        if self:castSkill(slot, sk, ctx) then self.hitTaken = 0 end
                    end
                elseif triggerType == "on_kill" then
                    if st and (st.cdLeft <= 0 or self:hasFreeActiveSkillCast()) then
                        local hasTarget = false
                        for _, m in ipairs(self.monsters) do
                            if m.alive then hasTarget = true break end
                        end
                        local hasSelfEffect = false
                        for _, effect in ipairs(sk.effects or {}) do
                            if effect.type == "heal" or effect.type == "shield" then
                                hasSelfEffect = true break
                            end
                        end
                        if (hasTarget or hasSelfEffect) and self:castSkill(slot, sk, ctx) then
                            st.cdLeft = math.floor(assert(tg.cd, sk.id .. " 缺少 trigger_cd") / 10000); st.cdMax = st.cdLeft
                            self:applyFreeCastCooldown(slot, st)
                        end
                    end
                elseif triggerType == "on_basic_crit_extra" then
                    -- 普攻暴击时立即追加，不进入施法队列，不占用后续行动。
                    if self.state == "fighting" then
                        local targets = self:pickTargets(sk.target, ctx)
                        if #targets > 0 then
                            self:emit("onSkillCast", slot, sk)
                            self:doCastEffects(slot, sk, ctx, self.wave)
                        end
                    end
                elseif triggerType == "on_crit" or triggerType == "on_dodge" or triggerType == "on_shield_break" then
                    if st then
                        local need = st.nextTriggerCount or tg.count or 1
                        st.triggerCount = (st.triggerCount or 0) + 1
                        if st.triggerCount >= need then
                            if self:castSkill(slot, sk, ctx) then
                                st.triggerCount, st.nextTriggerCount = 0, nil
                            end
                        end
                    end
                end
            end
        end
    end
end

-- 血线替代不是击杀：不伪造击杀上下文，也不增加击杀计数或击杀专属奖励。
-- 冷却/沉默/同回合已释放时保留机会，条件恢复后再尝试；按首领和技能类别记一次。
function Battle:checkBossHpTriggers()
    if self.state ~= "fighting" or not self.player or self.player.hp <= 0 then return end
    if self.data.hasBuff(self.run, self.data.cfg.types.buff.silence)
        or (self.player.silenceExpiresAfterRound or 0) >= (self.round or 0) then return end
    local boss
    for _, monster in ipairs(self.monsters or {}) do
        if monster.alive then
            if boss or monster.tier ~= "boss" then return end
            boss = monster
        end
    end
    if not boss or boss.maxHp <= 0 then return end
    self:syncUnlockedSkillStates()
    for slot = 1, self.data.skillSlotCount() do
        local skill = self:skill(self.run.equip[slot])
        local rule = self.data.skillRule(skill).bossHpFallback
        local key = skill and (skill.familyId or skill.id)
        local used = boss.skillHpFallbackUsed and boss.skillHpFallbackUsed[key]
        local st = self.skillState[slot]
        if rule and skill.trigger and skill.trigger.type == "on_kill" and not skill.passive
            and self.data.isSlotUnlocked(self.run, slot) and not used
            and boss.hp / boss.maxHp <= rule.threshold
            and st and (st.cdLeft <= 0 or self:hasFreeActiveSkillCast()) then
            boss.skillHpFallbackUsed = boss.skillHpFallbackUsed or {}
            boss.skillHpFallbackUsed[key] = true
            if self:castSkill(slot, skill, nil, rule.effectRate) then
                st.cdLeft = math.floor(skill.trigger.cd / 10000)
                st.cdMax = st.cdLeft
                self:applyFreeCastCooldown(slot, st)
                self:emit("onBattleEvent", "boss_hp_fallback", {skillId = skill.id, target = boss, effectRate = rule.effectRate})
            else
                boss.skillHpFallbackUsed[key] = nil
            end
        end
    end
end

function Battle:checkHpTrigger(skipBossTriggers)
    self:syncUnlockedSkillStates()
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        if sid and sid ~= "" and self.data.isSlotUnlocked(self.run, slot) then
            local sk = self:skill(sid)
            local tg = sk and sk.trigger
            if tg and tg.type == "hp_below" then
                local st = self.skillState[slot]
                local threshold = assert(tg.threshold, sk.id .. " 缺少 trigger_thresh")
                if st and (st.cdLeft <= 0 or self:hasFreeActiveSkillCast())
                    and self.player.hp / self.player.maxHp < (threshold / 10000) then
                    if self:castSkill(slot, sk) then
                        st.cdLeft = math.floor(assert(tg.cd, sk.id .. " 缺少 trigger_cd") / 10000); st.cdMax = st.cdLeft
                        self:applyFreeCastCooldown(slot, st)
                    end
                end
            end
        end
    end
    if not skipBossTriggers then self:checkBossHpTriggers() end
end

-- 技能释放占用技能所在回合的玩家行动。
function Battle:skillActionRound()
    if self.action or self.pendingCast then return self.round or 0 end
    if self.turnQueue and self.turnIdx and self.turnIdx <= #self.turnQueue then
        return self.round or 0
    end
    return (self.round or 0) + 1
end

--- 选择目标列表
function Battle:pickTargets(tsel, ctx)
    if tsel == "all" then
        local r = {}
        for _, m in ipairs(self.monsters) do if m.alive then r[#r + 1] = m end end
        return r
    elseif tsel == "attacker" and ctx then
        return { ctx }
    else -- current / self
        for _, m in ipairs(self.monsters) do if m.alive then return { m } end end
        return {}
    end
end

function Battle:controlChance(stats, target, ef)
    local base = ef.baseChance or 0
    local effect = self.data.effectRate(stats.effectHit or 0)
    local resist = self.data.controlResistRate(target.controlResist or 0)
    return math.min(1, base + effect * (ef.effectScale or 0.65)) * (1 - resist)
end

function Battle:healFromDamage(damage, stats, fixedRate, sourceSkill, effect)
    local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
    local bloodBonus = sourceSkill and sourceSkill.familyId == 3 and equipment
        and (equipment.bloodLifesteal or 0) / 10000 or 0
    local treeBonus = effect and effect.treeLowHpLifesteal and self.player.maxHp > 0
        and self.player.hp / self.player.maxHp <= 0.5 and effect.treeLowHpLifesteal or 0
    local rating=stats.equipmentRatings and stats.equipmentRatings.lifesteal
    local rate = math.min(self.g.lifestealCap, (fixedRate or 0) + bloodBonus + treeBonus + self.data.lifestealRate(stats.lifesteal or 0,rating))
    if sourceSkill and sourceSkill.familyId == 3 and self.player.maxHp > 0
        and self.player.hp / self.player.maxHp <= .5 then
        for _, bond in ipairs(self:activeSkillBonds()) do
            for _, rule in ipairs(bond.def.runtimeEffects or {}) do
                if rule.type == "low_hp_heal_bonus" and rule.memberFamily == sourceSkill.familyId then
                    rate = math.min(self.g.lifestealCap, rate * (1 + bond.strength))
                end
            end
        end
    end
    local heal = math.floor(self:healingAmount(damage * rate))
    if self.abyss then heal=self:absorbHealing(heal) end
    if heal > 0 then
        local before = self.player.hp
        self.player.hp = math.min(self.player.maxHp, self.player.hp + heal)
        local actual = self.player.hp - before
        if actual > 0 then
            self:emit("onPlayerHeal", actual)
            self:emit("onBattleEvent", "player_heal", {amount = actual, sourceSkill = sourceSkill})
            if sourceSkill then self:conditionEvent(sourceSkill, "heal_success", {heal = actual, source = "lifesteal"}) end
        end
        if sourceSkill and heal > actual then
            local overflow = heal - actual
            self:emit("onBattleEvent", "heal_overflow", {amount = overflow, sourceSkill = sourceSkill})
            self:conditionEvent(sourceSkill, "heal_overflow", {heal = actual, overflow = overflow, source = "lifesteal"})
            if effect and effect.overhealToShield then
                local cap = math.floor(self.player.maxHp * (effect.shieldCapHpRate or 1))
                self:addShield(math.floor(overflow * effect.overhealToShield), math.max(0, cap - (self.player.shield or 0)))
            end
        end
    end
end

--- 释放技能。每个槽位同一回合最多触发一次；不同槽位可以依次进入施法队列。
--- 被动效果不走此入口，不受影响。
--- 施法演出统一排队：空闲立即开演；动作/其他施法进行中则暂存，
--- 待场上空闲后再播 skill 动画（命中关键帧结算，与普攻同一节奏）。
--- 返回 true=进入队列；false=该槽本回合已经触发过
function Battle:castSkill(slot, sk, ctx, effectRate)
    self.castedSlotsThisRound = self.castedSlotsThisRound or {}
    if self.realtimePosition then
        -- 即时制按冷却和事件触发，不被回合边界额外限速；同槽已在施法队列中则不重复入队。
        if self.pendingCast and self.pendingCast.slot == slot then return false end
        for _, pending in ipairs(self.castQueue or {}) do
            if pending.slot == slot then return false end
        end
    elseif self.castedSlotsThisRound[slot] then return false end
    self.castedSlotsThisRound[slot] = true
    local actionRound = self:skillActionRound()
    local playerAlreadyActed = (self.playerActionsTakenThisRound or 0) > 0
        or (self.action and self.action.who and self.action.who.__isPlayer)
    if playerAlreadyActed then actionRound = math.max(actionRound, (self.round or 0) + 1) end
    self.playerSkillActionRound = math.max(self.playerSkillActionRound or 0, actionRound)
    self.castQueue = self.castQueue or {}
    self.castQueue[#self.castQueue + 1] = { slot = slot, sk = sk, ctx = ctx,
        t = 0, dur = self.g.castFallbackSec, struck = false, wave = self.wave, effectRate = effectRate,
        deferUntilRound = playerAlreadyActed and actionRound or nil }
    if self:claimFreeActiveSkillCast(sk) then
        self.freeActiveCastSlots = self.freeActiveCastSlots or {}
        self.freeActiveCastSlots[slot] = true
    end
    if not self.action and not self.pendingCast and #self.castQueue == 1 then
        self:beginCast()
    end
    return true
end

function Battle:hasLivingEnemy()
    for _, monster in ipairs(self.monsters or {}) do if monster.alive then return true end end
    return false
end

function Battle:resolveWaveEndSelfCast(pc)
    for _, effect in ipairs(pc.sk.effects or {}) do
        if (effect.type == "heal" and self.player.hp < self.player.maxHp) or effect.type == "shield" then
            self:doCastEffects(pc.slot, pc.sk, pc.ctx, pc.wave, pc.effectRate)
            return
        end
    end
end

--- 从队列开始施法演出（播 skill 动画）
function Battle:beginCast()
    if not self.castQueue or #self.castQueue == 0 then return end
    local nextCast = self.castQueue[1]
    if nextCast.deferUntilRound and (self.round or 0) < nextCast.deferUntilRound then return end
    local pc = table.remove(self.castQueue, 1)
    if self.wave ~= pc.wave or self.state ~= "fighting" then
        if #self.castQueue > 0 then self:beginCast() end
        return
    end
    local targetGone = pc.sk.target == "attacker" and pc.ctx and pc.ctx.alive == false
    if not self:hasLivingEnemy() or targetGone then
        -- 波末只即时结算确有收益的治疗/护盾，不播放对空施法动作。
        self:resolveWaveEndSelfCast(pc)
        if targetGone then self:emit("onSkillCastSkipped", pc.sk, "target_dead") end
        if #self.castQueue > 0 then self:beginCast() end
        return
    end
    self.pendingCast = pc
    self:emit("onSkillCast", pc.slot, pc.sk)
    self:emit("onUnitCastStart", self.player)
end

--- 施法演出推进：命中关键帧结算，动画播完清队
function Battle:updateCast(dt)
    local pc = self.pendingCast
    local targetGone = pc.sk.target == "attacker" and pc.ctx and pc.ctx.alive == false
    if not pc.struck and (not self:hasLivingEnemy() or targetGone) then
        self.pendingCast = nil
        self:resolveWaveEndSelfCast(pc)
        self:emit("onUnitCastCancelled", self.player, pc.sk, targetGone and "target_dead" or "wave_end")
        self:beginCast()
        return
    end
    pc.t = pc.t + dt
    if not pc.struck and pc.t >= pc.dur * (pc.releasePct or self.g.battleHitFramePct) then
        pc.struck = true
        if not self.realtimePosition or not self.realtimePosition:launchSkillSwords(pc) then
            self:doCastEffects(pc.slot, pc.sk, pc.ctx, pc.wave, pc.effectRate)
        end
    end
    if pc.t >= pc.dur then
        self.pendingCast = nil
        if self.castQueue and #self.castQueue > 0 and self.state == "fighting" then
            self:beginCast()
        end
    end
end

--- 技能效果结算（换波后旧 cast 作废，避免误伤新波怪物）
function Battle:doCastEffects(slot, sk, ctx, wave, effectRate, forcedTargets, hitStream)
    if self.wave ~= wave then return end
    effectRate = effectRate or 1
    local previousGemSlot, previousGemSkill = self.gemSourceSlot, self.gemSourceSkill
    self.gemSourceSlot, self.gemSourceSkill = slot, sk
    local p = self.player
    local stats = self:playerStats()
    self:syncPlayerMaxHp(stats)
    self:gemOnReactiveSkill(slot, sk)
    self:conditionEvent(sk, "skill_cast")
    local qStateBySkill = self.qualityEffectState or {}
    local qState = qStateBySkill[sk.id] or {}
    self.qualityEffectState = qStateBySkill
    qStateBySkill[sk.id] = qState
    local nextCastPowerRate = qState.nextCastPowerRate or 0
    qState.nextCastPowerRate = nil
    local nextGodCritRate = sk.familyId == 14 and (qState.nextGodCritRate or 0) or 0
    if sk.familyId == 14 then qState.nextGodCritRate = nil end
    local bondCastDamageRate = self:consumeSkillBondCastBonus(sk)
    for _, effect in ipairs(sk.effects) do
        if effect.power and (effect.power.spd or 0) ~= 0 then
            self:conditionEventForEquipped("speed_skill_trigger", {sourceSkill = sk})
            break
        end
    end
    stats = self:playerStats()
    local skillHitCount = 0
    local utilitySucceeded = false
    for _, ef in ipairs(sk.effects) do
        if ef.type == "direct_damage" or ef.type == "lifesteal_damage" then
            local targets = forcedTargets or self:pickTargets(sk.target, ctx)
            local hits, hitEvents, damageAmp, ampConsumed = 0, {}, 0, false
            ---@type integer[]
            local extraControls = {}
            local function targetIterator()
                if not hitStream or hitStream.started then return ipairs(targets) end
                hitStream.started = true
                local index = 0
                return function()
                    local target = hitStream.pending
                    hitStream.pending = nil
                    if not target then
                        -- 挂起期间不能把技能宝石来源泄漏给其他战斗事件。
                        self.gemSourceSlot, self.gemSourceSkill = previousGemSlot, previousGemSkill
                        target = coroutine.yield()
                        self.gemSourceSlot, self.gemSourceSkill = slot, sk
                    end
                    if not target then return nil end
                    index = index + 1
                    targets[index] = target
                    return index, target
                end
            end
            for _, m in targetIterator() do
                local markSpec = ef.sameSkillMarkBonus
                local markState = markSpec and m.statuses and m.statuses[markSpec.buffId]
                local hasSameSkillMark = markState and self:hasMonsterStatus(m, markSpec.buffId)
                    and markState.sourceSkillId == sk.id and not markState.sameSkillBonusUsed
                local markBefore = ef.markedStatusId and self:hasMonsterStatus(m, ef.markedStatusId)
                local markExtra = 0
                local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
                local skillBonus = equipment and (sk.familyId == 1 and equipment.slashDamage
                    or sk.familyId == 2 and equipment.flameDamage or sk.familyId == 3 and equipment.bloodDamage
                    or sk.familyId == 8 and equipment.meteorDamage) or 0
                local multiplier = effectRate * (1 + (skillBonus or 0)/10000)
                if sk.treeShieldDamage and self:hasPlayerShield() then
                    multiplier=multiplier*(1+sk.treeShieldDamage)
                end
                if equipment and sk.familyId==1 and (equipment.slashBonusVsBurning or 0)>0
                    and self:hasMonsterStatus(m,self:statusBuffId('burn')) then
                    multiplier=multiplier*(1+equipment.slashBonusVsBurning/10000)
                end
                local executeHit = ef.targetHpBelow and m.maxHp > 0 and m.hp / m.maxHp <= ef.targetHpBelow
                if executeHit then
                    multiplier = multiplier * (ef.bonusMultiplier or 1)
                end
                local lowHpBonus = ef.playerHpBelowBonus
                if lowHpBonus and p.maxHp > 0 and p.hp / p.maxHp <= lowHpBonus.threshold then
                    multiplier = multiplier * (1 + lowHpBonus.rate)
                end
                local statusBonus = ef.targetStatusDamageBonus
                if statusBonus and self:hasMonsterStatus(m, statusBonus.buffId) then
                    multiplier = multiplier * (1 + statusBonus.rate)
                end
                if hasSameSkillMark then multiplier = multiplier * (1 + markSpec.rate) end
                if nextCastPowerRate > 0 then multiplier = multiplier * (1 + nextCastPowerRate) end
                if bondCastDamageRate > 0 then multiplier = multiplier * (1 + bondCastDamageRate) end
                local bondMultiplier, bondExtra, consumeBondMark, consumeBondHeal = self:skillBondDamageBonus(sk, m, ef)
                multiplier = multiplier * bondMultiplier
                markExtra = markExtra + bondExtra
                if ef.consecutiveTargetSpeedBonus
                    and qState.lastConsecutiveTarget == m then
                    for attr, coef in pairs(ef.consecutiveTargetSpeedBonus.power or {}) do
                        markExtra = markExtra + (stats[attr] or 0) * coef
                    end
                end
                local markDamage = ef.targetMarkExtraPower
                local targetMarkState = markDamage and m.statuses and m.statuses[markDamage.buffId]
                local markSourceSkill = targetMarkState and targetMarkState.sourceSkillId
                    and self:skill(targetMarkState.sourceSkillId)
                local mayUseMark = markSourceSkill and (markSourceSkill.id == sk.id
                    or hasSkillEffectFlag(markSourceSkill, "markConsumableByOtherExecuteSkills"))
                if markDamage and mayUseMark and self:hasMonsterStatus(m, markDamage.buffId) then
                    for attr, coef in pairs(markDamage.power or {}) do
                        markExtra = markExtra + (stats[attr] or 0) * coef
                    end
                else
                    markDamage = nil
                end
                local resolvePower, trueExtra = ef.power, 0
                if ef.trueHpDamage and ef.power and ef.power.hp then
                    resolvePower = {}
                    for attr, coef in pairs(ef.power) do
                        if attr == "hp" then trueExtra = trueExtra + (stats.maxHp or stats.hp or 0) * coef
                        else resolvePower[attr] = coef end
                    end
                end
                if ef.debuffedTargetMaxHpRate and self:hasMonsterStatus(m, 303) then
                    local extra = (m.maxHp or 0) * ef.debuffedTargetMaxHpRate
                    if m.tier == "boss" and ef.bossCapMaxHpRate then
                        extra = math.min(extra, (m.maxHp or 0) * ef.bossCapMaxHpRate)
                    end
                    trueExtra = trueExtra + math.floor(extra)
                end
                local res = self:resolveHit(stats, m, self.layer, resolvePower,
                    { canCrit = ef.canCrit, critPower = ef.critPower,
                      critRateBonus = nextGodCritRate + (sk.familyId == 8 and equipment and (equipment.meteorCritChance or 0)/10000 or 0),
                      trueDamage = ef.trueDamage, trueHit = ef.trueHit,
                      extra = markExtra,
                      trueExtra = trueExtra,
                      independent = multiplier }, self.rng, true)
                if not res.dodged then
                    if res.crit then
                        local vuln = m.statuses and m.statuses[308]
                        if vuln and self:hasMonsterStatus(m, 308) then
                            res.dmg = math.floor(res.dmg * (1 + (vuln.value or 0)))
                            m.statuses[308] = nil
                        end
                        if ef.ownCritReducesNextTriggerCount and self.skillState and self.skillState[slot] then
                            self.skillState[slot].nextTriggerCount = math.max(1,
                                (sk.trigger and sk.trigger.count or 1) - ef.ownCritReducesNextTriggerCount)
                        end
                        for _, bond in ipairs(self:activeSkillBonds()) do
                            for _, rule in ipairs(bond.def.runtimeEffects or {}) do
                                if rule.type == "meteor_crit_damage" and sk.familyId == rule.memberFamily then
                                    res.dmg = math.floor(res.dmg * (1 + bond.strength))
                                end
                            end
                        end
                        local extend = ef.extendTargetStatusOnCrit
                        if extend and self:hasMonsterStatus(m, extend.buffId)
                            and self:claimMonsterQualityUse(m, extend.onceKey) then
                            self:extendMonsterStatus(m, extend.buffId, extend.rounds)
                        end
                        self:conditionEventForEquipped("player_crit", {target = m, sourceSkill = sk})
                        self:emit("onBattleEvent", "skill_crit", {skillId = sk.id, target = m, damage = res.dmg})
                        local critAmp = self:consumeCondition("crit_damage_amp", sk.id)
                        if critAmp > 0 then
                            local baseCritMultiplier = self.g.critDmgBase + (self.critDmgBonus or 0)
                            res.dmg = math.floor(res.dmg * (baseCritMultiplier + critAmp) / baseCritMultiplier)
                        end
                    end
                    local extendConfuse = ef.extendConfuseOnHit
                    if extendConfuse and self:hasMonsterStatus(m, extendConfuse.buffId)
                        and (not extendConfuse.oncePerTarget
                            or self:claimMonsterQualityUse(m, "extend_confuse_once")) then
                        self:extendMonsterStatus(m, extendConfuse.buffId, extendConfuse.rounds)
                    end
                    if not ampConsumed then
                        damageAmp, extraControls = self:consumeCondition("damage_amp", sk.id)
                        ampConsumed = true
                    end
                    local baseDamage = res.dmg
                    local hunter = (m.tier == "elite" or m.tier == "strong" or m.tier == "boss")
                        and self.data.gemBonus(self.run, slot, "lieshou") or 0
                    res.dmg = math.max(1, math.floor(baseDamage * (1 + damageAmp) * (1 + hunter)))
                    self:emit("onSkillDamageResolved", sk.id, baseDamage, res.dmg, damageAmp)
                    hits = hits + 1
                    local wasAlive = m.alive
                    -- 技能暴击与普攻共用图片字反馈；数字仍由 onMonsterHurt 生成一次。
                    if res.crit then self:emit("onCritical", p, m, res.dmg) end
                    self:emit("onSkillImpact", sk, m) -- 纯表现通知，命中后才播，不增加结算。
                    self:applyDamage(m, res.dmg, sk.name, true, nil, res.crit)
                    local dealtDamage = self.run and self.run.mode == "main" and self.data.AdBuffSeconds("damage") > 0
                        and math.floor(res.dmg * 1.5) or res.dmg
                    if hasSameSkillMark and markState then markState.sameSkillBonusUsed = true end
                    if markDamage and markDamage.consume then m.statuses[markDamage.buffId] = nil end
                    if consumeBondMark then m.statuses[306] = nil end
                    if consumeBondHeal then consumeBondHeal.healToNextHit = 0 end
                    qState.lastConsecutiveTarget = m
                    if ef.markOnExecute and executeHit and m.alive then
                        self:applyMonsterStatus(m, ef.markOnExecute.buffId, ef.markOnExecute.duration, 0,
                            {sourceSkillId = sk.id, sourceFamilyId = sk.familyId})
                    end
                    if ef.applyCritVulnerability and m.alive then
                        self:applyMonsterStatus(m, ef.applyCritVulnerability.buffId,
                            ef.applyCritVulnerability.duration, ef.applyCritVulnerability.rate,
                            {sourceSkillId = sk.id, sourceFamilyId = sk.familyId})
                    end
                    if ef.godBossNextCritRate and m.tier == "boss" and not qState.godCritBonusSet then
                        qState.godCritBonusSet = true
                        qState.nextGodCritRate = ef.godBossNextCritRate
                    end
                    if res.crit and ef.firstCritAttackPower and not qState.firstCritAttackBonusUsed then
                        qState.firstCritAttackBonusUsed = true
                        if m.alive then
                            local bonus = self:resolveHit(stats, m, self.layer,
                                {atk = ef.firstCritAttackPower}, {trueHit = true, canCrit = false}, self.rng, true)
                            self:applyDamage(m, bonus.dmg, sk.name .. "·首次暴击追加", true)
                            self:emit("onBattleEvent", "meteor_first_crit_bonus", {
                                skillId = sk.id, target = m, damage = bonus.dmg,
                            })
                        end
                    end
                    if wasAlive and not m.alive and markBefore and ef.markedKillSplashRate
                        and not self.processingMarkedKillSplash
                        and self:claimQualityUse(sk.id, "markedKillSplash", "round") then
                        local splash = math.floor(res.dmg * ef.markedKillSplashRate)
                        self.processingMarkedKillSplash = true
                        for _, splashTarget in ipairs(self.monsters or {}) do
                            if splashTarget.alive and splashTarget ~= m then
                                self:applyDamage(splashTarget, splash, sk.name .. "·标记溅射", true)
                            end
                        end
                        self.processingMarkedKillSplash = false
                        self:emit("onBattleEvent", "marked_kill_splash", {
                            source = m, damage = splash, sourceSkill = sk, round = self.round,
                        })
                    end
                    if wasAlive and not m.alive and ef.killSplashRate
                        and self:claimQualityUse(sk.id, "skillKillSplash", "round") then
                        local splash = math.floor(res.dmg * ef.killSplashRate)
                        for _, splashTarget in ipairs(self.monsters or {}) do
                            if splashTarget.alive and splashTarget ~= m then
                                self.processingDamageReflection = true
                                self:applyDamage(splashTarget, splash, sk.name .. "·击杀溅射", true)
                                self.processingDamageReflection = false
                            end
                        end
                        self:emit("onBattleEvent", "skill_kill_splash", {
                            skillId = sk.id, source = m, damage = splash, round = self.round,
                        })
                    end
                    if m.alive and ef.burnEveryNthHit then
                        local bySkill = self.qualityEffectState and self.qualityEffectState[sk.id]
                        bySkill = bySkill or {}
                        self.qualityEffectState = self.qualityEffectState or {}
                        self.qualityEffectState[sk.id] = bySkill
                        bySkill.burnHitCount = (bySkill.burnHitCount or 0) + 1
                        if bySkill.burnHitCount % ef.burnEveryNthHit == 0 then
                            local burnId = self:statusBuffId("burn")
                            local dot = self:resolveHit(stats, m, self.layer, {atk = ef.burnRate or 0},
                                {trueHit = true}, self.rng, true).dmg
                            local existing = m.statuses and m.statuses[burnId]
                            local source = (not existing or dot >= (existing.value or 0))
                                and {sourceGemSlot = slot, sourceSkillId = sk.id} or nil
                            local duration = ef.burnDuration or 1
                            self:applyMonsterStatus(m, burnId, duration, dot, source)
                            if sk.familyId == 2 then self:extendEquipmentBurn(m,burnId,duration) end
                        end
                    end
                    if wasAlive and not m.alive and ef.cooldownReduceOnKill
                        and self:claimQualityUse(sk.id, "cooldownReduceOnKill", ef.cooldownKillLimit or "round") then
                        local ownState = self.skillState and self.skillState[slot]
                        if ownState then ownState.cdLeft = math.max(0, ownState.cdLeft - ef.cooldownReduceOnKill) end
                    end
                    if m.alive then
                        ---@cast extraControls -nil
                        for _, controlBuffId in ipairs(extraControls) do
                            local controlBuff = self.data.cfg.buffs[controlBuffId] --[[@as any]]
                            local duration = controlBuff and controlBuff.param2 or 1
                            if self:applyMonsterStatus(m, controlBuffId, duration) then
                                local controlName = controlBuff and controlBuff.type == self.data.cfg.types.buff.confuse
                                    and "confuse" or "stun"
                                self:emit("onControlApplied", controlName, m, duration)
                            end
                        end
                    end
                    self:applySkillBondPostHit(sk, m)
                    extraControls = {}
                    hitEvents[#hitEvents + 1] = {target = m, damage = dealtDamage,
                        baseDamage = math.max(1, math.floor(baseDamage * (1 + damageAmp)))}
                    if executeHit then
                        self:conditionEvent(sk, "execute_hit", {target = m, damage = dealtDamage})
                        if wasAlive and not m.alive then
                            self:conditionEvent(sk, "execute_kill", {target = m, damage = dealtDamage})
                        end
                    end
                    self:conditionEvent(sk, "skill_damage", {target = m, hitTargets = #targets, damage = dealtDamage})
                    if res.crit then self:conditionEvent(sk, "skill_crit", {target = m}) end
                    self:healFromDamage(dealtDamage, stats, ef.type == "lifesteal_damage" and ef.lifesteal or 0, sk, ef)
                    if sk.trigger and sk.trigger.type == "on_dodge" then
                        self:conditionEvent(sk, "dodge_counter_hit", {target = m, damage = dealtDamage})
                    end
                    self:gemSkillHit(slot, sk, m, res.crit, stats)
                else
                    self:emit("onUnitDodge", m)   -- 技能被该目标闪避：后移归位表现
                end
            end
            for _, hit in ipairs(hitEvents) do
                hit.hitTargets = hits
                self:conditionEvent(sk, "skill_hit", hit)
                self:conditionEventForEquipped("player_skill_hit", hit)
            end
            local nextCastSpec = ef.nextCastPowerRateOnMultiHit
            if nextCastSpec and hits >= (nextCastSpec.minTargets or 2) then
                qState.nextCastPowerRate = nextCastSpec.rate or 0
                self:emit("onBattleEvent", "skill_next_cast_power_primed", {
                    skillId = sk.id, rate = qState.nextCastPowerRate, hitTargets = hits,
                })
            end
            if ef.secondaryLowestHpRate and hitEvents[1] then
                local primary = hitEvents[1].target
                local secondary
                for _, candidate in ipairs(self.monsters or {}) do
                    if candidate.alive and candidate ~= primary
                        and (not secondary or candidate.hp / candidate.maxHp < secondary.hp / secondary.maxHp) then
                        secondary = candidate
                    end
                end
                if secondary then
                    local hunter = (secondary.tier == "elite" or secondary.tier == "strong" or secondary.tier == "boss")
                        and self.data.gemBonus(self.run, slot, "lieshou") or 0
                    local extra = math.floor(hitEvents[1].baseDamage * ef.secondaryLowestHpRate * (1 + hunter))
                    self:applyDamage(secondary, extra, sk.name .. "·次要目标", true)
                    if extra > 0 then self:gemSkillHit(slot, sk, secondary, false, stats) end
                    self:emit("onBattleEvent", "skill_secondary_target_damage", {
                        skillId = sk.id, target = secondary, damage = extra,
                    })
                end
            end
            local extraSpec = ef.primaryExtraPowerOnMultiHit
            if extraSpec and hits >= (extraSpec.minTargets or 3) and hitEvents[1] then
                local primary = hitEvents[1].target --[[@as table<string, any>?]]
                if primary and primary.alive then
                    local extra = self:resolveHit(stats, primary, self.layer, extraSpec.power or {},
                        {canCrit = false, independent = effectRate}, self.rng, true)
                    if not extra.dodged then
                        self:applyDamage(primary, extra.dmg, sk.name .. "·多目标追加", true)
                        self:emit("onBattleEvent", "multi_hit_primary_bonus", {
                            skillId = sk.id, target = primary, damage = extra.dmg, hitTargets = hits,
                        })
                    end
                end
            end
            local lowestSpec = ef.lowestHpExtraPowerOnMultiHit
            if lowestSpec and hits >= (lowestSpec.minTargets or 2) then
                local lowest
                for _, candidate in ipairs(self.monsters or {}) do
                    if candidate.alive and (not lowest
                        or candidate.hp / candidate.maxHp < lowest.hp / lowest.maxHp) then lowest = candidate end
                end
                if lowest then
                    local extraHit = self:resolveHit(stats, lowest, self.layer, lowestSpec.power or {},
                        {canCrit = false, independent = effectRate}, self.rng, true)
                    if not extraHit.dodged then
                        self:applyDamage(lowest, extraHit.dmg, sk.name .. "·最低生命追加", true)
                        self:emit("onBattleEvent", "lowest_hp_extra_damage", {
                            skillId = sk.id, target = lowest, damage = extraHit.dmg, hitTargets = hits,
                        })
                    end
                end
            end
            self:recordSkillBondHit(sk, hits)
            skillHitCount = skillHitCount + hits
        elseif ef.type == "shield" then
            local sh = 0
            for attr, coef in pairs(ef.power) do sh = sh + (stats[attr] or 0) * coef end
            local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
            if equipment then sh = sh * (1 + (equipment.shieldEffect or 0)/10000) end
            local amount=sh * effectRate * self:gemSupportMultiplier(slot, sk) * (self.petId == "turtle" and (1 + self.petRate) or 1)
            local duration=assert(ef.duration, sk.id .. " 的 shield 效果缺少 duration")
            if sk.familyId==4 and self.data.UsesEquipmentProgression and self.data.UsesEquipmentProgression(self.run) then
                utilitySucceeded = self:refreshIceShield(amount,sk,duration,false)>0 or utilitySucceeded
            else
                p.shieldOriginalAmount=self:addShield(amount)
                utilitySucceeded=utilitySucceeded or p.shieldOriginalAmount>0
                p.shieldSourceSkill=sk
                self:setShieldDuration(duration)
                p.shieldRecastUsed,p.shieldControlBlocked=false,false
            end
        elseif ef.type == "heal" then
            local h = 0
            for attr, coef in pairs(ef.power) do
                if attr == "hp" then h = h + p.maxHp * coef else h = h + (stats[attr] or 0) * coef end
            end
            local equipment = self.data.EquipmentEffects and self.data.EquipmentEffects(self.run)
            if equipment then h = h * (1 + (equipment.healEffect or 0)/10000) end
            if ctx and ctx.__isMonster and (ctx.tier == "elite" or ctx.tier == "boss") then
                h = h + p.maxHp * (ef.eliteBossKillHealRate or 0)
            end
            h = math.floor(self:healingAmount(h * effectRate * self:gemSupportMultiplier(slot, sk) * (self.petId == "deer" and (1 + self.petRate) or 1)))
            local before = p.hp
            p.hp = math.min(p.maxHp, p.hp + h)
            local actual = p.hp - before
            utilitySucceeded = utilitySucceeded or actual > 0
            if actual > 0 then
                self:emit("onPlayerHeal", actual)
                self:emit("onSkillHeal", sk, p)
                self:emit("onBattleEvent", "player_heal", {amount = actual, sourceSkill = sk})
                self:conditionEvent(sk, "heal_success", {heal = actual})
                if ctx and ctx.__isMonster then self:conditionEvent(sk, "heal_after_kill", {heal = actual, target = ctx}) end
                if ef.refundNextHitRate then
                    p.healRefund = {pending = true, rate = ef.refundNextHitRate,
                        expiresRound = (self.round or 0) + 2, sourceSkill = sk}
                end
                if ef.lethalSaveOnce then p.lethalSaveOnce = {sourceSkill = sk} end
                for _, bond in ipairs(self:activeSkillBonds()) do
                    for _, rule in ipairs(bond.def.runtimeEffects or {}) do
                        if rule.type == "heal_to_next_hit" and rule.healerFamily == sk.familyId then
                            self:bondState(bond.id).healToNextHit = math.floor(actual * bond.strength)
                        elseif rule.type == "kill_heal_to_shield" and rule.memberFamily == sk.familyId
                            and ctx and ctx.__isMonster then
                            self:addShield(math.floor(actual * bond.strength))
                        end
                    end
                end
            end
            if ctx and ctx.__isMonster and ef.freeNextActiveAfterConsecutiveKills then
                local state = self.qualityEffectState[sk.id]
                state.killStreak = (state.killStreak or 0) + 1
                if state.killStreak >= ef.freeNextActiveAfterConsecutiveKills then
                    state.freeActiveReady = true
                end
            end
            if h > actual then self:conditionEvent(sk, "heal_overflow", {heal = actual, overflow = h - actual}) end
            if ef.healToShield and actual > 0 then
                local cap = math.floor(p.maxHp * (ef.shieldCapHpRate or 1))
                self:addShield(math.floor(actual * ef.healToShield), cap)
            end
            if ef.overhealToShield and h > actual then
                local sh = math.floor((h - actual) * ef.overhealToShield)
                local cap = ef.shieldCapHpRate and math.floor(p.maxHp * ef.shieldCapHpRate)
                local room = cap and math.max(0, cap - (p.shield or 0)) or nil
                self:addShield(sh, room)
            end
        elseif ef.type == "thorns" then
            if ctx and ctx.__isMonster and ctx.alive then
                local bySkill = self.qualityEffectState and self.qualityEffectState[sk.id]
                bySkill = bySkill or {reflectRound = self.round, reflectDamage = 0, reflectCount = 0}
                self.qualityEffectState = self.qualityEffectState or {}
                self.qualityEffectState[sk.id] = bySkill
                bySkill.reflectDamage = bySkill.reflectDamage or 0
                bySkill.reflectCount = bySkill.reflectCount or 0
                if bySkill.reflectRound ~= self.round then
                    bySkill.reflectRound, bySkill.reflectDamageByTarget, bySkill.reflectCount = self.round, {}, 0
                end
                bySkill.reflectDamageByTarget = bySkill.reflectDamageByTarget or {}
                local t = 0
                for attr, coef in pairs(ef.power) do t = t + (stats[attr] or 0) * coef end
                if (ef.shieldAbsorbBonusRate or 0) > 0 and (ctx.playerShieldWasUp or false) then
                    t = t + (ctx.playerShieldAbsorbed or 0) * ef.shieldAbsorbBonusRate
                end
                local cap = math.floor((ctx.maxHp or ctx.hp or 0) * (ef.roundCapTargetHpRate or 1))
                local targetDamage = bySkill.reflectDamageByTarget[ctx] or 0
                local amount = math.min(math.max(1, math.floor(t)), math.max(0, cap - targetDamage))
                if amount > 0 then
                    bySkill.reflectDamageByTarget[ctx] = targetDamage + amount
                    bySkill.reflectCount = bySkill.reflectCount + 1
                    local aliveBefore = ctx.alive
                    self.processingDamageReflection = true
                    self:applyDamage(ctx, amount, sk.name, true)
                    self.processingDamageReflection = false
                    if aliveBefore and not ctx.alive and ef.killShieldPower then
                        local shield = 0
                        for attr, coef in pairs(ef.killShieldPower) do shield = shield + (stats[attr] or 0) * coef end
                        self:addShield(math.floor(shield))
                        self.player.shieldSourceSkill = sk
                        self:setShieldDuration(ef.killShieldDuration)
                    end
                    if ctx.alive and ef.attackDownEveryNthReflect
                        and bySkill.reflectCount % ef.attackDownEveryNthReflect == 0 then
                        self:applyMonsterStatus(ctx, self:statusBuffId("attack_down"),
                            ef.attackDownDuration, ef.attackDownRate)
                    end
                    self:conditionEvent(sk, "reflect_hit", {target = ctx, damage = amount})
                    self:gemSkillHit(slot, sk, ctx, false, stats)
                end
            end
        elseif ef.type == "cooldown_reduce" then
            local rounds = math.max(0, math.floor(ef.rounds or 0))
            if not ef.minHitTargets or skillHitCount >= ef.minHitTargets then
                for otherSlot, st in pairs(self.skillState or {}) do
                    if otherSlot ~= slot then st.cdLeft = math.max(0, st.cdLeft - rounds) end
                end
            end
        elseif ef.type == "armor_break" then
            for _, m in ipairs(forcedTargets or self:pickTargets(sk.target, ctx)) do
                if self:applyMonsterStatus(m, self:statusBuffId("armor_break"), ef.duration or 1, ef.ratio or 0) then
                    self:conditionEvent(sk, "armor_break_applied", {target = m})
                end
            end
        elseif ef.type == "apply_control" then
            for _, m in ipairs(forcedTargets or self:pickTargets(sk.target, ctx)) do
                if not (ef.treeExcludeBoss and m.tier=='boss') and self.rng:float() < self:controlChance(stats, m, ef) then
                    local buffId = self:statusBuffId(ef.control or "stun")
                    if self:applyMonsterStatus(m, buffId, ef.duration or 1) then
                        self:emit("onControlApplied", ef.control or "stun", m, ef.duration or 1)
                        self:conditionEvent(sk, "control_success", {target = m, controlBuffId = buffId})
                    end
                elseif not (ef.treeExcludeBoss and m.tier=='boss') and ef.damageOnControlFailRate then
                    local extra = (m.hp or 0) * ef.damageOnControlFailRate
                    if m.tier == "boss" then extra = extra * (ef.bossFailRate or 1) end
                    if ef.bossFailCapHpRate and m.tier == "boss" then
                        extra = math.min(extra, (m.maxHp or 0) * ef.bossFailCapHpRate)
                    end
                    extra = math.floor(extra)
                    self:applyDamage(m, extra, sk.name .. "·控制抵抗伤害", true)
                    self:emit("onBattleEvent", "control_fail_extra_damage", {
                        skillId = sk.id, target = m, damage = extra, round = self.round,
                    })
                end
            end
        elseif ef.type == "reduce_acc" then
            for _, m in ipairs(forcedTargets or self:pickTargets(sk.target, ctx)) do
                if self.rng:float() < self:controlChance(stats, m, ef) then
                    m.accDebuff = math.max(m.accDebuff or 0, ef.value or 0)
                    m.accDebuffRounds = math.max(m.accDebuffRounds or 0, ef.duration or 1)
                    self:emit("onAccuracyDown", m, ef.value or 0, ef.duration or 1)
                end
            end
        end
    end
    for _, ef in ipairs(sk.effects) do
        if ef.nextBasicFireRate then
            self.pendingBasicFires = self.pendingBasicFires or {}
            self.pendingBasicFires[#self.pendingBasicFires + 1] = {
                rate = ef.nextBasicFireRate, allowCombo = ef.allowComboFire == true,
                sourceSkillId = sk.id,
            }
        end
        if ef.nextBasicSpeedRate then
            self.pendingBasicSpeedRate = (self.pendingBasicSpeedRate or 0) + ef.nextBasicSpeedRate
        end
    end
    self:gemOnSupportResolved(slot, sk, utilitySucceeded or skillHitCount > 0)
    self.gemSourceSlot, self.gemSourceSkill = previousGemSlot, previousGemSkill
    return true
end

-- ---------------------------------------------------------------------------
-- 每帧更新（逻辑时间，不依赖帧率；18.11）
-- ---------------------------------------------------------------------------
function Battle:Update(dt, transitionDt)
    local hadActiveAnimation = self.action ~= nil or self.pendingCast ~= nil
    local roundAtStart = self.round or 0
    if self.state == "idle" then
        self:setup()
    end
    self.time = self.time + dt
    local p = self.player
    local ps = self:playerStats()
    self:syncPlayerMaxHp(ps)

    -- 致死命中也继续衰减白闪；不能放在 fighting 分支之后，否则波末尸体会一直闪。
    p.hitFlash = math.max(0, (p.hitFlash or 0) - dt)
    for _, m in ipairs(self.monsters) do
        m.hitFlash = math.max(0, (m.hitFlash or 0) - dt)
    end

    -- 技能冷却为回合制：每轮开始（rebuildTurnQueue）时 -1 回合，此处不再按时间推进

    -- 动作状态机每帧优先推进（放在波次状态分支之前）：击杀本波最后一只怪的
    -- 瞬间 state 即切 break/layerClear，若此处不驱动动作，主角"返回原位"会
    -- 冻结在原地直到下一波刷出（表现为小怪战看不出位移）
    if self.action then
        self:updateAction(dt)
    end

    -- 施法演出推进（skill 动画）：播完前不进入下一个单位，伤害在命中帧结算
    if self.pendingCast then
        self:updateCast(dt)
    end

    if self.pendingWaveClear then
        if self.action or self.pendingCast then return end
        local queuedCast = self.castQueue and self.castQueue[1]
        if queuedCast then
            -- 波末没有下一轮行动可等；本波已触发的技能在换波前释放。
            if queuedCast.wave == self.wave then queuedCast.deferUntilRound = nil end
            self:beginCast()
            return
        end
        self:completeWaveClear()
    end

    if self.state == "break" or self.state == "layerClear" then
        if not self.action and not self.pendingCast then   -- 回位/施法动画未完 → 不开始波次倒计时
            local breakDt = hadActiveAnimation and transitionDt or dt
            self.breakTimer = self.breakTimer - (breakDt or dt)
            if self.breakTimer <= 0 then
                if self.state == "layerClear" then
                    self.wave = 0
                    self.data.RequestCombatSave(self.run)
                end
                self:startNextWave()
            end
        end
        return
    end
    if self.state ~= "fighting" then return end

    local g = self.g

    -- 当前出手动作/施法动画推进中 → 完成前不放技能、不进入下一单位
    -- （技能检查同样门控：避免单位还没归位，主角技能就抢跑）
    if self.action or self.pendingCast then return end

    -- 被动触发的技能暂存在队列：场上空闲后才开演（如怪物攻击归位后才轮到受击反伤技能）
    local queuedCast = self.castQueue and self.castQueue[1]
    if queuedCast and (not queuedCast.deferUntilRound or (self.round or 0) >= queuedCast.deferUntilRound) then
        self:beginCast()
        return
    end

    -- 冷却/血量型技能检查（空闲时才释放，转好即放）
    self:checkSkillTriggers("cooldown")
    self:checkHpTrigger()
    local deferredCast = self.castQueue and self.castQueue[1]
    local waitingForRound = deferredCast and deferredCast.deferUntilRound
        and (self.round or 0) < deferredCast.deferUntilRound
    if self.pendingCast or ((self.castQueue and #self.castQueue > 0) and not waitingForRound) then return end

    local turnDt = hadActiveAnimation and transitionDt or dt
    self:updateTurnOrder(turnDt or dt, ps)

    if (self.round or 0) ~= roundAtStart then
        self.simIdleChecked = false
    elseif not self.action and not self.pendingCast then
        self.simIdleChecked = true
    end
end

-- 模拟专用事件推进：保持固定时间刻度，只在战斗状态可能变化的刻度调用 Update。
-- 正式战斗仍由引擎每帧调用 Update(dt)，不使用此跳步路径。
local function ticksTo(seconds, dt)
    if seconds <= 0 then return 1 end
    return math.max(1, math.ceil((seconds - 1e-9) / dt))
end

function Battle:AdvanceSimulationEvent(dt, maxTicks)
    local ticks = math.huge
    if self.pendingWaveClear and not self.action and not self.pendingCast then
        ticks = 1
    elseif self.state == "fighting" and not self.action and not self.pendingCast then
        if not self.simIdleChecked then
            ticks = 1 -- 空闲后的首次更新需先检查立即可释放的技能
        else
            ticks = ticksTo(self.turnTimer or dt, dt)
        end
    elseif (self.state == "break" or self.state == "layerClear") and not self.action and not self.pendingCast then
        ticks = ticksTo(self.breakTimer or dt, dt)
    end
    if self.action then
        local a = self.action
        local actionTicks = 1
        if a.phase == "approach" or a.phase == "retreat" then
            actionTicks = ticksTo(a.timer or dt, dt)
        elseif a.phase == "attack" then
            local elapsed = a.atkDur - a.timer
            local hitRemaining = a.atkDur * (a.hitFramePct or self.g.battleHitFramePct) - elapsed
            -- 普攻在 Update 开头判命中，先跳到阈值刻度，再留一个更新作判定。
            local hitTicks = hitRemaining <= 1e-9 and 1 or ticksTo(hitRemaining, dt)
            actionTicks = math.min(hitTicks, ticksTo(a.timer or dt, dt))
        end
        if (a.hitStopRemaining or 0) > 0 then actionTicks = ticksTo(a.hitStopRemaining, dt) end
        ticks = math.min(ticks, actionTicks)
    end
    if self.pendingCast then
        local pc = self.pendingCast
        local hitTicks = pc.struck and math.huge or ticksTo(pc.dur * (pc.releasePct or self.g.battleHitFramePct) - pc.t, dt)
        ticks = math.min(hitTicks, ticksTo(pc.dur - pc.t, dt))
    end
    if ticks == math.huge then ticks = 1 end
    ticks = math.max(1, math.min(ticks, maxTicks or ticks))
    local elapsed = ticks * dt
    self:Update(elapsed, dt)
    if self.action or self.pendingCast or self.state ~= "fighting" then
        self.simIdleChecked = false
    end
    return elapsed, ticks
end

-- ---------------------------------------------------------------------------
-- 回合制行动队列
--   规则：行动序 = 速度降序；速度相同 → 我方优先；同阵营同速 → 按占位（slot）
--   队列每轮跑一遍（每个存活单位行动一次），出手之间留有衔接间隙
--   近战：移动到目标身前 → 攻击 → 返回原位；远程：原地施法 → 攻击
-- ---------------------------------------------------------------------------

--- 速度排序键（数值大 = 先出手）：speed*100 + 同速决胜（玩家 +100 恒大于占位值）
function Battle:turnOrderKey(u)
    local base = (u.spd or 0) * 100
    if u.__isPlayer then return base + 100        -- 同速时我方先出手
    end
    return base + (100 - (u.slot or 0))           -- 同阵营同速：占位靠前（slot 小）先出手
end

--- 重建本轮行动队列（存活单位，按出手序排好）
function Battle:rebuildTurnQueue()
    -- 回合制冷却推进：每开始新一轮，所有技能 CD 减 1 回合
    self.round = (self.round or 0) + 1
    self.waveRound = (self.waveRound or 0) + 1
    self.data.advanceBuffs(self.run)
    self.castedSlotsThisRound = {}
    for _, st in pairs(self.skillState or {}) do
        if st.cdLeft > 0 then st.cdLeft = st.cdLeft - 1 end
    end
    self:advanceMonsterStatuses()
    self:expirePlayerShield()
    local gemShields = self.player.gemShields or {}
    for i = #gemShields, 1, -1 do
        if self.round > gemShields[i].expiresAfterRound then table.remove(gemShields, i) end
    end
    if (self.player.stunExpiresAfterRound or 0) < self.round then self.player.stunExpiresAfterRound = nil end
    if (self.player.silenceExpiresAfterRound or 0) < self.round then self.player.silenceExpiresAfterRound = nil end
    local q = {}
    self.playerActionsTakenThisRound = 0
    self.comboTriggeredThisRound = false
    self.comboAttackPending = false
    local skillUsedThisRound = self.playerSkillActionRound == self.round
    if self.player.hp > 0 and not skillUsedThisRound then
        local actionBudget = self.data.atkSpeed(self.player.spd or 0) + (self.playerActionCarry or 0)
        local actionCount = math.max(1, math.floor(actionBudget))
        self.playerActionCarry = actionBudget - actionCount
        for _ = 1, actionCount do q[#q + 1] = self.player end
    end
    for _, m in ipairs(self.monsters) do
        if m.alive then q[#q + 1] = m end
    end
    table.sort(q, function(a, b) return self:turnOrderKey(a) > self:turnOrderKey(b) end)
    self.turnQueue = q
    self.turnIdx = 1
    self.turnTimer = self.g.roundGapSec
end

--- 每帧驱动回合队列：轮到谁 → 发起一个出手动作（action 状态机），动作完成前不推进下一位
function Battle:updateTurnOrder(dt, ps)
    if not self.turnQueue or self.turnIdx > #self.turnQueue then
        -- 本轮打完 → 重建下一轮（跳过已死亡单位）；速度取最新（中途加点即时生效）
        self.player.spd = ps.spd
        self:rebuildTurnQueue()
    end
    local queuedCast = self.castQueue and self.castQueue[1]
    if queuedCast and queuedCast.deferUntilRound and (self.round or 0) >= queuedCast.deferUntilRound then return end
    self.turnTimer = self.turnTimer - dt
    if self.turnTimer > 0 then return end

    local unit
    repeat
        unit = self.turnQueue[self.turnIdx]
        self.turnIdx = self.turnIdx + 1
    until not unit or not (unit.__isPlayer and self.playerSkillActionRound == self.round)
    if not unit then return end
    if unit.__isPlayer then
        self.playerActionsTakenThisRound = (self.playerActionsTakenThisRound or 0) + 1
        if unit.hp > 0 and not self.data.hasBuff(self.run, self.data.cfg.types.buff.stun)
            and (self.player.stunExpiresAfterRound or 0) < (self.round or 0) then self:beginAction(unit, ps) end
    else
        if unit.alive and (unit.stunRounds or 0) <= 0 then self:beginAction(unit, ps) end
    end
end

--- 发起出手动作：
---   近战（含玩家）→ 移动到目标身前 → 播放攻击并结算 → 返回原位
---   远程（tmpl.ranged）→ 原地施法 → 播放攻击并结算（不移动）
function Battle:beginAction(who, ps)
    local target = nil
    if who.__isPlayer then
        for _, m in ipairs(self.monsters) do if m.alive then target = m break end end
    else
        target = self.player
        if (who.confuseRounds or 0) > 0 then
            local choices = {}
            for _, m in ipairs(self.monsters) do if m.alive then choices[#choices + 1] = m end end
            if #choices > 0 then target = choices[self.rng:range(1, #choices)] end
        end
    end
    if not target then return end
    local ranged = (not who.__isPlayer) and who.ranged
    local isComboAttack = who.__isPlayer and self.comboAttackPending == true
    if isComboAttack then self.comboAttackPending = false end
    self.action = {
        who = who, target = target, ps = ps,
        isComboAttack = isComboAttack,
        melee = not ranged,
        phase = (not ranged) and "approach" or "attack",
        timer = (not ranged) and self.g.meleeMoveSec or 0,
        struck = false,
        atkDur = self.g.strikeFallbackSec,   -- emit 后由 UI 回调写入攻击动画真实时长
        hitFramePct = who.__isPlayer and self.g.combatFeedback.playerBasicHitPct / 10000 or self.g.battleHitFramePct,
    }
    who.adv = who.adv or 0
    if isComboAttack then self:emit("onComboAttackStart", who, self.action) end
    if ranged then
        self:emit("onUnitAttackStart", who)          -- playAct 回填 action.atkDur
        self.action.timer = self.action.atkDur
    end
end

--- 出手动作状态机推进
function Battle:updateAction(dt)
    local a = self.action
    -- UI 命中停顿只延长当前动作，战斗以外的界面与实际时间计时继续推进。
    if (a.hitStopRemaining or 0) > 0 then
        local held = math.min(dt, a.hitStopRemaining)
        a.hitStopRemaining = a.hitStopRemaining - held
        dt = dt - held
        if dt <= 0 then return end
    end
    a.who.adv = a.who.adv or 0
    if a.who.__isPlayer and a.target and not a.target.alive and not a.struck and a.phase ~= "retreat" then
        self:emit("onAttackAnimationEnd", a.who, a)
        if a.melee and a.who.adv > 0 then
            a.phase, a.timer = "retreat", self.g.meleeMoveSec * a.who.adv
        else
            self:finishAction()
        end
        return
    end
    if a.phase == "approach" then
        a.timer = a.timer - dt
        a.who.adv = math.min(1, 1 - a.timer / self.g.meleeMoveSec)
        if a.timer <= 0 then
            a.who.adv = 1
            a.phase = "attack"
            self:emit("onUnitAttackStart", a.who)   -- playAct 回填 atkDur（须在赋值 timer 前）
            a.timer = a.atkDur                      -- 等攻击动画真实时长播完再收招回位
        end
    elseif a.phase == "attack" then
        -- 命中关键帧比例来自 Config（伤害/受击/死亡对齐动画节拍）
        if not a.struck and (a.atkDur - a.timer) >= a.atkDur * (a.hitFramePct or self.g.battleHitFramePct) then
            a.struck = true
            self:doStrike(a)
            if (a.hitStopRemaining or 0) > 0 then return end
        end
        a.timer = a.timer - dt
        if a.timer <= 0 then
            self:emit("onAttackAnimationEnd", a.who, a)
            if a.melee then
                a.phase = "retreat"
                a.timer = self.g.meleeMoveSec
            else
                self:finishAction()
            end
        end
    elseif a.phase == "retreat" then
        a.timer = a.timer - dt
        a.who.adv = math.max(0, a.timer / self.g.meleeMoveSec)
        if a.timer <= 0 then
            a.who.adv = 0
            self:finishAction()
        end
    end
end

function Battle:finishAction()
    if self.action and self.action.who then self.action.who.adv = 0 end
    self.action = nil
    self.turnTimer = self.g.actionGapSec
end

--- 攻击结算（近战已到位 / 远程原地）
function Battle:doStrike(a)
    local who, ps = a.who, a.ps
    if who.__isPlayer then
        local target = a.target
        if not (target and target.alive) then return end
        local fireExtra, fireCharges = 0, {}
        for index, charge in ipairs(self.pendingBasicFires or {}) do
            if not a.isComboAttack or charge.allowCombo then
                fireExtra = fireExtra + ps.atk * charge.rate
                fireCharges[#fireCharges + 1] = index
            end
        end
        local basicSpeedRate = (not a.isComboAttack) and (self.pendingBasicSpeedRate or 0) or 0
        if basicSpeedRate > 0 then
            fireExtra = fireExtra + (ps.spd or 0) * basicSpeedRate
            self.pendingBasicSpeedRate = 0
        end
        local res = self:resolveHit(ps, target, self.layer, nil,
            { canCrit = true, extra = fireExtra }, self.rng, true)
        if not res.dodged then res.dmg = math.max(1, math.floor(res.dmg * (1 + self:gemPassiveHunterBonus(target)))) end
        local dealtDamage = res.dmg and self.run and self.run.mode == "main" and self.data.AdBuffSeconds("damage") > 0
            and math.floor(res.dmg * 1.5) or res.dmg
        self:recordSkillBondBasicAttack()
        self:conditionEventForEquipped("normal_attack", {target = target, damage = dealtDamage or 0, dodged = res.dodged == true})
        if not res.dodged then
            if #fireCharges > 0 then
                for i = #fireCharges, 1, -1 do table.remove(self.pendingBasicFires, fireCharges[i]) end
            end
            if res.crit then self:emit("onCritical", who, target, res.dmg, a) end
            self:applyDamage(target, res.dmg, self.data.TXT("attack_normal"), true, nil, res.crit)
            self:emit("onAttackImpact", who, target, res.crit, a)
            self:healFromDamage(dealtDamage, ps, 0)
            self:gemOnBasicHit(target, res.crit, ps)
            if a.isComboAttack then
                self:emit("onBattleEvent", "combo_hit", {target = target, damage = dealtDamage, round = self.round})
            end
            self.atkCounter = (self.atkCounter or 0) + 1
            self:recordTreeBasicHit()
            if res.crit then
                target.critMark = true
                self:conditionEventForEquipped("player_crit", {target = target, damage = dealtDamage})
                self:checkSkillTriggers("on_basic_crit_extra", target)
                if self.rng:float() < (self.g.critTriggerProb or 1) then
                    self:checkSkillTriggers("on_crit")
                end
            end
            self:checkSkillTriggers("on_attack_count")
            if self.pendingBondBasicCount then
                self.pendingBondBasicCount = nil
                self:checkSkillTriggers("on_attack_count")
            end
        else
            self:emit("onUnitDodge", target)   -- 目标闪避：快速后移归位表现
        end
        self:tryCombo()
    else
        if self.state ~= "fighting" or who.hp == 0 then return end
        local g = self.g
        local ms = { atk = who.atk * (1 - (who.attackDown or 0)), crit = who.crit,
            acc = math.max(0, who.acc - (who.accDebuff or 0)) }
        local enrage = 1
        local waveElapsed = math.max(0, self.time - (self.waveStartedAt or self.time))
        if who.tier == "boss" and waveElapsed > g.bossEnrageStartSec then
            enrage = 1 + g.bossEnragePerSec * (waveElapsed - g.bossEnrageStartSec)
        end
        local mainline = self:usesMainlineMonsterRules()
        local layerRates = mainline and self.data.cfg.mainlineBalance.outgoingDamageByLayer[self.layer]
        local damageMultiplier = enrage * (layerRates and layerRates[who.tier] or 1)
        local target = a.target or self.player
        if target.__isPlayer then
            local res = self:resolveHit(ms, ps, self.layer, nil, { canCrit = who.crit > 0 }, self.rng, false)
            if not res.dodged then
                self:applyDamage(target, math.max(g.minDamage, math.floor(res.dmg * damageMultiplier)), who.name, false, who, res.crit)
                self:emit("onAttackImpact", who, target, res.crit, a)
            else
                self:emit("onUnitDodge", self.player)
                self:checkSkillTriggers("on_dodge", who)
            end
        else
            local res = self:resolveHit(ms, target, self.layer, nil, { canCrit = who.crit > 0 }, self.rng, false)
            if not res.dodged then
                self:applyDamage(target, math.max(g.minDamage, math.floor(res.dmg * damageMultiplier)), who.name, false, who, res.crit)
                self:emit("onAttackImpact", who, target, res.crit, a)
            end
        end
    end
end

-- 普攻命中结算后即时判连击；成功时把一次追加攻击插入本回合队列，单回合最多追加一次。
function Battle:tryCombo()
    if self.comboTriggeredThisRound or self.state ~= "fighting" or self.player.hp <= 0 then return end
    local hasTarget = false
    for _, m in ipairs(self.monsters) do if m.alive then hasTarget = true break end end
    if not hasTarget then return end
    local ps = self:playerStats()
    if self.rng:float() < self.data.comboRate(ps.combo or 0) then
        self.comboTriggeredThisRound = true
        self.comboAttackPending = true
        self:emit("onCombo", self.player)
        self:emit("onBattleEvent", "combo_trigger", {player = self.player, round = self.round})
        if self.turnQueue and self.turnIdx then table.insert(self.turnQueue, self.turnIdx, self.player) end
    end
end

--- 初始化玩家实体与技能状态
function Battle:setup()
    local g = self.g
    local ps = self:playerStats()
    self.player = {
        maxHp = ps.hp, hp = ps.hp, shield = 0, shieldTimer = 0,
        spd = ps.spd, slot = 0,
        hitFlash = 0, adv = 0, __isPlayer = true,
    }
    self.turnQueue = nil   -- 由 updateTurnOrder 在战斗首个 fighting 帧重建
    self.round = 0
    self.waveRound = 0
    self.castedSlotsThisRound = {}
    self.castQueue = {}
    self.playerActionCarry = 0
    self.skillState = {}
    for slot = 1, self.data.skillSlotCount() do
        local sid = self.run.equip[slot]
        if sid and sid ~= "" and self.data.isSlotUnlocked(self.run, slot) then
            local sk = self:skill(sid)
            -- 被动不参与释放（checkSkillTriggers 有 not sk.passive 守卫），给它建 CD 状态
            -- 只会让技能槽显示一个永远不动的假倒计时——被动的 trigger_cd=9990000 是
            -- 「永不释放」的哨兵值，不是真冷却。
            if sk and sk.trigger and not sk.passive then
                -- cd 单位为回合（表内以 ×10000 整数存储）。
                -- 冷却由 startNextWave 每波清零，这里只建立槽位状态。
                local cd = math.floor((sk.trigger.cd or 0) / 10000)
                self.skillState[slot] = { cdLeft = 0, cdMax = cd }
            end
        end
    end
    self.monsters = {}
    self.atkCounter = 0
    self.hitTaken = 0
    self.state = "break"
    self.breakTimer = self.g.battleInitialDelaySec
end

-- 正式每帧、直接技能结算和独立击杀入口均有边界；模拟器不接触正式保存批次。
do
    local update, cast, kill = Battle.Update, Battle.doCastEffects, Battle.afterKill
    -- 流式飞剑由每次恢复协程的调用方建立存档批次，不能跨帧挂起批次。
    Battle.doStreamCastEffects = cast
    function Battle:Update(dt, transitionDt)
        return self.data.WithCombatSaveBatch(self.run, update, self, dt, transitionDt)
    end
    function Battle:doCastEffects(...)
        return self.data.WithCombatSaveBatch(self.run, cast, self, ...)
    end
    function Battle:afterKill(mon)
        return self.data.WithCombatSaveBatch(self.run, kill, self, mon)
    end
end

return M
