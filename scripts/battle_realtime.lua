-- ============================================================================
-- battle_realtime.lua  横版推图 · 即时制战斗引擎（纯逻辑，不含渲染）
--
-- 表现定位：左侧我方主角持续向右推进，右侧刷出怪物迎面走来，双方进入交战
--   距离后各自按攻速独立出手，击杀整波后继续推进到下一波点；打完一层最后一
--   波（Boss）→ 过场 → 进入下一层继续。
--
-- 时间语义（与回合制的本质区别，全部可调参数见 battle_realtime_rules.lua）：
--   · 伤害公式、技能效果、宝石触发完全复用 battle.lua（core）；差别只在时钟：
--     core.round = floor(core.time / rules.secondPerRound)，core 内部仍以
--     「回合计」的数值（buff expiresAfterRound、宝石支援持续、波内延迟）经此
--     折算为逻辑秒。
--   · 技能 CD 已从回合折算中**独立出来**：引擎用「到期时刻」通道
--     （refreshCdChannel / cdDisplay）登记精确秒数，数值查
--     rules.realtimeCdSec（逐技能 skillCdSec → 档位 cdSecByRounds → 线性外推），
--     2 回合技能即时制为 2 秒、剩余随 core.time 逐帧连续递减，不再受回合
--     边界取整影响（此前「施法后秒变 1s」即被此通道取代）。
--   · 普攻（主角/怪物）走各自秒计时器；施法演出复用 core 的
--     castQueue/pendingCast/updateCast 管线，但**只冻结玩家自己的走位与普攻**
--     （GCD 语义）——怪物照常逼近、照常按自己的独立 CD 出手，双方真正同时行动，
--     不再像回合制那样全场等待一条行动队列。
--
-- 世界坐标约定（逻辑单位 = 设计像素，屏幕宽由调用方 UI 决定）：
--   self.distance   主角在世界中的累计里程（向右增大）
--   mon.rt.wx       怪物在世界中的位置（向左走来，逐步减小）
--   rel = mon.rt.wx - self.distance  怪在主角右前方的距离
-- ============================================================================
---@type RealtimeDataFacade
local GD = require("battle_realtime_data")   -- 即时制独立数值 facade（玩法表物理副本）
local RULES = require("battle_realtime_rules")
local PetSystem = require("realtime_pet_system")
local Swords = require("realtime_swords")
local HeroSkills = require("hero_skill_battle")
local HeroDamage = require("hero_damage")
local EnemyEffects = require("hero_enemy_effects")

---@class RealtimeMonsterAI 挂在各怪 mon.rt 上的即时制 AI 状态
---@field wx number 世界位置（向左走）
---@field engaged boolean 是否已进入交战
---@field stopGap number 本帧的停步与普攻距离，不含显示车道偏移
---@field followFrom number 上帧世界位置，前排还要扣掉尚未跟完的击退距离
---@field cameraTracked? boolean 已走进跟镜框的怪物才参与取景
---@field linePushed? boolean 从接敌位置被击退，复位前同排同射程按原槽位排序
---@field contactInset? number 怪潮接敌时向射程内错开的距离
---@field readySince? number 怪潮普攻就绪且进入射程的时刻
---@field crowdCooling? boolean 本次出手在自身冷却结束前占用一个名额
---@field atkCd number 出手周期（秒）
---@field atkTimer number 距下次出手的剩余时间（秒）
---@field ranged boolean 是否远程
---@field walkSpeed number 逼近速度（逻辑单位/秒）
---@field spawnDt number 出场累计时间
---@field entryStart? number 分批怪物从屏外跑入的起点，相对主角锚点
---@field entrySeconds? number 该怪物从屏外跑入正常车道的用时
---@field entrySpeed? number 出生时按排位计算的匀速入场速度，到位后清空
---@field entryPacing? boolean 此单位尚在本批的原速入场阶段
---@field entering? boolean 尚未进入可受击区域
---@field walkAcc number 行走累计时间，供 UI 区分走动与车道调整

---@class BattleRealtime 横版推图即时制引擎实例（由 M.new(core) 创建）
---@field core table battle.lua 的 Battle 实例（共享结算内核）
---@field rules table 参数表（同 M.RULES 引用）
---@field events table<string, function|nil> 引擎级回调
---@field distance number 主角世界里程
---@field followOffset number 击退跟进在屏幕上留下的队伍偏移
---@field cameraTravel number 战斗镜头累计平移，供各层背景同步滚动
---@field bossDefeatDistance number 击败 Boss 时的里程
---@field state string advance | combat | recovering | bossReady | settling | stageClear | complete | dead
---@field stageTimer number stageClear 过场剩余里程
---@field playerAtkTimer number 主角普攻秒计时器
---@field casting boolean 本帧是否处于技能施法动画
---@field _waveCount integer 当前层总波数
---@field _nextWaveTrigger number 下一波的触发里程
---@field _walkLeft? number 前七关普通、精英房行进剩余战斗秒
---@field _pendingWaveSpawn boolean 进入 combat 后待刷波
---@field _cdSnap table<integer, number> 上一帧各槽 cdLeft 快照
---@field _cdExpire table<integer, number> 槽位 → 冷却到期时刻（core.time 秒制）
---@field _cdMaxSec table<integer, number> 槽位 → 本段冷却总秒数
local M = {}
M.__index = M
M.RULES = RULES   -- 调试/调平入口：外部可直接改 M.RULES.* 参数（引用同一表）
-- 即时制数值 provider（玩法表物理副本 facade）。共享内核 battle.lua 以
-- Battle.new(run, M.DATA) 注入它，即时制结算即读独立表；回合制不传第二参数、
-- 回落 gamedata 原表。
M.DATA = GD

--- 频率系数：即时制独立曲线 RULES.atkRateCurve（默认复刻 GD.atkSpeed ≈[1,3)），下限 0.4 防静止
local function playerAtkRate(spd)
    return math.max(0.4, RULES.atkRateCurve(spd or 0))
end

--- 属性速度折算行走速度（推图手感随加点提速，有上下限）
local function heroWalkFor(spd)
    local gain = math.min(RULES.speedWalkGainCap, (spd or 0) / RULES.speedWalkRef) * RULES.speedWalkGain
    return RULES.heroWalkSpeed * (RULES.speedWalkBase + gain)
end

local function heroMoveMultiplier(core)
    local p = core.player
    local art = core.heroGear and core.heroGear.art
    local speed = 1 + (art and art.moveUntil and math.ceil(math.max(0,art.moveUntil-core.time))/4 or 0)
    if art and core.time<art.rally then speed=speed+.1 end
    if art and art.spirit and art.spirit.buffs[18604] then
        speed=speed+require("hero_spirit_proc_config")[18604].mods[1][2]/10000
    end
    local threshold = core.data.EquipmentLowHpThreshold and core.data.EquipmentLowHpThreshold()
    local moveFactor=p and HeroSkills.slowFactor(core,p,true) or 1
    if not p or not threshold or not p.maxHp or p.maxHp <= 0 or p.hp / p.maxHp > threshold then return speed*moveFactor end
    local effects = core.data.EquipmentEffects and core.data.EquipmentEffects(core.run)
    return (speed + (effects and effects.lowHpMoveSpeed or 0) / 10000)*moveFactor
end

local function heroWalkStep(core,dt)
    local stats=core.player and core:playerStats()
    return heroWalkFor(stats and stats.spd) * heroMoveMultiplier(core)
        * require("hero_timing").walkFactor(stats and stats.heroPanel) * dt
end

-- 引擎级事件（除 onWave/onKill/onPlayerHurt/onCritical 等沿用 core.events）：
--   onEngage(mon)                某怪进入交战距离
--   onPlayerStrike(mon, res)     主角一次普攻命中
--   onMonsterStrike(mon, res)    某怪一次普攻命中主角
--   onWaveBegin(wave, tier, mons) 一波刷出并赋予世界坐标
--   onWaveCleared(wave)          本波全灭
--   onStageClear(layer)          整层通关，进入过场
--   onLayerBegin(layer, waveCount) 新一层路程开始

