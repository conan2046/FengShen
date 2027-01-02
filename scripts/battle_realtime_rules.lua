-- ============================================================================
-- battle_realtime_rules.lua  即时制（横版推图）数值规则模块
--
-- 定位：即时制表现模式下「所有可调数值与语义折算」的唯一出处。battle_realtime.lua
--   只负责调度（谁在走、谁在打、何时换波），具体参数一律从这里取，方便单独调平
--   即时制手感而不触碰回合制配置。
--
-- 回合制 → 即时制的数值桥：
--   战斗公式（伤害/暴击/命中/护盾…）与技能效果（doCastEffects、宝石触发）完全
--   复用 battle.lua / gamedata 配置，不另造一套；「时间语义」按域独立，互不污染：
--   · 技能冷却：独立数值表 realtimeCdSec（逐技能 skillCdSec → 档位 cdSecByRounds
--     → 线性默认），引擎登记「到期时刻」精确到逻辑帧，不再经回合折算——
--     2 回合技能即时制为 2 秒。
--   · buff / 宝石支援 / 波内延迟：仍走 core 的 round 域，由 secondPerRound 一个
--     系数统一折算（调它只影响这一域，不影响技能 CD 与普攻节奏）。
--   · 普攻节奏：playerAtkBaseSec / monsterAtkCadence 的基准与档位系数都是本模块
--     独立字段（只借用 GD.atkSpeed 这条属性→频率曲线）；要偏离回合制手感只改这里。
-- ============================================================================

local GD = require("gamedata")

local M = {}

-- ---------------------------------------------------------------
-- 时间语义折算（buff / 宝石支援 / 波内延迟域）
-- ---------------------------------------------------------------
--- 1 个「回合」等价的逻辑秒数。core 内部仍以回合计的数值（buff 到期、宝石支援
--- 持续、波内延迟）经引擎时钟统一折算；技能 CD 不走此桥，见上方独立数值表。
--- 标定 2.0：与回合制实测节奏对齐（一轮≈2.2 逻辑步），2 回合 buff≈4 秒。
--- 想给 buff 单独调快慢只改这里，不影响技能 CD / 普攻 / 怪物 AI。
M.secondPerRound = 2.0

-- ---------------------------------------------------------------
-- 即时制技能数值（独立一份，不借用回合制折算）
-- ---------------------------------------------------------------
--- 技能即时制冷却秒数的第一查表：键=技能 id，值=秒。逐技能精确调平衡只改这里，
--- 示例：["sk_slash_q8"] = 6.0。
M.skillCdSec = {}

--- 按「配置里的冷却回合数」给出的即时制标准秒数表（skillCdSec 未命中时使用）。
--- 即时制冷却较原档位缩短约两成；其他触发条件和持续时间不变。
M.cdSecByRounds = { [1] = 1.2, [2] = 2.0, [3] = 2.8, [4] = 3.6 }
--- 表外回合数按每回合 0.8 秒计算。
M.cdSecPerRound = 0.8

--- 技能即时制冷却（秒）：skillCdSec 逐技能覆写 → cdSecByRounds 档位表 → 线性默认。
function M.realtimeCdSec(skillId, rounds)
    local s = M.skillCdSec[skillId]
    if s and s > 0 then return s end
    local r = math.floor(rounds or 0)
    if r <= 0 then return 0 end
    return M.cdSecByRounds[r] or (r * M.cdSecPerRound)
end

-- ---------------------------------------------------------------
-- 普攻出手节奏（秒）
-- ---------------------------------------------------------------
--- 主角出手基准间隔：实际间隔 = atkBaseSec / M.atkRateCurve(spd)。
M.playerAtkBaseSec = 1.30
--- 即时制攻速属性→出手频率曲线（独立属性表入口）。atkRateParams 指向
--- 即时制 global 副本表（battle_realtime_data.build 注入，键：atkSpeedBase/
--- speedMaxMult/speedBase）；注入前兜底读回合制 global，数值一致。
--- 想只改即时制攻速收益：改 global 副本的上述键，或替换整个函数。
---@type table<string, number>|nil
M.atkRateParams = nil
---@type fun(spd: number): number
M.atkRateCurve = function(spd)
    local g = M.atkRateParams or GD.cfg.global
    return g.atkSpeedBase * (1 + g.speedMaxMult * (spd or 0) / ((spd or 0) + g.speedBase))
