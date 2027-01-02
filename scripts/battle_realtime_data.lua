-- ============================================================================
-- battle_realtime_data.lua  即时制独立数值 facade（玩法表物理复制）
--
-- 目标：回合制与即时制的「属性表 / 技能表 / buff 表 / 怪物表 / 波次表 / 结算公式」
--   各自一份物理数据，任何一侧调平衡都不会污染另一侧。
--
-- 结构：
--   · 深拷贝域（lazy build，首次访问时从已归一化的 GD 运行时数据克隆）：
--     skills / gems / monsters / buffs / waves / skillRules / skillBonds /
--     global / attributes / mainlineBalance / trialBalance
--     —— 以及依赖这些表的公式函数副本（critRate/hitRate/defReduction/...、
--     computeFinals/buffModifiers/hasBuff/advanceBuffs、resolveLayer/
--     MainlineMonsterTuning/TrialMonsterMultiplier、gemBonus/skillRule 等）。
--     副本带独立缓存（resolveLayer、monsterReferenceAdds）。
--   · 透传域（__index 回落 GD）：TXT 文案、main/session 存档、掉落与奖励、
--     广告 buff、存档请求等元系统。这些不属于两模式数值，共用一份实现。
--   · types 枚举只读共享（引用，不复制）。
--
-- 使用方式：共享结算内核 battle.lua 通过构造参数接收本模块 ——
--   Battle.new(run, require("battle_realtime_data"))；回合制 Battle.new(run)
--   缺省回落 gamedata 原表。battle_realtime.lua 以 M.DATA 暴露本 facade 供接线。
--   回合制继续直接用 gamedata，两侧数值互不可见。
--
-- 调平入口：即时制改技能/怪物/buff 数值 → 只动本模块 T.skills 等副本
--   （运行时可在 GD.LoadAll 之后、战斗开始前用 T.applyOverrides 落表）。
-- 注意：build 必须发生在 GD.LoadAll() 之后（万分比→小数已归一化）；本模块
--   首次访问自动 build，正式流程 gameui 启动即 LoadAll，天然满足。
-- ============================================================================
local GD = require("gamedata")
local RULES = require("battle_realtime_rules")
local PROGRESSION = require("realtime_progression_config")
local EquipmentBalance = require("equipment_attribute_balance")
local SkillPermanentStats = require("skill_permanent_stats")
local skillPermanentRules={}
for _,row in ipairs(PROGRESSION.skillPermanentRules or {}) do skillPermanentRules[row.key]=row.value end
local combatRules={}
for _,row in ipairs(PROGRESSION.combatRules or {}) do combatRules[row.key]=row.value end

---@class RealtimeDataFacade 即时制独立数值表（深拷贝域 + __index 透传 gamedata）
---@field TXT fun(key: string, ...: unknown): string
---@field cfg table
---@field candidateGrowthOverride boolean|nil 测试覆盖；正常运行使用配置
local T = {}
T.equipmentProgression = GD.Equipment.enabled

-- 此处是即时制独立怪潮规则，回合制和极限试炼保留原出怪。
function T.UsesRoomFormation(layer,session,tier)
    local plan=session and session.plan
    return plan and plan.combat and not plan.bossRoom and layer<RULES.roomCrowd.firstLayer
end

function T.WaveTargetCount(layer, session, tier)
    local room=RULES.roomCrowd
    if session and not session.plan.bossRoom and tier=='normal' and layer>=room.firstLayer then
        return room.size,room
    end
    return RULES.crowdCount(layer)
end

