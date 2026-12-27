-- ============================================================================
-- balance_sim.lua  战斗数值模拟器（设计文档 18.17）
--
-- 复用正式 Battle 逻辑，输出可复现的技能组合推图结果：
--   1) 20 技能两两组合矩阵（用于快速筛查技能协同/失衡）
--   2) 典型六槽构筑（用于验证完整推图曲线）
--
-- 作为 headless 入口运行：
--   dotnet .../Luban.dll ...（数据校验）
--   Maker 远程构建时将 entry 指向 balance_sim.lua
-- ============================================================================
local GD = require("gamedata")
local Battle = require("battle")
local Builds = require("builds")
local M = {}

-- 模拟器固定步长与近战移动配置（0.3 秒）对齐；回合和技能冷却仍由正式 Battle 逻辑推进。
local DT = 0.3
local PAIR_MAX_SECONDS = 90
-- 主线死亡重试会经历多轮“击杀→加点→重开”，必须保留足够时间推进到技能槽解锁层。
-- 典型构筑以“累计获得属性点”作为终止条件；这里只按预算给足模拟步数，
-- 防止异常状态导致协程永不结束，不作为测试时长或平衡结论。
-- 5000/10000 点档此前分别只给 10万/20万模拟秒，慢构筑未达到目标便超时；
-- 高档增加安全预算，1000 点档仍沿用原上限，避免低档等待被放大。
local BUILD_SAFETY_FRAMES_PER_POINT = { [1000] = 100, [5000] = 1000, [10000] = 1000 }
local PAIR_TARGET_LAYER = 2
---@type number[]
local BUILD_POINT_BUDGETS = { 1000, 5000, 10000 }

local function allocOf(hp, atk, def, spd, crit, acc, evasion, effectHit, controlResist, lifesteal, combo, counter)
    return {
        hp = hp or 0, atk = atk or 0, def = def or 0, spd = spd or 0,
        crit = crit or 0, acc = acc or 0, evasion = evasion or 0,
        effectHit = effectHit or 0, controlResist = controlResist or 0,
        lifesteal = lifesteal or 0, combo = combo or 0, counter = counter or 0,
    }
end

-- 统一测试基准：使用 trial 规则，bestLayer 从第1层开始，技能槽严格按正式推层规则解锁。
-- 属性点是测试输入，不代表线上推荐配点；构筑中的后置技能只在达到对应层数后生效。
---@type table<string, any>[]
local PROFILES = {
    -- 三档只表达投入倾向，具体属性由构筑的技能联动计划决定。
    { id = "starter", bestLayer = 1, modifiers = { hp = 1.30, def = 1.25, evasion = 1.15, atk = 0.90, spd = 0.90, crit = 0.85, acc = 0.90 } },
    { id = "mid", bestLayer = 1, modifiers = { hp = 1.00, atk = 1.00, def = 1.00, spd = 1.00, crit = 1.00, acc = 1.00, evasion = 1.00 } },
    { id = "late", bestLayer = 1, modifiers = { atk = 1.15, spd = 1.10, crit = 1.20, acc = 1.15, hp = 0.90, def = 0.90, evasion = 0.95 } },
}

local function buildProfile(build, profile)
    local weights = {}
    for attr, weight in pairs(build.weights or {}) do
        weights[attr] = weight * (profile.modifiers[attr] or 1.0)
    end
    return {
        id = profile.id,
        buildName = build.id,
        bestLayer = profile.bestLayer,
        weights = weights,
    }
end

local function autoSpend(run, profile)
    local weights = {}
    for attr, weight in pairs(profile.weights or {}) do
        -- 前5层仍偏重攻击，第6层起恢复构筑原始权重。
        weights[attr] = weight
        if (run.layer or 1) <= 5 and attr == "atk" then
            weights[attr] = weight * 2.25
        end
    end
    local totalWeight = 0
    for _, weight in pairs(weights) do totalWeight = totalWeight + weight end
    while (run.free or 0) > 0 and totalWeight > 0 do
        local bestAttr, bestRatio
        for attr, weight in pairs(weights) do
            if weight > 0 then
                local ratio = (run.alloc[attr] or 0) / weight
                if not bestRatio or ratio < bestRatio then
                    bestAttr, bestRatio = attr, ratio
                end
            end
        end
        if not bestAttr then break end
        run.alloc[bestAttr] = (run.alloc[bestAttr] or 0) + 1
        run.free = run.free - 1
    end
end