end
--- 怪物出手基准间隔：实际间隔 = monsterAtkBaseSec / 档位系数 / 攻速系数 × 抖动。
M.monsterAtkBaseSec = 1.60
--- 怪物档位出手加速。
M.monsterAtkRateByTier = { boss = 1.4, strong = 1.2 }
--- 怪物攻速折算强度：0 = 忽略 spd；1 = 与主角同用 GD.atkSpeed 曲线。
--- 只压缩到 [1, spdPow]，怪物不会因高 spd 变得比基准还慢。
M.monsterSpdAtkGain = 0.5
--- 个体出手抖动范围（相对倍率）：每只怪刷出时随机一次并固化为其专属冷却，
--- 保证同波怪不齐射、且与玩家计时器完全无关。
M.monsterAtkJitter = { min = 0.85, max = 1.25 }

-- ---------------------------------------------------------------
-- 空间推进与交战
-- ---------------------------------------------------------------
--- 主角行走基准速度（逻辑像素/秒），属性速度按 speedWalk 规则加成。
M.heroWalkSpeed = 240
-- 540 宽截图的横向跟镜框 x=82..432，换算为相对主角初始中心 x=260 的逻辑坐标。
M.cameraLeft, M.cameraRight = 82*2-260, 432*2-260
M.heroScreenMin = -120  -- 单次受击的后退保护，跟镜另算。
--- 御剑在主角活动区内缓慢巡游；战斗弹体与表现共用同一偏移。
function M.heroHoverOffset(time)
    return -50 + 95 * math.sin((time or 0) * 0.8)
end
function M.heroHoverOffsetX(time)
    return 80 * math.sin((time or 0) * 0.53)
end
--- 怪物迎面行走基准速度。
M.monsterWalkSpeed = 70
--- 受伤击退真实世界位置；短间隔内连续命中不重复叠加位移。
M.hitKnockback = { monster=40, player=28, repeatInterval=0.18 }
-- 赶路时匀速滚动，交战时只叠加镜头实际移动的距离。
M.backgroundScrollSpeed = 72
function M.backgroundOffset(elapsed, tile, cameraTravel)
    return (math.max(0, elapsed or 0) * M.backgroundScrollSpeed + (cameraTravel or 0)) % tile
end
--- Boss 移速折算。
M.monsterWalkSpeedByTier = { boss = 0.7 }
--- 近战交战距离：敌我中心间距小于此值即可互相出手。
M.engageGap = 150
--- 战斗画面中怪物中心相对世界距离的额外偏移。
M.visualCenterOffset = 60
--- 远程怪停步施法距离。
M.rangedStopGap = 270
-- 后排与最前方敌人距离过大时加速追赶，避免长时间落单。
M.monsterCatchupGap = 120
M.monsterCatchupSpan = 200
M.monsterCatchupMaxBonus = 0.5
function M.monsterCatchupMultiplier(position, frontPosition)
    local lag = math.max(0, (position or 0) - (frontPosition or position or 0) - M.monsterCatchupGap)
    return 1 + math.min(M.monsterCatchupMaxBonus, lag / M.monsterCatchupSpan)
end
--- 新波首只怪出现在主角右前方的距离（屏幕外入场由渲染层裁切兜底）。
M.spawnAhead = 720
--- 同波多怪的横向间隔。
M.monsterStride = 150
-- 怪潮体验初版：即时制主线普通波，奖励仍以原波次怪物为基准。
M.crowd = { maxCount=24, countPerLayer=3, normalHpBp=700, rows=8, columnSpacing=125,
    rowSpacing=48, frontOffset=50, positionJitterX=45, positionJitterY=5, maxAttackers=5,
    closeInDistance=300, contactStagger=40 }
-- 封神路普通房。各批共用房间进度，列间距按战斗坐标计算。
-- 1080 宽画布的主角锚点为 260，右边界距锚点 820。整列从屏外跑入，越过边缘才可受击。
M.roomCrowd = { firstLayer=8, batches=4, size=12, rows=4, columnSpacing=155,
    farScale=0.5, entryStart=910, entrySeconds=4.0, reinforceSeconds=3.2, visibleAt=740, speedSpread=0.15 }
M.entryNormalFraction = 0.65

-- 整批跑入时按实时时间播放，队首完成主要位移后恢复所选档位。
-- 只在播放端调节每帧推进的战斗时间，离线结算与回放仍走相同的逻辑步长。
function M.entryPlaybackSpeed(rt,selected)
    if selected<=1 or not rt or rt.state~="combat" then return selected end
    local approaching=false
    for _,m in ipairs(rt.core.monsters or {}) do
        local lane=m.rt
        if m.alive and lane then
            -- 已在场的单位继续交战，增援不拖慢正在进行的攻击和技能。
            if not lane.entrySeconds or lane.engaged or (m.hp and m.maxHp and m.hp<m.maxHp)
                or lane.spawnDt>=lane.entrySeconds*M.entryNormalFraction then
                return selected
            end
            approaching=true
        end
    end
    return approaching and 1 or selected
