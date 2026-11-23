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
--     2 回合技能即时制精确 5 秒。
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
--- 标定点：2 回合技能 = 5 秒（与回合制体感对齐，玩家验收基准）。
--- 1 回合略短；4 回合 = 9 秒：与回合制实测（4 回合技能实际释放间隔 ~8.8s）
--- 误差 <3%，保证不同冷却档位的相对节奏不被扭曲。
M.cdSecByRounds = { [1] = 3.0, [2] = 5.0, [3] = 7.0, [4] = 9.0 }
--- 表外回合数按 4 回合锚点线性外推（cdSecByRounds 的斜率 ≈2 秒/回合）。
M.cdSecPerRound = 2.0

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
--- 怪物迎面行走基准速度。
M.monsterWalkSpeed = 210
--- Boss 移速折算。
M.monsterWalkSpeedByTier = { boss = 0.7 }
--- 近战交战距离：敌我中心间距小于此值即可互相出手。
M.engageGap = 150
--- 战斗画面中怪物中心相对世界距离的额外偏移，以及新波接近时的目标中心间距。
M.visualCenterOffset = 60
M.approachStopScreenGap = 300
--- 远程怪停步施法距离。
M.rangedStopGap = 470
--- 新波首只怪出现在主角右前方的距离（屏幕外入场由渲染层裁切兜底）。
M.spawnAhead = 720
--- 同波多怪的横向间隔。
M.monsterStride = 150
--- 每层起步到第一波点的路程。
M.baseStage = 1400
--- 清一波后到下一波点的路程。
M.perWave = 900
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