--- 创建即时制引擎
---@param core table battle.lua 的 Battle 实例（已可调用 setup/playerStats/...）
---@return BattleRealtime
function M.new(core)
    assert(core, "battle_realtime 需要一个 core(Battle) 实例")
    local rt = setmetatable({}, M)
    rt.core = core
    core.realtimePosition = rt
    rt.rules = RULES
    rt.events = {}                       -- 引擎级回调，UI 单独注册
    rt.distance = 0.0                    -- 主角世界里程（向右推进）
    rt.actorOrigin = 0.0                 -- 战斗画面的世界坐标原点
    rt.cameraTravel = 0
    rt.followOffset = 0
    rt.bossDefeatDistance = 0.0          -- 击败 Boss 时的里程（供 UI 显示击杀距离）
    rt.state = "advance"                 -- advance | combat | stageClear | dead
    rt.stageTimer = 0.0                  -- stageClear 过场剩余里程
    rt.playerAtkTimer = 0.0              -- 主角普攻秒制计时
    rt.casting = false                   -- 本帧是否处于技能施法动画（仅冻结玩家）
    rt.swords = Swords.New(rt, RULES.swordAttack)
    rt.skillSwordVolleys = {}
    rt._waveCount = 0                    -- 当前层总波数
    rt._nextWaveTrigger = 0.0            -- 下一波的触发里程
    rt._pendingWaveSpawn = false         -- 进入 combat 后需要刷波（在 Update 里调 core，避开事件重入）
    rt._cdSnap = {}                      -- CD 通道巡检：上一帧各槽 cdLeft 快照
    rt._cdExpire = {}                    -- 槽位 → 冷却到期时刻（core.time 秒制，独立数值表驱动）
    rt._cdMaxSec = {}                    -- 槽位 → 本段冷却总秒数（UI 扇形分母）
    rt._skillSlotOwners = nil            -- 装备变化时按技能迁移冷却与触发进度
    rt._skillStateCache = {}
    return rt
end

function M:emit(ev, a, b, c, d)
    local f = self.events[ev]
    if f then f(a, b, c, d) end
end

function M:screenOrigin()
    return self.actorOrigin or self.distance
end

function M:playerScreenOffset()
    return self.distance - self:screenOrigin()
end

--- 只在即时制中修改受击者的世界位置，后续走位和距离判定继续使用该位置。
function M:knockback(target, damage, context, source)
    if self.state ~= 'combat' or not target or not damage or damage <= 0 then return end
    local now = self.core.time or 0
    if target.__isPlayer and context and context.guardEffect then
        require("hero_campaign_combat").push(self.core,target,source,context.effectId,context.guardEffect)
        return
    end
    if self.core.heroGear and self.core.heroGear.combatRoom then
        if context and context.effectId then
            require("hero_campaign_combat").push(self.core,target,source,context.effectId)
        end
        return
    end
    if target._rtLastKnockback and now - target._rtLastKnockback < RULES.hitKnockback.repeatInterval then return end
    if target.__isPlayer then
        if target.hp <= 0 then return end
        self.distance = math.max(0, (self.actorOrigin or self.distance) + RULES.heroScreenMin,
            self.distance - require("hero_timing").pushDistance(self.core.heroGear and
                require("hero_gear_battle").panel(self.core),RULES.hitKnockback.player))
    elseif target.rt and target.alive and target.hp > 0 then
        if self.skillSwordKnockback and target.tier=='boss' then return end
        if target.riftAffix and (target.riftAffix.immune or self.skillSwordKnockback
            and not target.riftAffix.control(target,self.core.time,"push")) then return end
        target.rt.wx = target.rt.wx + require("hero_timing").pushDistance(target.heroPanel,
            self.skillSwordKnockback or RULES.hitKnockback.monster)
        target.rt.engaged = false
    else
        return
    end
    target._rtLastKnockback = now
end

--- 初始化一场即时制战斗：复用 core 建玩家实体，重置为「第一段路 + 第一波」。
function M:Begin(boss)
    local core = self.core
    self.swords = Swords.New(self, RULES.swordAttack)
    self.skillSwordVolleys = {}
    -- core.setup 会按属性生成 player 与 skillState，并把 state 设为 break；本模式自行接管。
    core:setup()
    self._skillSlotOwners = nil
    self._skillStateCache = {}
    self._cdExpire, self._cdMaxSec, self._cdSnap = {}, {}, {}
    self:syncEquippedSkillStates()
    core.round = 0
    core.time = 0                        -- 即时制逻辑秒时钟（round 由它折算）
    core.wave = 0                        -- 第一波将在推进到触发点时经 startNextWave 生成
    core.state = "fighting"
    core.turnQueue = nil                 -- 即时制不使用回合队列，清空防误用
    core.action = nil
    core.pendingCast = nil
    core.castQueue = {}
    core.monsters = {}
    self.distance = 0.0
    self.actorOrigin = 0.0
    self.followOffset = 0
    self.state = "advance"
    self._pendingWaveSpawn = false
    self._nextWaveTrigger = 0.0
    self.bossDefeatDistance = 0.0
    self.stageTimer = 0.0
    self.playerAtkTimer = 0.0
    self.casting = false
    -- 当前层总波数（theme 依赖 core.layer）。第一波点从起步距离起算。
    self:beginStage(boss)
    print(string.format("[RT] Begin layer=%d waveCount=%d firstTrigger=%s secondPerRound=%.2f",
        core.layer, self._waveCount, self._walkLeft and self._walkLeft.."s" or self._nextWaveTrigger, RULES.secondPerRound))
end

local function scheduleEncounter(rt,initial)
    local core=rt.core
    local plan=core.heroGear and core.heroGear.plan
    rt._nextWaveTrigger=rt.distance+(initial and RULES.baseStage or RULES.perWave)
    rt._walkLeft=nil
    if plan and plan.combat and not plan.bossRoom and core.layer<RULES.roomCrowd.firstLayer then
        local rule=RULES.openingRoom
        rt._walkLeft=rule.walk+(initial and core.wave==0 and rule.departure or 0)
    end
end

--- 一层（一段路）的开始：解析波数、把波次归零，第一波触发点放在前方一段距离处。
function M:beginStage(boss)
    local core = self.core
    local completed=0
    if GD.UsesHeroGear and GD.UsesHeroGear(core.run) then
        completed=require("hero_gear_battle").start(core,boss)
    else core.heroGear=nil end
    self.activePet = PetSystem.Begin(core)
    local theme = core:theme()
    self._waveCount = tonumber(theme and theme.waveCount) or 1
    -- 即时制每层从第 1 波打起：core.wave 归零后 startNextWave 递增为 1。
    -- （换层时 core:clearLayer 只 +layer 不归零 wave，这里必须重置，否则
    --   startNextWave 会命中 wave>=waveCount 分支再次 clearLayer 造成连续跳层。）
    core.wave = completed
    core.waveType = ""
    if core.heroGear and completed==self._waveCount then self.state="bossReady" end
    -- 起步先空跑一段，营造「已经在推进」再遇到第一波
    scheduleEncounter(self,true)
    self:emit("onLayerBegin", core.layer, self._waveCount)
end

-- 首领待战时只重刷最后一个普通房。每波独立场次，保留当前血量、冷却和首领资格。
function M:farmBeforeBoss()
    local core=self.core
    local gear=require("hero_gear_battle")
    if self.state~="bossReady" or not core.heroGear or #core.heroGear.queue>0
        or not gear.active(core.run) or core.state=="dead" then return false end
    ---@type table
    local st=core.heroGear.main.heroResources
    local auto=require("hero_auto")
    if not auto.enabled(st.gear) or not auto.canPay(st) or auto.mayChallenge(st.gear,core.layer) then return false end
    local completed=gear.start(core,false)
    assert(completed==self._waveCount,"首领待战房间进度不符")
    core.heroGear.farming=true
    core.wave=completed-1
    scheduleEncounter(self,false)
    self.state="advance"
    return true
end

function M:canEnterBoss()
    local h=self.core.heroGear
    return self.state=="bossReady" or (h and h.farming and (self.state=="advance" or self.state=="combat"))
end

-- 独立首领房使用新战斗场次，重建生命、技能和飞剑，保留本关普通房完成记录。
function M:challengeBoss(automatic)
    local core=self.core
    if not self:canEnterBoss() or not core.heroGear or #core.heroGear.queue>0
        or not require("hero_gear_battle").active(core.run) then return false end
    self:Begin(true)
    if automatic then
        core.heroGear.automatic=true
        core.heroGear.queue[1].automatic=true
    end
    return true
end