end

-- 全批速度均值保持为 1。每列各取一档慢、中慢、中快、快，再独立打乱站位。
function M.roomSpeedRates(rules,rng)
    local rates={}
    local columns=math.ceil(rules.size/rules.rows)
    for column=0,columns-1 do
        local base=column*rules.rows
        for row=0,rules.rows-1 do
            local rank=row*columns+(column+row)%columns
            local fraction=rank/math.max(1,rules.size-1)
            rates[base+row+1]=1+rules.speedSpread*(2*fraction-1)
        end
        for i=base+rules.rows,base+2,-1 do
            local j=rng:range(base+1,i)
            rates[i],rates[j]=rates[j],rates[i]
        end
    end
    return rates
end
function M.crowdCount(layer)
    return math.min(M.crowd.maxCount, math.max(1, math.floor(tonumber(layer) or 1)) * M.crowd.countPerLayer)
end
-- 金吒普攻：每次发射一把剑，使用完整的一次普攻伤害预算。
M.swordAttack = { count=1, angle=40, duration=0.85, spacing=0, scale=1.4,
    windup=1.47, hitRadius=36, followSeconds=1.2, range=1200 }
-- 前七关每路最多四只。普攻命中队首后沿该路平飞，至多再穿三只。
M.openingLine = { depth=4, laneGap=90, spacing=112, start=450, speed=1300 }
-- 普通房 10002 行进两秒。首次离营另留起步时间，出生区间按当前屏宽平移到右边界外。
M.openingRoom = {
    walk=2, departure=.35, edge=980, visibleAt=600,
    -- Cocos monsterGetPoint 的相对距离、区间宽度，及封神跑入车道的战斗秒数。
    points={{600,120,2.1},{800,200,2.7},{1200,240,3.4}},
}
-- 三技能样板：剑数为单次释放上限，普攻与其他技能单独计算。
---@type table<integer, any>
M.skillSwords = {
    [1]={counts={2,2,2,2,3,3,4,5},pierce=1,knockback=60,angle=8,scale=1.8},
    [5]={counts={2,4,6,8,10,13,16,20},pierce=2,knockback=25,angle=40,scale=2.0},
}
function M.skillSwordConfig(skill)
    local spec=skill and M.skillSwords[skill.familyId]
    if not spec then return nil end
    local q=math.max(1,math.min(8,tonumber(tostring(skill.quality):match('q(%d+)')) or 1))
    return {count=spec.counts[q],angle=spec.angle,duration=.55,spacing=skill.familyId==5 and 0 or .05,
        windup=0,hitRadius=36,followSeconds=.8,range=1200,scale=spec.scale,
        pierce=spec.pierce+(skill.treeSwordPierce or 0),knockback=spec.knockback,familyId=skill.familyId,
        launchFan=skill.familyId==5}
end
--- 每层起步到第一波点的路程。
M.baseStage = 1400
--- 清一波后到下一波点的路程。
M.perWave = 450
--- 层末过场额外冲刺里程（跑完即换层）。
M.stageClearRun = 900
--- 过场冲刺速度倍率。
M.stageClearSpeedMult = 1.6
--- 主角出手节奏随属性速度的加成：walk = heroWalkSpeed × speedWalk(dt) 下限/上限。
M.speedWalkBase = 0.85
M.speedWalkGain = 0.4
M.speedWalkGainCap = 1.5
M.speedWalkRef = 400

--- 怪物独立出手周期（逻辑秒）——怪物 AI 专属 CD 通道。
--- 输入只有三样：档位系数、该怪自身的 spd、刷出时固化的个体抖动。
--- 不读玩家普攻计时、不读技能 cdLeft、不随 secondPerRound 变化，
--- 因此怪物的冷却节奏与玩家的任何时钟完全解耦（并行判定）。
function M.monsterAtkCadence(tier, spd, jitter)
    local cadence = M.monsterAtkBaseSec / (M.monsterAtkRateByTier[tier] or 1.0)
    local spdMult = M.atkRateCurve(spd)               -- 独立攻速曲线（默认同回合制）
    local gain = 1 + (spdMult - 1) * M.monsterSpdAtkGain
    cadence = cadence / math.max(1.0, gain)
    return cadence * (jitter or 1.0)
end

--- 怪物行走速度（逻辑像素/秒）。
function M.monsterWalkFor(tier)
    return M.monsterWalkSpeed * (M.monsterWalkSpeedByTier[tier] or 1.0)
end

return M