-- 只初始化本批的单位，保持房内槽位唯一，之前倒下的怪物仍可播放死亡动画。
local function fillCrowd(battle, monsters, sources, first, last)
    for i=#monsters+1,last do
        local m=battle:makeMonster(sources[(i-1)%#sources+1],battle.wave,'normal',i)
        m._crowdExtra=true
        monsters[i]=m
    end
    for i=first,#monsters do
        local m=monsters[i]
        if m.tier=='normal' and not (battle.heroGear and battle.heroGear.combatRoom) then
            m.maxHp=math.max(1,math.floor(m.maxHp*RULES.crowd.normalHpBp/10000+0.5))
            m.hp=m.maxHp
        end
    end
end

function T.ConfigureWave(battle, monsters)
    if not (battle.run and battle.run.mode=='main') then return end
    if battle.heroGear then battle.heroGear.crowd=nil end
    local campaign=battle.heroGear and battle.heroGear.plan.combat and require("hero_campaign_combat")
    if campaign then campaign.room(battle) end
    if battle.heroGear and battle.heroGear.plan.bossRoom then
        if campaign then campaign.populate(battle,monsters) end
        return
    end
    local original=#monsters
    if original==0 then return end
    if T.UsesRoomFormation(battle.layer,battle.heroGear,battle.waveType) then
        -- 前期以房间已抽出的角色为准，封神波次只提供外观。每个槽位独立结算。
        local room=battle.heroGear.combatRoom
        room.sourceFormation=true
        local n=#room.roles
        assert(n>0,"主线房间缺少怪物")
        while #monsters>n do table.remove(monsters) end
        for i=original+1,n do
            local source=monsters[(i-1)%original+1]
            monsters[i]=battle:makeMonster(source.tid,battle.wave,source.tier,i)
        end
        campaign.populate(battle,monsters)
        return
    end
    local target,room=T.WaveTargetCount(battle.layer,battle.heroGear,battle.waveType)
    if battle.waveType=='normal' then
        while #monsters>target do table.remove(monsters) end
    end
    local sources={}
    if battle.waveType=='normal' then
        for _,m in ipairs(monsters) do sources[#sources+1]=m.tid end
    else
        local normalWave=battle:waveDef(1)
        for _,entry in ipairs(normalWave and normalWave.mons or {}) do
            sources[#sources+1]=entry.id
        end
    end
    if #sources==0 then return end
    fillCrowd(battle,monsters,sources,1,target)
    if campaign then campaign.populate(battle,monsters) end
    if room then
        battle.heroGear.crowd={index=1,rules=room,sources=sources}
    end
end

function T.ReinforceRoom(battle)
    local group=battle.heroGear and battle.heroGear.crowd
    if not group or group.index>=group.rules.batches then return end
    local first=#battle.monsters+1
    fillCrowd(battle,battle.monsters,group.sources,first,first+group.rules.size-1)
    if battle.heroGear.combatRoom then require("hero_campaign_combat").populate(battle,battle.monsters,first) end
    group.index=group.index+1
    return first
end
function T.UsesEquipmentProgression(run)
    return T.equipmentProgression and GD.session and GD.session.mode == 'main'
        and GD.session.run == run and run and run.mode == 'main'
end

function T.UsesHeroGear(run)
    return T.UsesEquipmentProgression(run) and GD.main and GD.main.heroResources
        and GD.main.heroResources.gear~=nil
end

-- ---------------------------------------------------------------------------
-- 深拷贝（只处理 table/array 数据，函数与标量原样引用；types 等只读表不复制）
-- ---------------------------------------------------------------------------
local function deepCopy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = deepCopy(v) end
    return r
end

-- ---------------------------------------------------------------------------
-- 玩法表副本（lazy build）
-- ---------------------------------------------------------------------------
local built = false
---@type table<string, any> 键=原表名，值=深拷贝后的独立玩法表
T.tables = {}

-- 层解析与怪物基准的独立缓存（副本表专用，声明必须在 build 之前）
local resolvedMode, resolvedFloor, resolvedMainlineCycle, resolvedLayer
local monsterReferenceAdds

--- 从 GD 重建全部玩法表副本并清掉本模块缓存。默认只在首次访问执行一次；
--- 回合制改了 GD 数据后想重置即时制基准时，可手动再调。
function T.build()
    local c = GD.cfg
    T.tables.skills = {}
    for id, s in pairs(GD.skillsById or {}) do
        local skill = deepCopy(s)
        if skill.familyId == 4 then
            local factor = assert(combatRules.iceShieldPowerBp, '缺少即时制玄冰盾系数') / 10000
            for _, effect in ipairs(skill.effects or {}) do
                if effect.type == 'shield' then
                    for attr, value in pairs(effect.power or {}) do effect.power[attr] = value * factor end
                end
            end
        end
        T.tables.skills[id] = skill
    end
    T.tables.gems = {}
    for id, g in pairs(GD.gemsById or {}) do T.tables.gems[id] = deepCopy(g) end
    T.tables.monsters = {}
    for id, m in pairs(GD.monstersById or {}) do T.tables.monsters[id] = deepCopy(m) end
    T.tables.buffs = deepCopy(c.buffs)
    T.tables.waves = deepCopy(c.waves)
    T.tables.waveSets = deepCopy(c.waveSets)
    T.tables.layers = deepCopy(c.layers)
    T.tables.skillRules = deepCopy(c.skillRules)
    T.tables.skillBonds = deepCopy(c.skillBonds)
    T.tables.global = deepCopy(c.global)
    T.tables.attributes = deepCopy(c.attributes)
    T.tables.mainlineBalance = deepCopy(c.mainlineBalance)
    T.tables.trialBalance = deepCopy(c.trialBalance)
    T.tables.quality = deepCopy(c.quality)
    -- 独立候选表供即时制读取；装备部分已接线，完整战斗与宠物模型仍待验证。
    T.tables.realtimeProgression = deepCopy(PROGRESSION)
    resolvedMode, resolvedFloor, resolvedMainlineCycle, resolvedLayer = nil, nil, nil, nil
    monsterReferenceAdds = nil
    -- 攻速曲线数据源切到即时制 global 副本（表引用、读取实时生效：改副本即改手感）。
    -- 未 build 前 rules 默认兜底读回合制 global，数值一致。
    RULES.atkRateParams = T.tables.global
    built = true
end

-- 对外索引（battle_realtime_core 以 GD.* 习惯使用）。__index 返回单个键的副本值，
-- 首次访问前先触发 build。
T.skillsById = setmetatable({}, { __index = function(_, id)
    if not built then T.build() end
    return T.tables.skills[id]
end })
T.gemsById = setmetatable({}, { __index = function(_, id)
    if not built then T.build() end
    return T.tables.gems[id]
end })
T.monstersById = setmetatable({}, { __index = function(_, id)
    if not built then T.build() end
    return T.tables.monsters[id]
end })

-- cfg：已复制的键走副本，其余（types、texts、items、speedRules…只读枚举/文案）回落 GD.cfg
T.cfg = setmetatable({}, { __index = function(_, key)
    if not built then T.build() end
    local local_ = T.tables[key]
    if local_ ~= nil then return local_ end
    return GD.cfg[key]
end })

T.attrList = setmetatable({}, { __index = function(_, k)
    if not built then T.build() end
    return T.tables.attributes.list[k]
end })
T.baseAttrs = setmetatable({}, { __index = function(_, k)
    if not built then T.build() end
    return T.tables.attributes.base[k]
end })

-- ---------------------------------------------------------------------------
-- 公式函数副本（实现与 gamedata 等价，但读取本模块副本表）
-- ---------------------------------------------------------------------------
local function attributeChance(value, initial, cap, base)
    local v = math.max(0, value or 0)
    local b = math.max(0.000001, base or 0)
    return math.min(cap, initial + (cap - initial) * v / (v + b))
end

function T.critRate(critVal, equipmentRating)
    local g = T.cfg.global
    if equipmentRating then return EquipmentBalance.RatingChance('crit',equipmentRating,g.critCap) end
    return attributeChance(critVal, g.critInitial, g.critCap, g.critBase)
end
--- 即时制攻速曲线：唯一出处在 battle_realtime_rules（atkRateCurve），
--- 默认实现复刻回合制公式，两侧从此可各自演化。
function T.atkSpeed(spd)
    return RULES.atkRateCurve(spd or 0)
end
function T.hitRate(ev, acc)
    local g = T.cfg.global
    local dodge = attributeChance(ev, g.dodgeInitial, g.dodgeCap, (acc or 0) + g.dodgeBase)
    return math.max(g.hitRateMin, math.min(g.hitRateMax, 1 - dodge))
end
function T.dodgeRate(ev, acc)
    return 1 - T.hitRate(ev, acc)
end
function T.effectRate(value)
    local g = T.cfg.global
    return g.effectHitCap * value / (value + g.effectBase)
end
function T.controlResistRate(value)
    local g = T.cfg.global
    return g.controlResistCap * value / (value + g.effectBase)
end
function T.comboRate(value)
    local g = T.cfg.global
    return attributeChance(value, g.comboInitial, g.comboCap, g.effectBase)
end
function T.counterRate(value)
    local g = T.cfg.global
    return attributeChance(value, g.counterInitial, g.counterCap, g.effectBase)
end
function T.lifestealRate(value, equipmentRating)
    local g = T.cfg.global
    if equipmentRating then return EquipmentBalance.RatingChance('lifesteal',equipmentRating,g.lifestealCap) end
    return g.lifestealCap * value / (value + g.effectBase)
end
-- 关卡到成长阶的映射独立于玩家境界：装备落后仍会受到关卡压力。
function T.CandidateLevelForLayer(layer)
    return GD.Equipment.LevelForLayer(layer)
end

function T.CandidateGrowthActive(run)
    local enabled = GD.Equipment.rules.growthCombatEnabled == 1
    if T.candidateGrowthOverride ~= nil then enabled = T.candidateGrowthOverride == true end
    return T.UsesEquipmentProgression(run) and enabled
end

function T.CandidateMonsterStats(run, layer, tier)
    if not T.CandidateGrowthActive(run) then return nil end
    local config = T.cfg.realtimeProgression
    local kind = tier == 'strong' and 'elite' or tier
    local row
    for _, candidate in ipairs(config.monsters) do if candidate.id == kind then row = candidate; break end end
    if not row then return nil end
    local growth = config.growth[T.CandidateLevelForLayer(layer)]
    return {hp=math.max(1,math.floor(row.hpCoefBp*growth.gBp/100000000+0.5)),
        atk=math.max(0,math.floor(row.atkCoefBp*growth.gBp/100000000+0.5)),
        def=math.max(0,math.floor(row.defCoefBp*growth.gBp/100000000+0.5))}
end

function T.CandidateMonsterSkill(run,tier)
    if not T.CandidateGrowthActive(run) then return nil end
    local kind=tier=='strong' and 'elite' or tier
    for _,row in ipairs(T.cfg.realtimeProgression.monsters) do
        if row.id==kind and row.skillIntervalSecBp>0 and row.skillAttackBp>0 then
            return {interval=row.skillIntervalSecBp/10000,attackRate=row.skillAttackBp/10000}
        end
    end
end

function T.defReduction(def, layer)
    local g = T.cfg.global
    local base = assert(g.defBase, "Config.defBase 缺失")
    if GD.session and T.CandidateGrowthActive(GD.session.run) then
        base = T.cfg.realtimeProgression.growth[T.CandidateLevelForLayer(layer)].defBaseTarget
    end
    return math.min(def / (def + base), g.dmgReductionCap)
end

-- ---------------------------------------------------------------------------
-- buff 域（定义读副本表；run.buffState 仍存于 run，两种模式共用同一份运行态）
-- ---------------------------------------------------------------------------
function T.buffModifiers(run)
    local flat, percent, control = {}, {}, {}
    for buffId, state in pairs(run.buffState or {}) do
        local b = T.cfg.buffs[buffId]
        if b and (state.stacks or 0) > 0 and (state.remaining == nil or state.remaining > 0) then
            local stacks = state.stacks
            local bt = GD.cfg.types.buff
            if b.type == bt.attr_flat and b.attrId then
                flat[b.attrId] = (flat[b.attrId] or 0) + (b.value or 0) * stacks
            elseif b.type == bt.attr_percent and b.attrId then
                percent[b.attrId] = (percent[b.attrId] or 0) + ((b.value or 0) / 100) * stacks
            elseif b.type == bt.stun or b.type == bt.silence then
                control[b.type] = true
            end
        end
    end
    return flat, percent, control
end

function T.hasBuff(run, buffType)
    local _, _, control = T.buffModifiers(run)
    return control[buffType] == true
end

function T.advanceBuffs(run)
    for buffId, state in pairs(run.buffState or {}) do
        local b = T.cfg.buffs[buffId]
        if b and b.param1 == 2 and state.remaining then
            state.remaining = state.remaining - 1
            if state.remaining <= 0 then run.buffState[buffId] = nil end
        end
    end
end

function T.activeSustainEffects(run)
    local result = {}
    for buffId, state in pairs(run.buffState or {}) do
        local b = T.cfg.buffs[buffId]
        if b and b.sustainEffect and (state.stacks or 0) > 0
            and (state.remaining == nil or state.remaining > 0) then
            result[#result + 1] = { buffId = buffId, effectId = b.sustainEffect, stacks = state.stacks }
        end
    end
    return result
end

-- ---------------------------------------------------------------------------
-- 属性合成（读副本 attributes + 副本 buffs）
-- ---------------------------------------------------------------------------
function T.computeFinals(alloc, buffs)
    local f = {}
    for _, a in ipairs(T.attrList) do
        local v = assert(T.baseAttrs[a.id], "属性缺少 base: " .. tostring(a.id))
            + (alloc[a.id] or 0) * assert(a.perPoint, "属性缺少 perPoint: " .. tostring(a.id)) / 10000
        if buffs and buffs[a.id] then v = v + buffs[a.id] end
        f[a.id] = v
    end
    return f
end

local function addEquipmentAttributes(f, equipmentStats, passiveBuffs, permanentStats)
    local ratingOdds={crit=0,lifesteal=0}
    local used={}
    local g=T.cfg.global
    local oddsBase={crit=g.critBase,lifesteal=g.effectBase}
    for attr,value in pairs(equipmentStats) do
        local rating=EquipmentBalance.ratings[attr]
        if rating and not rating.toLegacy then ratingOdds[attr]=value
        else f[attr]=(f[attr] or 0)+value*(rating and rating.toLegacy or 1) end
    end
    for attr,value in pairs(passiveBuffs or {}) do
        local primary,rating=EquipmentBalance.primary[attr],EquipmentBalance.ratings[attr]
        if primary then
            local amount=math.min(value,primary.skill)
            f[attr]=(f[attr] or 0)+amount
            used[attr]=math.max(0,amount)
        elseif rating and not rating.toLegacy then
            local points=EquipmentBalance.OddsRating(attr,value,oddsBase[attr])
            local amount=math.min(points,rating.skill)
            ratingOdds[attr]=ratingOdds[attr]+amount
            used[attr]=math.max(0,amount)
        else
            local amount=rating and math.min(value,rating.skill*rating.toLegacy) or value
            f[attr]=(f[attr] or 0)+amount
            if rating then used[attr]=math.max(0,amount/rating.toLegacy) end
        end
    end
    for attr,value in pairs(permanentStats or {}) do
        local primary,rating=EquipmentBalance.primary[attr],EquipmentBalance.ratings[attr]
        local spec=primary or rating
        if spec then
            local amount=math.max(0,math.min(value,spec.skill-(used[attr] or 0)))
            if primary then f[attr]=(f[attr] or 0)+amount
            elseif rating.toLegacy then f[attr]=(f[attr] or 0)+amount*rating.toLegacy
            else ratingOdds[attr]=(ratingOdds[attr] or 0)+amount end
        end
    end
    return ratingOdds
end

function T.computeBattleFinals(run, passiveBuffs, excludeTemporary)
    local equipment= T.UsesEquipmentProgression(run) and GD.main and GD.main.equipmentState
    ---@type table<string, any>
    local f=T.computeFinals(run.alloc,not equipment and passiveBuffs or nil)
    if run.riftPanel or T.UsesHeroGear(run) then
        local panel=run.riftPanel or require("hero_gear_battle").panel()
        local attr=require("hero_attributes")
        f.atk,f.def,f.hp=attr.get(panel,4),attr.get(panel,5),attr.get(panel,6)
        f.heroPanel=panel
    elseif equipment then
        local cfg=T.cfg.realtimeProgression
        local permanent=SkillPermanentStats.Calculate(run,equipment,GD,EquipmentBalance,skillPermanentRules,cfg.growth)
        f.equipmentOdds=addEquipmentAttributes(f,GD.Equipment.Stats(equipment),passiveBuffs,permanent)
        for attr,spec in pairs(EquipmentBalance.primary) do
            f[attr]=math.min(f[attr] or 0,spec.cap)
        end
    end
    ---@type table<string, number>, table<string, number>
    local flat, percent = {}, {}
    if not excludeTemporary then flat, percent = T.buffModifiers(run) end
    for attr, value in pairs(flat or {}) do f[attr] = (f[attr] or 0) + value end
    for attr, value in pairs(percent or {}) do
        f[attr] = (f[attr] or 0) * (1 + value)
        if f.equipmentOdds and f.equipmentOdds[attr] then f.equipmentOdds[attr]=f.equipmentOdds[attr]*(1+value) end
    end
    return f
end

function T.FinalizeEquipmentRatings(stats, percentageAdds)
    local odds=stats.equipmentOdds
    if not odds then return end
    local ratings={}
    local g=T.cfg.global
    local oddsBase={crit=g.critBase,lifesteal=g.effectBase}
    for attr,spec in pairs(EquipmentBalance.ratings) do
        local v=stats[attr] or 0
        local points
        if spec.toLegacy then
            points=v/spec.toLegacy
        else
            points=EquipmentBalance.OddsRating(attr,v,oddsBase[attr])
                +(odds[attr] or 0)*(1+((percentageAdds and percentageAdds[attr]) or 0))
        end
        points=math.max(0,math.min(spec.cap,points))
        ratings[attr]=points
        if spec.toLegacy then stats[attr]=points*spec.toLegacy end
    end
    stats.equipmentRatings=ratings
end

-- 仅正式主线即时制结算掉落；独立模拟和回合制不得写玩家背包。
function T.EquipmentKill(run, monster, rng)
    if T.UsesHeroGear(run) then return end
    if not T.equipmentProgression or GD.EquipmentSaveError() or not GD.main or not GD.main.equipmentState
        or not GD.session or GD.session.mode ~= 'main' or GD.session.run ~= run then return end
    if not monster or monster.alive ~= false or monster.equipmentRewarded then return end
    monster.equipmentRewarded = true
    local state = GD.main.equipmentState
    local options
    if run.layer == 1 then
        if monster.tier == 'boss' then
            options = {suppressEquipment=true}
        elseif monster.tier == 'normal' then
            -- 旧档已有生成记录视作已见过装备，避免重进第一关补发新手掉落。
            local seen = state.introLayerOneEquipmentDrops
            if seen == nil then seen = math.min(3, math.max(0, (state.nextId or 1) - 1)) end
            state.introLayerOneEquipmentDrops = math.max(0, math.min(3, math.floor(tonumber(seen) or 0)))
            options = {forceEquipment=state.introLayerOneEquipmentDrops==0,
                suppressEquipment=state.introLayerOneEquipmentDrops>=3}
        end
    end
    -- 主线由波间掉落弹窗统一处理，空位也等玩家选择。保留首关保底、上限和自动委托。
    options=options or {}
    options.manualWear=true
    local result = GD.Equipment.Kill(state, monster.tier, rng, options)
    if run.layer == 1 and monster.tier == 'normal' and result then
        state.introLayerOneEquipmentDrops = math.min(3, state.introLayerOneEquipmentDrops
            + #(result.items or {}) + (result.autoDismantled or 0))
    end
    GD.RequestCombatSave(run)
    return result
end

function T.EquipmentEffects(run)
    if T.UsesHeroGear(run) then return nil end
    if not T.equipmentProgression or not GD.main or not GD.main.equipmentState or not GD.session
        or GD.session.mode ~= 'main' or GD.session.run ~= run then return nil end
    return GD.Equipment.Effects(GD.main.equipmentState)
end
function T.EquipmentThornsCooldown() return GD.Equipment.rules.thornsCooldownMs / 1000 end
function T.EquipmentLowHpThreshold() return GD.Equipment.rules.lowHpThresholdBp / 10000 end
function T.EquipmentRoundSeconds(run) return T.UsesEquipmentProgression(run) and RULES.secondPerRound or nil end

-- 主动宠物独立使用三维预算。关卡进展决定可用预算，宠物等级继续影响攻击成长。
function T.ActivePetSpec(run, id)
    if not T.UsesEquipmentProgression(run) or not GD.main or not GD.main.equipmentState then return nil end
    local cfg = T.cfg.realtimeProgression
    local def
    for _, row in ipairs(cfg.pets) do if row.id == id and (run.bestLayer or 0) >= row.unlockLayer then def=row;break end end
    if not def then return nil end
    local rules={}
    for _, row in ipairs(cfg.petRules) do rules[row.key]=row.value end
    local growth=cfg.growth
    local top=growth[#growth]
    local current=growth[GD.Equipment.LevelForLayer(run.bestLayer or run.layer or 1)]
    local stats={
        hp=math.max(1,math.floor(EquipmentBalance.primary.hp.pet*current.hpTarget/top.hpTarget+0.5)),
        atk=math.max(1,math.floor(EquipmentBalance.primary.atk.pet*current.atkTarget/top.atkTarget+0.5)),
        def=math.max(0,math.floor(EquipmentBalance.primary.def.pet*current.defTarget/top.defTarget+0.5)),
        acc=EquipmentBalance.petAccuracy*EquipmentBalance.ratings.acc.toLegacy
            *(0.01+0.99*(current.level-1)/math.max(1,#growth-1)),
        evasion=0, petBodyBudget=true,
    }
    return def,rules,stats
end

-- ---------------------------------------------------------------------------
-- 技能槽 / 技能规则（读副本 global / skillRules）
-- ---------------------------------------------------------------------------
function T.skillSlotCount()
    return #assert(T.cfg.global.skillSlotUnlockLayers, "Config 缺少 skillSlotUnlockLayers")
end

function T.slotUnlockLayer(slot)
    local layers = assert(T.cfg.global.skillSlotUnlockLayers, "Config 缺少 skillSlotUnlockLayers")
    return layers[slot] or math.huge
end

function T.isSlotUnlocked(run, slot)
    if T.UsesHeroGear(run) then return false end
    return (run.bestLayer or 0) >= T.slotUnlockLayer(slot)
end

local EMPTY_SKILL_RULE = {}
function T.skillRule(skill)
    local rule=(skill and T.cfg.skillRules.byFamily[skill.familyId]) or EMPTY_SKILL_RULE
    return GD.SkillTree.ApplySkillRule(skill,rule)
end

function T.skillMissingHpAmpCap(skill)
    local rule = T.skillRule(skill)
    return (rule.missingHpAmpCapByQuality and rule.missingHpAmpCapByQuality[skill.quality]) or rule.missingHpAmpCap
end

function T.skillConditionEvent(id, buff)
    return T.cfg.skillRules.conditionEvents[id] or (buff and buff.eventType)
end

function T.skillGemRole(skill)
    if not skill then return "unknown" end
    if skill.passive then return "passive" end
    local heal, shield, reactive = false, false, false
    for _, effect in ipairs(skill.effects or {}) do
        if effect.type == "direct_damage" or effect.type == "lifesteal_damage" then return "damage" end
        heal = heal or effect.type == "heal"
        shield = shield or effect.type == "shield"
        reactive = reactive or effect.type == "thorns"
    end
    return reactive and "reactive" or heal and "heal" or shield and "shield" or "unknown"
end

function T.gemAppliesToSkill(gem, skill)
    if not gem or not skill then return false end
    local additions = T.cfg.skillRules.gemSupport.additions[skill.familyId]
    if additions and additions[gem.kind] then return true end
    if skill.passive then return false end
    if gem.kind == "shouhu" then return skill.trigger and skill.trigger.type == "on_hit_taken" end
    for _, effect in ipairs(skill.effects or {}) do
        local direct = effect.type == "direct_damage" or effect.type == "lifesteal_damage"
        if (gem.kind == "lianzhan" or gem.kind == "pojia" or gem.kind == "lieshou" or gem.kind == "shisheng") and direct then return true end
        if gem.kind == "shisheng" and (effect.type == "thorns" or effect.damageOnControlFailRate) then return true end
        if gem.kind == "zhuixing" and direct and (effect.canCrit or effect.critPower) then return true end
    end
    return false
end

function T.gemBonus(run, slot, kind)
    local skill = T.skillsById[(run.equip or {})[slot]]
    if not T.gemAppliesToSkill({ kind = kind }, skill) then return 0 end
    local sum = 0
    for _, entry in ipairs((run.gemSlots or {})[tostring(slot)] or {}) do
        local gem = T.gemsById[GD.skillGemId(entry)]
        if gem and gem.kind == kind then sum = sum + gem.power / 10000 end
    end
    return sum
end

-- ---------------------------------------------------------------------------
-- 层数解析 / 怪物成长（实现复制自 gamedata，读副本表；缓存变量在文件顶部声明，
-- 与 build() 清缓存指向同一组 upvalue）
-- ---------------------------------------------------------------------------
local function roundDiv10Even(n)
    local q, rem = n // 10, n % 10
    if rem > 5 or (rem == 5 and q % 2 ~= 0) then return q + 1 end
    return q
end

local function mainlineWaveIds(waveSet, floor)
    local rule = T.cfg.realtimeProgression.mainlineWaves[1]
    local cycleLayer = (floor - 1) % rule.cycleLayers + 1
    local finalType = cycleLayer == rule.eliteLayer and "elite"
        or cycleLayer == rule.bossLayer and "boss" or nil
    local normalCount = rule.maxWaves - (finalType and 1 or 0)
    local waveIds, finalWaveId = {}, nil
    for _, id in ipairs(waveSet) do
        local waveType = T.cfg.waves[id].type
        if waveType == "normal" and #waveIds < normalCount then
            waveIds[#waveIds + 1] = id
        elseif waveType == finalType and not finalWaveId then
            finalWaveId = id
        end
    end
    assert(#waveIds == normalCount, "即时制主线普通波不足")
    if finalType then waveIds[#waveIds + 1] = assert(finalWaveId, "即时制主线缺少末波 " .. finalType) end
    return waveIds
end

-- 试炼怪物强度仍参考原主线波组，以免主线排波调整改变试炼强度。
function T.resolveLayer(mode, floor, legacyMainlineWaves)
    mode = mode == "trial" and "trial" or "main"
    assert(type(floor) == "number" and floor >= 1 and floor % 1 == 0, "层数必须为正整数")
    -- 前两层沿用原表的波数、顺序和指定替换。
    local mainlineCycle = mode == "main" and floor > 2 and not legacyMainlineWaves
    if resolvedMode == mode and resolvedFloor == floor and resolvedMainlineCycle == mainlineCycle then
        return resolvedLayer
    end
    local rules = assert(T.cfg.layers[mode], "模式缺少 Layer 规则")
    local base
    for _, rule in ipairs(rules.base) do
        if floor >= rule.startLayer and (not rule.endLayer or floor <= rule.endLayer) then
            base = rule
            break
        end
    end
    assert(base, "Layer 基础规则未覆盖第 " .. floor .. " 层")
    local tune
    for _, rule in ipairs(rules.tune) do
        if rule.startLayer == floor then tune = rule break end
    end
    local themeCodes = (tune and tune.themeCodes) or base.themeCodes
    local anchor = (tune and tune.themeCodes) and floor or base.startLayer
    local theme = themeCodes[(floor - anchor) % #themeCodes + 1]
    local waveSet = assert(T.cfg.waveSets[theme], "缺少 Wave 波组 " .. theme)
    local waveIds
    if mainlineCycle then
        waveIds = mainlineWaveIds(waveSet, floor)
    else
        local wavePick = (tune and tune.wavePick) or base.wavePick
        local waveCount = (tune and tune.waveCount) or base.waveCount
        waveIds = {}
        for _, id in ipairs(waveSet) do
            if wavePick == "all" or T.cfg.waves[id].type == "normal" then
                waveIds[#waveIds + 1] = id
                if #waveIds == waveCount then break end
            end
        end
        assert(#waveIds == waveCount, "Layer 波数不足：" .. theme)
        for _, rule in ipairs({ base, tune or {} }) do
            for _, swap in ipairs(rule.waveSwap or {}) do
                assert(swap[1] >= 1 and swap[1] <= waveCount and T.cfg.waves[swap[2]], "Layer.waveSwap 无效")
                waveIds[swap[1]] = swap[2]
            end
        end
    end
    local t = floor - 1
    local add = {}
    for _, key in ipairs({ "hp", "atk", "def", "spd" }) do
        local linear = base[key .. "Linear"]
        local quad10 = base[key .. "Quad10"]
        local value = roundDiv10Even(10 * linear * t + quad10 * t * t)
            + ((base.add or {})[key] or 0) + (((tune or {}).add or {})[key] or 0)
        if value ~= 0 then add[key] = value end
    end
    for _, rule in ipairs({ base, tune or {} }) do
        for key, value in pairs(rule.add or {}) do
            if key ~= "hp" and key ~= "atk" and key ~= "def" and key ~= "spd" then
                add[key] = (add[key] or 0) + value
            end
        end
    end
    local result = {
        theme = theme, waveIds = waveIds, waveCount = #waveIds, add = add,
        normalAtkMultiplier = (tune and tune.normalAtkMultiplier) or base.normalAtkMultiplier,
        bossAtkMultiplier = (tune and tune.bossAtkMultiplier) or base.bossAtkMultiplier,
    }
    for _, tier in ipairs({ "normal", "elite", "strong", "boss" }) do
        for _, stat in ipairs({ "Atk", "Hp", "Def" }) do
            local key = tier .. stat .. "Multiplier"
            result[key] = (tune and tune[key]) or base[key]
        end
    end
    resolvedMode, resolvedFloor, resolvedMainlineCycle, resolvedLayer = mode, floor, mainlineCycle, result
    return result
end

--- 层主题解析的便捷别名：mode 缺省沿用会话模式。
function T.theme(mode, floor)
    return T.resolveLayer(mode, floor)
end

function T.MainlineMonsterTuning(floor, tier)
    local config = T.cfg.mainlineBalance
    local anchors = config and config.tiers[tier]
    if not anchors or floor < config.firstLayer then return nil end
    if not monsterReferenceAdds then
        monsterReferenceAdds = {}
        for _, theme in ipairs(config.referenceThemes) do
            for _, waveId in ipairs(assert(T.cfg.waveSets[theme], "怪物强度基准缺少主题波组")) do
                local wave = T.cfg.waves[waveId]
                local adds = monsterReferenceAdds[wave.type] or {}
                monsterReferenceAdds[wave.type] = adds
                for _, stat in ipairs({ "hp", "atk", "def" }) do
                    adds[stat] = math.max(adds[stat] or 0, (wave.add or {})[stat] or 0)
                end
            end
        end
    end
    local left, right = anchors[1], anchors[#anchors]
    for index = 2, #anchors do
        if floor <= anchors[index].layer then left, right = anchors[index - 1], anchors[index]; break end
    end
    local progress = right.layer == left.layer and 1 or math.min(1, math.max(0, (floor - left.layer) / (right.layer - left.layer)))
    local multipliers = {}
    for _, stat in ipairs({ "hp", "atk", "def" }) do multipliers[stat] = left[stat] + (right[stat] - left[stat]) * progress end
    return multipliers, monsterReferenceAdds[tier]
end

function T.TrialMonsterMultiplier(layer)
    local rule = T.cfg.trialBalance
    local progress = math.min(1, math.max(0, (layer - rule.firstLayer) / (rule.capLayer - rule.firstLayer)))
    return rule.firstMultiplier + (rule.maxMultiplier - rule.firstMultiplier) * progress
end

-- ---------------------------------------------------------------------------
-- 元系统透传：TXT/存档/会话/掉落/广告等，__index 回落 GD 本体。
-- ---------------------------------------------------------------------------
setmetatable(T, { __index = GD })

return T