--- 计算某波刷出后每只怪的世界坐标（在 core:startNextWave 之后调用）。
function M:spawnCurrentWave(first)
    local core = self.core
    local mons = core.monsters or {}
    local base = self.distance + RULES.spawnAhead
    local tier = core.waveType
    local group = core.heroGear and core.heroGear.crowd
    local room=core.heroGear and core.heroGear.combatRoom
    local line=room and room.sourceFormation and RULES.openingLine
    local entry=line and core.layer<RULES.roomCrowd.firstLayer and RULES.openingRoom
    local lanes=line and math.ceil(#mons/line.depth)
    local formation = self.riftFormation or group and group.rules or RULES.crowd
    local columns = math.ceil((#mons-(first or 1)+1)/formation.rows)
    local rates = (group or self.riftFormation) and RULES.roomSpeedRates(formation,core.crowdRng)
    -- 清组后重新入场。若场内还有怪物，增援沿用当前节奏，避免切换正在进行的战斗。
    local continuing,paceEntry=false,false
    for i=1,(first or 1)-1 do
        local prev=mons[i]
        if prev.alive then
            continuing=true
            if prev.rt and prev.rt.entryPacing then paceEntry=true;break end
        end
    end
    -- 波内逻辑秒起点：waveRound 由此折算，供技能波内延迟判断。
    if not first then core.waveStartRound = core.round or 0 end
    for slot=first or 1,#mons do
        local mon,i=mons[slot],slot-(first or 1)+1
        local speedRate = rates and rates[i] or 1
        local monTier = mon.tier or tier
        local crowd = core.run.mode=='main' and (monTier=='normal' or self.riftFormation) and #mons>3
        local column = math.floor((i-1)/formation.rows)
        local row = crowd and ((i-1)%formation.rows) or 0
        -- 四只一列，前后列错开半行，沿用原有八条显示车道。
        if rates then row=row*2+(column+(self.reinforceOffset or 0))%2 end
        local jitterX = crowd and math.floor((core.rng:float()*2-1)*RULES.crowd.positionJitterX) or 0
        local jitterY = crowd and math.floor((core.rng:float()*2-1)*RULES.crowd.positionJitterY) or 0
        local groundOffset = crowd and (RULES.crowd.frontOffset-row*RULES.crowd.rowSpacing+jitterY) or 0
        local ahead = base + (crowd and column*formation.columnSpacing
            or (i-1)*RULES.monsterStride)
        local start,seconds
        if entry then
            local pos=room.positions[slot]
            local point=entry.points[pos.point]
            start=entry.edge+point[1]-entry.points[1][1]+point[2]*pos.fraction
            seconds=point[3]
        end
        if line then
            row=(i-1)%lanes
            column=math.floor((i-1)/lanes)
            groundOffset=-row*line.laneGap
            ahead=self.distance+line.start+column*line.spacing+row*28
            jitterX=0
        end
        -- 怪物 AI 独立 CD 通道：刷出时随机固化「个体抖动」，此后该怪的出手
        -- 周期 = RULES.monsterAtkCadence(tier, 自身 spd, 抖动)，只随自身属性
        -- 变化；首次出手仍错峰，避免整波同帧齐射。atkCd 一旦算定便不再从
        -- 玩家时钟（playerAtkTimer / skillState.cdLeft / secondPerRound）取任何值。
        local jit = RULES.monsterAtkJitter
        local special=core.data.CandidateMonsterSkill and core.data.CandidateMonsterSkill(core.run,monTier)
        if core.heroGear and core.data.monstersById then
            EnemyEffects.bind(mon,core.data.monstersById[mon.tid])
        end
        mon.rt = {
            wx = ahead,                       -- 世界位置（向左走）
            followFrom = ahead,
            engaged = false,                  -- 是否已进入交战
            stopGap = mon.ranged and RULES.rangedStopGap or RULES.engageGap,
            atkCd = RULES.monsterAtkCadence(monTier, mon.spd,
                jit.min + core.rng:float() * (jit.max - jit.min)),
            atkTimer = 0.30 + i * 0.18,       -- 错峰首刀（之后每次出手用 atkCd 复位）
            skill = special,
            skillTimer = special and special.interval or nil,
            ranged = mon.ranged == true,
            walkSpeed = RULES.monsterWalkFor(monTier)*speedRate,
            spawnDt = 0.0,
            entryStart = start or rates and formation.entryStart+(column*formation.columnSpacing+jitterX)*formation.farScale,
            entrySeconds = seconds or rates and (self.reinforceOffset and formation.reinforceSeconds or formation.entrySeconds)/speedRate,
            entryVisibleAt = entry and entry.visibleAt or rates and formation.visibleAt,
            walkAcc = 0.0,
            crowdRow = row,
            isCrowd = crowd,
            -- 同一高度的前后排在射程内错开，最后一排最多站在射程边界。
            contactInset = not line and crowd and (columns-1-column)*RULES.crowd.contactStagger or nil,
            crowdSpacing = line and line.spacing or crowd and formation.columnSpacing*0.65 or nil,
            openingLine = line,
            crowdOffsetX = jitterX,
            laneGroundOffset = groundOffset,
            laneTargetY = -40+groundOffset,
        }
    end
    if core.riftGuard or core.heroGear and core.heroGear.combatRoom then
        for i=first or 1,#mons do require("hero_campaign_combat").setup(mons[i]) end
    end
    if rates or entry then
        local stops={}
        for i=first or 1,#mons do
            local lane=mons[i].rt
            local stop=self.distance-M.screenOrigin(self)+(lane.reach or lane.stopGap)
                +RULES.visualCenterOffset-(lane.contactInset or 0)
            if lane.openingLine then
                local prev=stops[lane.crowdRow]
                if prev then stop=math.max(stop,prev+lane.crowdSpacing) end
                stops[lane.crowdRow]=stop
            end
            -- 只在出生时计算一次，不能对每帧都在靠近的目标位置反复插值。
            lane.laneRel=lane.entryStart
            lane.entrySpeed=(lane.entryStart-math.min(stop,lane.entryVisibleAt))/lane.entrySeconds
            lane.entryPacing=not continuing or paceEntry
        end
        self:updateSwordTargetLanes(0)
    end
    if first then return end -- 只初始化增援，保留同一战场原有单位的血量、位置和冷却。
    self:emit("onWaveBegin", core.wave, tier, mons)
    print(string.format("[RT] spawn layer=%d wave=%d/%d tier=%s count=%d atD=%.0f",
        core.layer, core.wave, self._waveCount, tostring(tier), #mons, self.distance))
end

-- 候选首领技能走普通伤害/护盾/死亡链；伤害为配置中的攻击倍率，不触发普攻词条。
function M:monsterSpecialStrike(monster,attackRate)
    local core=self.core
    if not monster.alive or not core.player or core.player.hp<=0 or not (attackRate or monster.rt.skill) then return false end
    if monster.staggerMark and core.heroGear and core.heroGear.art and require("hero_rift_battle").marks.enemyCast(core,core.heroGear.art,monster) then return false end
    if core.heroGear and not EnemyEffects.pay(monster) then return false end
    local stats={atk=monster.atk*(1-(monster.attackDown or 0)),acc=monster.acc or 0,crit=0}
    local hit=core:resolveHit(stats,core:playerStats(),core.layer,nil,
        {trueHit=true,independent=attackRate or monster.rt.skill.attackRate},core.rng,false)
    core:emit('onBossSkill',monster,hit)
    core:emit('onUnitAttackStart',monster)
    core:applyDamage(core.player,HeroSkills.receive(core,monster,hit.dmg,{trueHit=true,kind="HurtSkill"}),monster.name..'·猛击',false,monster,false)
    core:emit('onAttackImpact',monster,core.player,false)
    return true
end

--- 判断本波是否已全部击杀
function M:waveCleared()
    for _, m in ipairs(self.core.monsters or {}) do
        if m.alive then return false end
    end
    return true
end

--- 主角向前最近的一只存活怪（相对距离最小），供出手目标选择。
function M:frontMonster(includeEntering)
    local best, bestRel = nil, math.huge
    for _, m in ipairs(self.core.monsters or {}) do
        if m.alive and m.rt and (includeEntering or not (m.rt.openingLine and m.rt.entering)) then
            local rel = m.rt.wx - self.distance
            if rel < bestRel then bestRel, best = rel, m end
        end
    end
    return best, bestRel
end

-- 越界时仅平移超出的部分。画面装不下整队时，优先保留金吒左侧空间。
local function trackCombatCamera(self,ordered,right)
    local hero=self:playerScreenOffset()
    local pan=math.min(hero-RULES.cameraLeft,math.max(0,math.max(hero,right)-RULES.cameraRight))
    if pan==0 then return end
    self.actorOrigin=self:screenOrigin()+pan
    self.cameraTravel=self.cameraTravel+pan
    self.followOffset=math.min(self.followOffset,math.max(0,hero-pan))
    -- 只变换投影，保留本帧飞剑碰撞和接敌判定共用的世界坐标。
    for _,m in ipairs(ordered) do m.rt.laneRel=m.rt.laneRel-pan end
end

-- 车道与飞剑共用位置，接敌时还需检查怪物的真实世界距离。
function M:updateSwordTargetLanes(dt)
    local ordered={}
    for _,m in ipairs(self.core.monsters or {}) do
        if m.alive and m.rt then ordered[#ordered+1]=m end
    end
    -- 同排一起被击退时，随机距离差不能让相邻怪来回换位、拖动镜头。
    local function orderX(rt)
        return rt.linePushed and self.distance+rt.stopGap or rt.wx
    end
    table.sort(ordered,function(a,b)
        local ax,bx=orderX(a.rt),orderX(b.rt)
        if ax~=bx then return ax<bx end
        return (a.slot or 0)<(b.slot or 0)
    end)
    local widths={normal=150,elite=200,strong=220,boss=300}
    local previous,previousWidth={},{}
    local group=self.core.heroGear and self.core.heroGear.crowd
    local formation=self.riftFormation or group and group.rules
    local right=RULES.cameraRight
    for _,m in ipairs(ordered) do
        local width=(widths[m.tier] or (#ordered==1 and 200 or 150))*(m.rt.bodyScale or 1)
        local row=m.rt.crowdRow or 0
        local origin=M.screenOrigin(self)
        local rel=m.rt.wx-origin+(m.rt.crowdOffsetX or 0)
        -- 分批怪潮的远端压入可视区，飞剑与模型共用落点。AI、技能范围仍用原世界距离。
        if formation and rel>RULES.engageGap then
            rel=RULES.engageGap+(rel-RULES.engageGap)*formation.farScale
        end
        local desired=math.max(40,rel+RULES.visualCenterOffset)
        local spacing=(m.rt.isCrowd or m.rt.openingLine) and m.rt.crowdSpacing
            or ((previousWidth[row] or width)+width)*0.52
        if m.rt.contactInset then
            -- 靠近时逐渐收掉随机偏移和排距，前排不能把后排顶在射程外。
            local gap = m.rt.wx-self.distance
            local remaining = math.max(0,gap-m.rt.stopGap)
            local scale = formation and formation.farScale or 1
            local contact = self.distance-origin + math.min(gap,m.rt.stopGap) + remaining*scale
                + RULES.visualCenterOffset - m.rt.contactInset
            local blend = math.max(0,1-remaining/RULES.crowd.closeInDistance)
            desired = math.max(40,desired+(contact-desired)*blend)
        elseif previous[row] then
            desired=math.max(desired,previous[row]+spacing)
        end
        local current=m.rt.laneRel or desired
        local speed=m.rt.entrySpeed or math.max(180,m.rt.walkSpeed or 0)
        local maxStep=speed*math.max(0,dt or 0)
        local step=math.max(-maxStep,math.min(maxStep,desired-current))
        m.rt.laneRel=current+step
        if m.rt.entrySpeed and math.abs(desired-current)<=maxStep
            and m.rt.wx<=self.distance+m.rt.stopGap+1 then
            m.rt.entrySpeed,m.rt.entryPacing=nil,nil
        end
        if m.rt.entryVisibleAt and m.rt.entering~=false then
            m.rt.entering=m.rt.laneRel>m.rt.entryVisibleAt and m.rt.entrySpeed~=nil
        end
        m.rt.laneWorldX=origin+m.rt.laneRel
        if not m.rt.entering then
            if m.rt.laneRel<=RULES.cameraRight then m.rt.cameraTracked=true end
            if m.rt.cameraTracked then right=math.max(right,m.rt.laneRel) end
        end
        previous[row],previousWidth[row]=desired,width
    end
    if self.state=="combat" then trackCombatCamera(self,ordered,right) end
end

--- 一次普攻结算（主角→怪 或 怪→主角），复用 core 的伤害公式与受击处理。
--- 起手动画与命中停顿/音效通过复用 core 事件 onUnitAttackStart / onAttackImpact
--- 交给 UI 现成回调（playAct / PauseImpact），即时制不重造这套表现。
---@param attackerIsPlayer boolean
function M:strike(attacker, target, attackerIsPlayer, isComboAttack)
    local core = self.core
    if not target then return nil end
    if not attackerIsPlayer and attacker.staggerMark and core.heroGear and core.heroGear.art and require("hero_rift_battle").marks.enemyCast(core,core.heroGear.art,attacker) then return nil end
    if attackerIsPlayer then
        if core.heroGear and not isComboAttack then require("hero_gear_battle").cast(core) end
        local basicBlocked=core.invasion and (core.invasion:playerRate()==0 or (self.invasionBasic or 0)>1e-7)
        local skill
        if core.heroGear and not isComboAttack then skill=HeroSkills.begin(core,basicBlocked) end
        if basicBlocked and not skill then return false end
        local volley=Swords.Begin(self.swords)
        if not skill and target.rt.openingLine then
            volley.cfg.line=target.rt.openingLine
            volley.cfg.pierce=volley.cfg.line.depth-1
        end
        volley.art=skill
        volley.isComboAttack=isComboAttack==true
        -- 选定神通后再通知表现层，沿用本次齐射的实际前摇。
        core:emit('onUnitAttackStart',attacker,volley.art and volley.art.s.id,volley.cfg.windup)
        return volley.art
    end
    if not attackerIsPlayer and PetSystem.ShouldTarget(core,self.activePet) then
        core:emit('onUnitAttackStart',attacker)
        local hit=PetSystem.ReceiveAttack(core,self.activePet,attacker)
        self:emit('onMonsterStrike',attacker,hit)
        return hit
    end
    -- 起手：复用回合制的「出手动画」钩子（玩家 attack / 怪 attack）
    core:emit("onUnitAttackStart", attacker)
    local atkStats, defStats
    if attackerIsPlayer then
        atkStats = core:playerStats()
        defStats = target   -- 怪自身属性即 defStats 所需字段
    else
        atkStats = { atk = attacker.atk * (1 - (attacker.attackDown or 0)), crit = attacker.crit,
            acc = math.max(0, attacker.acc - (attacker.accDebuff or 0)) }
        defStats = core:playerStats()
    end
    local heroDefense=not attackerIsPlayer and HeroSkills.sync(core)
    local critDef=0
    if not attackerIsPlayer and core.heroGear and defStats.heroPanel then
        local panel=require("hero_gear_battle").panel(core)
        if heroDefense then panel=require("hero_spirit_battle").panel(core,heroDefense,panel) end
        critDef=require("hero_attributes").get(panel,69)/10000
    end
    local res = core:resolveHit(atkStats, defStats, core.layer, nil,
        { canCrit = true,trueHit=not not heroDefense,critRateBonus=-critDef }, core.rng, attackerIsPlayer)
    if not res.dodged and (heroDefense or (not attackerIsPlayer and core.heroGear and defStats.heroPanel)) then
        if not attackerIsPlayer and not core.run.riftPanel then res.basicTid=attacker.tid end
        res.dmg=HeroSkills.receive(core,attacker,res.dmg,res)
    end
    if res.dodged then
        core:emit("onUnitDodge", target)
        if not attackerIsPlayer and target.__isPlayer and target.hp>0 then
            core:checkSkillTriggers("on_dodge", attacker)
        end
        return res
    end
    local dmg = math.max(core.g.minDamage, res.dmg or 0)
    if attackerIsPlayer then
        -- 主角击杀链路复用 core：applyDamage 内部处理死亡→afterKill→pendingWaveClear，
        -- 并在其中触发 on_kill 等技能（castSkill→castQueue 管线，由引擎当帧/后续帧
        -- beginCast+updateCast 演出，秒制 CD）。普攻后续触发在此补齐。
        if res.crit then core:emit("onCritical", attacker, target, res.dmg) end
        core:applyDamage(target, dmg, GD.TXT("attack_normal"), true, nil, res.crit == true)
        core:emit("onAttackImpact", attacker, target, res.crit)
        -- 吸血续航（healFromDamage 读玩家吸血属性，与回合制 doStrike 对齐）
        core:healFromDamage(dmg, atkStats, 0)
        core.atkCounter = (core.atkCounter or 0) + 1
        -- 普攻命中后即时判定：暴击追加 / 暴击触发 / 普攻计数触发
        if res.crit then
            core:checkSkillTriggers("on_basic_crit_extra", target)
            if core.rng:float() < (core.g.critTriggerProb or 1) then
                core:checkSkillTriggers("on_crit")
            end
        end
        core:checkSkillTriggers("on_attack_count")
        self:emit("onPlayerStrike", target, res)
        -- 连击：即时追加一次普攻（core.tryCombo 守卫保证每轮至多一次，
        -- 且 turnQueue 写入被 nil 判断跳过，可安全复用）。
        core:tryCombo()
        if core.comboAttackPending then
            core.comboAttackPending = false
            core:emit("onComboAttackStart", attacker)
            if target.alive then
                self:strike(attacker, target, true, true)
            end
        end
    else
        -- 怪物攻击主角：走 core 玩家受击（护盾/致命保护/死亡判定都在内部，
        -- on_hit_taken 荆棘类直接在 doCastEffects 结算，不入演出队列）。
        if core.player and core.player.hp > 0 then
            core:applyDamage(target, heroDefense and res.dmg or dmg, attacker.name, false, attacker, res.crit == true)
            core:emit("onAttackImpact", attacker, target, res.crit)
        end
        self:emit("onMonsterStrike", attacker, res)
    end
    return res
end

-- 每把剑只消耗一次普攻预算的对应份额；普攻触发与连击每轮齐射至多一次。
function M:swordHit(projectile, target)
    local core, volley = self.core, projectile.volley
    if not target or not target.alive or not core.player or core.player.hp<=0 then return end
    if volley.art then
        -- 一轮神通只施放一次。侧剑先到不挪动技能中心，主目标提前死亡才由其余剑接续。
        if volley.art.done or (projectile.side and volley.primary.alive and volley.primary.rt) then return end
        HeroSkills.impact(core,volley.art,target)
        return
    end
    if volley.payload then
        local payload=volley.payload
        local pc=payload.cast
        if payload.seen[target] or pc.cancelledByUnequip or core.wave~=pc.wave then return end
        payload.seen[target]=true
        if not payload.thread then
            payload.stream={pending=target}
            payload.thread=coroutine.create(function()
                core:doStreamCastEffects(pc.slot,pc.sk,pc.ctx,pc.wave,pc.effectRate,payload.targets,payload.stream)
            end)
        end
        self.skillSwordKnockback=payload.knockback
        local ok,err=core.data.WithCombatSaveBatch(core.run,coroutine.resume,payload.thread,target)
        self.skillSwordKnockback=nil
        if not ok then error(err) end
        return
    end
    local stats=volley.stats
    if not volley.speedChargeCaptured then
        volley.speedChargeCaptured=true
        volley.basicSpeedRate=not volley.isComboAttack and (core.pendingBasicSpeedRate or 0) or 0
        if not volley.isComboAttack then core.pendingBasicSpeedRate=0 end
    end
    local result=core:resolveHit(stats,target,core.layer,nil,
        {canCrit=true,extra=(stats.spd or 0)*(volley.basicSpeedRate or 0)},core.rng,true)
    if result.dodged then core:emit('onUnitDodge',target); return end
    -- 只处理普通齐射。神通与技能弹道已经在上方各自结算并返回。
    local final=1
    if core.heroGear and stats.heroPanel then
        final=HeroDamage.finalMultiplier(stats.heroPanel,HeroSkills.enemy(target,core))
    end
    local full=math.max(core.g.minDamage,math.floor((result.dmg or 0)
        * (1+core:gemPassiveHunterBonus(target))*final))
    local count=volley.cfg and volley.cfg.count or self.rules.swordAttack.count
    local damage=math.floor(full*projectile.index/count)-math.floor(full*(projectile.index-1)/count)
    if damage<=0 then return end
    if result.crit then core:emit('onCritical',core.player,target,damage) end
    if volley.cfg.line then target.lineHit=projectile end
    core:applyDamage(target,damage,GD.TXT('attack_normal'),true,nil,result.crit==true,
        core.invasion and {kind="HurtAttack",element="Phy"} or nil)
    target.lineHit=nil
    core:emit('onAttackImpact',core.player,target,result.crit)
    core:healFromDamage(damage,stats,0)
    if not volley.triggered then
        volley.triggered=true
        core:gemOnBasicHit(target,result.crit,stats)
        core.atkCounter=(core.atkCounter or 0)+1
        if core.recordTreeBasicHit then core:recordTreeBasicHit() end
        if result.crit then
            core:checkSkillTriggers('on_basic_crit_extra',target)
            if core.rng:float()<(core.g.critTriggerProb or 1) then core:checkSkillTriggers('on_crit') end
        end
        core:checkSkillTriggers('on_attack_count')
        self:emit('onPlayerStrike',target,result)
        core:tryCombo()
        if core.comboAttackPending then
            core.comboAttackPending=false
            core:emit('onComboAttackStart',core.player)
            local nextTarget=self:frontMonster()
            if nextTarget then self:strike(core.player,nextTarget,true,true) end
        end
    end
end

-- 逐次碰撞沿用同一施法结算上下文；多目标汇总效果在本轮结束后结算。
function M:launchSkillSwords(pc)
    local cfg=RULES.skillSwordConfig(pc.sk)
    if not cfg then return false end
    local payload={cast=pc,targets={},seen={},knockback=cfg.knockback}
    local volley=Swords.Begin(self.swords,cfg,payload)
    self.skillSwordVolleys[#self.skillSwordVolleys+1]=volley
    return true
end

function M:finishSkillSwords()
    for i=#self.skillSwordVolleys,1,-1 do
        local volley=self.skillSwordVolleys[i]
        local busy=false
        for _,v in ipairs(self.swords.windups) do if v==volley then busy=true;break end end
        if not busy then
            for _,p in ipairs(self.swords.active) do if p.volley==volley then busy=true;break end end
        end
        if not busy then
            table.remove(self.skillSwordVolleys,i)
            local payload=volley.payload
            local pc=payload.cast
            if payload.thread and coroutine.status(payload.thread)=='suspended'
                and not pc.cancelledByUnequip and self.core.wave==pc.wave and self.core.player and self.core.player.hp>0 then
                self.skillSwordKnockback=payload.knockback
                local ok,err=self.core.data.WithCombatSaveBatch(self.core.run,coroutine.resume,payload.thread,nil)
                self.skillSwordKnockback=nil
                if not ok then error(err) end
            end
        end
    end
end

--- 装备变动时将状态按技能 ID 迁移；卸下后冷却仍按真实战斗时间流逝。
function M:syncEquippedSkillStates()
    local core = self.core
    local equipped = core.run and core.run.equip or {}
    local owners = self._skillSlotOwners
    local count = core.data.skillSlotCount()
    if not owners then
        owners = {}
        for slot=1,count do owners[slot] = equipped[slot] or '' end
        self._skillSlotOwners = owners
        return
    end
    local changed = false
    for slot=1,count do
        if (owners[slot] or '') ~= (equipped[slot] or '') then changed=true;break end
    end
    if not changed then return end
    local cache = self._skillStateCache or {}
    self._skillStateCache = cache
    for slot=1,count do
        local id = owners[slot]
        if id and id ~= '' then
            cache[id] = {state=core.skillState and core.skillState[slot], expire=self._cdExpire[slot],
                max=self._cdMaxSec[slot], snap=self._cdSnap[slot]}
        end
    end
    local states, expires, maxima, snaps, newOwners, slots = {}, {}, {}, {}, {}, {}
    for slot=1,count do
        local id = equipped[slot] or ''
        newOwners[slot] = id
        if id ~= '' then
            slots[id] = slot
            local saved = cache[id]
            if saved then
                states[slot] = saved.state
                if saved.expire and saved.expire > (core.time or 0) then
                    expires[slot], maxima[slot], snaps[slot] = saved.expire, saved.max, saved.snap
                    if states[slot] then states[slot].cdLeft = math.ceil((saved.expire - (core.time or 0)) / RULES.secondPerRound) end
                elseif saved.expire and states[slot] then
                    states[slot].cdLeft = 0
                end
                cache[id] = nil
            end
        end
    end
    core.skillState, self._cdExpire, self._cdMaxSec, self._cdSnap = states, expires, maxima, snaps
    self._skillSlotOwners = newOwners
    -- 移动中的技能继续指向新槽；已卸下的排队技能不再释放到错误槽位。
    if core.pendingCast and core.pendingCast.sk then
        local slot = slots[core.pendingCast.sk.id]
        if slot then core.pendingCast.slot = slot else core.pendingCast = nil end
    end
    for i=#(core.castQueue or {}),1,-1 do
        local cast = core.castQueue[i]
        local slot = cast.sk and slots[cast.sk.id]
        if slot then cast.slot = slot else table.remove(core.castQueue,i) end
    end
    for _,volley in ipairs(self.skillSwordVolleys or {}) do
        local cast = volley.payload and volley.payload.cast
        if cast and cast.sk then
            local slot = slots[cast.sk.id]
            if slot then cast.slot = slot else cast.cancelledByUnequip = true end
        end
    end
    core:syncUnlockedSkillStates()
end

--- 即时制技能 CD 独立通道（数值表 rules.realtimeCdSec，精确到逻辑帧）。
--- core 的施法路径把 cdLeft 写成表内「回合数」；引擎每帧巡检，把它翻译成
--- 逻辑秒「到期时刻」：
---   · expire 空而 cdLeft>0 → 刚施法落 CD，登记 expire = time + 独立表秒数
---   · 冷却中 cdLeft 被外部写小（击杀减CD/宝石支援减CD）→ 剩余按 cur/engine 比例缩放
---   · 外部写 0（免冷却释放/波重置 resetSkillCooldowns）→ 通道清空、槽位就绪
--- 之后 cdLeft 由引擎按剩余反写（core 以 cdLeft<=0 判断可放），归零精确发生在
--- expire 当帧——冷却时长不再受回合边界取整影响（此前「施法后秒变 1s」即此bug）。
function M:refreshCdChannel()
    local core = self.core
    local expire, maxSec = self._cdExpire, self._cdMaxSec
    local now = core.time or 0
    local spr = RULES.secondPerRound
    for slot, st in pairs(core.skillState or {}) do
        local cur = st.cdLeft or 0
        local exp = expire[slot]
        if exp then
            local rem = exp - now
            if cur <= 0 then
                expire[slot], maxSec[slot] = nil, nil
                st.cdLeft = 0
            else
                local engineCur = rem > 0 and math.ceil(rem / spr) or 0
                if cur < engineCur then
                    -- 外部减CD：按剩余比例立即折算新的到期时刻
                    rem = rem * (cur / math.max(engineCur, 1))
                    expire[slot] = now + rem
                end
                st.cdLeft = rem > 0 and math.ceil(rem / spr) or 0
                if rem <= 0 then
                    expire[slot], maxSec[slot] = nil, nil
                end
            end
        elseif cur > 0 then
            -- 本帧刚施法落 CD：独立数值表定秒数，登记到期时刻
            local sid = core.run.equip[slot]
            local sec = sid and RULES.realtimeCdSec(sid, cur)
            if not sec or sec <= 0 then sec = cur * spr end
            expire[slot] = now + sec
            maxSec[slot] = sec
            st.cdLeft = math.ceil(sec / spr)
        end
    end
end

--- UI 冷却显示（即时制）：返回剩余秒、总秒（连续小数，扇形丝滑扫描）。
--- 未登记通道时按剩余回合折算兜底。
function M:cdDisplay(slot)
    local core = self.core
    if core.heroGear and core.heroGear.art and next(core.heroGear.art.bar) then return HeroSkills.cd(core,slot) end
    if not (core.run.equip[slot] and core.run.equip[slot] ~= '') then return 0, 0 end
    local exp, maxSec = self._cdExpire[slot], self._cdMaxSec[slot]
    if exp and maxSec then
        local rem = exp - (core.time or 0)
        return math.max(0, rem), maxSec
    end
    local st = core.skillState and core.skillState[slot]
    local spr = RULES.secondPerRound
    local left = st and st.cdLeft or 0
    return left * spr, math.max(0, (st and st.cdMax or 0)) * spr
end

--- 推进技能演出管线（复用 core 的 castQueue/pendingCast/updateCast）。
--- 只维护 core.pendingCast 状态与本帧 casting 标记；调用方据 casting 决定
--- 是否暂停玩家行动。怪物与场景推进不受影响。
function M:updateCastPipeline(dt)
    local core = self.core
    if core.pendingCast then
        core:updateCast(dt)
    end
    if not core.pendingCast then
        local queuedCast = core.castQueue and core.castQueue[1]
        if queuedCast and (not queuedCast.deferUntilRound or (core.round or 0) >= queuedCast.deferUntilRound) then
            core:beginCast()
        end
    end
    self.casting = core.pendingCast ~= nil
end

--- 推进逻辑一帧。dt 已含倍速（与回合制一致，由 UI 传入 dt*GameSpeed）。
function M:Update(dt)
    if not dt or dt <= 0 then return end
    if not self.core.heroGear then return self:updateStep(dt) end
    local gear=require("hero_gear_battle")
    if not gear.flush(self.core,self.swords.active) then return end
    if self.state=="recovering" then
        -- 结算成功再回原波，避免丢失回刷击杀或重复发放奖励。
        GD.session.stalledRoom=nil
        self.core.layer=self.core.run.layer
        self:Begin()
        return
    end
    if self.state=="complete" then return end
    if self.state=="bossReady" then
        if self.events.onBossReady then self:emit("onBossReady",self.core.layer)
        else self:challengeBoss() end
        return
    end
    if self.state=="settling" then
        if self.core.heroGear.settled then self:startStageClear() end
        return
    end
    self:updateStep(dt)
    gear.flush(self.core,self.swords.active)
end

function M:updateStep(dt)
    local core = self.core
    -- 战败后的收势由画面时钟推进，等待重试时不再推进战斗或结算持续伤害。
    if core.state == "dead" then
        if self.state ~= "dead" then
            self.state = "dead"
            print(string.format("[RT] DEAD layer=%d wave=%d atD=%.0f kills=%d t=%.0fs",
                core.layer, core.wave, self.distance, core.run.kills or 0, core.time or 0))
        end
        return
    end
    if self.state == "dead" then return end
    local art=core.heroGear and core.heroGear.art
    local forcedMove=core.player.campaignPush or (art and art.motion)
    if core.heroGear then
        local room=core.heroGear.combatRoom
        if room and self.state=="combat" and core.state~="dead" then
            if room.deadline and core.time+dt>=room.deadline-1e-8 and not self:waveCleared() then
                core.time=room.deadline
                room.timedOut=true
                self.state="dead"
                core:playerDead()
                return
            end
            require("hero_campaign_combat").move(self,core.player,dt)
        end
        if core.heroGear.main and (not core.run.riftPanel or core.heroGear.petOwner) then
            local companions=require("hero_pet_battle")
            self.activePet=companions.sync(core,self.activePet)
            if self.state=="combat" then companions.tick(core,dt) end
        end
        HeroSkills.sync(core)
    end
    self:syncEquippedSkillStates()

    -- 即时制逻辑秒时钟：round 由秒数按 secondPerRound 折算。core 内部仍以
    -- “回合计”的数值（buff 到期、宝石支援冷却、波内延迟）由此获得秒制语义。
    -- 技能 CD 不在此递减：改由 refreshCdChannel 用「到期时刻」独立通道权威维护。
    core.time = (core.time or 0) + dt
    if core.invasion then
        core.invasion:tick()
        if core.player.hp<=0 then return end
    end
    if core.riftGuard then require("hero_rift_guard").tick(core,self,dt) end
    local newRound = math.floor(core.time / RULES.secondPerRound)
    if newRound ~= (core.round or 0) then
        core.round = newRound
        core.castedSlotsThisRound = {}
        core.comboTriggeredThisRound = false   -- 即时制「每轮」≡每秒：允许下一轮再触发一次连击
        core.waveRound = core.round - (core.waveStartRound or core.round)
        core:advanceMonsterStatuses()
        core:expirePlayerShield()
    end
    if core.player and (core.player.shieldBonusExpiresAt
        or (core.player.iceShield and core.player.iceShield.bonusExpiresAt)) then core:expirePlayerShield() end
    core:advanceExtendedBurns()
    if self.state=="combat" and core.heroGear then
        if core.heroGear.main then
            local panel=require("hero_gear_battle").basePanel(core)
            if panel.trinket or core.heroGear.horse then require("hero_trinket_battle").tick(core,panel) end
        end
        HeroSkills.tick(core)
    end

    -- 本帧的状态或技能也可能造成死亡。
    if core.state == "dead" or self.state == "dead" then return end

    local petTarget,petDistance
    if self.state=='combat' then petTarget,petDistance=self:frontMonster() end
    local petReach=RULES.engageGap+24
    if self.activePet and self.activePet.spec then
        petReach=require("hero_pet_actions").reach(self.activePet,petReach)
    end
    if not petDistance or petDistance>petReach then petTarget=nil end
    PetSystem.Update(core,self.activePet,dt,petTarget)

    -- 技能演出管线先行：施法只冻结玩家（casting），不再冻结全场
    self:updateCastPipeline(dt)

    -- 延后刷波：进入 combat 的当帧只置标志，下一帧再调 core，避免与 onWave 回调重入
    if self._pendingWaveSpawn then
        self._pendingWaveSpawn = false
        core:startNextWave()
        self._skillStateCache = {}
        self:spawnCurrentWave()
        self:refreshCdChannel()   -- startNextWave 已把 cdLeft 清零，同帧清空冷却通道
        return
    end

    if self.state == "advance" then
        self:updateAdvance(dt)
    elseif self.state == "combat" then
        self:updateCombat(dt,forcedMove)
    elseif self.state == "stageClear" then
        self:updateStageClear(dt)
    end
    -- 冷却通道统一在帧末巡检：本帧所有 cdLeft 写入（施法落 CD / 击杀减 CD /
    -- 宝石支援减 CD）都先于此处发生，登记或折算的到期时刻精确到当前帧。
    self:refreshCdChannel()
end

--- 推进态：主角向右走（施法时暂停走位），里程到达下一波点则切 combat 并请求刷波。
function M:updateAdvance(dt)
    local core = self.core
    if not self.casting then
        local step = heroWalkStep(core,dt)
        -- 空场时平滑收回跟进产生的屏幕偏移，给下一波留出前移空间。
        local recover=math.min(self.followOffset or 0,math.max(0,self:playerScreenOffset()),step*.5)
        self.followOffset=recover>0 and self.followOffset-recover or 0
        self.actorOrigin = self:screenOrigin() + step + recover
        self.distance = self.distance + step
        if self._walkLeft then self._walkLeft=self._walkLeft-dt end
    end

    -- advance 态永远只在中途遭遇「还有一波」；最后一波清完直接走 stageClear，
    -- 不会再回到 advance，因此这里无需处理 wave>=waveCount 的分支。
    local arrived=self.distance>=self._nextWaveTrigger
    if self._walkLeft then arrived=self._walkLeft<=1e-6 end
    if arrived and core.wave < self._waveCount then
        self.state = "combat"
        self._pendingWaveSpawn = true
    end
end

-- 停步与起手都检查同一个世界距离。飞剑或先出手的怪可能在本帧造成击退。
local function canReach(rt, distance)
    local limit = distance + rt.stopGap + 1
    if rt.wx > limit or rt.entering then return false end
    return not (rt.contactInset or rt.openingLine) or (rt.laneWorldX and rt.laneWorldX - RULES.visualCenterOffset <= limit)
end

local function monsterTurn(self, m)
    local core, rt = self.core, m.rt
    if m.campaign then
        if rt.atkTimer<=0 then require("hero_campaign_combat").cast(core,m) end
        return
    end
    if rt.atkTimer <= 0 then
        rt.atkTimer = rt.atkCd
        if core.invasion then core.invasion:normal(self,m)
        elseif not HeroSkills.intercept(core,m) then self:strike(m, core.player, false) end
        if core.heroGear and m.alive then EnemyEffects.restore(m,core.time) end
    end
    if rt.skillTimer and rt.skillTimer<=0 and core.player.hp>0 then
        if self:monsterSpecialStrike(m) then rt.skillTimer=rt.skill.interval end
    end
end

-- 只补前排让出的空间。未走完的距离挂在当前前排，死亡、换波时自然失效。
local function followKnockback(self,front,previous,dt,forcedMove)
    if not front or front.wx<=previous or forcedMove or self.casting then return end
    local core=self.core
    local art=core.heroGear and core.heroGear.art
    if core.player.hp<=0 or core.player.campaignPush or (art and art.motion)
        or (core.abyssStun or 0)>core.time or (core.riftStun or 0)>core.time then return end
    local space=front.wx-self.distance-math.min(front.stopGap,RULES.engageGap)
    if space<=0 then return end
    local step=math.min(front.wx-previous,space,heroWalkStep(core,dt))
    if step<=0 then return end
    front.followFrom=previous+step
    self.distance=self.distance+step
    self.followOffset=math.max(0,math.min(self:playerScreenOffset(),(self.followOffset or 0)+step))
end

local function readyFirst(a,b)
    if a.rt.readySince ~= b.rt.readySince then return a.rt.readySince < b.rt.readySince end
    return a.slot < b.slot
end

--- 交战态：主角与怪物同时各自按 CD 出手；技能到点即放（秒制 CD），
--- 施法动画仅暂停主角自己的走位/普攻，怪物照常逼近与攻击。
function M:updateCombat(dt,forcedMove)
    local core = self.core
    if not core.monsters or #core.monsters == 0 then return end
    local hasMelee = false
    for _, m in ipairs(core.monsters) do
        if m.alive and m.rt and not m.rt.ranged then
            hasMelee = true
            break
        end
    end
    -- 只剩远程怪时，由最近的一只继续靠近，保证站定的主角始终有机会普攻。
    local frontMonster = self:frontMonster(true)
    local frontRanged = not hasMelee and frontMonster
    local frontX = frontMonster and frontMonster.rt.wx

    local previousFront,front=math.huge,nil
    -- 1) 怪物向主角逼近，直到进入各自射程（远程停在较远处，近战贴身）
    for _, m in ipairs(core.monsters) do
        if m.alive and m.rt then
            m.rt.spawnDt = m.rt.spawnDt + dt
            if m.seal or m.energyDownTo or m.petWeakTo then EnemyEffects.update(m,core.time) end
            local stop = m.rt.ranged and m ~= frontRanged and RULES.rangedStopGap or RULES.engageGap
            stop=m.rt.reach or stop*(m.rt.bodyScale or 1)
            if m.rt.openingLine and m.campaignPush and m.campaignPush.left>0
                and m.rt.wx<=self.distance+stop+1 then m.rt.linePushed=true end
            local pushed=m.guardMoving or m.campaign and require("hero_campaign_combat").move(self,m,dt)
            m.rt.stopGap = stop
            if not pushed and (m.heroStun or 0)<=core.time and (m.rt.wx - self.distance > stop or not canReach(m.rt,self.distance)) then
                if m.rt.wx - self.distance > stop then
                    local speed = m.rt.walkSpeed * RULES.monsterCatchupMultiplier(m.rt.wx,frontX)*HeroSkills.slowFactor(core,m,true)
                    m.rt.wx = math.max(self.distance + stop, m.rt.wx - speed * dt)
                end
                m.rt.walkAcc = m.rt.walkAcc + dt
            end
            -- 用同一批存活且已入场的怪比较前后位置，群攻不能按命中只数累加。
            if not m.rt.entering then
                previousFront=math.min(previousFront,m.rt.followFrom or m.rt.wx)
                if not front or m.rt.wx<front.wx then front=m.rt end
            end
            m.rt.followFrom=m.rt.wx
            if m.rt.linePushed and not pushed and m.rt.wx<=self.distance+stop then m.rt.linePushed=nil end
        end
    end
    followKnockback(self,front,previousFront,dt,forcedMove)

    -- 先推进车道。后排即使已经走到逻辑距离，也要等画面真正进入攻击范围。
    self:updateSwordTargetLanes(dt)
    for _, m in ipairs(core.monsters) do
        if m.alive and m.rt then
            local inRange = canReach(m.rt, self.distance)
            if inRange and not m.rt.engaged then self:emit("onEngage", m) end
            m.rt.engaged = inRange
        end
    end

    -- 飞剑属于战斗逻辑，不能依赖画面或 UI 更新；先推进并结算碰撞。
    local winding = #self.swords.windups>0
    if winding or #self.swords.active>0 or #self.swords.casts>0 or #self.skillSwordVolleys>0 then
        core.data.WithCombatSaveBatch(core.run,function()
            Swords.Update(self.swords,dt,function(projectile,target) self:swordHit(projectile,target) end)
            self:finishSkillSwords()
        end)
    end
    -- 冰封仅冻结普通齐射的进度。神通保留公共出手节奏与各自冷却。
    if core.invasion and self.invasionBasic and not self.casting then
        self.invasionBasic=math.max(0,self.invasionBasic-dt*core.invasion:playerRate())
    end
    if winding and not self.casting then self.playerAtkTimer=math.max(0,self.playerAtkTimer-dt) end
    -- 2) 主角行动（技能施法和普攻前摇期间暂停）。
    if (core.abyssStun or 0)<=core.time and (core.riftStun or 0)<=core.time
        and not self.casting and not winding and #self.swords.windups==0 then
        local ps = core.player
        if ps and ps.hp > 0 then
            -- 血线治疗与普通冷却同时就绪时，先排入治疗；已开始的施法不被打断。
            -- 首领血线替代触发仍放在普通冷却之后，保留其原有相对顺序。
            core:checkHpTrigger(true)
            core:checkSkillTriggers("cooldown")
            core:checkBossHpTriggers()
            -- 刚置起施法 → 本帧玩家不再行动
            if not core.pendingCast then
                local target, trel = self:frontMonster()
                if target then
                    -- 普攻射程独立于击退跟进，刷波后仍原地迎敌。
                    if trel <= RULES.swordAttack.range then
                        self.playerAtkTimer = math.max(0,self.playerAtkTimer - dt)
                        if self.playerAtkTimer <= 0 and (not self.command or require("hero_battle_key").consume(self,target)) then
                            local cast=self:strike(ps, target, true)
                            if cast~=false then
                                self.playerAtkTimer = RULES.playerAtkBaseSec / playerAtkRate(core:playerStats().spd)
                                    / math.max(.1,HeroSkills.rate(core,cast and cast.s.id))
                                if self.command then self.command.duration=self.playerAtkTimer end
                                if core.invasion then self.invasionBasic=self.playerAtkTimer end
                            end
                        end
                    end
                end
            end
        end
    end

    -- 3) 每只进入射程的怪独立出手打主角：计时器只被该怪自己的 atkCd 复位，
    --    不在 casting 块内、不读玩家任何计时字段 → 与玩家并行判定。
    --    未交战（还在行进）的怪同样持续充能，进入射程时可能立刻出手。
    local capped = not core.riftGuard and core.run.mode=='main' and #core.monsters>6
    local available, waiting = RULES.crowd.maxAttackers, nil
    for _, m in ipairs(core.monsters) do
        if m.alive and m.rt then
            if core.riftGuard and not core.riftGuard.boss.alive then return end
            if m.campaign then
                require("hero_campaign_combat").tick(core,m)
                if core.state=="dead" then return end
            end
            local aura=core.heroGear and core.heroGear.petEnemy
            if m.rt.skillTimer then m.rt.skillTimer=math.max(0,m.rt.skillTimer-dt*(1+(aura and aura[44] or 0)/10000)) end
            local rt = m.rt
            local eligible = rt.engaged and (m.heroStun or 0)<=core.time and canReach(rt,self.distance)
            local rate = eligible and HeroSkills.slowFactor(core,m,false)*(1-(aura and aura[105] or 0)/10000)*(m.riftSpeed or 1) or 1
            if core.invasion and (not eligible or core.invasion.cast or core.time*1000<core.invasion.shield) then
                eligible,rate=false,0
            end
            rt.atkTimer = math.max(0, rt.atkTimer - dt*rate)
            if capped and m.tier=='normal' then
                -- 五个名额按各自的出手周期释放，不能每帧重选前五只，也不能每帧放行五只。
                if rt.atkTimer>0 then
                    if rt.crowdCooling then available = available - 1 end
                else
                    rt.crowdCooling = nil
                    -- 暂时被击退或眩晕时保留排队时间，但不占名额，也不能隔空出手。
                    if eligible then
                        rt.readySince = rt.readySince or core.time
                        waiting = waiting or {}
                        waiting[#waiting+1] = m
                    end
                end
            elseif eligible then
                monsterTurn(self,m)
            end
        end
    end
    if waiting and available>0 then
        table.sort(waiting,readyFirst)
        for _,m in ipairs(waiting) do
            if available<=0 or core.player.hp<=0 then break end
            local rt = m.rt
            if m.alive and rt.engaged and (m.heroStun or 0)<=core.time and canReach(rt,self.distance) then
                rt.readySince,rt.crowdCooling = nil,true
                available = available - 1
                monsterTurn(self,m)
            end
        end
    end

    -- 房内清组立即接战，不走换房结算、重置飞剑或冷却。
    if not self:waveCleared() then return end
    if core.heroGear and core.heroGear.crowd and core.state~="dead" and core.player.hp>0 then
        local first=GD.ReinforceRoom(core)
        if first then
            core.pendingWaveClear=nil
            self:spawnCurrentWave(first)
            core:emit("onReinforce",first)
            return
        end
    end
    self:finishWave()
end

--- 只交给画面已经发射的剑，未发射的队列和延迟命中随本场结束。
function M:takeFlyingSwords()
    local airborne = self.swords.active
    self.swords = Swords.New(self, self.rules.swordAttack)
    return airborne
end

--- 波次结算：最后一波→层末过场；否则继续推进到下一波点。
function M:finishWave()
    local core = self.core
    if core.heroGear and not require("hero_gear_battle").finishRoom(core) then return end
    local airborne = self:takeFlyingSwords()
    local cleared = core.wave
    core.pendingWaveClear = nil
    -- 复用 core 事件：UI 侧 onWaveClear 绑定负责每波均伤统计与按波云同步，不能漏发。
    core:emit("onWaveClear", cleared, airborne)
    -- 每波（含 Boss 波）清空后结算该波配置的掉落箱，与回合制 completeWaveClear 对齐。
    local wv = core:waveDef(cleared)
    local monsterDrop = GD.cfg.skillRules.monsterDrop
    if wv and wv.drop and (not monsterDrop or core.layer < monsterDrop.fromLayer) then
        core:rollDrop(wv.drop)
    end
    self:emit("onWaveCleared", cleared)
    if core.heroGear and core.heroGear.recovery then
        self.state="recovering"
        return
    end
    if cleared >= self._waveCount then
        if core.heroGear then
            self.state=core.heroGear.plan.bossRoom and "settling" or "bossReady"
            return
        end
        self.bossDefeatDistance = self.distance
        self:startStageClear()
    else
        -- 还有下一波：继续向前推进，设新触发点
        self.state = "advance"
        scheduleEncounter(self,false)
        print(string.format("[RT] wave %d cleared at t=%.1fs, nextTrigger=%s (layer %d)",
            cleared, core.time, self._walkLeft and self._walkLeft.."s" or self._nextWaveTrigger, core.layer))
    end
end

--- 层末过场：短暂加速冲刺，里程跑完后换层（core:clearLayer）并开新段路。
function M:startStageClear()
    if self.core.heroGear then
        if not self.core.heroGear.settled then return end
        self.bossDefeatDistance=self.distance
        if self.core.layer==require("hero_campaign").last then self.state="complete";return end
    end
    self.state = "stageClear"
    self.stageTimer = RULES.stageClearRun
    self:emit("onStageClear", self.core.layer)
    print(string.format("[RT] STAGE CLEAR layer=%d atD=%.0f", self.core.layer, self.distance))
end

function M:updateStageClear(dt)
    local core = self.core
    if self.casting then return end
    -- 过场保持推进手感（固定速度跑完预留里程）
    local speed = RULES.heroWalkSpeed * RULES.stageClearSpeedMult * heroMoveMultiplier(core)
    self.distance = self.distance + speed * dt
    self.actorOrigin = self:screenOrigin() + speed * dt
    self.stageTimer = self.stageTimer - speed * dt
    if self.stageTimer <= 0 then
        -- 换层：core:clearLayer 会 +layer、emit onLayerClear、推进成长；重置战斗态
        core:clearLayer()
        core.monsters = {}
        core.action = nil
        core.pendingCast = nil
        core.castQueue = {}
        core.state = "fighting"
        self.state = "advance"
        self:beginStage()
        print(string.format("[RT] LAYER-> %d waveCount=%d trigger=%s",
            core.layer, self._waveCount, self._walkLeft and self._walkLeft.."s" or self._nextWaveTrigger))
    end
end

return M