local function copyEquip(source)
    local equip = GD.defaultEquip()
    for i = 1, math.min(#equip, #source) do equip[i] = source[i] or "" end
    return equip
end

local function copyAlloc(source)
    local alloc = {}
    for attr, value in pairs(source or {}) do alloc[attr] = value end
    return alloc
end

local function makeRun(profile, equip, seed, qualityProgression)
    local initialEquip = qualityProgression and GD.defaultEquip() or copyEquip(equip)
    return {
        -- 使用主线主题与死亡重试规则，但不写入正式主线存档。
        mode = "main_sim",
        layer = 1,
        bestLayer = profile.bestLayer,
        bestWave = 0,
        free = 0,
        alloc = allocOf(),
        bag = {},
        equip = initialEquip,
        locked = {},
        dex = {},
        kills = 0,
        simSeed = seed,
    }
end

local function simulate(profile, equip, seed, pointBudget, trace, yieldEvery, pointFloorOverride, tierOnly, simOptions)
    simOptions = simOptions or {}
    local qualityProgression = simOptions.qualityProgression == true
    local run = makeRun(profile, equip, seed, qualityProgression)
    local b = Battle.new(run)
    local pointFloor = pointFloorOverride or math.max(0, pointBudget - 1000)
    local metric = {
        profile = profile.id,
        build = table.concat(equip, "+"),
        seconds = 0,
        layers = 0,
        wave = 0,
        kills = 0,
        casts = 0,
        damageToMonsters = 0,
        damageToPlayer = 0,
        monsterHits = 0,
        lastMonsterDamage = 0,
        waveHits = 0,
        waveStartTime = 0,
        waveStartRound = 0,
        waveStartDamageToMonsters = 0,
        waveStartDamageToPlayer = 0,
        waveStartCasts = 0,
        waveRoundsCount = 0,
        waveRoundsTotal = 0,
        waveRoundsMin = nil,
        waveRoundsMax = 0,
        waveCastTotal = 0,
        waveRoundBuckets = {},
        tierWaveRoundBuckets = {},
        tierRoundDamageBuckets = {},
        waveTypeStats = {},
        skillBooksDroppedByQuality = {},
        skillBooksSynthesizedByQuality = {},
        skillCastsByQuality = {},
        qualityTierWaveRounds = {},
        candidateHpScaleByTier = {},
        conditionBuffTriggers = {},
        conditionBuffConsumes = {},
        bondEvents = {},
        autoSynthConsumed = 0,
        autoEquipChanges = 0,
        maxEquippedQualityOrder = 0,
        maxEquippedQualityId = "",
        activeBondsSeen = {},
        tierWaveCount = 0,
        tierWaveCastTotal = 0,
        wavePointStart = 0,
        status = "timeout",
        attributeBudget = pointBudget,
        earnedPoints = 0,
    }
    local planSlots, targetFamilies = {}, {}
    if qualityProgression then
        for slot = 1, #equip do
            local source = GD.skillsById[equip[slot]]
            local familyId = source and source.familyId
            planSlots[slot] = familyId
            if familyId then targetFamilies[familyId] = true end
        end
    end
    local synthRngState = (seed + 104729) % 2147483646 + 1
    local synthRng = {
        range = function(_, low, high)
            synthRngState = (synthRngState * 48271) % 2147483647
            return low + (synthRngState % (high - low + 1))
        end,
    }
    local function trackQualityLoadout()
        if not qualityProgression then return end
        for slot = 1, GD.skillSlotCount() do
            local sid = run.equip[slot]
            local skill = sid and GD.skillsById[sid]
            local order = skill and (GD.qOrder[skill.quality] or 0) or 0
            if order > metric.maxEquippedQualityOrder then
                metric.maxEquippedQualityOrder = order
                metric.maxEquippedQualityId = skill.quality
            end
        end
        for _, bond in ipairs(b:activeSkillBonds()) do
            metric.activeBondsSeen[tostring(bond.id)] = true
        end
    end
    local function equippedQualityOrder()
        local maxOrder = 0
        for slot = 1, GD.skillSlotCount() do
            local sid = run.equip[slot]
            local skill = sid and GD.skillsById[sid]
            maxOrder = math.max(maxOrder, skill and (GD.qOrder[skill.quality] or 0) or 0)
        end
        return maxOrder
    end
    local function applyQualityProgressionPolicy()
        if not qualityProgression then return end
        local consumed, produced = GD.autoSynthesize(run, synthRng)
        metric.autoSynthConsumed = metric.autoSynthConsumed + (consumed or 0)
        for _, sid in ipairs(produced or {}) do
            local skill = GD.skillsById[sid]
            if skill then
                local quality = skill.quality
                metric.skillBooksSynthesizedByQuality[quality] = (metric.skillBooksSynthesizedByQuality[quality] or 0) + 1
            end
        end

        -- 演练策略：只使用真实掉落/合成入包的技能；优先补齐预设家族，再用已获得技能填空槽。
        for slot = 1, GD.skillSlotCount() do
            if GD.isSlotUnlocked(run, slot) then
                local desiredFamily = planSlots[slot]
                local currentId = run.equip[slot]
                local current = currentId ~= "" and GD.skillsById[currentId] or nil
                local choice, choiceOrder
                if desiredFamily then
                    for _, entry in ipairs(run.bag) do
                        local candidate = GD.skillsById[entry.skillId]
                        local order = candidate and GD.qOrder[candidate.quality] or 0
                        if candidate and candidate.familyId == desiredFamily and order > (choiceOrder or -1) then
                            choice, choiceOrder = candidate.id, order
                        end
                    end
                    if current and current.familyId == desiredFamily
                        and (not choice or (GD.qOrder[current.quality] or 0) >= choiceOrder) then
                        choice = nil
                    end
                end
                if not current and not choice then
                    for _, entry in ipairs(run.bag) do
                        local candidate = GD.skillsById[entry.skillId]
                        local order = candidate and GD.qOrder[candidate.quality] or 0
                        if candidate and not targetFamilies[candidate.familyId]
                            and order > (choiceOrder or -1) then
                            choice, choiceOrder = candidate.id, order
                        end
                    end
                end
                if choice then
                    if currentId ~= "" then GD.unequipSkill(run, slot) end
                    local ok = GD.equipSkill(run, choice, slot)
                    if ok then
                        metric.autoEquipChanges = metric.autoEquipChanges + 1
                        b.skillState[slot] = nil
                    end
                end
            end
        end
        b:applyPassives()
        b:syncUnlockedSkillStates()
        trackQualityLoadout()
    end
    local function bindEvents()
    b.events.onWave = function(wave, tier, monsters)
        metric.wave = wave
        metric.waveType = tier or "normal"
        local hpScale = qualityProgression and simOptions.tierHpScales
            and simOptions.tierHpScales[metric.waveType]
        local normalPressure = qualityProgression and metric.waveType == "normal"
            and simOptions.normalHpPressure
        if normalPressure then
            local spentPoints = 0
            for _, value in pairs(run.alloc or {}) do spentPoints = spentPoints + math.max(0, value or 0) end
            local pointRatio = math.max(0, math.min(1, (spentPoints - 1000) / 9000))
            local layerRange = math.max(1, (normalPressure.maxLayer or 240) - (normalPressure.startLayer or 35))
            local layerRatio = math.max(0, math.min(1,
                (b.layer - (normalPressure.startLayer or 35)) / layerRange))
            hpScale = 1 + (normalPressure.pointMultiplier or 0) * pointRatio
                + (normalPressure.layerMultiplier or 0) * layerRatio
        end
        if hpScale and hpScale > 0 and hpScale ~= 1 then
            local scaleStat = metric.candidateHpScaleByTier[metric.waveType]
                or { sum = 0, count = 0, max = 0 }
            scaleStat.sum = scaleStat.sum + hpScale
            scaleStat.count = scaleStat.count + 1
            scaleStat.max = math.max(scaleStat.max, hpScale)
            metric.candidateHpScaleByTier[metric.waveType] = scaleStat
            for _, monster in ipairs(monsters or {}) do
                monster.hp = math.max(1, math.floor(monster.hp * hpScale + 0.5))
                monster.maxHp = monster.hp
            end
        end
        metric.waveHits = 0
        metric.waveStartTime = metric.seconds
        metric.waveStartRound = b.round or 0
        metric.waveStartCasts = metric.casts
        metric.wavePointStart = metric.earnedPoints
        metric.waveEquippedQualityOrder = equippedQualityOrder()
        metric.waveStartDamageToMonsters = metric.damageToMonsters
        metric.waveStartDamageToPlayer = metric.damageToPlayer
        if trace then
            local ps = b:playerStats()
            local unlocked = 0
            for slot = 1, GD.skillSlotCount() do
                if GD.isSlotUnlocked(run, slot) then unlocked = unlocked + 1 end
            end
            local mons = {}
            for _, mon in ipairs(monsters or {}) do
                mons[#mons + 1] = string.format("%s:生命%d/攻击%d/防御%d",
                    mon.name or mon.tid, mon.hp, mon.atk, mon.def)
            end
            print(string.format("[战斗诊断] 构筑=%s 档位=%s 层=%d 波=%d 类型=%s 开始时间=%.1f 玩家=生命%d/攻击%d/防御%d/速度%d 技能槽=%d/%d 怪物=%s",
                profile.id, table.concat(equip, "+"), b.layer, wave, tier or "普通",
                metric.seconds,
                ps.hp, ps.atk, ps.def, ps.spd, unlocked, GD.skillSlotCount(),
                table.concat(mons, "；")))
        end
    end
    b.events.onWaveClear = function(wave)
        -- 同一行动轮立即清场也按 1 回合统计，避免出现没有玩家意义的 0 回合。
        local rounds = math.max(1, (b.round or 0) - (metric.waveStartRound or 0))
        local waveCasts = math.max(0, metric.casts - (metric.waveStartCasts or 0))
        metric.waveRoundsCount = metric.waveRoundsCount + 1
        metric.waveRoundsTotal = metric.waveRoundsTotal + rounds
        metric.waveRoundsMin = metric.waveRoundsMin and math.min(metric.waveRoundsMin, rounds) or rounds
        metric.waveRoundsMax = math.max(metric.waveRoundsMax, rounds)
        metric.waveCastTotal = metric.waveCastTotal + waveCasts
        metric.waveRoundBuckets[rounds] = (metric.waveRoundBuckets[rounds] or 0) + 1
        if qualityProgression then
            local qualityKey = "q" .. tostring(metric.waveEquippedQualityOrder or 0)
            local tierStats = metric.qualityTierWaveRounds[qualityKey]
            if not tierStats then tierStats = {}; metric.qualityTierWaveRounds[qualityKey] = tierStats end
            local typeStats = tierStats[metric.waveType] or { waves = 0, rounds = {} }
            typeStats.waves = typeStats.waves + 1
            typeStats.rounds[rounds] = (typeStats.rounds[rounds] or 0) + 1
            tierStats[metric.waveType] = typeStats
        end
        if metric.wavePointStart >= pointFloor then
            metric.tierWaveCount = metric.tierWaveCount + 1
            metric.tierWaveRoundBuckets[rounds] = (metric.tierWaveRoundBuckets[rounds] or 0) + 1
            metric.tierWaveCastTotal = metric.tierWaveCastTotal + waveCasts
            local bucket = metric.tierRoundDamageBuckets[rounds]
            if not bucket then
                bucket = { waves = 0, seconds = 0, playerDamage = 0, enemyDamage = 0 }
                metric.tierRoundDamageBuckets[rounds] = bucket
            end
            bucket.waves = bucket.waves + 1
            bucket.seconds = bucket.seconds + math.max(DT, metric.seconds - (metric.waveStartTime or metric.seconds))
            bucket.playerDamage = bucket.playerDamage + math.max(0, metric.damageToMonsters - metric.waveStartDamageToMonsters)
            bucket.enemyDamage = bucket.enemyDamage + math.max(0, metric.damageToPlayer - metric.waveStartDamageToPlayer)
            local typeStats = metric.waveTypeStats[metric.waveType] or {
                waves = 0, totalRounds = 0, minRounds = rounds, maxRounds = rounds,
                playerDamage = 0, enemyDamage = 0, rounds = {},
            }
            typeStats.waves = typeStats.waves + 1
            typeStats.totalRounds = typeStats.totalRounds + rounds
            typeStats.minRounds = math.min(typeStats.minRounds, rounds)
            typeStats.maxRounds = math.max(typeStats.maxRounds, rounds)
            typeStats.rounds[rounds] = (typeStats.rounds[rounds] or 0) + 1
            typeStats.playerDamage = typeStats.playerDamage
                + math.max(0, metric.damageToMonsters - metric.waveStartDamageToMonsters)
            typeStats.enemyDamage = typeStats.enemyDamage
                + math.max(0, metric.damageToPlayer - metric.waveStartDamageToPlayer)
            metric.waveTypeStats[metric.waveType] = typeStats
        end
        if trace then print(string.format("[战斗诊断] 构筑=%s 层=%d 波=%d 已清空 用时=%.1f 本波命中=%d 击杀=%d",
            profile.id, b.layer, wave, metric.seconds - metric.waveStartTime, metric.waveHits, run.kills or 0)) end
    end
    b.events.onLayerClear = function(newLayer)
        metric.layers = newLayer - 1
        applyQualityProgressionPolicy()
    end
    b.events.onKill = function(_, reward)
        metric.kills = metric.kills + 1
        metric.earnedPoints = metric.earnedPoints + reward
        autoSpend(run, profile)
    end
    b.events.onSkillCast = function(_, skill)
        metric.casts = metric.casts + 1
        if qualityProgression and skill and skill.quality then
            local quality = skill.quality
            metric.skillCastsByQuality[quality] = (metric.skillCastsByQuality[quality] or 0) + 1
        end
    end
    b.events.onDrop = function(itemId)
        if not qualityProgression then return end
        local item = GD.cfg.items[itemId]
        local skillCode = item and item.type == GD.cfg.types.item.skill_book
            and GD.cfg.skills.byId[item.parameter] or nil
        local skill = skillCode and GD.skillsById[skillCode] or nil
        if skill then
            local quality = skill.quality
            metric.skillBooksDroppedByQuality[quality] = (metric.skillBooksDroppedByQuality[quality] or 0) + 1
        end
        applyQualityProgressionPolicy()
    end
    b.events.onConditionBuff = function(buffId)
        if qualityProgression then
            local id = tostring(buffId)
            metric.conditionBuffTriggers[id] = (metric.conditionBuffTriggers[id] or 0) + 1
        end
    end
    b.events.onConditionConsumed = function(buffId)
        if qualityProgression then
            local id = tostring(buffId)
            metric.conditionBuffConsumes[id] = (metric.conditionBuffConsumes[id] or 0) + 1
        end
    end
    b.events.onBattleEvent = function(eventType)
        if qualityProgression and type(eventType) == "string" and eventType:find("bond_", 1, true) then
            metric.bondEvents[eventType] = (metric.bondEvents[eventType] or 0) + 1
        end
    end
    b.events.onMonsterHurt = function(monster, damage)
        local hitDamage = math.max(0, damage or 0)
        local effectiveDamage = math.min(hitDamage, math.max(0, (monster.hp or 0) + hitDamage))
        metric.damageToMonsters = metric.damageToMonsters + effectiveDamage
        metric.monsterHits = metric.monsterHits + 1
        metric.waveHits = metric.waveHits + 1
        metric.lastMonsterDamage = damage or 0
    end
    b.events.onPlayerHurt = function(damage)
        local hitDamage = math.max(0, damage or 0)
        local effectiveDamage = math.min(hitDamage, math.max(0, (b.player and b.player.hp or 0) + hitDamage))
        metric.damageToPlayer = metric.damageToPlayer + effectiveDamage
    end
    end
    bindEvents()

    local safetyFramesPerPoint = BUILD_SAFETY_FRAMES_PER_POINT[pointBudget] or 100
    local maxFrames = math.max(100000, math.floor(pointBudget * safetyFramesPerPoint))
    local retries = 0
    local simulatedTicks = 0
    local nextYieldTick = yieldEvery
    while simulatedTicks < maxFrames do
        local elapsed, ticks = b:AdvanceSimulationEvent(DT, maxFrames - simulatedTicks)
        simulatedTicks = simulatedTicks + ticks
        metric.seconds = metric.seconds + elapsed
        if metric.earnedPoints >= pointBudget then
            metric.status = "达成属性点"
            break
        end
        if b.state == "dead" then
            retries = retries + 1
            -- 主线规则：死亡回到当前层第1波，保留 run.free/alloc/bestLayer。
            run.startWave = 1
            b = Battle.new(run)
            bindEvents()
        end
        if yieldEvery and simulatedTicks >= nextYieldTick then
            coroutine.yield(false)
            nextYieldTick = simulatedTicks + yieldEvery
        end
    end
    metric.wave = math.max(metric.wave, b.wave or 0)
    metric.layers = math.max(metric.layers, run.layer - 1)
    metric.kills = math.max(metric.kills, run.kills or 0)
    metric.retries = retries
    metric.free = run.free or 0
    metric.alloc = copyAlloc(run.alloc)
    metric.hpPct = b.player and (b.player.hp / math.max(1, b.player.maxHp)) or 0
    metric.unlockedSlots = 0
    metric.skillSlots = {}
    local active = {}
    for slot = 1, GD.skillSlotCount() do
        metric.skillSlots[slot] = ""
        if GD.isSlotUnlocked(run, slot) then
            metric.unlockedSlots = metric.unlockedSlots + 1
            metric.skillSlots[slot] = run.equip[slot] or ""
            if run.equip[slot] and run.equip[slot] ~= "" then active[#active + 1] = run.equip[slot] end
        end
    end
    metric.activeBuild = table.concat(active, "+")
    trackQualityLoadout()
    if tierOnly then metric.waveRoundBuckets = metric.tierWaveRoundBuckets end
    local attrOrder = { "hp", "atk", "def", "spd", "crit", "acc", "evasion", "effectHit", "controlResist", "lifesteal", "combo", "counter" }
    local allocParts = {}
    for _, attr in ipairs(attrOrder) do
        allocParts[#allocParts + 1] = attr .. "=" .. tostring(metric.alloc[attr] or 0)
    end
    metric.allocText = table.concat(allocParts, ";")
    local slotParts = {}
    for slot = 1, GD.skillSlotCount() do
        slotParts[#slotParts + 1] = tostring(slot) .. "=" .. tostring(metric.skillSlots[slot] or "")
    end
    metric.slotsText = table.concat(slotParts, ";")
    local waveBucketParts = {}
    for rounds = 1, metric.waveRoundsMax do
        local count = metric.tierWaveRoundBuckets[rounds] or 0
        if count > 0 then
            local bucket = metric.tierRoundDamageBuckets[rounds]
            local totalRounds = rounds * count
            local playerDamagePerRound = math.floor((bucket and bucket.playerDamage or 0) / totalRounds + 0.5)
            local enemyDamagePerRound = math.floor((bucket and bucket.enemyDamage or 0) / totalRounds + 0.5)
            waveBucketParts[#waveBucketParts + 1] = string.format(
                "%d回合：%d波（我方每回合伤害=%d，敌方每回合伤害=%d）",
                rounds, count, playerDamagePerRound, enemyDamagePerRound)
        end
    end
    local typeParts = {}
    for _, waveType in ipairs({"normal", "elite", "strong", "boss"}) do
        local s = metric.waveTypeStats[waveType]
        if s and s.waves > 0 then
            typeParts[#typeParts + 1] = string.format("%s %d波：回合%d-%d/均%.1f，我方伤害/回合%d，敌方伤害/回合%d",
                GD.waveTypeLabel(waveType), s.waves, s.minRounds, s.maxRounds, s.totalRounds / s.waves,
                math.floor(s.playerDamage / s.totalRounds + .5),
                math.floor(s.enemyDamage / s.totalRounds + .5))
        end
    end
    local pointCeiling = pointBudget
    metric.waveStatsText = string.format("窗口%d-%d点；样本%d波；每回合伤害=单波有效总伤害/该波回合数，再按波数取平均；",
        pointFloor, pointCeiling, metric.tierWaveCount)
        .. table.concat(waveBucketParts, "；") .. "；按战斗类型：" .. table.concat(typeParts, "；")
        .. string.format("；技能触发：%d次", metric.tierWaveCastTotal)
    print(string.format("[BALANCE],波回合汇总,%d,%s,%s,%s",
        pointBudget, profile.buildName, profile.id, metric.waveStatsText))
    if trace then
        local current = {}
        for _, mon in ipairs(b.monsters or {}) do
            if mon.alive then current[#current + 1] = string.format("%s:生命%d/%d",
                mon.name or mon.tid, mon.hp, mon.maxHp) end
        end
        local action = b.action
        local actionWho = action and action.who and (action.who.__isPlayer and "玩家" or action.who.name) or "无"
        local actionTarget = action and action.target and action.target.name or "无"
        local actionTargetAlive = action and action.target and tostring(action.target.alive) or "无"
        local actionPhase = action and action.phase or "无"
        local queueSize = b.turnQueue and #b.turnQueue or 0
        print(string.format("[战斗诊断] 结束 构筑=%s 层=%d 波=%d 用时=%.1f 状态=%s 属性点=%d/%d 玩家生命=%d/%d 回合=%d 普攻次数=%d 命中次数=%d 最近伤害=%d 施法=%d 重试=%d 剩余点=%d 当前怪物=%s",
            profile.id, run.layer, b.wave, metric.seconds, metric.status, metric.earnedPoints, pointBudget,
            b.player and b.player.hp or 0, b.player and b.player.maxHp or 0,
            b.round or 0, b.atkCounter or 0, metric.monsterHits, metric.lastMonsterDamage,
            metric.casts, metric.retries, metric.free, table.concat(current, "；")))
        print(string.format("[战斗诊断] 卡点 状态=%s 行动阶段=%s 行动者=%s 目标=%s 目标存活=%s 队列=%d/%d 待施法=%s 行动计时=%.2f",
            b.state or "无", actionPhase, actionWho, actionTarget, actionTargetAlive,
            queueSize, b.turnIdx or 0, tostring(b.pendingCast ~= nil), action and action.timer or 0))
    end
    return metric
end

local function csv(value)
    local s = tostring(value or "")
    if s:find("[,\"]") then return '"' .. s:gsub('"', '""') .. '"' end
    return s
end

local function printMetric(m, kind)
    print("[BALANCE]," .. table.concat({
        kind, csv(m.profile), csv(m.build), csv(m.attributeBudget), csv(m.earnedPoints),
        string.format("%.2f", m.seconds), m.layers, m.wave, m.kills, m.casts,
        string.format("%.2f", m.hpPct), m.status,
        csv(m.waveStatsText),
    }, ","))
end

local function allSkillIds()
    local ids = {}
    for _, sk in ipairs(GD.cfg.skills.list) do ids[#ids + 1] = sk.id end
    table.sort(ids)
    return ids
end

local function curatedBuilds()
    return Builds.list
end

-- 按网页版的预算→构筑→档位顺序提供63组战斗演练输入，供游戏内逐场播放。
function M.TestScenarioCount()
    return #curatedBuilds() * #PROFILES * #BUILD_POINT_BUDGETS
end

function M.GetTestScenario(index)
    local builds = curatedBuilds()
    local perBudget = #builds * #PROFILES
    assert(index >= 1 and index <= perBudget * #BUILD_POINT_BUDGETS, "战斗演练方案索引越界")
    local budgetIndex = math.floor((index - 1) / perBudget) + 1
    local withinBudget = (index - 1) % perBudget
    local buildIndex = math.floor(withinBudget / #PROFILES) + 1
    local profileIndex = (withinBudget % #PROFILES) + 1
    local build, profile = builds[buildIndex], PROFILES[profileIndex]
    local pointBudget = BUILD_POINT_BUDGETS[budgetIndex]
    local run = { alloc = allocOf(), free = pointBudget, layer = 1 }
    autoSpend(run, buildProfile(build, profile))
    local buildNames = {
        starter_safe = "安全续航构筑", attack_cycle = "攻击循环构筑", crit_burst = "暴击爆发构筑",
        sustain_kill = "击杀续航构筑", hp_tank = "生命坦克构筑", speed_chain = "速度连击构筑",
        boss_break = "破王构筑",
    }
    local profileNames = { starter = "稳态联动", mid = "均衡联动", late = "极限联动" }
    return {
        id = index, buildName = build.id, buildNameText = buildNames[build.id] or build.id,
        profileId = profile.id, profileName = profileNames[profile.id] or profile.id,
        pointBudget = pointBudget, alloc = run.alloc, free = run.free,
        equip = copyEquip(build.skills),
    }
end

-- 长时典型构筑按单组分批执行，供界面每帧推进，避免一次调用超过远程脚本时限。
function M.CuratedBuildCount()
    local count = 0
    for _ in ipairs(curatedBuilds()) do count = count + 1 end
    local profileCount = 0
    for _ in ipairs(PROFILES) do profileCount = profileCount + 1 end
    return count * profileCount
end

function M.RunCuratedOne(index, options)
    options = options or {}
    local builds = curatedBuilds()
    local profileIndex = ((index - 1) % #PROFILES) + 1
    local buildIndex = math.floor((index - 1) / #PROFILES) + 1
    local build = builds[buildIndex]
    local profile = PROFILES[profileIndex]
    assert(build and profile, "典型构筑索引越界: " .. tostring(index))
    local pointBudget = options.pointBudget or BUILD_POINT_BUDGETS[1]
    local m = simulate(buildProfile(build, profile), build.skills, 510000 + index + pointBudget, pointBudget,
        options.trace == true, nil, options.pointFloor, options.tierOnly == true, options)
    m.buildName = build.id
    return m
end

function M.StartCuratedOne(index, options)
    options = options or {}
    local builds = curatedBuilds()
    local profileIndex = ((index - 1) % #PROFILES) + 1
    local buildIndex = math.floor((index - 1) / #PROFILES) + 1
    local build = builds[buildIndex]
    local profile = PROFILES[profileIndex]
    assert(build and profile, "典型构筑索引越界: " .. tostring(index))
    local pointBudget = options.pointBudget or BUILD_POINT_BUDGETS[1]
    local co = coroutine.create(function()
        return simulate(buildProfile(build, profile), build.skills, 510000 + index + pointBudget, pointBudget,
            options.trace == true, 900, options.pointFloor, options.tierOnly == true)
    end)
    return { coroutine = co, buildName = build.id, pointBudget = pointBudget }
end

function M.AttributePointBudgets()
    return BUILD_POINT_BUDGETS
end

-- ============================================================================
-- 战斗测试预设方案：供 gameui「选择战斗构筑」页面使用。
-- 共 7 构筑 × 3 档位 × 3 加点预算 = 63 组；顺序为每 9 组切换一个构筑。
-- 返回 run 结构（alloc/equip/bag/locked/dex/free），可被 gameui 的 copyTestRun 直接使用。
-- ============================================================================
function M.TestScenarioCount()
    return #curatedBuilds() * #PROFILES * #BUILD_POINT_BUDGETS
end

local function testScenarioParts(index)
    local builds = curatedBuilds()
    local perBuild = #PROFILES * #BUILD_POINT_BUDGETS
    local total = #builds * perBuild
    assert(index >= 1 and index <= total, "测试方案索引越界: " .. tostring(index))
    local buildIndex = math.floor((index - 1) / perBuild) + 1
    local rem = (index - 1) % perBuild
    local profileIndex = math.floor(rem / #BUILD_POINT_BUDGETS) + 1
    local budgetIndex = (rem % #BUILD_POINT_BUDGETS) + 1
    return builds[buildIndex], PROFILES[profileIndex], BUILD_POINT_BUDGETS[budgetIndex]
end

-- 列表只读名称、档位和预算。逐点分配只在查看或运行具体方案时执行。
function M.GetTestScenarioInfo(index)
    local build, profile, pointBudget = testScenarioParts(index)
    return { buildName = build.id, profile = profile.id, pointBudget = pointBudget }
end

function M.GetTestScenario(index)
    local build, profile, pointBudget = testScenarioParts(index)
    local prof = buildProfile(build, profile)
    local run = makeRun(prof, build.skills, 530000 + index)
    -- 按构筑权重把预算点数全部投入（与模拟器 autoSpend 相同的确定性算法）
    run.free = pointBudget
    autoSpend(run, prof)
    run.buildName = build.id
    run.profile = profile.id
    run.pointBudget = pointBudget
    return run
end

-- 本地批量入口：不跑技能两两组合，只跑正式的7套典型构筑×3个加点档位×指定属性点预算。
-- 供本地预览运行时直接执行，结果按 CSV 行输出，避免远程窗口逐批等待。
function M.RunAllCuratedBudgets(options)
    options = options or {}
    local emit = options.emit ~= false
    local trace = options.trace == true
    local budgets = options.budgets or BUILD_POINT_BUDGETS
    local builds = curatedBuilds()
    local profiles = PROFILES
    if options.buildIds then
        local wanted = {}
        for _, id in ipairs(options.buildIds) do wanted[id] = true end
        local filtered = {}
        for _, build in ipairs(builds) do if wanted[build.id] then filtered[#filtered + 1] = build end end
        builds = filtered
    end
    if options.profileIds then
        local wanted = {}
        for _, id in ipairs(options.profileIds) do wanted[id] = true end
        local filtered = {}
        for _, profile in ipairs(profiles) do if wanted[profile.id] then filtered[#filtered + 1] = profile end end
        profiles = filtered
    end
    local results = {}
    if emit then
        print("[BALANCE],kind,预算,构筑,档位,层数,波数,击杀,耗时,状态,技能槽,已获属性点,生命比例,重试次数,实际技能,最终配点,技能槽明细,每波回合统计")
    end

    local resultIndex = 0
    for budgetIndex, pointBudget in ipairs(budgets) do
        for buildIndex, build in ipairs(builds) do
            for profileIndex, profile in ipairs(profiles) do
                resultIndex = resultIndex + 1
                local seed = 610000 + budgetIndex * 1000 + buildIndex * 10 + profileIndex
                if emit then
                    print(string.format("[BALANCE],开始,%d,63,%d,%s,%s", resultIndex, pointBudget, build.id, profile.id))
                end
                local m = simulate(buildProfile(build, profile), build.skills, seed, pointBudget, trace,
                    nil, options.pointFloor, options.tierOnly == true, options)
                m.buildName = build.id
                results[#results + 1] = m
                if emit then
                    print(string.format("[BALANCE],结果,%d,%s,%s,%d,%d,%d,%.1f,%s,%d,%d,%.3f,%d,%s,%s,%s,%s",
                        pointBudget, build.id, profile.id, m.layers, m.wave, m.kills, m.seconds,
                        m.status, m.unlockedSlots, m.earnedPoints, m.hpPct, m.retries,
                        m.activeBuild or "", m.allocText or "", m.slotsText or "", m.waveStatsText or ""))
                end
            end
        end
    end
    if emit then print("[BALANCE],完成,总组数=" .. resultIndex) end
    return results
end

-- Explicit best-effort progression harness: skill books still come only from configured
-- Drop boxes; QualityUnlock, DropUnlock, synthesis gates, and unseen-book selection remain authoritative.
function M.RunQualityProgression(options)
    options = options or {}
    options.qualityProgression = true
    return M.RunAllCuratedBudgets(options)
end

function M.StepCuratedOne(job)
    local ok, result = coroutine.resume(job.coroutine)
    if not ok then error(result) end
    if coroutine.status(job.coroutine) == "dead" then
        result.buildName = job.buildName
        return true, result
    end
    return false, nil
end

function M.Run(options)
    options = options or {}
    local emit = options.emit ~= false
    local curatedOnly = options.curatedOnly == true
    local trace = options.trace == true
    if emit then print("[BALANCE],kind,profile,build,attributeBudget,earnedPoints,seconds,layers,wave,kills,casts,hpPct,status") end

    local ids = allSkillIds()
    local pairResults = {}
    local pairIndex = 0
    local pairProfile = PROFILES[2]
    if not curatedOnly then
        for i = 1, #ids - 1 do
            for j = i + 1, #ids do
                pairIndex = pairIndex + 1
                local pair = { ids[i], ids[j], "", "", "", "" }
                local m = simulate(pairProfile, pair, 410000 + pairIndex, BUILD_POINT_BUDGETS[1], trace)
                pairResults[#pairResults + 1] = m
                if emit then printMetric(m, "pair") end
            end
        end
    end

    table.sort(pairResults, function(a, b)
        if a.layers ~= b.layers then return a.layers > b.layers end
        if a.wave ~= b.wave then return a.wave > b.wave end
        return a.seconds < b.seconds
    end)
    if emit then
        print("[BALANCE],TOP_PAIRS,profile,build,attributeBudget,earnedPoints,seconds,layers,wave,kills,casts,hpPct,status")
        for i = 1, math.min(10, #pairResults) do printMetric(pairResults[i], "top_pair_" .. i) end
    end

    local buildIndex = 0
    local buildResults = {}
    for _, build in ipairs(curatedBuilds()) do
        for _, profile in ipairs(PROFILES) do
            buildIndex = buildIndex + 1
            local m = simulate(buildProfile(build, profile), build.skills, 510000 + buildIndex, BUILD_POINT_BUDGETS[1], trace)
            m.buildName = build.id
            buildResults[#buildResults + 1] = m
            if emit then printMetric(m, "build_" .. build.id) end
        end
    end

    if emit then print("[BALANCE],PASS,pair_count," .. #pairResults .. ",curated_count," .. #buildResults) end
    return { pairResults = pairResults, buildResults = buildResults }
end

function Start()
    GD.LoadAll()
    GD.LoadSaves()
    M.Run({ emit = true })
    engine:Exit()
end

function Stop() end

return M
