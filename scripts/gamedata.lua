-- ============================================================================
-- gamedata.lua  存档 / 会话状态 / 索引 / 品质合成 / 掉落 / 榜单 / 文本 / 公式
-- 数值配置来自 data.lua（Lua 数据表，随包加载）；存档用 File 读写沙箱
-- 强制规范：程序只执行通用逻辑，所有游戏规则来自数据表
-- ============================================================================
local GD = require("data")
GD.tasks = require("task_data")
-- 宠物入口和原引导任务的开放条件不同。更换主线时保留原引导进度门槛。
local petGuideLayer
for _,task in ipairs(GD.tasks) do
    if task.code=="MAIN_028" and task.kind=="layer" then petGuideLayer=task.target;break end
end
GD.skillRules = require("skill_rules")
GD.mainlineBalance = require("mainline_balance")
GD.trialBalance = require("trial_balance")
-- 转盘停用。历史配置可能仍为开启，主线与极限都不再启动或发奖。
if GD.global.crazyTime then GD.global.crazyTime.enabled=false end
if GD.trialBalance.wheelReward then GD.trialBalance.wheelReward.enabled=false end
GD.monsterAtlas = require("monster_atlas_data")
local Builds = require("builds")
local GemSlots = require("gem_slots")
local Exchange = require("exchange")
local OfflineReward = require("offline_reward")
local RankCounters = require("rank_counters")
local Evolution = require("evolution")
local MonsterAtlas = require("monster_atlas")
local Pets = require("pets")
local SkillPerf = require("skill_perf")
local Equipment = require("equipment")
local AttributePower = require("attribute_power")
local SafeSave = require("safe_save")
local M = {}

-- 统一使用属性配置权重；排行榜保留独立的历史属性点口径。
function M.AttributeCombatPower(attributes)
    return AttributePower.Calculate(attributes, assert(GD.global.powerWeights, '缺少战力权重配置'))
end
local EMPTY_SKILL_RULE = {}

---@class PlayerAutoPushSettings
---@field mode string
---@field recordDeaths boolean
---@field recordKills boolean
---@field recordDps boolean
---@field [string] any
---@class PlayerAutoPushStats
---@field deaths number
---@field kills number
---@field lastWaveDamagePerRound number
---@class PlayerAutoBuildSettings
---@field selectedBuildId string
---@field userSelected boolean
---@class PlayerAudioSettings
---@field musicEnabled boolean
---@field sfxEnabled boolean
---@field musicVolume integer
---@field sfxVolume integer
---@field volumeConfigured boolean
---@class PlayerMainState
---@field heroResources? table
---@field autoPushSettings PlayerAutoPushSettings
---@field autoPushStats PlayerAutoPushStats
---@field dismantleOnReplace boolean
---@field autoBuildSettings PlayerAutoBuildSettings
---@field audioSettings PlayerAudioSettings
---@field [string] any

M.cfg = GD
M.texts = GD.texts

-- Config 中所有原小数项按万分比整数保存；统一在加载时还原为运行时小数。
local FIXED_POINT_CONFIG_KEYS = {
    "actionGapSec",
    "atkSpeedBase",
    "attrHoldDelaySec",
    "attrHoldRepeatSec",
    "battleHitFramePct",
    "battleInitialDelaySec",
    "bossEnragePerSec",
    "castFallbackSec",
    "comboCap",
    "comboInitial",
    "controlResistCap",
    "counterCap",
    "counterInitial",
    "critCap",
    "critDmgBase",
    "critInitial",
    "critTriggerProb",
    "deathRetryDelaySec",
    "dmgReductionCap",
    "dodgeCap",
    "dodgeInitial",
    "effectHitCap",
    "hitFlashSec",
    "hitRateMax",
    "hitRateMin",
    "layerBreakSec",
    "layerHealPct",
    "lifestealCap",
    "meleeMoveSec",
    "normalAtkCoef",
    "roundGapSec",
    "speedExpiryCheckSec",
    "speedMaxMult",
    "strikeFallbackSec",
    "waveBreakSec",
    "waveHealPct",
 }
local globalCfg = GD.global
---@cast globalCfg table<string, number>
for _, key in ipairs(FIXED_POINT_CONFIG_KEYS) do
    if globalCfg[key] ~= nil then globalCfg[key] = globalCfg[key] / 10000 end
end

local SAVE_MAIN = "tower_save_main.json"
local SAVE_TRIAL = "tower_save_trial.json"
local SAVE_SETTINGS = "tower_settings.json"
-- 只在启动读档之前切换，主档、试炼和设置不能跨档混用。
function M.UsePreviewProfile()
    assert(not M.main,"已读档，禁止切换存档")
    M.previewProfile=true
    SAVE_MAIN="fengshen_preview_v1_main.json"
    SAVE_TRIAL="fengshen_preview_v1_trial.json"
    SAVE_SETTINGS="fengshen_preview_v1_settings.json"
end
local SkillTree = require('skill_tree_rules')
M.SkillTree = SkillTree
local DAY_TZ_OFFSET = 8 * 3600
local mainSaveBlocked
local combatFile
local combatWrite={} -- 仅内部战斗事务可选分帧归档，其他 SaveNow 调用仍要求主档完成。

--- 当前 UTC+8 自然日序号；用于每日统计和每日广告计数。
function M.DayIndexUTC8()
    return math.floor((os.time() + DAY_TZ_OFFSET) / 86400)
end

-- ---------------------------------------------------------------------------
-- 存档 JSON 读写（沙箱路径；配置不走文件）
-- ---------------------------------------------------------------------------
local function writeJSON(path, t, mode)
    if path == SAVE_MAIN and mainSaveBlocked then
        print("[gamedata] 主存档只读: " .. mainSaveBlocked)
        return false
    end
    local ok, s = pcall(cjson.encode, t)
    if not ok then print("[gamedata] 存档编码失败: " .. tostring(s)) return false end
    if path == SAVE_MAIN then
        if combatFile then
            combatFile.confirmed=nil
            combatFile.viewBusy=true
        end
        local saved,reason,mustBlock
        if combatFile and mode==combatWrite and t.heroResources and t.heroResources.gear then
            saved,reason,mustBlock=SafeSave.Checkpoint(combatFile,s)
            combatFile.wrote=true
        else
            saved=true
            local verified
            if combatFile then
                local promoting=combatFile.pending
                saved,reason,mustBlock=SafeSave.Flush(combatFile)
                if saved and promoting then verified=combatFile.primary end
                -- 手动/切后台/云档写入后不能继续沿用上次战斗的内存基准。
                combatFile.primary,combatFile.archiveDelay=nil,nil
            end
            if saved then saved,reason,mustBlock=SafeSave.Write(path,s,fileSystem,File,FILE_READ,FILE_WRITE,verified) end
        end
        if not saved then
            print('[gamedata] 主存档保存失败: '..tostring(reason))
            if mustBlock then mainSaveBlocked = reason end
        end
        return saved
    end
    local f = File(path, FILE_WRITE)
    if not f or not f:IsOpen() then print("[gamedata] 无法写入存档: " .. path) return false end
    local wrote = f:WriteString(s)
    f:Close()
    if not wrote then print("[gamedata] 存档写入未完成: " .. path) end
    return wrote == true
end

local function readJSON(path)
    if not fileSystem:FileExists(path) then return nil end
    local f = File(path, FILE_READ)
    if not f or not f:IsOpen() then return nil end
    local s = f:ReadString()
    f:Close()
    local ok, v = pcall(cjson.decode, s)
    if not ok then return nil end
    return v
end

-- ---------------------------------------------------------------------------
-- 网络流量累计
-- 游戏逻辑不依赖这些计数，纯供设置页展示，且每次读取都重建自「当日已存字节」，
-- 因此存档缺失 dailyTraffic 字段时按 0 处理即可，无需迁移。
-- ---------------------------------------------------------------------------
-- M.main 由 LoadSaves() 建立，而最早的下载（UI.Init 加载字体）发生在它之前，
-- 下载和云上传只做内存计数。打开设置或已有保存时才合并，不单独请求写盘。
local pendingTrafficBytes,pendingTrafficDay = 0,nil

local function foldPendingTraffic()
    if pendingTrafficBytes <= 0 or not M.main then return end
    local today = M.DayIndexUTC8()
    local bytes=pendingTrafficBytes
    pendingTrafficBytes=0
    if today~=pendingTrafficDay then return end
    if (M.main.dailyTraffic or {}).day ~= today then
        M.main.dailyTraffic = { day = today, bytes = 0 }
    end
    M.main.dailyTraffic.bytes = (M.main.dailyTraffic.bytes or 0) + bytes
end

--- 把一段真实发生的网络流量并入今日累计（跨自然日自动归零）。
--- 只接受正数，避免调用方传入负值把计数冲掉。
function M.AddTrafficBytes(n)
    n = tonumber(n)
    if not n or n <= 0 then return end
    local today=M.DayIndexUTC8()
    if today~=pendingTrafficDay then pendingTrafficBytes,pendingTrafficDay=0,today end
    pendingTrafficBytes = pendingTrafficBytes + n
end

--- 今日累计网络流量（字节）
--- 会顺带把待并入的字节折进来，因此这是个带副作用的读取。
function M.TodayTrafficBytes()
    foldPendingTraffic()
    local rec = M.main and M.main.dailyTraffic
    if not rec or rec.day ~= M.DayIndexUTC8() then return 0 end
    return math.max(0, tonumber(rec.bytes) or 0)
end

local function hexToRGBA(hex)
    local r = tonumber(hex:sub(2, 3), 16) or 255
    local g = tonumber(hex:sub(4, 5), 16) or 255
    local b = tonumber(hex:sub(6, 7), 16) or 255
    return { r, g, b, 255 }
end

-- ---------------------------------------------------------------------------
-- 配置索引（data.lua 提供表内容）
-- ---------------------------------------------------------------------------
M.attrList = GD.attributes.list
M.baseAttrs = GD.attributes.base
M.qList = {}
M.qById = {}
M.qOrder = {}
M.synthByFrom = {}
M.qUnlockByLayer = GD.quality.qualityUnlockByLayer
M.skillsById = {}
M.autoBuilds = Builds.list
M.skillPoolByQuality = {}
M.monstersById = {}
M.speedByCode = {}

-- Layer 表的区间规则与指定层细调共用此解析器；只缓存当前层，避免长线层数占内存。
local resolvedLayer
local resolvedMode, resolvedFloor
local function roundDiv10Even(n)
    local q, rem = n // 10, n % 10
    if rem > 5 or (rem == 5 and q % 2 ~= 0) then return q + 1 end
    return q
end

function M.resolveLayer(mode, floor)
    mode = mode == "trial" and "trial" or "main"
    assert(type(floor) == "number" and floor >= 1 and floor % 1 == 0, "层数必须为正整数")
    if resolvedMode == mode and resolvedFloor == floor then return resolvedLayer end
    local rules = assert(GD.layers[mode], "模式缺少 Layer 规则")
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
    local wavePick = (tune and tune.wavePick) or base.wavePick
    local waveCount = (tune and tune.waveCount) or base.waveCount
    local waveSet = assert(GD.waveSets[theme], "缺少 Wave 波组 " .. theme)
    local waveIds = {}
    for _, id in ipairs(waveSet) do
        if wavePick == "all" or GD.waves[id].type == "normal" then
            waveIds[#waveIds + 1] = id
            if #waveIds == waveCount then break end
        end
    end
    assert(#waveIds == waveCount, "Layer 波数不足：" .. theme)
    for _, rule in ipairs({base, tune or {}}) do
        for _, swap in ipairs(rule.waveSwap or {}) do
            assert(swap[1] >= 1 and swap[1] <= waveCount and GD.waves[swap[2]], "Layer.waveSwap 无效")
            waveIds[swap[1]] = swap[2]
        end
    end
    local t = floor - 1
    local add = {}
    for _, key in ipairs({"hp", "atk", "def", "spd"}) do
        local linear = base[key .. "Linear"]
        local quad10 = base[key .. "Quad10"]
        local value = roundDiv10Even(10 * linear * t + quad10 * t * t)
            + ((base.add or {})[key] or 0) + (((tune or {}).add or {})[key] or 0)
        if value ~= 0 then add[key] = value end
    end
    for _, rule in ipairs({base, tune or {}}) do
        for key, value in pairs(rule.add or {}) do
            if key ~= "hp" and key ~= "atk" and key ~= "def" and key ~= "spd" then
                add[key] = (add[key] or 0) + value
            end
        end
    end
    local result = {
        theme = theme, waveIds = waveIds, waveCount = waveCount, add = add,
        normalAtkMultiplier = (tune and tune.normalAtkMultiplier) or base.normalAtkMultiplier,
        bossAtkMultiplier = (tune and tune.bossAtkMultiplier) or base.bossAtkMultiplier,
    }
    for _, tier in ipairs({"normal", "elite", "strong", "boss"}) do
        for _, stat in ipairs({"Atk", "Hp", "Def"}) do
            local key = tier .. stat .. "Multiplier"
            result[key] = (tune and tune[key]) or base[key]
        end
    end
    resolvedMode, resolvedFloor, resolvedLayer = mode, floor, result
    return result
end

local monsterReferenceAdds

--- 极限额外倍率仅增长到配置封顶层；主线自身成长在封顶后继续生效。
function M.TrialMonsterMultiplier(layer)
    local rule = M.cfg.trialBalance
    local progress = math.min(1, math.max(0, (layer - rule.firstLayer) / (rule.capLayer - rule.firstLayer)))
    return rule.firstMultiplier + (rule.maxMultiplier - rule.firstMultiplier) * progress
end

--- 非普通怪按同阶级的主题属性基准计算，避免换主题后耐久大幅倒退。
function M.MainlineMonsterTuning(floor, tier)
    local config = M.cfg.mainlineBalance
    local anchors = config and config.tiers[tier]
    if not anchors or floor < config.firstLayer then return nil end
    if not monsterReferenceAdds then
        monsterReferenceAdds = {}
        for _, theme in ipairs(config.referenceThemes) do
            for _, waveId in ipairs(assert(M.cfg.waveSets[theme], "怪物强度基准缺少主题波组")) do
                local wave = M.cfg.waves[waveId]
                local adds = monsterReferenceAdds[wave.type] or {}
                monsterReferenceAdds[wave.type] = adds
                for _, stat in ipairs({"hp", "atk", "def"}) do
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
    for _, stat in ipairs({"hp", "atk", "def"}) do multipliers[stat] = left[stat] + (right[stat] - left[stat]) * progress end
    return multipliers, monsterReferenceAdds[tier]
end

function M.TXT(key, ...)
    local s = M.texts[key] or key
    if select("#", ...) > 0 then
        local ok, r = pcall(string.format, s, ...)
        if ok then return r end
    end
    return s
end

local WAVE_TEXT_KEYS = {
    normal = "wave_normal", elite = "wave_elite", strong = "wave_strong", boss = "wave_boss",
}
function M.waveTypeLabel(waveType)
    return M.TXT(WAVE_TEXT_KEYS[waveType] or WAVE_TEXT_KEYS.normal)
end

local KILL_REWARD_TIER_INDEX = { normal = 1, elite = 2, strong = 3, boss = 4 }
function M.KillRewardAttrPoints(tier)
    local index = assert(KILL_REWARD_TIER_INDEX[tier], "未知怪物阶级的击杀属性点奖励: " .. tostring(tier)) --[[@as integer]]
    ---@type number[]
    local rewards = assert(M.cfg.monsters.killRewardAttrPointsByTier, "Config.KillingReward 缺失")
    local points = assert(tonumber(rewards[index]), "Config.KillingReward 缺少阶级奖励: " .. tostring(tier))
    assert(points >= 0 and points == math.floor(points), "Config.KillingReward 必须为非负整数")
    return points
end

function M.LoadAll()
    local cfg = M.cfg
    monsterReferenceAdds = nil

    resolvedMode, resolvedFloor, resolvedLayer = nil, nil, nil

    M.qList = {}
    M.qById = {}
    M.qOrder = {}
    M.skillsById = {}
    M.skillPoolByQuality = {}
    M.gemsById = {}
    M.gemPoolByQuality = {}
    for _, gem in ipairs(cfg.gems.list) do
        M.gemsById[gem.id] = gem
        M.gemPoolByQuality[gem.quality] = M.gemPoolByQuality[gem.quality] or {}
        table.insert(M.gemPoolByQuality[gem.quality], gem.id)
    end
    M.monstersById = {}
    M.speedByCode = {}
    for _, q in ipairs(cfg.quality.list) do
        q.rgba = hexToRGBA(q.color)
        M.qList[#M.qList + 1] = q
        M.qById[q.id] = q
        M.qOrder[q.id] = q.order
    end
    table.sort(M.qList, function(a, b) return a.order < b.order end)
    M.synthByFrom = {}
    for _, s in ipairs(cfg.quality.synth) do M.synthByFrom[s.from] = s end

    for _, s in ipairs(cfg.skills.list) do
        M.skillsById[s.id] = s
        M.skillPoolByQuality[s.quality] = M.skillPoolByQuality[s.quality] or {}
        table.insert(M.skillPoolByQuality[s.quality], s.id)
    end

    for _, m in ipairs(cfg.monsters.list) do M.monstersById[m.id] = m end
    for _, rule in ipairs(cfg.speedRules) do M.speedByCode[rule.code] = rule end

    print("[gamedata] 配置加载完成: 技能" .. #cfg.skills.list .. " 怪物" .. #cfg.monsters.list)
end

-- ---------------------------------------------------------------------------
-- 品质 / 层数解锁
-- ---------------------------------------------------------------------------
function M.qualityCapForLayer(layer)
    for _, u in ipairs(M.qUnlockByLayer) do
        if layer <= u.maxLayer then
            return M.qOrder[u.maxQuality], u.maxQuality
        end
    end
    return #M.qList, M.qList[#M.qList].id
end

function M.canSynthFrom(fromQid, bestLayer)
    -- 合成链门槛以 synth 规则的 unlockLayer 为准
    -- （qualityUnlockByLayer 只控制掉落/产出品质上限，不再作为合成门禁，避免两套门槛互相矛盾）
    local rule = M.synthByFrom[fromQid]
    if not rule then return false end
    return bestLayer >= rule.unlockLayer, rule
end

function M.itemQualityAllowed(run, itemId)
    local item = M.cfg.items[itemId]
    if not item or item.quality == nil then return true end
    local capOrder, capId = M.qualityCapForLayer(run and run.bestLayer or 1)
    local itemOrder = M.qOrder[item.quality]
    local maxOrder = capOrder or M.qOrder[capId]
    local lateDrop = GD.skillRules.lateDrop
    if item.type == M.cfg.types.item.skill_book and lateDrop
        and (run and run.bestLayer or 1) >= lateDrop.fromLayer then
        maxOrder = math.min(maxOrder, M.qOrder[lateDrop.maxQuality])
    end
    return itemOrder == nil or maxOrder == nil or itemOrder <= maxOrder
end

local function dropEntryAllowed(run, entry)
    if entry.reward then return M.itemQualityAllowed(run, entry.reward[1]) end
    return true -- nested boxes are filtered again when their rewards are granted
end

-- ---------------------------------------------------------------------------
-- 掉落（Drop 表：按 BoxId 分箱，由 Wave.dropBoxId 引用）
--   Box 内每条 entry：
--     type=1 单抽：同箱内所有 type=1 条目按 prob 加权，只抽 1 条
--     type=2 独立roll：每条按自身 prob（0..10000）独立判定是否掉落
--     reward    = [ItemId, count]       → 落地 Item
--     randomBox = [BoxId, min, max]     → 自引用开嵌套箱（开 min..max 次）
--     unlock    = {type=1,param=层数}   → 历史最高层达到参数值后才进入候选池
--   Item 多态（type）：1属性点 / 2技能书 / 3掉落包 / 4属性 / 5buff
-- ---------------------------------------------------------------------------
local DROP_DEPTH_MAX = 8
local DROP_UNLOCK_BEST_LAYER = 1

function M.isDropEntryUnlocked(run, entry)
    local unlock = entry.unlock
    if not unlock then return true end
    if unlock.type == DROP_UNLOCK_BEST_LAYER then
        return (run.bestLayer or 0) >= unlock.param
    end
    return false
end

--- 解析一个掉落箱，返回落地清单 granted = { {itemId,count,type,name,skillId?}, ... }
function M.rollDropBox(rng, run, boxId, depth, excludeSkillBooks)
    local granted = {}
    depth = depth or 0
    if not boxId or depth > DROP_DEPTH_MAX then return granted end
    local box = M.cfg.monsters.boxes[boxId]
    if not box then return granted end

    local dropType = M.cfg.types.drop
    -- independent 独立 roll；single 进入单抽池
    local pool1 = {}
    for _, e in ipairs(box) do
        if M.isDropEntryUnlocked(run, e) and dropEntryAllowed(run, e) and e.type == dropType.single then
            pool1[#pool1 + 1] = e
        elseif M.isDropEntryUnlocked(run, e) and dropEntryAllowed(run, e) and e.type == dropType.independent then
            if rng:range(0, 9999) < (e.prob or 0) then
                M._grantDropEntry(rng, run, e, depth, granted, excludeSkillBooks)
            end
        end
    end
    if #pool1 > 0 then
        local total = 0
        for _, e in ipairs(pool1) do total = total + (e.prob or 0) end
        if total > 0 then
            local r = rng:range(0, total - 1)
            local acc = 0
            for _, e in ipairs(pool1) do
                acc = acc + (e.prob or 0)
                if r < acc then
                    M._grantDropEntry(rng, run, e, depth, granted, excludeSkillBooks)
                    break
                end
            end
        end
    end
    return granted
end

function M._grantDropEntry(rng, run, e, depth, granted, excludeSkillBooks)
    if e.randomBox then
        local bid, mn, mx = e.randomBox[1], e.randomBox[2], e.randomBox[3]
        local n = rng:range(mn, mx)
        for _ = 1, n do
            local start = #granted
            local sub = M.rollDropBox(rng, run, bid, depth + 1, excludeSkillBooks)
            for _, g in ipairs(sub) do granted[#granted + 1] = g end
            if e.marqueeId then
                for i = start + 1, #granted do granted[i].marqueeId = e.marqueeId end
            end
        end
    elseif e.reward then
        local start = #granted
        M.grantItem(run, e.reward[1], e.reward[2] or 1, rng, depth, granted, excludeSkillBooks)
        if e.marqueeId then
            for i = start + 1, #granted do granted[i].marqueeId = e.marqueeId end
        end
    end
end

--- 落地一个 Item（按 type 多态），登记到 granted
function M.grantItem(run, itemId, count, rng, depth, granted, excludeSkillBooks)
    local it = M.cfg.items[itemId]
    if not it then return end
    if excludeSkillBooks and it.type == M.cfg.types.item.skill_book then return end
    if not M.itemQualityAllowed(run, itemId) then return end
    count = count or 1
    local itemType = M.cfg.types.item
    if it.type == itemType.currency then
        -- 属性点：直接进自由点池
        run.free = run.free + count
        granted[#granted + 1] = { itemId = itemId, count = count, type = itemType.currency, name = it.name }
    elseif it.type == itemType.pet_material then
        if itemId ~= Pets.config.upgradeItemId or not run.petState then return end
        run.petState.essence = run.petState.essence + count
        granted[#granted + 1] = { itemId = itemId, count = count, type = itemType.pet_material, name = it.name }
        if M.onPetMaterialGranted then M.onPetMaterialGranted(run) end
    elseif it.type == itemType.skill_book then
        -- 技能书：parameter = Skill.id（int），转 code 入包；count 副本
        local code = M.cfg.skills.byId[it.parameter]
        if code then
            for _ = 1, count do
                local ok, _, actualId = M.gainSkillBook(run, code)
                if ok then
                    local actualItemId, actualItem = itemId, it
                    if actualId ~= code then
                        for id, candidate in pairs(M.cfg.items) do
                            if candidate.type == itemType.skill_book and M.cfg.skills.byId[candidate.parameter] == actualId then
                                actualItemId, actualItem = id, candidate
                                break
                            end
                        end
                    end
                    granted[#granted + 1] = { itemId = actualItemId, count = 1, type = itemType.skill_book, name = actualItem.name, skillId = actualId }
                end
            end
        end
    elseif it.type == itemType.drop_box then
        -- 掉落包：parameter = BoxId，递归开箱 count 次
        for _ = 1, count do
            local sub = M.rollDropBox(rng, run, it.parameter, (depth or 0) + 1, excludeSkillBooks)
            for _, g in ipairs(sub) do granted[#granted + 1] = g end
        end
    elseif it.type == itemType.attribute then
        -- 属性道具：attributeIncome 永久加成到 run.alloc
        if it.attributeIncome then
            for _, ai in ipairs(it.attributeIncome) do
                run.alloc[ai.attrId] = (run.alloc[ai.attrId] or 0) + ai.value * count
            end
            granted[#granted + 1] = { itemId = itemId, count = count, type = itemType.attribute, name = it.name }
        end
    elseif it.type == itemType.buff then
        -- buff 道具：parameter = Buff.id
        M.applyItemBuff(run, it.parameter, count)
        granted[#granted + 1] = { itemId = itemId, count = count, type = itemType.buff, name = it.name }
    end
end

local function buffState(run)
    run.buffState = run.buffState or {}
    return run.buffState
end

function M.buffModifiers(run)
    local flat, percent, control = {}, {}, {}
    for buffId, state in pairs(run.buffState or {}) do
        local b = M.cfg.buffs[buffId]
        if b and (state.stacks or 0) > 0 and (state.remaining == nil or state.remaining > 0) then
            local stacks = state.stacks
            local bt = M.cfg.types.buff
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

function M.hasBuff(run, buffType)
    local _, _, control = M.buffModifiers(run)
    return control[buffType] == true
end

function M.activeSustainEffects(run)
    local result = {}
    for buffId, state in pairs(run.buffState or {}) do
        local b = M.cfg.buffs[buffId] --[[@as table<string, any>?]]
        if b and b.sustainEffect and (state.stacks or 0) > 0
            and (state.remaining == nil or state.remaining > 0) then
            result[#result + 1] = { buffId = buffId, effectId = b.sustainEffect, stacks = state.stacks }
        end
    end
    return result
end

function M.advanceBuffs(run)
    for buffId, state in pairs(run.buffState or {}) do
        local b = M.cfg.buffs[buffId]
        if b and b.param1 == 2 and state.remaining then
            state.remaining = state.remaining - 1
            if state.remaining <= 0 then run.buffState[buffId] = nil end
        end
    end
end

--- buff 道具落地：Param1=1 为运行态，Param1=2 为本场；Param2 为持续回合，Maxlayer 为叠层上限。
function M.applyItemBuff(run, buffId, count)
    local b = M.cfg.buffs[buffId] --[[@as table<string, any>?]]
    if not b then return end
    count = count or 1
    local buffType = M.cfg.types.buff
    if b.type == buffType.speed then
        local dur = assert(b.time, "加速 Buff 缺少 BuffTime") / 1000
        M.main.speed3End = math.max(M.main.speed3End or 0, os.time() + dur)
    elseif b.type == buffType.attr_flat or b.type == buffType.attr_percent
        or b.type == buffType.stun or b.type == buffType.silence then
        local state = buffState(run)[buffId] or { stacks = 0 }
        state.stacks = math.min((b.maxlayer or math.huge), state.stacks + count)
        if b.param2 then state.remaining = math.max(state.remaining or 0, b.param2) end
        if b.sustainEffect then state.sustainEffect = b.sustainEffect end
        buffState(run)[buffId] = state
    end
end

-- ---------------------------------------------------------------------------
-- 属性与公式
-- ---------------------------------------------------------------------------
function M.computeFinals(alloc, buffs)
    local f = {}
    for _, a in ipairs(M.attrList) do
        local v = assert(M.baseAttrs[a.id], "属性缺少 base: " .. tostring(a.id))
            + (alloc[a.id] or 0) * assert(a.perPoint, "属性缺少 perPoint: " .. tostring(a.id)) / 10000
        if buffs and buffs[a.id] then v = v + buffs[a.id] end
        f[a.id] = v
    end
    return f
end

function M.computeBattleFinals(run, passiveBuffs, excludeTemporary)
    local f = M.computeFinals(run.alloc, passiveBuffs)
    local flat, percent = {}, {}
    if not excludeTemporary then flat, percent = M.buffModifiers(run) end
    for attr, value in pairs(flat) do f[attr] = (f[attr] or 0) + value end
    for attr, value in pairs(percent) do f[attr] = (f[attr] or 0) * (1 + value) end
    return f
end

-- 属性点软上限换算：初始率 + (上限 - 初始率) × 属性值 / (属性值 + 基准)
local function attributeChance(value, initial, cap, base)
    local v = math.max(0, value or 0)
    local b = math.max(0.000001, base or 0)
    return math.min(cap, initial + (cap - initial) * v / (v + b))
end

function M.critRate(critVal)
    local g = M.cfg.global
    return attributeChance(critVal, g.critInitial, g.critCap, g.critBase)
end
function M.atkSpeed(spd)
    local g = M.cfg.global
    return g.atkSpeedBase * (1 + g.speedMaxMult * spd / (spd + g.speedBase))
end
function M.hitRate(ev, acc)
    local g = M.cfg.global
    local dodge = attributeChance(ev, g.dodgeInitial, g.dodgeCap, (acc or 0) + g.dodgeBase)
    return math.max(g.hitRateMin, math.min(g.hitRateMax, 1 - dodge))
end
function M.dodgeRate(ev, acc)
    return 1 - M.hitRate(ev, acc)
end
function M.effectRate(value)
    local g = M.cfg.global
    return g.effectHitCap * value / (value + g.effectBase)
end
function M.controlResistRate(value)
    local g = M.cfg.global
    return g.controlResistCap * value / (value + g.effectBase)
end
function M.comboRate(value)
    local g = M.cfg.global
    return attributeChance(value, g.comboInitial, g.comboCap, g.effectBase)
end
function M.counterRate(value)
    local g = M.cfg.global
    return attributeChance(value, g.counterInitial, g.counterCap, g.effectBase)
end
function M.lifestealRate(value)
    local g = M.cfg.global
    return g.lifestealCap * value / (value + g.effectBase)
end
function M.defReduction(def, _layer)
    local g = M.cfg.global
    -- 玩家与怪物共用固定防御基数；层数只影响各自的 DEF 属性成长。
    local base = assert(g.defBase, "Config.defBase 缺失")
    return math.min(def / (def + base), g.dmgReductionCap)
end

-- ---------------------------------------------------------------------------
-- 存档结构 / 会话
-- ---------------------------------------------------------------------------
---@type PlayerMainState
M.main = nil
M.trial = nil
M.session = { mode = "main", run = nil }
M.nextUid = 1

local function defaultAlloc()
    local a = {}
    for _, at in ipairs(M.attrList) do a[at.id] = 0 end
    return a
end

function M.skillSlotCount()
    return #assert(M.cfg.global.skillSlotUnlockLayers, "Config 缺少 skillSlotUnlockLayers")
end

function M.defaultEquip()
    local equip = {}
    for i = 1, M.skillSlotCount() do equip[i] = "" end
    return equip
end

function M.modeRule(mode)
    return assert(M.cfg.modes[mode or M.session.mode], "未配置模式规则: " .. tostring(mode))
end

local defaultAutoRecordOn = false
local Tasks = require("tasks")

local function checkResourceSection(data)
    if data.heroResources == nil then return true end
    local ok,section = pcall(function() return require("hero_resource_save").loadSection(data) end)
    if not ok then return false, "战斗资源存档版本或内容无效，禁止覆盖" end
    return true,nil,section
end

function M.LoadSaves(isGM)
    if combatFile then
        SafeSave.CancelPreparation(combatFile)
        require("hero_resource_save").clearPrepared()
    end
    M.offlineSessionActive = false
    if isGM ~= nil then defaultAutoRecordOn = isGM == true end
    local loaded = readJSON(SAVE_MAIN)
    mainSaveBlocked = nil
    combatFile=nil
    if fileSystem:FileExists(SAVE_MAIN) and type(loaded) ~= 'table' then
        mainSaveBlocked = '主存档读取或解码失败，禁止覆盖'
    end
    if not mainSaveBlocked and GetPlatform and GetPlatform()=="Web" then
        combatFile=SafeSave.CombatFile(SAVE_MAIN,fileSystem,File,FILE_READ,FILE_WRITE)
        local recovered
        local ok,reason=SafeSave.Recover(combatFile,function(text)
            local decoded,data=pcall(cjson.decode,text)
            if not decoded or type(data)~="table" or not loaded or type(data.heroResources)~="table"
                or not data.heroResources.gear or not tonumber(data.savedAt)
                or tonumber(data.savedAt)<(tonumber(loaded.savedAt) or 0)
                or not checkResourceSection(data) or not Equipment.NewState(data.equipmentState) then return false end
            recovered=data
            return true
        end)
        if not ok then mainSaveBlocked=reason
        elseif recovered then loaded=recovered end
    end
    local d = type(loaded) == 'table' and loaded or {}
    local resourceOk, resourceError, resourceSection = checkResourceSection(d)
    if not resourceOk then mainSaveBlocked = resourceError end
    if M.previewProfile and not d.heroResources and (fileSystem:FileExists(SAVE_MAIN)
        or fileSystem:FileExists(SAVE_MAIN..".previous") or fileSystem:FileExists(SAVE_MAIN..".pending")
        or fileSystem:FileExists(SAVE_SETTINGS) or fileSystem:FileExists(SAVE_TRIAL)) then
        mainSaveBlocked="本地测试档不完整，保留原文件和备份"
    end
    local equipmentState, equipmentError = Equipment.NewState(d.equipmentState)
    if not equipmentState then mainSaveBlocked = equipmentError end
    local savedSettings = readJSON(SAVE_SETTINGS) or d
    local savedAutoPush = savedSettings.autoPushSettings or {}
    local savedAutoBuild = savedSettings.autoBuildSettings or {}
    local savedSynthesis = savedSettings.synthesisSettings or d.synthesisSettings or {}
    local savedAudio = savedSettings.audioSettings or {}
    local savedDailyTraffic = d.dailyTraffic or {}
    local today = M.DayIndexUTC8()
    local saveUpdatedAt = math.max(0, tonumber(d.savedAt) or 0, tonumber(savedSettings.savedAt) or 0)
    local hasLocalMain = fileSystem:FileExists(SAVE_MAIN)
    if hasLocalMain and type(loaded)=='table' and d.equipmentState==nil and equipmentState
        and Equipment.rules.legacyRealmMigration==1 then
        -- 旧档只按已到达层数迁移境界，不凭空创建或授予装备实例。
        equipmentState.realm=Equipment.LevelForLayer(tonumber(d.curLayer) or 1)
    end
    local hasLocalSave = hasLocalMain
        or fileSystem:FileExists(SAVE_SETTINGS) or fileSystem:FileExists(SAVE_TRIAL)
    local lastExitAt = math.max(0, tonumber(d.lastExitAt) or 0)
    local lastActivityAt = math.max(0, tonumber(d.lastActivityAt) or 0)
    local offlineAnchor = lastExitAt > 0 and lastExitAt or (lastActivityAt > 0 and lastActivityAt or math.max(0, tonumber(d.savedAt) or 0))
    local offlineSeconds = offlineAnchor > 0 and math.max(0, os.time() - offlineAnchor) or 0
    ---@type PlayerMainState
    local st = {
        version = d.version or 1,
        heroResources = resourceSection or d.heroResources,
        heroGuide = d.heroGuide,
        heroArena = d.heroArena,
        saveUpdatedAt = saveUpdatedAt,
        localSaveExists = hasLocalSave,
        -- 已移除开局配点引导；后续引导仍使用此标记判断前置流程。
        newPlayerGuideDone = true,
        bestLayer = d.bestLayer or 1,
        -- 老档按已到达的主线层数或既有技能树进度迁移，避免收回已解锁入口。
        skillTreeUnlocked = d.skillTreeUnlocked == true or (d.skillTreeUnlocked == nil and (
            (tonumber(d.bestLayer) or 1)>1 or (tonumber(d.curLayer) or 1)>1
            or (type(d.skillTree)=='table' and ((tonumber(d.skillTree.points) or 0)>0
                or (type(d.skillTree.levels)=='table' and next(d.skillTree.levels)~=nil))))),
        skillEvolution = Evolution.NewState(d.skillEvolution),
        skillTree = SkillTree.NewState(d.skillTree),
        treeEquipSlots = type(d.treeEquipSlots)=='table' and d.treeEquipSlots or {},
        pets = Pets.NewState(d.pets),
        equipmentState = equipmentState,
        monsterAtlas = MonsterAtlas.NewState(d.monsterAtlas, os.time()),
        curLayer = d.curLayer or 1,
        bestWave = d.bestWave or 1,
        totalFree = d.totalFree or 0,
        tasks = Tasks.newState(d.tasks),
        -- 保留旧档字段供回退。待领奖层不再折算为新次数，也不进入战斗运行态。
        crazyTimeTickets = d.crazyTimeTickets,
        crazyTimeQueue = d.crazyTimeQueue,
        crazyTimePendingLayer = d.crazyTimePendingLayer,
        alloc = d.alloc or defaultAlloc(),
        bag = d.bag or {},
        gemBag = d.gemBag or {},
        gemSlots = d.gemSlots or {},
        gemSlotLocks = d.gemSlotLocks or {},
        skillBagUnread = d.skillBagUnread == true,
        gemBagUnread = d.gemBagUnread == true,
        exchangeUnlocked = d.exchangeUnlocked == true,
        autoBuildHoldEmpty = d.autoBuildHoldEmpty or {},
        equip = d.equip or M.defaultEquip(),
        equipLocks = d.equipLocks or {},
        locked = d.locked or {},
        dex = d.dex or {},
        synthTipAck = d.synthTipAck or false,
        synthesisSettings = { skill = savedSynthesis.skill == true, gem = savedSynthesis.gem == true },
        speed3End = d.speed3End or 0,   -- X3 加速到期时间戳（os.time，0=未解锁）
        lastExitAt = lastExitAt,       -- 最近一次正常关闭时间（os.time）
        lastActivityAt = lastActivityAt,
        offlineSeconds = offlineSeconds,
        pendingOfflinePoints = OfflineReward.Pending(d.pendingOfflinePoints, 0),
        rankKills = math.max(0, math.floor(tonumber(d.rankKills) or 0)),
        rankDeaths = math.max(0, math.floor(tonumber(d.rankDeaths) or 0)),
        rankCounterResetPending = {
            kills = type(d.rankCounterResetPending) == "table" and d.rankCounterResetPending.kills == true,
            deaths = type(d.rankCounterResetPending) == "table" and d.rankCounterResetPending.deaths == true,
        },
        adDay = d.adDay or 0,           -- 广告每日计次所属自然日（UTC+8 天数，0=未计）
        adDayCount = d.adDayCount or 0, -- 当日已完整观看激励视频次数
        adChestDay = tonumber(d.adChestDay) or 0,
        adChestSkillCount = math.max(0, tonumber(d.adChestSkillCount) or 0),
        adChestGemCount = math.max(0, tonumber(d.adChestGemCount) or 0),
        adBuff = type(d.adBuff) == "table" and d.adBuff or {},
        adWatchStats = d.adWatchStats, -- 按入口累计 {speed|chest_skill|chest_gem, {requests, completed}}
        autoPushSettings = {
            mode = savedAutoPush.mode == "trial" and "trial" or "main",
            recordDeaths = defaultAutoRecordOn and savedAutoPush.recordDeaths ~= false,
            recordKills = defaultAutoRecordOn and savedAutoPush.recordKills ~= false,
            recordDps = defaultAutoRecordOn and savedAutoPush.recordDps ~= false,
        },
        autoBuildSettings = {
            -- 新玩家默认关闭；只恢复玩家在设置中明确保存的流派。
            selectedBuildId = savedAutoBuild.userSelected == true
                and Builds.byId[savedAutoBuild.selectedBuildId] and savedAutoBuild.selectedBuildId or "",
            userSelected = savedAutoBuild.userSelected == true,
        },
        -- 旧档的逐怪同步与未设置的账号统一使用每波同步。
        cloudSaveMode = savedSettings.cloudSaveMode == "layer" and "layer" or "wave",
        battleSpeedIndex = math.max(1, math.min(#M.cfg.speedRules,
            math.floor(tonumber(savedSettings.battleSpeedIndex) or 1))),
        normalBattleSpeedIndex = math.max(1, math.min(#M.cfg.speedRules,
            math.floor(tonumber(savedSettings.normalBattleSpeedIndex)
                or tonumber(savedSettings.battleSpeedIndex) or 1))),
        gmSpeedOverride = savedSettings.gmSpeedOverride == true,
        dismantleOnReplace = d.dismantleOnReplace == true,
        autoPushStats = {
            deaths = math.max(0, tonumber((d.autoPushStats or {}).deaths) or 0),
            kills = math.max(0, tonumber((d.autoPushStats or {}).kills) or 0),
            lastWaveDamagePerRound = math.max(0,
                tonumber((d.autoPushStats or {}).lastWaveDamagePerRound) or 0),
        },
        dailyTraffic = {
            day = today,
            bytes = tonumber(savedDailyTraffic.day) == today
                and math.max(0, tonumber(savedDailyTraffic.bytes) or 0) or 0,
        },
        audioSettings = {
            -- 新账号默认开启；保留玩家明确保存的关闭选择。
            musicEnabled = savedAudio.musicEnabled ~= false,
            sfxEnabled = savedAudio.sfxEnabled ~= false,
            musicVolume = math.max(1,math.min(100,math.floor(tonumber(savedAudio.musicVolume) or 100))),
            sfxVolume = math.max(1,math.min(100,math.floor(tonumber(savedAudio.sfxVolume) or 100))),
            volumeConfigured = savedAudio.volumeConfigured == true,
        },
        showDamage = savedSettings.showDamage ~= false,
        -- 帧率显示开关。属于本机偏好，不进云存档快照（见 BuildCloudSaveSnapshot）。
        -- 新玩家默认关闭；保留玩家明确保存的开关选择。
        showFps = savedSettings.showFps == true,
        -- 设备适配属于本机偏好，不随云存档在设备间迁移。
        cutoutScreenLayout = savedSettings.cutoutScreenLayout == true,
        -- 战斗表现模式（本机偏好，不进云快照）：turn=回合制 | realtime=即时制。
        -- 新项目默认即时制，保留用户明确选择的回合制。
        battleMode = savedSettings.battleMode == "turn" and "turn" or "realtime",
    }
    M.main = st
    Pets.ActivateByLayer(st.pets, st.bestLayer)
    -- 将旧版按技能类型锁定的状态迁移到每个背包实例和装备槽。
    for _, entry in ipairs(st.bag) do
        if st.locked[entry.skillId] then entry.locked = true end
    end
    for slot, sid in ipairs(st.equip) do
        if st.locked[sid] then st.equipLocks[tostring(slot)] = true end
    end
    st.locked = {}
    -- 兼容此前错误配置的五类宝石；保留数量、品质和所在槽位。
    local oldKinds = {damage = "zhuixing", critical = "lianzhan", execute = "pojia",
        shield = "shouhu", heal = "shisheng"}
    local function migrateGemId(id)
        if type(id) ~= "string" then return id end
        local kind, quality = id:match("^([a-z]+)_(q%d+)$")
        local mapped = kind and oldKinds[kind] and (oldKinds[kind] .. "_" .. quality)
        return mapped and M.gemsById[mapped] and mapped or id
    end
    for _, entry in ipairs(st.gemBag) do entry.gemId = migrateGemId(entry.gemId) end
    M.nextUid = 1
    for _, e in ipairs(st.bag) do
        if (e.uid or 0) >= M.nextUid then M.nextUid = e.uid + 1 end
    end
    M.nextGemUid = 1
    for _, e in ipairs(st.gemBag) do
        if (e.uid or 0) >= M.nextGemUid then M.nextGemUid = e.uid + 1 end
    end
    for _, sockets in pairs(st.gemSlots) do
        for _, entry in ipairs(sockets) do
            if type(entry) == "table" then
                entry.gemId = migrateGemId(entry.gemId)
                M.nextGemUid = math.max(M.nextGemUid, (entry.uid or 0) + 1)
            end
        end
    end
    for key, sockets in pairs(st.gemSlots) do
        local locks = st.gemSlotLocks[key]
        for i, entry in ipairs(sockets) do
            local id = GemSlots.gemId(entry)
            if id and id ~= "" and type(entry) ~= "table" then
                sockets[i] = {uid = M.nextGemUid, gemId = migrateGemId(id), level = 1,
                    locked = locks and locks[tostring(i)] == true or nil}
                M.nextGemUid = M.nextGemUid + 1
            end
        end
    end
    st.gemSlotLocks = {}
    -- 旧存档兼容：重复装备的技能退回背包，只保留最前面的槽位。
    local seenEquip = {}
    for slot = 1, M.skillSlotCount() do
        local sid = st.equip[slot]
        if sid == nil then st.equip[slot] = "" end
        if sid and sid ~= "" then
            if seenEquip[sid] then
                st.equip[slot] = ""
                M.addSkillToBag(st, sid)
            else
                seenEquip[sid] = true
            end
        end
    end

    local t = readJSON(SAVE_TRIAL) or {}
    M.main.saveUpdatedAt = math.max(M.main.saveUpdatedAt, tonumber(t.savedAt) or 0)
    M.trial = { bestLayer = t.bestLayer or 0, bestWave = t.bestWave or 0, bestKills = t.bestKills or 0,
                bestPower = t.bestPower or 0, runs = t.runs or 0, tipAck = t.tipAck or false }

    M.session.mode = "main"
    M.session.backgroundTrialRun = nil
    M.session.run = M.BuildMainRun()
    -- 无引导状态的旧档按 300 层任务是否已完成区分触发方式。
    local savedPetGuide = d.petGuideState
    if savedPetGuide == 'waiting' or savedPetGuide == 'legacy' or savedPetGuide == 'pending' or savedPetGuide == 'done' then
        st.petGuideState = savedPetGuide
    else
        local item = M.TaskVisible()[1]
        local alreadyComplete = st.tasks.claimed.MAIN_028 == true
            or M.HeroPetGuideReady()
            or (item and item.task.code == 'MAIN_028' and item.complete)
        st.petGuideState = alreadyComplete and 'legacy' or 'waiting'
    end
    -- 首次登录尚未选定本地档或云档，不因解锁标记提前刷新旧档时间戳。
    if M.UpdateExchangeUnlock() and st.heroResources and st.heroResources.gear then M.SaveNow() end
    print("[gamedata] 存档加载: 最高层=" .. st.bestLayer .. " 背包=" .. #st.bag)
end

function M.BuildMainRun()
    local st = M.main
    st.gemBag, st.gemSlots = st.gemBag or {}, st.gemSlots or {}
    local rule = M.modeRule("main")
    local alloc = rule.inheritAttrs and st.alloc or defaultAlloc()
    local bag = rule.inheritSkills and st.bag or {}
    local equip = rule.inheritSkills and st.equip or M.defaultEquip()
    -- 旧技能仍归原档所有，不让旧主动、被动在未装神通时重新进入即时战斗。
    if st.heroResources and st.heroResources.gear then equip=M.defaultEquip() end
    return {
        mode = "main",
        skillTreeUnlocked = st.skillTreeUnlocked == true,
        skillTree = st.skillTree,
        skillEvolution = st.skillEvolution,
        treeEquipSlots = st.treeEquipSlots,
        petState = st.pets,
        layer = st.curLayer,
        bestLayer = st.bestLayer,
        bestWave = st.bestWave,
        startWave = rule.deathRestartWave,
        free = rule.attrPermanent and (st.totalFree - M.allocUsed({ alloc = alloc })) or 0,
        alloc = alloc,
        bag = bag,
        gemBag = rule.inheritSkills and st.gemBag or {},
        gemSlots = rule.inheritSkills and st.gemSlots or {},
        gemSlotLocks = rule.inheritSkills and st.gemSlotLocks or {},
        skillBagUnread = st.skillBagUnread == true,
        gemBagUnread = st.gemBagUnread == true,
        autoBuildHoldEmpty = st.autoBuildHoldEmpty,
        equip = equip,
        equipLocks = rule.inheritSkills and st.equipLocks or {},
        locked = rule.inheritSkills and st.locked or {},
        dex = rule.inheritSkills and st.dex or {},
        kills = 0,
    }
end

function M.UsesHeroMainTask()
    return M.session.mode=="main" and M.main and M.main.battleMode=="realtime"
        and M.main.heroResources and M.main.heroResources.gear~=nil
end

function M.HeroPetGuideReady()
    return M.UsesHeroMainTask() and petGuideLayer and M.main.bestLayer>=petGuideLayer
        and Pets.Unlocked(M.main.bestLayer)
end

function M.TaskVisible()
    if not M.main then return {} end
    if M.UsesHeroMainTask() then return require("hero_main_task").visible(M.main.heroResources,M.main.pets) end
    local run = M.session.mode == "main" and M.session.run or M.main
    Tasks.sync(M.main.tasks, run, M.skillsById, M.gemsById, M.qOrder)
    return Tasks.visible(M.cfg.tasks or {}, M.main.tasks, M.main.bestLayer)
end

function M.RecordTaskKill(run)
    if not M.main or M.session.mode ~= "main" or M.session.run ~= run then return end
    if M.UsesHeroMainTask() then return end -- 主线按有效击杀批次入账，避免表现层重复计数。
    local item = M.TaskVisible()[1]
    if item and item.task.kind == "kill" and not item.complete then
        M.main.tasks.kills = math.min(item.total, M.main.tasks.kills + 1)
    end
end

function M.ClaimTask(code,automatic)
    if M.session.mode ~= "main" or not M.session.run then return false end
    for _, item in ipairs(M.TaskVisible()) do
        if item.task.code == code and item.complete then
            if item.task.kind=="hero" then
                return require("hero_gear_battle").change{action="mainTask",id=item.task.sourceId,automatic=automatic==true}
            end
            local previousPetGuide = M.main.petGuideState
            if code == 'MAIN_028' and previousPetGuide == 'waiting' then M.main.petGuideState = 'pending' end
            M.main.tasks.claimed[code] = true
            M.session.run.free = M.session.run.free + item.task.reward
            local previousTotal = M.main.totalFree
            local previousKills = M.main.tasks.kills
            local previousActive = M.main.tasks.active
            if item.task.kind == "kill" then M.main.tasks.kills = 0 end
            M.main.tasks.active = nil
            if not M.SaveNow() then
                M.main.petGuideState = previousPetGuide
                M.main.tasks.claimed[code] = nil
                M.session.run.free = M.session.run.free - item.task.reward
                M.main.totalFree = previousTotal
                M.main.tasks.kills = previousKills
                M.main.tasks.active = previousActive
                return false
            end
            return true
        end
    end
    return false
end

function M.allocUsed(run)
    local used = 0
    for _, a in ipairs(M.attrList) do used = used + (run.alloc[a.id] or 0) end
    return used
end

function M.StartTrialRun()
    local tr = M.cfg.modes.trial
    local run = {
        mode = "trial",
        layer = tr.trialBaseLayer,
        bestLayer = tr.trialBaseLayer,
        bestWave = 0,
        free = tr.trialBasePoints,
        alloc = defaultAlloc(),
        bag = {},
        gemBag = {},
        gemSlots = {},
        gemSlotLocks = {}, equipLocks = {},
        equip = M.defaultEquip(),
        locked = {},
        dex = {},
        kills = 0,
    }
    M.session.mode = "trial"
    M.session.run = run
    return run
end

function M.RestartCurrentRun()
    local mode = M.session.mode
    local rule = M.modeRule(mode)
    if rule.deathEnds then return M.StartTrialRun() end
    if mode == "main" then
        local run = M.BuildMainRun()
        M.session.run = run
        return run
    end
    error("模式缺少重试构建器: " .. tostring(mode))
end

local function syncMainRunProgress()
    if M.session.run then
        local rule = M.modeRule(M.session.mode)
        if M.session.mode == "main" and rule.attrPermanent then
            M.main.curLayer = M.session.run.layer
            M.main.bestLayer = M.session.run.bestLayer
            M.main.bestWave = M.session.run.bestWave or M.main.bestWave
            M.main.totalFree = M.allocUsed(M.session.run) + M.session.run.free
        end
    end
end

local function mainSaveData()
    syncMainRunProgress()
    return {
        version = M.main.version, bestLayer = M.main.bestLayer, curLayer = M.main.curLayer,
        heroResources = M.main.heroResources,
        heroGuide = M.main.heroGuide,
        heroArena = M.main.heroArena,
        newPlayerGuideDone = M.main.newPlayerGuideDone == true,
        petGuideState = M.main.petGuideState,
        savedAt = M.main.saveUpdatedAt or 0,
        bestWave = M.main.bestWave, totalFree = M.main.totalFree, alloc = M.main.alloc,
        tasks = M.main.tasks,
        crazyTimeTickets = M.main.crazyTimeTickets,
        crazyTimeQueue = M.main.crazyTimeQueue,
        crazyTimePendingLayer = M.main.crazyTimePendingLayer,
        bag = M.main.bag, equip = M.main.equip, locked = M.main.locked, dex = M.main.dex,
        skillEvolution = M.main.skillEvolution,
        skillTree = M.main.skillTree,
        skillTreeUnlocked = M.main.skillTreeUnlocked == true,
        treeEquipSlots = M.main.treeEquipSlots,
        pets = M.main.pets,
        equipmentState = M.main.equipmentState,
        monsterAtlas = M.main.monsterAtlas,
        gemBag = M.main.gemBag, gemSlots = M.main.gemSlots,
        gemSlotLocks = M.main.gemSlotLocks, equipLocks = M.main.equipLocks,
        exchangeUnlocked = M.main.exchangeUnlocked == true,
        skillBagUnread = (M.session.mode == "main" and M.session.run and M.session.run.skillBagUnread == true)
            or (M.session.mode ~= "main" and M.main.skillBagUnread == true),
        gemBagUnread = (M.session.mode == "main" and M.session.run and M.session.run.gemBagUnread == true)
            or (M.session.mode ~= "main" and M.main.gemBagUnread == true),
        autoBuildHoldEmpty = M.main.autoBuildHoldEmpty,
        synthTipAck = M.main.synthTipAck, speed3End = M.main.speed3End,
        synthesisSettings = M.main.synthesisSettings,
        lastExitAt = M.main.lastExitAt,
        lastActivityAt = M.main.lastActivityAt,
        pendingOfflinePoints = M.main.pendingOfflinePoints,
        rankKills = M.main.rankKills,
        rankDeaths = M.main.rankDeaths,
        rankCounterResetPending = M.main.rankCounterResetPending,
        adDay = M.main.adDay, adDayCount = M.main.adDayCount,
        adChestDay = M.main.adChestDay, adChestSkillCount = M.main.adChestSkillCount,
        adChestGemCount = M.main.adChestGemCount,
        adBuff = M.main.adBuff,
        adWatchStats = M.main.adWatchStats,
        autoPushSettings = M.main.autoPushSettings,
        autoPushStats = M.main.autoPushStats,
        dismantleOnReplace = M.main.dismantleOnReplace == true,
        dailyTraffic = M.main.dailyTraffic,
        audioSettings = M.main.audioSettings,
        showDamage = M.main.showDamage,
        autoBuildSettings = M.main.autoBuildSettings,
        cloudSaveMode = M.main.cloudSaveMode,
    }
end

function M.BuildCloudSaveSnapshot()
    return {
        schemaVersion = 1,
        savedAt = M.main.saveUpdatedAt or 0,
        main = mainSaveData(),
        trial = {
            bestLayer = M.trial.bestLayer, bestWave = M.trial.bestWave,
            bestKills = M.trial.bestKills, bestPower = M.trial.bestPower,
            runs = M.trial.runs, tipAck = M.trial.tipAck,
        },
        settings = {
            autoPushSettings = M.main.autoPushSettings,
            audioSettings = M.main.audioSettings,
            showDamage = M.main.showDamage,
            autoBuildSettings = M.main.autoBuildSettings,
            battleSpeedIndex = M.main.battleSpeedIndex,
            normalBattleSpeedIndex = M.main.normalBattleSpeedIndex,
            gmSpeedOverride = M.main.gmSpeedOverride,
            cloudSaveMode = M.main.cloudSaveMode,
        },
    }
end

local function archiveLegacyMain()
    if M.previewProfile or (M.main and M.main.heroResources and M.main.heroResources.gear) then return true end
    if SafeSave.Archive(SAVE_MAIN,fileSystem,File,FILE_READ)
        and SafeSave.Archive(SAVE_TRIAL,fileSystem,File,FILE_READ) then return true end
    mainSaveBlocked="原主档备份失败，禁止覆盖"
    return false
end

function M.ApplyCloudSaveSnapshot(snapshot)
    if mainSaveBlocked then return false, mainSaveBlocked end
    if type(snapshot) ~= "table" or snapshot.schemaVersion ~= 1
        or type(snapshot.main) ~= "table" or type(snapshot.trial) ~= "table"
        or type(snapshot.settings) ~= "table" then
        return false, "云存档格式不受支持"
    end
    local savedAt = tonumber(snapshot.savedAt)
    if not savedAt or savedAt <= 0 then return false, "云存档缺少有效时间戳" end
    if M.main and M.main.heroResources ~= nil and snapshot.main.heroResources == nil then
        return false, "云存档缺少本地已有的战斗资源段，保留本地存档"
    end
    local resourceOk, resourceError = checkResourceSection(snapshot.main)
    if not resourceOk then return false, resourceError end
    if M.main and M.main.heroResources and M.main.heroResources.version=="2"
        and snapshot.main.heroResources.version~="2" then
        return false, "云存档缺少角色进度，禁止降级覆盖"
    end
    if M.main and M.main.heroResources and M.main.heroResources.gear and not snapshot.main.heroResources.gear then
        return false, "云存档缺少主线装备，禁止降级覆盖"
    end
    local _, equipmentError = Equipment.NewState(snapshot.main.equipmentState)
    if equipmentError then return false, equipmentError end

    local mainData, trialData, settingsData = {}, {}, {}
    for key, value in pairs(snapshot.main) do mainData[key] = value end
    for key, value in pairs(snapshot.trial) do trialData[key] = value end
    for key, value in pairs(snapshot.settings) do settingsData[key] = value end
    settingsData.cutoutScreenLayout = M.main and M.main.cutoutScreenLayout == true or false
    -- 战斗表现模式与设备适配同为「本机偏好」：云档不含此字段时保留当前选择，
    -- 否则玩家切到即时制后，一次云同步就会被重置回回合制。
    settingsData.battleMode = (M.main and M.main.battleMode == "realtime") and "realtime" or "turn"
    mainData.savedAt = savedAt
    mainData.lastExitAt = savedAt
    trialData.savedAt = savedAt
    settingsData.savedAt = savedAt

    if not archiveLegacyMain() then return false,mainSaveBlocked end
    local mainOk = writeJSON(SAVE_MAIN, mainData)
    local settingsOk = mainOk and writeJSON(SAVE_SETTINGS, settingsData)
    local trialOk = settingsOk and writeJSON(SAVE_TRIAL, trialData)
    if not mainOk or not settingsOk or not trialOk then
        mainSaveBlocked="云存档已下载，但本地写入未完整成功"
        return false, mainSaveBlocked
    end
    M.LoadSaves()
    return not mainSaveBlocked,mainSaveBlocked
end

local combatSaveBatch, combatSaveRetry

local function prepareMainSave()
    foldPendingTraffic()
    -- 旧任务需要同步计数。即时主线的进度已在资源事务内记录，visible 只构造显示数据。
    if M.main and M.session.mode == "main" and M.session.run and not M.UsesHeroMainTask() then
        M.TaskVisible()
    end
    M.main.saveUpdatedAt = math.max(os.time(), M.main.saveUpdatedAt or 0)
    if M.offlineSessionActive then
        M.main.lastActivityAt = math.max(os.time(), M.main.lastActivityAt or 0)
    end
    syncMainRunProgress()
end

function M.SaveNow(mode)
    if mainSaveBlocked then return false end
    local perfStarted=SkillPerf.Begin()
    prepareMainSave()
    local success = writeJSON(SAVE_MAIN, mainSaveData(),mode)
    -- 即时保存仍返回真实结果；云推送/需回滚的操作也可在结算中强制落盘。
    if success then
        if combatSaveBatch and combatSaveBatch.main == M.main then combatSaveBatch.pending = false end
        if combatSaveRetry == M.main then combatSaveRetry = nil end
    end
    return SkillPerf.Finish("save",perfStarted,success)
end

-- 帧尾准备候选装备时避开战斗写盘帧。判断用未乘游戏倍速的真实时间。
function M.CanPrepareDrop(dt,work)
    return combatFile and not mainSaveBlocked and not combatFile.viewBusy
        and dt<=0.033 and work<=0.005 and (combatFile.age or 0)<4
end

-- 波间的前两个空闲帧留给备份与主档替换。临近兜底时限也优先归档。
function M.CanRefreshBattleView(phase)
    local job=combatFile
    if not job or mainSaveBlocked then return true end
    if job.viewBusy then return false end
    if job.archiveDelay then return true end
    if (job.retry or 0)>0.10 then return true end
    if (job.age or 0)>=4 then return false end
    return not job.pending or phase=="combat" or (job.wait or 0)>=2
end

-- 波间空场优先，每帧只做备份、替换、自动云同步中的一步。连续写入不重置等待时间。
function M.StepCombatSave(dt,phase,work,cloudDue,reserved)
    local job=combatFile
    if not job then return cloudDue end
    local wrote,busy=job.wrote,job.viewBusy
    job.wrote,job.viewBusy=nil,nil
    if mainSaveBlocked then SafeSave.CancelPreparation(job); return false end
    local elapsed=math.max(0,dt or 0)
    local playing=phase=="combat" or phase=="advance"
    -- .combat 每笔已落盘并读回。只合并已确认快照到主档的搬运，
    -- 连续战斗时避免每一小波都重写 .previous，待同步或结束时立即解除。
    if job.archiveDelay then
        job.archiveDelay=job.archiveDelay-elapsed
        if not playing or cloudDue or job.archiveDelay<=0 then job.archiveDelay=nil end
    end
    if job.staged then
        job.stagedAge=job.stagedAge+elapsed
        if not playing or job.stagedAge>=3 then SafeSave.CancelPreparation(job) end
    end
    -- 与配装、界面任务和归档互斥。空闲帧只预开文件或准备一份内存草稿。
    if playing and not busy and not reserved and elapsed<=0.033 and work<=0.005
        and (job.retry or 0)<=0 and (not job.pending and not cloudDue
        or job.archiveDelay or phase=="combat" and (job.age or 0)+elapsed<4) then
        if job.canPrepare then
            SafeSave.PrepareCheckpoint(job)
        elseif M.main and M.main.heroResources and M.main.heroResources.gear and M.session.mode=="main" then
            reserved=require("hero_resource_save").prepareNext(M.main)
        end
    end
    if not job.pending and not cloudDue then
        job.confirmed=nil
        job.age,job.wait,job.retry=0,0,0
        return false
    end
    if job.archiveDelay then return false end
    job.age=(job.age or 0)+elapsed
    local gap=phase=="advance" or phase=="bossReady" or phase=="stageClear" or not phase
    job.wait=gap and (job.wait or 0)+1 or 0
    job.retry=math.max(0,(job.retry or 0)-elapsed)
    if job.retry>0 then return false end
    -- 刚击杀、刚处理装备或上一帧过慢都让一让。连续低帧时不无限等待。
    if wrote then return false end
    if job.age<6 then
        if reserved then return false end
        if not gap and job.age<4 then return false end
        if work>0.008 or (elapsed>0.033 and job.wait<6) then return false end
    end
    if job.pending then
        local text=job.pending
        local ok,reason,block=SafeSave.Step(job)
        if not ok then
            if block then mainSaveBlocked=reason end
            job.retry=1
            print("[gamedata] 战斗归档未完成: "..tostring(reason))
        elseif not job.pending then
            job.age,job.wait=0,0
            if cloudDue then
                -- 本帧已替换主档并读回校验，下一帧核对当前状态后再发云档。
                job.confirmed=text
            elseif playing then
                job.archiveDelay=10
            end
        end
        return false
    end
    job.age,job.wait=0,0
    if cloudDue and job.confirmed then
        local confirmed=job.confirmed
        job.confirmed=nil
        local ok,text=pcall(cjson.encode,mainSaveData())
        -- 只在逐字节相同时复用落盘结果。期间若有新变化仍走原同步保存路径。
        return true,ok and text==confirmed
    end
    return cloudDue
end

-- 仅处理已初始化的源资源段。严禁在此将旧资产视为源物品或自动创建空账。
local function commitHeroResources(prepare, mode, ...)
    if mainSaveBlocked then return false, mainSaveBlocked end
    local st = M.main
    if not st or st.heroResources == nil then return false, "战斗资源尚未迁入" end
    local ok, section, receipt = pcall(prepare, st, ...)
    if not ok then return false, tostring(section) end
    if type(section) ~= "table" or type(receipt) ~= "table" then return false, "战斗资源回执无效" end
    if receipt.duplicate or section==st.heroResources then return true, receipt end
    local key=require("hero_coupon_rules").key
    if tonumber(section.items[key] or 0)~=tonumber(st.heroResources.items[key] or 0)
        and prepare~=require("hero_resource_save").prepareCouponReceipt then
        return false,"请通过广告券服务结算"
    end
    local previous, savedAt, last = st.heroResources, st.saveUpdatedAt, st.lastActivityAt
    st.heroResources = section
    local called, success = pcall(M.SaveNow,mode)
    if called and success then return true, receipt end
    st.heroResources, st.saveUpdatedAt, st.lastActivityAt = previous, savedAt, last
    return false, mainSaveBlocked or "战斗资源保存失败"
end

function M.ApplyCouponReceipt(data)
    return commitHeroResources(require("hero_resource_save").prepareCouponReceipt,nil,data)
end

function M.ChangeHeroResources(kind, sequence, ...)
    return commitHeroResources(require("hero_resource_save").prepare,nil,kind,sequence,...)
end

function M.CommitCombatResources(queue,runId)
    return commitHeroResources(require("hero_resource_save").prepareCombat,combatWrite,queue,runId)
end

function M.CommitHeroDrops(ids,now,day,before,preview)
    return commitHeroResources(require("hero_resource_save").prepareDrops,combatWrite,ids,now,day,before,preview)
end

-- BOSS 的技能点属于玩家主档；只接受当前正式主线或试炼会话，排除战斗模拟副本。
M.skillTreeUnlockHint='击败主线首领后解锁技能'
function M.GrantBossSkillPoint(run, monster)
    if M.UsesHeroMainTask() then return false end
    if not monster or monster.tier~='boss' or monster.skillPointGranted
        or not M.main or not M.session or M.session.run~=run
        or (run.mode~='main' and run.mode~='trial') then return false end
    monster.skillPointGranted=true
    local firstUnlock=run.mode=='main' and not M.IsSkillTreeUnlocked(run)
    if firstUnlock then
        run.skillTreeUnlocked=true
        M.main.skillTreeUnlocked=true
    end
    M.main.skillTree=M.main.skillTree or SkillTree.NewState()
    local tree=M.main.skillTree
    tree.points=tree.points+1
    M.RequestCombatSave(run)
    return true,firstUnlock
end

function M.UpgradeTreeSkill(id)
    if not M.main or M.session.mode~='main' then return false,'请在主线中升级技能' end
    if not M.IsSkillTreeUnlocked(M.session.run) then return false,M.skillTreeUnlockHint end
    local tree=M.main.skillTree
    local ok,reason=SkillTree.CanUpgrade(M,tree,id)
    if not ok then return false,reason end
    local oldLevel,oldUpdated,oldSequence,oldPoints=tree.levels[id],tree.updated[id],tree.sequence,tree.points
    local oldSaveTime,oldActivity=M.main.saveUpdatedAt,M.main.lastActivityAt
    tree.points=tree.points-SkillTree.cost
    tree.levels[id]=SkillTree.Level(tree,id)+1
    tree.sequence=tree.sequence+1
    tree.updated[id]=tree.sequence
    if not M.SaveNow() then
        tree.levels[id],tree.updated[id],tree.sequence,tree.points=oldLevel,oldUpdated,oldSequence,oldPoints
        M.main.saveUpdatedAt,M.main.lastActivityAt=oldSaveTime,oldActivity
        return false,'保存失败，升级已撤销'
    end
    return true,tree.levels[id]
end

-- 重置五个分页：返还已投入点数，技能树来源的上阵技能随学习状态一并移除。
function M.ResetSkillTree()
    local run=M.session and M.session.mode=='main' and M.session.run
    if not M.main or not run or not M.main.skillTree then return false,'请在主线中重置技能树' end
    local tree=M.main.skillTree
    local refund=0
    for id in pairs(tree.levels or {}) do
        if SkillTree.Find(M,id) then refund=refund+SkillTree.Level(tree,id)*SkillTree.cost end
    end
    if refund==0 then return false,'当前没有已升级的技能' end
    local oldLevels,oldUpdated,oldSeq,oldPoints=tree.levels,tree.updated,tree.sequence,tree.points
    local oldTime,oldActivity=M.main.saveUpdatedAt,M.main.lastActivityAt
    local oldHold=run.autoBuildHoldEmpty
    local newHold={}
    for k,v in pairs(oldHold or {}) do newHold[k]=v end
    local oldSlots=run.treeEquipSlots or {}
    local oldLocks=run.equipLocks or {}
    local equipment={}
    for i=1,M.skillSlotCount() do
        local key=tostring(i)
        if oldSlots[key] then
            equipment[#equipment+1]={index=i,id=run.equip[i],locked=oldLocks[key]}
            run.equip[i]=''; oldLocks[key]=nil; newHold[key]=true
        end
    end
    tree.levels,tree.updated,tree.sequence,tree.points={},{},0,tree.points+refund
    run.treeEquipSlots={}; M.main.treeEquipSlots=run.treeEquipSlots
    run.autoBuildHoldEmpty=newHold; M.main.autoBuildHoldEmpty=newHold
    if not M.SaveNow() then
        tree.levels,tree.updated,tree.sequence,tree.points=oldLevels,oldUpdated,oldSeq,oldPoints
        run.treeEquipSlots=oldSlots; M.main.treeEquipSlots=oldSlots
        run.autoBuildHoldEmpty=oldHold; M.main.autoBuildHoldEmpty=oldHold
        for _,item in ipairs(equipment) do
            run.equip[item.index]=item.id; oldLocks[tostring(item.index)]=item.locked
        end
        M.main.saveUpdatedAt,M.main.lastActivityAt=oldTime,oldActivity
        return false,'保存失败，重置已撤销'
    end
    return true,refund
end

M.Equipment = Equipment
function M.EquipmentSaveError() return mainSaveBlocked end

-- 已到达的主线关卡可重新挑战；最高进度不回退，保存失败时恢复当前会话。
function M.ChangeEquipmentLayer(value)
    local run=M.session and M.session.mode=='main' and M.session.run
    if mainSaveBlocked or not Equipment.enabled or not M.main or M.main.battleMode~='realtime' or not run then
        return false,mainSaveBlocked or '请在即时制主线中选择关卡'
    end
    local layer=tonumber(value)
    if not layer or layer~=layer or layer==math.huge or layer<1 or layer~=math.floor(layer)
        or layer>(run.bestLayer or 1) then return false,'请输入已到达的关卡' end
    if not pcall(M.resolveLayer,'main',layer) then return false,'该关卡没有可用配置' end
    local oldRunLayer,oldStartWave=run.layer,run.startWave
    local oldMain={curLayer=M.main.curLayer,bestLayer=M.main.bestLayer,bestWave=M.main.bestWave,
        totalFree=M.main.totalFree,saveUpdatedAt=M.main.saveUpdatedAt,lastActivityAt=M.main.lastActivityAt}
    run.layer,run.startWave=layer,1
    M.main.curLayer=layer
    if not M.SaveNow() then
        run.layer,run.startWave=oldRunLayer,oldStartWave
        for _,key in ipairs({'curLayer','bestLayer','bestWave','totalFree','saveUpdatedAt','lastActivityAt'}) do M.main[key]=oldMain[key] end
        return false,'保存失败，关卡未切换'
    end
    return true,'已从 '..require("hero_campaign").label(layer)..' 开始'
end

-- 玩家主动操作必须先写盘；写失败时完整回滚材料与装备实例。
function M.ChangeEquipment(action, ...)
    if mainSaveBlocked or not Equipment.enabled or not M.main or not M.main.equipmentState or not M.session
        or M.session.mode ~= 'main' or M.main.battleMode ~= 'realtime' then
        return false, mainSaveBlocked or '请在即时制主线中操作装备'
    end
    local fn = ({equip=Equipment.Equip, unequip=Equipment.Unequip, enhance=Equipment.Enhance,
        insert=Equipment.Insert, remove=Equipment.Remove, unlockSocket=Equipment.UnlockSocket, upgradeGem=Equipment.UpgradeGem,
        breakthrough=Equipment.Breakthrough,
        quality=Equipment.UpgradeQuality, autoDelegate=Equipment.SetAutoDelegate,
        lock=Equipment.ToggleLock, dismantle=Equipment.Dismantle, replaceDrop=Equipment.ReplaceDrop,
        dismantleGem=Equipment.DismantleGem,
        inherit=Equipment.InheritAndEquip,
        meditation=Equipment.ToggleMeditation, meditationReward=Equipment.MeditationReward})[action]
    if not fn then return false, '装备操作无效' end
    local old = Equipment.Copy(M.main.equipmentState)
    local oldUpdated, oldActivity = M.main.saveUpdatedAt, M.main.lastActivityAt
    local ok, message = fn(M.main.equipmentState, ...)
    if not ok then return false, message end
    if not M.SaveNow() then
        M.main.equipmentState = old
        M.main.saveUpdatedAt, M.main.lastActivityAt = oldUpdated, oldActivity
        return false, '保存失败，操作已撤销'
    end
    return true, message
end

-- 仅替代不检查保存返回值的战斗请求；排队不冒充保存成功。
function M.RequestCombatSave(run)
    if combatSaveBatch and combatSaveBatch.run == run and combatSaveBatch.main == M.main then
        prepareMainSave() -- 任务、进度和时间戳仍在原请求点更新。
        combatSaveBatch.pending = true
        return
    end
    return M.SaveNow()
end

function M.WithCombatSaveBatch(run, action, ...)
    if combatSaveBatch or not M.main or not M.session or M.session.run ~= run then
        return action(...)
    end
    local batch = {run = run, main = M.main, pending = combatSaveRetry == M.main}
    combatSaveBatch = batch
    local results = table.pack(xpcall(action, debug.traceback, ...))
    combatSaveBatch = nil
    -- 嵌套施法/击杀共用外层边界；即使回调报错也先保存已实际入账的奖励。
    if batch.pending and batch.main == M.main then
        combatSaveRetry = batch.main
        M.SaveNow(combatWrite) -- 失败保留重试标记，下一次实际会话结算再尝试。
    end
    if not results[1] then error(results[2], 0) end
    return table.unpack(results, 2, results.n)
end

-- 宠物操作仅作用于正式主线；写盘失败时恢复状态及保存时间。
function M.ChangePet(action, id)
    local run = M.session.mode == "main" and M.session.run
    if not run or not M.main or run.petState ~= M.main.pets or not Pets.Unlocked(M.main.bestLayer) then
        return false, "宠物功能尚未解锁"
    end
    local fn = ({equip=Pets.Equip, unequip=Pets.Unequip, upgrade=Pets.Upgrade, rebirth=Pets.Rebirth})[action]
    if action=="formation" and type(id)=="table" then
        fn=function(state,request)
            return require("hero_pet_roster").assign(state,M.main.heroResources,request.slot,request.uid)
        end
    end
    if not fn then return false, "无效操作" end
    local old = Pets.NewState(M.main.pets)
    local updated, activity, total = M.main.saveUpdatedAt, M.main.lastActivityAt, M.main.totalFree
    local ok, result = fn(M.main.pets, id)
    if not ok then return false, result end
    if not M.SaveNow() then
        M.main.pets, run.petState = old, old
        M.main.saveUpdatedAt, M.main.lastActivityAt, M.main.totalFree = updated, activity, total
        return false, "保存失败，请检查存储空间"
    end
    return true, result
end

function M.ClaimMonsterAtlas(entry, index)
    local run = M.session.mode == "main" and M.session.run
    if not run or not M.main or not MonsterAtlas.Unlocked(M.main.bestLayer) or not entry or MonsterAtlas.byId[entry.id] ~= entry then return false end
    local oldTotal, oldUpdated, oldActivity = M.main.totalFree, M.main.saveUpdatedAt, M.main.lastActivityAt
    local ok, points, rollback = MonsterAtlas.Claim(M.main.monsterAtlas, entry, index, run)
    if not ok then return false end
    if not M.SaveNow() then
        rollback(); M.main.totalFree, M.main.saveUpdatedAt, M.main.lastActivityAt = oldTotal, oldUpdated, oldActivity
        return false
    end
    return true, points
end

function M.ActivateMonsterAtlas(entry)
    if M.session.mode ~= "main" or not M.session.run or not M.main or not MonsterAtlas.Unlocked(M.main.bestLayer) or not entry or MonsterAtlas.byId[entry.id] ~= entry then return false end
    local oldTotal, oldUpdated, oldActivity = M.main.totalFree, M.main.saveUpdatedAt, M.main.lastActivityAt
    local ok, rollback = MonsterAtlas.Activate(M.main.monsterAtlas, entry)
    if not ok then return false end
    if not M.SaveNow() then rollback(); M.main.totalFree, M.main.saveUpdatedAt, M.main.lastActivityAt = oldTotal, oldUpdated, oldActivity; return false end
    return true
end

-- 生产不依赖灵田窗口或在线奖励的解锁条件。常规存档保存最新余额，
-- 未落盘的部分可从上一次 farmAt 重算，前后台切换不重置零头。
local farmSecond
function M.TickFarm(force)
    local st=M.main
    local section=st and st.heroResources
    if not (section and section.gear and section.gear.juling) then return end
    local now=require("hero_gear_battle").now()//1000
    if not force and now==farmSecond then return end
    farmSecond=now
    st.heroResources=require("hero_resource_save").settleFarm(section,now)
end

function M.MarkSessionStarted()
    local st = M.main
    -- 选档完成后与本次登录一起保存，离线天数不补登。前后台切换同日不重复写入。
    local previous=st.heroResources
    M.TickFarm(true)
    if previous and previous.gear and previous.gear.rift then
        local tasks=require("hero_scroll_tasks")
        local day=require("hero_gear_battle").day()
        if tasks.pending(previous,day) then
            local save=require("hero_resource_save")
            local state=save.read(st)
            tasks.login(state,day)
            st.heroResources=save.stage(st,state).heroResources
        end
    end
    local oldPending, oldExit, oldActivity, oldSeconds = st.pendingOfflinePoints, st.lastExitAt, st.lastActivityAt, st.offlineSeconds
    -- 属性点属于旧回合制成长；即时制不再产生新属性点，已有未领取收益原样保留。
    st.pendingOfflinePoints = OfflineReward.Pending(oldPending,
        Equipment.enabled and st.battleMode == 'realtime' and 0 or oldSeconds)
    M.main.lastExitAt = 0
    st.lastActivityAt = math.max(os.time(), st.lastActivityAt or 0, oldExit or 0)
    st.offlineSeconds = 0
    if not writeJSON(SAVE_MAIN, mainSaveData()) then
        st.heroResources=previous
        st.pendingOfflinePoints, st.lastExitAt, st.lastActivityAt, st.offlineSeconds = oldPending, oldExit, oldActivity, oldSeconds
        return false
    end
    M.offlineSessionActive = true
    return true
end

local function clearProgress(st)
    st.heroGuide = {}
    st.heroArena = nil
    st.bestLayer, st.curLayer, st.bestWave, st.totalFree = 1, 1, 1, 0
    st.tasks = Tasks.newState()
    st.petGuideState = 'waiting'
    st.crazyTimePendingLayer = nil
    st.crazyTimeTickets = 0
    st.crazyTimeQueue = {}
    st.pendingOfflinePoints = 0
    st.rankKills, st.rankDeaths = 0, 0
    st.rankCounterResetPending = { kills = true, deaths = true }
    st.alloc, st.bag, st.equip = defaultAlloc(), {}, M.defaultEquip()
    st.gemBag, st.gemSlots = {}, {}
    st.gemSlotLocks, st.equipLocks = {}, {}
    st.skillBagUnread = false
    st.gemBagUnread = false
    st.exchangeUnlocked = false
    st.autoBuildHoldEmpty = {}
    st.locked, st.dex = {}, {}
    st.skillEvolution = Evolution.NewState()
    st.skillTree = SkillTree.NewState()
    st.skillTreeUnlocked = false
    st.treeEquipSlots = {}
    st.equipmentState = assert(Equipment.NewState())
    st.monsterAtlas = MonsterAtlas.NewState(nil, os.time())
    st.synthTipAck, st.speed3End = false, 0
    st.autoPushStats = { deaths = 0, kills = 0, lastWaveDamagePerRound = 0 }
end

local function emptyTrial()
    return { bestLayer=0, bestWave=0, bestKills=0, bestPower=0, runs=0, tipAck=false }
end

-- 只在本地与云端选档结束后调用。切前后台继续使用 MarkSessionStarted。
function M.StartMainline(role,remoteVerified)
    if mainSaveBlocked then return false,mainSaveBlocked end
    local st=M.main
    local section=st.heroResources
    local init=not (section and section.gear)
    local job=require("hero_skill_config").job
    if not init and tonumber(section.actor.profession)~=job then
        return false,"当前角色职业与主线配置不匹配，已保留原存档"
    end
    local reset=init and remoteVerified and not M.previewProfile and st.localSaveExists
    local previousMain,previousRun,previousTrial=st,M.session.run,M.trial
    local mode,layer,best,savedAt=st.battleMode,st.curLayer,st.bestLayer,st.saveUpdatedAt
    if init then
        if not archiveLegacyMain() then return false,mainSaveBlocked end
        if reset then
            -- 远端旧号只重开一次。重用重置规则，保留设备偏好和每日计次。
            local nextMain={}
            for k,v in pairs(st) do nextMain[k]=v end
            clearProgress(nextMain)
            nextMain.pets=Pets.NewState()
            nextMain.heroResources=require("hero_gear_battle").fresh(job,role)
            nextMain.battleMode="realtime"
            st=nextMain
            M.main,M.trial=st,emptyTrial()
        elseif M.previewProfile and not st.localSaveExists and not section then
            require("preview_profile").seed(M)
        else
            st.heroResources=require("hero_gear_battle").fresh(job,role,section and st)
            st.curLayer=1
        end
        st.saveUpdatedAt=math.max(os.time(),savedAt+1)
    end
    local oldGuide=st.heroGuide
    if init and not M.previewProfile then st.heroGuide={} end
    if st.heroResources.gear and not st.heroResources.gear.rift then
        local save=require("hero_resource_save")
        local state=save.read(st)
        require("hero_rift").start(state,require("hero_gear_battle").day())
        st.heroResources=save.stage(st,state).heroResources
    end
    st.battleMode="realtime"
    M.session.run=M.BuildMainRun()
    if (reset and not M.SaveTrial()) or not M.MarkSessionStarted() then
        st.heroResources,st.curLayer,st.bestLayer,st.battleMode,st.saveUpdatedAt=section,layer,best,mode,savedAt
        st.heroGuide=oldGuide
        M.main,M.session.run,M.trial=previousMain,previousRun,previousTrial
        return false,mainSaveBlocked or "主线存档保存失败"
    end
    if reset then M.nextUid,M.nextGemUid,Evolution.testUnlocked=1,1,false end
    local source=reset and "restart" or init and (st.localSaveExists and "migrated" or "new") or "resume"
    local h=st.heroResources
    print("[mainline]",source,"hero",h.actor.level,st.curLayer,h.gear.taskIndex or 1)
    return true
end

function M.ClaimOfflineReward()
    local st, run = M.main, M.session.run
    local points = st and math.floor(tonumber(st.pendingOfflinePoints) or 0) or 0
    if points <= 0 or not run or M.session.mode ~= "main" then return false, 0 end
    local oldFree, oldTotal = run.free, st.totalFree
    run.free, st.pendingOfflinePoints = run.free + points, 0
    if not M.SaveNow() then
        run.free, st.totalFree, st.pendingOfflinePoints = oldFree, oldTotal, points
        return false, points
    end
    return true, points
end

--- 单独保存本地偏好，避免设置开关依赖战斗进度存档时机。
function M.SaveSettingsNow()
    M.main.saveUpdatedAt = math.max(os.time(), M.main.saveUpdatedAt or 0)
    return writeJSON(SAVE_SETTINGS, {
        savedAt = M.main.saveUpdatedAt,
        autoPushSettings = M.main.autoPushSettings,
        audioSettings = M.main.audioSettings,
        showDamage = M.main.showDamage,
        autoBuildSettings = M.main.autoBuildSettings,
        battleSpeedIndex = M.main.battleSpeedIndex,
        normalBattleSpeedIndex = M.main.normalBattleSpeedIndex,
        synthesisSettings = M.main.synthesisSettings,
        gmSpeedOverride = M.main.gmSpeedOverride,
        cloudSaveMode = M.main.cloudSaveMode,
        showFps = M.main.showFps,
        cutoutScreenLayout = M.main.cutoutScreenLayout == true,
        battleMode = M.main.battleMode == "realtime" and "realtime" or "turn",
        fpsDefaultEnabled = true,
    })
end

function M.NewPlayerGuideConfig()
    local guide = {}
    for key, value in pairs(M.cfg.newPlayerGuide) do guide[key] = value end
    local rule = M.cfg.skillRules.onboarding or {}
    guide.recommendedBuildId = rule.recommendedBuildId or guide.recommendedBuildId
    local build, first = Builds.byId[guide.recommendedBuildId], M.skillsById[rule.firstSkillId]
    if build then guide.recommendedText = "推荐：" .. build.name end
    if first then guide.rewardNote = guide.rewardNote .. "首本技能书固定为「" .. first.name .. "」。" end
    if build and build.openingDescription then guide.battleTips = build.openingDescription .. "可在设置中切换流派或关闭自动加点。" end
    if M.main and M.main.battleMode == 'realtime' and Equipment.enabled then
        guide.body = '击败怪物可获得修为，还有机会掉落装备与材料。'
        guide.rewardNote = '穿戴、强化和镶嵌装备，提升境界与品质上限。'
        guide.manualText = '开始冒险'
        guide.recommendedText = build and ('推荐技能：'..build.name) or '推荐技能'
        guide.battleTips = '点击装备查看背包与境界；达到修为要求后可突破。'
    end
    return guide
end

function M.CompleteNewPlayerGuide(useRecommended)
    if not M.main or M.main.newPlayerGuideDone then return false end
    local buildId = useRecommended and M.NewPlayerGuideConfig().recommendedBuildId or ""
    if useRecommended and not Builds.byId[buildId] then return false end
    local previous = M.main.autoBuildSettings
    local previousUpdatedAt = M.main.saveUpdatedAt
    M.main.autoBuildSettings = { selectedBuildId = buildId, userSelected = true }
    if not M.SaveSettingsNow() then
        M.main.autoBuildSettings, M.main.saveUpdatedAt = previous, previousUpdatedAt
        return false
    end
    M.main.newPlayerGuideDone = true
    if not M.SaveNow() then
        M.main.newPlayerGuideDone = false
        M.main.autoBuildSettings = previous
        M.SaveSettingsNow()
        return false
    end
    return true
end

--- 重置玩家进度；保留声音、推图和记录偏好，以及广告每日计次。
function M.ResetPlayerProgress()
    local st = M.main
    if not st or mainSaveBlocked then return nil,mainSaveBlocked or '存档不可用' end
    local old={}
    for key,value in pairs(st) do old[key]=value end
    local oldTrial,oldRun,oldMode,oldBackground = M.trial,M.session.run,M.session.mode,M.session.backgroundTrialRun
    local oldUid,oldGemUid,oldTestUnlocked = M.nextUid,M.nextGemUid,Evolution.testUnlocked
    clearProgress(st)
    if st.heroResources and st.heroResources.gear then
        local job=require("hero_resource_save").read(st).actor.profession
        st.heroResources=require("hero_gear_battle").fresh(job,os.time())
    end
    Evolution.testUnlocked=false
    M.trial=emptyTrial()
    M.nextUid = 1
    M.nextGemUid = 1
    M.session.mode = "main"
    M.session.backgroundTrialRun = nil
    M.session.run = M.BuildMainRun()
    if not M.SaveNow() then
        for key in pairs(st) do st[key]=nil end
        for key,value in pairs(old) do st[key]=value end
        M.trial,M.session.run,M.session.mode,M.session.backgroundTrialRun=oldTrial,oldRun,oldMode,oldBackground
        M.nextUid,M.nextGemUid,Evolution.testUnlocked=oldUid,oldGemUid,oldTestUnlocked
        return nil,'主存档保存失败，进度重置已撤销'
    end
    M.SaveTrial()
    if M.SyncPendingCounterResets then M.SyncPendingCounterResets() end
    return M.session.run
end

-- ---------------------------------------------------------------------------
-- 激励视频每日计次（自然日 UTC+8；仅完整观看成功后计 1 次）
-- ---------------------------------------------------------------------------
local function adDayIndex()
    return M.DayIndexUTC8()
end

local AD_CHEST_FIELDS = { skill = "adChestSkillCount", gem = "adChestGemCount" }
local AD_CHEST_LIMIT_FIELDS = { skill = "adChestSkillDailyLimit", gem = "adChestGemDailyLimit" }

local AD_BUFF_KINDS = { damage = true, defense = true, health = true }

function M.AdBuffRemainingToday(kind)
    assert(AD_BUFF_KINDS[kind], "未知广告增益类型")
    local buff = M.main and M.main.adBuff and M.main.adBuff[kind]
    local count = type(buff) == "table" and buff.day == adDayIndex() and (tonumber(buff.count) or 0) or 0
    return math.max(0, 10 - count)
end

function M.AdBuffSeconds(kind, now)
    assert(AD_BUFF_KINDS[kind], "未知广告增益类型")
    local buff = M.main and M.main.adBuff and M.main.adBuff[kind]
    return math.max(0, (type(buff) == "table" and tonumber(buff.endsAt) or 0) - (now or os.time()))
end

-- 遮罩从续时后的全亮逐渐覆盖；旧存档没有起点时按剩余时长向上取整小时补齐。
function M.AdBuffCoverProgress(kind, now)
    assert(AD_BUFF_KINDS[kind], "未知广告增益类型")
    local buff = M.main and M.main.adBuff and M.main.adBuff[kind]
    if type(buff) ~= "table" then return 1 end
    now = now or os.time()
    local remaining = M.AdBuffSeconds(kind, now)
    if remaining <= 0 then return 1 end
    local endsAt = tonumber(buff.endsAt) or now
    local startsAt = tonumber(buff.startsAt)
    if not startsAt or startsAt >= endsAt then
        startsAt = endsAt - math.ceil(remaining / 3600) * 3600
        buff.startsAt = startsAt
    end
    return math.max(0, math.min(1, 1 - remaining / (endsAt - startsAt)))
end

function M.AdBuffGrant(kind)
    if M.AdBuffRemainingToday(kind) <= 0 then return false end
    local st = M.main
    st.adBuff = st.adBuff or {}
    local previous = st.adBuff[kind]
    local now, today = os.time(), adDayIndex()
    st.adBuff[kind] = { day = today, count = 1 + (type(previous) == "table" and previous.day == today
        and (tonumber(previous.count) or 0) or 0), startsAt = now, endsAt = now + M.AdBuffSeconds(kind, now) + 3600 }
    if M.SaveNow() then return true end
    st.adBuff[kind] = previous
    return false
end

function M.AdChestDailyLimit(kind)
    local field = assert(AD_CHEST_LIMIT_FIELDS[kind], "未知广告宝箱类型")
    local limit = assert(tonumber(M.cfg.global[field]), "缺少广告宝箱每日次数配置: " .. field)
    return math.max(0, math.floor(limit))
end

function M.AdChestRemainingToday(kind)
    local field = assert(AD_CHEST_FIELDS[kind], "未知广告宝箱类型")
    local st = M.main
    if not st then return 0 end
    local used = st.adChestDay == adDayIndex() and (st[field] or 0) or 0
    return math.max(0, M.AdChestDailyLimit(kind) - used)
end

function M.AdChestConsumeDaily(kind)
    local field = assert(AD_CHEST_FIELDS[kind], "未知广告宝箱类型")
    local st = M.main
    if not st or M.AdChestRemainingToday(kind) <= 0 then return false end
    local today = adDayIndex()
    if st.adChestDay ~= today then
        st.adChestDay, st.adChestSkillCount, st.adChestGemCount = today, 0, 0
    end
    st[field] = (st[field] or 0) + 1
    M.SaveNow()
    return true
end

--- 当日剩余可观看次数（跨天自动重置）
function M.AdRemainingToday()
    local st = M.main
    if not st then return 0 end
    local limit = (M.cfg.global and M.cfg.global.adDailyLimit) or 24
    local today = adDayIndex()
    local used = (st.adDay == today) and (st.adDayCount or 0) or 0
    return math.max(0, limit - used)
end

--- 观看成功后计一次；返回 (ok, remaining)。超限时 ok=false 且不计
function M.AdConsumeDaily()
    local st = M.main
    if not st then return false, 0 end
    local limit = (M.cfg.global and M.cfg.global.adDailyLimit) or 24
    local today = adDayIndex()
    local used = (st.adDay == today) and (st.adDayCount or 0) or 0
    if used >= limit then return false, 0 end
    st.adDay = today
    st.adDayCount = used + 1
    M.SaveNow()
    return true, limit - (used + 1)
end

-- ---------------------------------------------------------------------------
-- 激励视频按入口打点（累计，跨天不清零）
-- entry: "speed" | "chest_skill" | "chest_gem"
-- ---------------------------------------------------------------------------
local AD_WATCH_ENTRIES = { speed = true, chest_skill = true, chest_gem = true,
    buff_damage = true, buff_defense = true, buff_health = true }

--- 记录一次广告请求（accepted 后调用）
function M.AdWatchRecordRequest(entry)
    local st = M.main
    if not st or not AD_WATCH_ENTRIES[entry] then return end
    st.adWatchStats = st.adWatchStats or {}
    local e = st.adWatchStats[entry]
    if not e then st.adWatchStats[entry] = { requests = 0, completed = 0 }; e = st.adWatchStats[entry] end
    e.requests = (e.requests or 0) + 1
end

--- 记录一次完整观看成功（发奖后调用），并落盘
function M.AdWatchRecordComplete(entry)
    local st = M.main
    if not st or not AD_WATCH_ENTRIES[entry] then return end
    st.adWatchStats = st.adWatchStats or {}
    local e = st.adWatchStats[entry]
    if not e then st.adWatchStats[entry] = { requests = 0, completed = 0 }; e = st.adWatchStats[entry] end
    e.completed = (e.completed or 0) + 1
    M.SaveNow()
end

--- 读取累计统计（返回 nil 表示尚无数据）
function M.AdWatchGet(entry)
    local st = M.main
    if not st or not st.adWatchStats then return nil end
    return st.adWatchStats[entry]
end

function M.SaveTrial()
    M.main.saveUpdatedAt = math.max(os.time(), M.main.saveUpdatedAt or 0)
    return writeJSON(SAVE_TRIAL, {
        savedAt = M.main.saveUpdatedAt,
        bestLayer = M.trial.bestLayer, bestWave = M.trial.bestWave,
        bestKills = M.trial.bestKills, bestPower = M.trial.bestPower, runs = M.trial.runs,
        tipAck = M.trial.tipAck,
    })
end

-- ---------------------------------------------------------------------------
-- 背包 / 装备 / 图鉴
-- ---------------------------------------------------------------------------
function M.UpdateExchangeUnlock()
    local st = M.main
    if st and not st.exchangeUnlocked and Exchange.unlocked(st, M.skillsById, M.gemsById, M.qOrder) then
        st.exchangeUnlocked = true
        return true
    end
    return false
end

function M.ExchangeAvailable(kind, quality)
    local run = M.session.mode == "main" and M.session.run
    if not run then return 0 end
    return Exchange.count(run, kind, quality, M.skillsById, M.gemsById, false)
end

function M.ExchangeQualityAllowed(quality)
    return Exchange.isAllowed(quality)
end

function M.ExchangeReward(kind, quality)
    local run = M.session.mode == "main" and M.session.run
    if not run or not M.main or not M.main.exchangeUnlocked then return false, "请返回主线后兑换" end
    local ok, result = Exchange.redeem(run, kind, quality, M.qById, M.skillsById, M.gemsById)
    if ok then M.SaveNow() end
    return ok, result
end

function M.addSkillToBag(run, skillId)
    if #run.bag >= M.cfg.global.bagCapacity then return false end
    local e = { uid = M.nextUid, skillId = skillId }
    M.nextUid = M.nextUid + 1
    table.insert(run.bag, e)
    if M.main and run.bag == M.main.bag then M.UpdateExchangeUnlock() end
    run.dex[skillId] = true
    return true, e
end

function M.SetBagEntryLocked(run, kind, uid, locked)
    local bag = kind == "skill" and run.bag or kind == "gem" and run.gemBag
    if not bag then return false end
    for _, entry in ipairs(bag) do
        if entry.uid == uid then
            entry.locked = locked == true or nil
            if M.session.mode == "main" and M.session.run == run then M.SaveNow() end
            return true
        end
    end
    return false
end

--- 获得技能书：优先填入已解锁空槽；无法上阵时留在背包并标记未读。
function M.gainSkillBook(run, skillId, skipAutoSynth)
    if not run or not M.skillsById[skillId] then return false end
    local target = run
    if not run.equip and M.main and run.bag == M.main.bag then
        target = M.session.mode == "main" and M.session.run or M.BuildMainRun()
    end
    -- 图鉴记录已获得过的技能；旧玩家即使卸下/消耗全部技能也不会再走首本保底。
    local firstBook = target.mode == "main" and not next(target.dex or {}) and #(target.bag or {}) == 0
    if firstBook then
        for _, equipped in pairs(target.equip or {}) do
            if equipped and equipped ~= "" then firstBook = false; break end
        end
    end
    local firstId = (M.cfg.skillRules.onboarding or {}).firstSkillId
    if firstBook and M.skillsById[firstId] then skillId = firstId end
    local emptySlot, duplicate
    if target.equip and target.bestLayer then
        for slot = 1, M.skillSlotCount() do
            local equipped = target.equip[slot]
            if equipped == skillId then duplicate = true end
            if not emptySlot and M.isSlotUnlocked(target, slot) and (not equipped or equipped == "") then
                emptySlot = slot
            end
        end
    end
    local equippedSlot
    if emptySlot and not duplicate then
        target.equip[emptySlot] = skillId
        if target.autoBuildHoldEmpty then target.autoBuildHoldEmpty[tostring(emptySlot)] = nil end
        target.dex[skillId] = true
        equippedSlot = emptySlot
    elseif M.addSkillToBag(target, skillId) then
        target.skillBagUnread = true
        if M.main and target.bag == M.main.bag then M.main.skillBagUnread = true end
    else
        return false
    end
    if not skipAutoSynth then M.TryAutoSynthesize(target, "skill") end
    if M.onSkillBookGranted then M.onSkillBookGranted(target, equippedSlot) end
    return true, equippedSlot, skillId
end

function M.removeBagEntry(run, uid)
    for i, e in ipairs(run.bag) do
        if e.uid == uid then table.remove(run.bag, i) return true end
    end
    return false
end

function M.groupBag(run)
    local groups = {}
    local orderList = {}
    for _, e in ipairs(run.bag) do
        local g = groups[e.skillId]
        if not g then
            g = { skillId = e.skillId, count = 0, uids = {}, locked = run.locked[e.skillId] == true }
            groups[e.skillId] = g
            orderList[#orderList + 1] = g
        end
        if not e.locked then
            g.count = g.count + 1
            g.uids[#g.uids + 1] = e.uid
        end
    end
    return groups, orderList
end

-- 背包与技能槽之间转移同一颗宝石，保留实例等级与锁定状态。
M.skillGemId = GemSlots.gemId

function M.addGemToBag(run, gemId, skipAutoSynth)
    if not M.gemsById[gemId] then return false, "宝石数据无效" end
    run.gemBag = run.gemBag or {}
    -- 满包时仍允许已开启的获得时自动合成先腾出空间；合成产物不能递归触发。
    if #run.gemBag >= M.cfg.gems.settings.bagCapacity and not skipAutoSynth then
        M.TryAutoSynthesize(run, "gem")
    end
    if #run.gemBag >= M.cfg.gems.settings.bagCapacity then return false, "宝石背包已满" end
    M.nextGemUid = M.nextGemUid or 1
    local entry = {uid = M.nextGemUid, gemId = gemId, level = 1}
    M.nextGemUid = M.nextGemUid + 1
    table.insert(run.gemBag, entry)
    if M.main and run.gemBag == M.main.gemBag then M.UpdateExchangeUnlock() end
    if not skipAutoSynth then M.TryAutoSynthesize(run, "gem") end
    return true, entry
end

function M.gemSocketCount(run, slot)
    if not M.isSlotUnlocked(run, slot) then return 0 end
    return GemSlots.socketCount(run.bestLayer or 1, M.cfg.gems.settings)
end

-- 兼容旧调用方，禁止读取或发放可用机会。
function M.CrazyTimeChanceCount() return 0 end
function M.CrazyTimeChanceQueue() return {} end
function M.PeekCrazyTimeChance() return nil end
function M.AddCrazyTimeChance() return false end

function M.canInsertSkillGem(run, entry, slot, socket, expectedSkillId)
    if not run or not slot or slot < 1 or slot > M.skillSlotCount() then return false, "技能槽不存在" end
    if run.mode ~= "main_sim" and not M.SkillGemUnlocked(run) then
        return false, "达到 "..require("hero_campaign").label(M.cfg.gems.settings.unlockLayer,run.mode).." 后解锁技能宝石"
    end
    local skillId = (run.equip or {})[slot]
    local skill = M.skillsById[skillId]
    if expectedSkillId and expectedSkillId ~= skillId then return false, "技能已更换，请重新选择宝石孔" end
    if not skill then return false, "请先在这个槽位装备技能，再镶嵌宝石" end
    local key = tostring(slot)
    local sockets = (run.gemSlots or {})[key] or {}
    local count = M.gemSocketCount(run, slot)
    if socket and (socket < 1 or socket > count) then return false, "宝石孔尚未解锁" end
    if socket and sockets[socket] and sockets[socket] ~= "" then return false, "请先卸下该孔的宝石" end
    local ok, reason = GemSlots.canInsert(M.isSlotUnlocked(run, slot), run.bestLayer or 1,
        sockets, entry.gemId, M.gemsById, M.cfg.gems.settings,run.mode)
    if not ok then return false, reason end
    local gem = M.gemsById[entry.gemId]
    if not M.gemAppliesToSkill(gem, skill) then
        return false, gem.name .. "对" .. skill.name .. "无效：" .. M.gemRequirementText(gem)
    end
    return true
end

function M.insertGem(run, uid, slot, socket, expectedSkillId)
    local index, entry
    for i, e in ipairs(run and run.gemBag or {}) do
        if e.uid == uid then index, entry = i, e; break end
    end
    if not entry then return false, "宝石不在背包中" end
    local ok, reason = M.canInsertSkillGem(run, entry, slot, socket, expectedSkillId)
    if not ok then return false, reason end
    local key = tostring(slot)
    local sockets = (run.gemSlots or {})[key] or {}
    if not socket then
        socket = 1
        while sockets[socket] and sockets[socket] ~= "" do socket = socket + 1 end
    end
    entry.level = entry.level or 1
    table.remove(run.gemBag, index)
    -- 用空字符串占位，保存时保持数组连续及孔位编号稳定。
    for i = #sockets + 1, socket - 1 do sockets[i] = "" end
    sockets[socket] = entry
    run.gemSlots = run.gemSlots or {}
    run.gemSlots[key] = sockets
    return true
end

function M.removeGem(run, slot, socket)
    local key = tostring(slot)
    local sockets = run.gemSlots and run.gemSlots[key]
    local entry = sockets and sockets[socket]
    if not entry or entry == "" then return false, "宝石孔为空" end
    run.gemBag = run.gemBag or {}
    if #run.gemBag >= M.cfg.gems.settings.bagCapacity then return false, "宝石背包已满" end
    if type(entry) == "string" then
        local locks = run.gemSlotLocks and run.gemSlotLocks[key]
        entry = {uid = M.nextGemUid or 1, gemId = entry, level = 1, locked = locks and locks[tostring(socket)]}
        M.nextGemUid = entry.uid + 1
        if locks then locks[tostring(socket)] = nil end
    end
    table.insert(run.gemBag, entry)
    sockets[socket] = ""
    while sockets[#sockets] == "" do sockets[#sockets] = nil end
    if M.main and run.gemBag == M.main.gemBag then M.UpdateExchangeUnlock() end
    return true
end

function M.ChangeSkillGem(run, slot, socket, uid, expectedSkillId)
    if not run or run ~= M.session.run then return false, "战斗已切换，请重新选择宝石孔" end
    local function change()
        if uid then return M.insertGem(run, uid, slot, socket, expectedSkillId) end
        return M.removeGem(run, slot, socket)
    end
    if M.session.mode ~= "main" then return change() end

    local main, key = M.main, tostring(slot)
    local bag, allSockets = run.gemBag, run.gemSlots
    local sockets = allSockets[key]
    local oldBag = table.move(bag, 1, #bag, 1, {})
    local oldSockets = sockets and table.move(sockets, 1, #sockets, 1, {})
    local slotLocks = run.gemSlotLocks --[[@as table<string, table<string, boolean>>|nil]]
    local locks = slotLocks and slotLocks[key]
    local oldLock = locks and locks[tostring(socket)]
    local oldUid, oldExchange = M.nextGemUid, main.exchangeUnlocked
    local updatedAt, activityAt = main.saveUpdatedAt, main.lastActivityAt
    local oldTasks = {}
    for name, value in pairs(main.tasks or {}) do oldTasks[name] = value end
    local ok, reason = change()
    if not ok then return false, reason end
    if M.SaveNow() then return true end

    for i = #bag, 1, -1 do bag[i] = nil end
    table.move(oldBag, 1, #oldBag, 1, bag)
    allSockets[key] = oldSockets
    if locks then locks[tostring(socket)] = oldLock end
    main.saveUpdatedAt, main.lastActivityAt = updatedAt, activityAt
    main.exchangeUnlocked, main.tasks, M.nextGemUid = oldExchange, oldTasks, oldUid
    return false, "保存失败，操作已撤销"
end

function M.gemBonus(run, slot, kind)
    local skill = M.skillsById[(run.equip or {})[slot]]
    if not M.gemAppliesToSkill({kind = kind}, skill) then return 0 end
    local sum = 0
    for _, entry in ipairs((run.gemSlots or {})[tostring(slot)] or {}) do
        local gem = M.gemsById[GemSlots.gemId(entry)]
        if gem and gem.kind == kind then sum = sum + gem.power / 10000 end
    end
    return sum
end

function M.skillGemRole(skill)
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

function M.skillRoleText(role)
    return ({ damage = "伤害技能", passive = "被动技能", heal = "治疗技能",
        shield = "护盾技能", reactive = "反伤技能" })[role] or "其他技能"
end

function M.skillTypeText(skill)
    return M.skillRoleText(M.skillGemRole(skill))
end

function M.gemAppliesToSkill(gem, skill)
    if not gem or not skill then return false end
    local additions = M.cfg.skillRules.gemSupport.additions[skill.familyId]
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

function M.skillRule(skill)
    local rule=(skill and M.cfg.skillRules.byFamily[skill.familyId]) or EMPTY_SKILL_RULE
    return SkillTree.ApplySkillRule(skill,rule)
end

function M.skillMissingHpAmpCap(skill)
    local rule = M.skillRule(skill)
    return (rule.missingHpAmpCapByQuality and rule.missingHpAmpCapByQuality[skill.quality]) or rule.missingHpAmpCap
end

function M.skillConditionEvent(id, buff)
    return M.cfg.skillRules.conditionEvents[id] or (buff and buff.eventType)
end

-- 详情读取正在结算的技能字段与修正规则，避免战斗和文案各维护一套数值。
function M.skillTriggerText(skill)
    local tg = skill and skill.trigger
    if not tg or skill.passive then return "装备后持续生效，无需释放" end
    local cooldown = (tg.cd or 0) / 10000
    local suffix = cooldown > 0 and ("，释放后冷却" .. string.format("%g", cooldown) .. "回合") or ""
    if tg.type == "cooldown" then return "冷却结束后自动释放" .. suffix end
    if tg.type == "on_attack_count" then return "普通攻击累计命中" .. tg.count .. "次时触发" end
    if tg.type == "on_hit_taken" then return "每受到" .. (tg.count or 1) .. "次攻击时触发" end
    if tg.type == "hp_below" then
        return "自身生命低于" .. string.format("%g%%", tg.threshold / 100) .. "且冷却结束时触发" .. suffix
    end
    if tg.type == "on_kill" then return "击杀敌人后触发" .. suffix end
    if tg.type == "on_crit" then return "普通攻击累计暴击" .. (tg.count or 1) .. "次时触发" end
    if tg.type == "on_dodge" then return "累计闪避" .. (tg.count or 1) .. "次时触发" end
    if tg.type == "on_basic_crit_extra" then return "普通攻击打出暴击时，立即追加一次技能攻击" end
    if tg.type == "on_shield_break" then return "护盾累计被打破" .. (tg.count or 1) .. "次时触发" end
    return "满足技能条件时自动触发"
end

function M.skillDescription(skill, context)
    if not skill then return "暂无技能说明" end
    local function n(value) return string.format("%g", value) end
    local function pct(value) return n(value * 100) .. "%" end
    local names = {atk = "自身攻击力", def = "自身防御力", spd = "自身速度", crit = "自身暴击值", acc = "自身命中值"}
    local function powerText(power)
        local parts = {}
        for _, attr in ipairs({"hp", "atk", "def", "spd", "crit", "acc", "fixed"}) do
            local value = (power or {})[attr]
            if value and value ~= 0 then
                parts[#parts + 1] = attr == "hp" and ("自身最大生命的" .. pct(value))
                    or attr == "fixed" and (n(value) .. "点")
                    or ((names[attr] or attr) .. "的" .. n(value) .. "倍")
            end
        end
        return table.concat(parts, "，加上")
    end
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    for _, ef in ipairs(skill.effects or {}) do
        local kind = ef.type
        if kind == "direct_damage" or kind == "lifesteal_damage" then
            local target = skill.target == "all" and "所有敌人，对每个敌人" or skill.target == "attacker" and "攻击你的敌人，" or "当前敌人，"
            add("攻击" .. target .. "造成相当于" .. powerText(ef.power) .. "的伤害。")
            if ef.targetHpBelow then
                add("敌人生命不高于" .. pct(ef.targetHpBelow) .. "时，这次技能伤害再乘以" .. n(ef.bonusMultiplier or 1) .. "。")
            end
            if ef.trueHit then add("这次技能攻击不会被闪避。") end
            if ef.trueHpDamage then add("由自身最大生命提供的伤害无视敌人防御，其余伤害仍会被防御减免。") end
            if ef.critPower then add("其中相当于" .. powerText(ef.critPower) .. "的部分可以暴击，其余部分不能暴击。")
            elseif ef.canCrit then add("这次技能伤害可以暴击。")
            else add("这次技能伤害不能暴击。") end
            if kind == "lifesteal_damage" then
                add("同时按实际伤害的" .. pct(ef.lifesteal or 0) .. "回复自身生命。")
                if ef.treeLowHpLifesteal then
                    add("自身生命不高于 50% 时，此技能额外按实际伤害的" .. pct(ef.treeLowHpLifesteal) .. "回复；仍受总吸血上限约束。")
                end
            end
        elseif kind == "shield" then
            add("获得护盾，可抵挡相当于" .. powerText(ef.power) .. "的伤害，最多保留" .. n(ef.duration) .. "回合。")
        elseif kind == "heal" then
            add("回复相当于" .. powerText(ef.power) .. "的生命，最多回复到生命上限。")
        elseif kind == "thorns" then
            add("受到攻击时，先按" .. powerText(ef.power) .. "计算反伤，再对攻击你的敌人结算，不占用行动。")
            if ef.roundCapTargetHpRate then
                add("这个技能每回合对同一个敌人的反伤总量，最多为该敌人最大生命的" .. pct(ef.roundCapTargetHpRate) .. "；算出的伤害再高，也只能打到这个上限。上限用完后，本回合不再对该敌人反伤。")
                if context and context.stats then
                    local raw = 0
                    for attr, coef in pairs(ef.power) do raw = raw + (context.stats[attr] or 0) * coef end
                    add("按当前属性计算，未受敌人生命上限限制的基础反伤为" .. n(raw) .. "点。")
                    local target = context.target
                    if target then
                        local cap = math.floor(target.maxHp * ef.roundCapTargetHpRate)
                        local remaining = math.max(0, cap - (context.thornsDamageUsed or 0))
                        add("当前敌人最大生命" .. n(target.maxHp) .. "点，本技能对它每回合最多反伤" .. n(cap)
                            .. "点，本回合还可反伤" .. n(remaining) .. "点。")
                    end
                end
            end
        elseif kind == "buff_attr" then
            local attrNames = {crit = "暴击值", spd = "速度", atk = "攻击力", def = "防御力", hp = "最大生命"}
            local attrName = attrNames[ef.attr] or ef.attr
            if ef.power.fixed then add("自身" .. attrName .. "增加" .. n(ef.power.fixed) .. "点。") end
            local scaling = {}
            for attr, value in pairs(ef.power) do if attr ~= "fixed" then scaling[attr] = value end end
            if next(scaling) then add("自身" .. attrName .. "额外增加" .. powerText(scaling) .. "。") end
        elseif kind == "missing_hp_amp" then
            add("自身每损失1%的最大生命，造成的伤害提高" .. n(ef.scale) .. "%。生命越低，伤害越高。")
            local cap = M.skillMissingHpAmpCap(skill)
            if cap then add("这个技能最多让伤害提高" .. pct(cap) .. "。") end
        elseif kind == "armor_break" then
            add("降低敌人" .. pct(ef.ratio) .. "的防御，持续" .. n(ef.duration) .. "回合。")
        elseif kind == "apply_control" then
            local controls = {stun = "眩晕（无法行动）", confuse = "混乱（随机攻击自己或同伴）", silence = "沉默（无法释放技能）"}
            add("有概率让" .. (ef.treeExcludeBoss and "非首领敌人" or "敌人") .. (controls[ef.control] or ef.control) .. "，持续" .. n(ef.duration) .. "回合；基础概率为" .. pct(ef.baseChance or 0) .. "，效果命中会提高概率，敌人的控制抵抗会降低概率。")
        elseif kind == "reduce_acc" then
            add("有概率降低敌人" .. n(ef.value) .. "点命中，持续" .. n(ef.duration) .. "回合；基础概率为" .. pct(ef.baseChance or 0) .. "，效果命中会提高概率，敌人的控制抵抗会降低概率。")
        elseif kind == "cooldown_reduce" then
            add((ef.minHitTargets and ("本次技能命中至少" .. n(ef.minHitTargets) .. "个敌人时，") or "") .. "其他已装备技能的剩余冷却减少" .. n(ef.rounds) .. "回合。")
        end
        -- 品质附加效果与基础效果同源；不再只展示低品质那一条旧说明。
        if ef.playerHpBelowBonus then add("自身生命不高于" .. pct(ef.playerHpBelowBonus.threshold) .. "时，这个技能的伤害额外提高" .. pct(ef.playerHpBelowBonus.rate) .. "。") end
        if ef.nextBasicFireRate then add("释放后，下次普通攻击额外附带自身攻击力" .. pct(ef.nextBasicFireRate) .. "的伤害" .. (ef.allowComboFire and "，连击也可消耗这次加成" or "") .. "。") end
        if ef.burnEveryNthHit then add("本技能累计命中" .. n(ef.burnEveryNthHit) .. "次时使目标灼烧，每回合受到自身攻击力" .. pct(ef.burnRate) .. "的伤害，持续" .. n(ef.burnDuration) .. "回合。") end
        if ef.burnKillSplash then add("带有灼烧的敌人死亡时，把剩余灼烧伤害结算给另一个生命比例最低的敌人。") end
        if ef.overhealToShield then add("回复生命时，多余治疗量的" .. pct(ef.overhealToShield) .. "转为护盾，护盾总量最多为自身最大生命的" .. pct(ef.shieldCapHpRate or 1) .. "。") end
        if ef.cooldownReduceOnKill then add("本技能击杀敌人后，自身剩余冷却减少" .. n(ef.cooldownReduceOnKill) .. "回合，每" .. (ef.cooldownKillLimit == "wave" and "波" or "回合") .. "最多1次。") end
        if ef.absorbHealRate then add("护盾抵挡伤害时，按抵挡量的" .. pct(ef.absorbHealRate) .. "回复生命，每回合最多回复自身最大生命的" .. pct(ef.absorbHealCapHpRate or 1) .. "。") end
        if ef.expireHealRate then add("护盾到期后，剩余护盾的" .. pct(ef.expireHealRate) .. "转为生命回复。") end
        if ef.breakRecastRate then add("护盾被打破时，重新获得原护盾量" .. pct(ef.breakRecastRate) .. "的护盾，最多持续" .. n(ef.duration) .. "回合，每次释放最多补盾1次。") end
        if ef.blockControlOnce then add("该护盾存在时，可抵挡1次眩晕或沉默。") end
        if ef.healToShield then add("本次实际回复生命的" .. pct(ef.healToShield) .. "转为额外护盾，护盾总量最多为自身最大生命的" .. pct(ef.shieldCapHpRate or 1) .. "。") end
        if ef.refundNextHitRate then add("治疗成功后，在本回合及之后2回合内，下次受到伤害时回复该次生命损失量的" .. pct(ef.refundNextHitRate) .. "。") end
        if ef.lethalSaveOnce then add("治疗成功后，可抵挡1次致命伤害并保留1点生命；再次成功治疗可重新获得此效果。") end
        if ef.shieldAbsorbBonusRate then add("反伤时，额外计入本次护盾抵挡伤害的" .. pct(ef.shieldAbsorbBonusRate) .. "。") end
        if ef.attackDownEveryNthReflect then add("同一回合内每成功反伤" .. n(ef.attackDownEveryNthReflect) .. "次，降低本次攻击者" .. pct(ef.attackDownRate) .. "的攻击力，持续" .. n(ef.attackDownDuration) .. "回合。") end
        if ef.killShieldPower then add("反伤击杀敌人后，获得相当于" .. powerText(ef.killShieldPower) .. "的护盾，最多持续" .. n(ef.killShieldDuration) .. "回合。") end
        if ef.eliteBossKillHealRate then add("击杀精英或首领时，额外回复自身最大生命的" .. pct(ef.eliteBossKillHealRate) .. "。") end
        if ef.freeNextActiveAfterConsecutiveKills then add("这个技能累计在击杀后触发" .. n(ef.freeNextActiveAfterConsecutiveKills) .. "次后，下次释放非被动技能可无视冷却，且释放后不进入冷却。") end
        if ef.secondaryLowestHpRate then add("技能命中后，对另一个生命比例最低的敌人追加本次主目标伤害" .. pct(ef.secondaryLowestHpRate) .. "的伤害。") end
        if ef.firstCritAttackPower then add("本场战斗中，这个技能第一次暴击后，若目标仍存活，追加自身攻击力" .. n(ef.firstCritAttackPower) .. "倍的伤害。") end
        if ef.applyCritVulnerability then add("命中后使目标在" .. n(ef.applyCritVulnerability.duration) .. "回合内受到的下次技能暴击伤害提高" .. pct(ef.applyCritVulnerability.rate) .. "。") end
        if ef.nextBasicSpeedRate then add("释放后，下次普通攻击额外附带自身速度" .. pct(ef.nextBasicSpeedRate) .. "的伤害。") end
        if ef.consecutiveTargetSpeedBonus then add("连续对同一个敌人释放本技能时，额外附带相当于" .. powerText(ef.consecutiveTargetSpeedBonus.power) .. "的伤害。") end
        if ef.damageOnControlFailRate then add("控制未成功时，改为造成敌人当前生命" .. pct(ef.damageOnControlFailRate) .. "的伤害" .. (ef.bossFailRate and ("；对首领只造成其中的" .. pct(ef.bossFailRate)) or "") .. (ef.bossFailCapHpRate and ("，且最多为首领最大生命的" .. pct(ef.bossFailCapHpRate)) or "") .. "。") end
        if ef.debuffedTargetMaxHpRate then add("目标已有破甲效果时，额外造成目标最大生命" .. pct(ef.debuffedTargetMaxHpRate) .. "的伤害，无视防御" .. (ef.bossCapMaxHpRate and ("；对首领最多为其最大生命的" .. pct(ef.bossCapMaxHpRate)) or "") .. "。") end
        if ef.godBossNextCritRate then add("本场战斗首次命中首领后，本技能下次释放的暴击率提高" .. pct(ef.godBossNextCritRate) .. "。") end
        if ef.killSplashRate then add("用本技能击杀敌人时，对其他敌人造成该次伤害" .. pct(ef.killSplashRate) .. "的伤害，每回合最多1次。") end
        if ef.markOnExecute then add("命中低生命的敌人并触发额外伤害后，若敌人仍存活，为其添加斩杀标记，持续" .. n(ef.markOnExecute.duration) .. "回合。") end
        if ef.sameSkillMarkBonus then add("再次命中由本技能标记的敌人时，这次伤害提高" .. pct(ef.sameSkillMarkBonus.rate) .. "，同一个标记最多生效1次。") end
        if ef.markConsumableByOtherExecuteSkills then add("本技能添加的斩杀标记，也可以被其他技能消耗来触发额外效果。") end
        if ef.markedKillSplashRate then add("击杀带有斩杀标记的敌人时，对其他敌人造成该次伤害" .. pct(ef.markedKillSplashRate) .. "的伤害，每回合最多1次。") end
        if ef.targetMarkExtraPower then add("命中可由本技能使用的斩杀标记时，额外附带相当于" .. powerText(ef.targetMarkExtraPower.power) .. "的伤害" .. (ef.targetMarkExtraPower.consume and "，并移除该标记" or "") .. "。") end
        if ef.targetStatusDamageBonus then add("命中已有破甲效果的敌人时，本次技能伤害提高" .. pct(ef.targetStatusDamageBonus.rate) .. "。") end
        if ef.extendTargetStatusOnCrit then add("本技能暴击时，让目标已有的破甲效果延长" .. n(ef.extendTargetStatusOnCrit.rounds) .. "回合，对每个敌人最多触发1次。") end
        if ef.extendConfuseOnHit then add("命中已经混乱的敌人时，让其混乱时间延长" .. n(ef.extendConfuseOnHit.rounds) .. "回合" .. (ef.extendConfuseOnHit.oncePerTarget and "，对每个敌人最多触发1次" or "") .. "。") end
        if ef.nextCastPowerRateOnMultiHit then add("本次命中至少" .. n(ef.nextCastPowerRateOnMultiHit.minTargets) .. "个敌人时，这个技能下次释放的伤害提高" .. pct(ef.nextCastPowerRateOnMultiHit.rate) .. "。") end
        if ef.primaryExtraPowerOnMultiHit then add("本次命中至少" .. n(ef.primaryExtraPowerOnMultiHit.minTargets) .. "个敌人时，对主目标追加相当于" .. powerText(ef.primaryExtraPowerOnMultiHit.power) .. "的伤害。") end
        if ef.lowestHpExtraPowerOnMultiHit then add("本次命中至少" .. n(ef.lowestHpExtraPowerOnMultiHit.minTargets) .. "个敌人时，对存活敌人中生命比例最低者追加相当于" .. powerText(ef.lowestHpExtraPowerOnMultiHit.power) .. "的伤害。") end
    end
    if skill.familyId == 2 or (skill.trigger and skill.trigger.type == "on_basic_crit_extra") then
        add("立即追加伤害，不占用下一次行动。")
    end
    local rule = M.skillRule(skill)
    if skill.treeShieldDamage then
        add("自身拥有护盾时，本技能伤害提高" .. pct(skill.treeShieldDamage) .. "。")
    end
    if skill.treeBasicCritMark then
        add("普通攻击暴击后，使存活目标下次受到的技能暴击伤害提高" .. pct(skill.treeBasicCritMark) .. "，持续 1 回合；同类效果取较高值。")
    end
    if skill.treeBasicSpeedCharge then
        add("普通攻击每命中 3 次，下次非连击普攻额外附带自身速度" .. pct(skill.treeBasicSpeedCharge) .. "的伤害；同类效果取较高值。")
    end
    if rule.waveDelayRounds then add("进入每一波后，先完整经过" .. n(rule.waveDelayRounds) .. "回合，这个技能才能释放。") end
    local fallback = rule.bossHpFallback
    if fallback then
        add("场上只剩1个首领时，首领生命降至" .. pct(fallback.threshold) .. "或以下，本技能还可额外触发1次；需要冷却就绪，且自身未被沉默。")
        local first = skill.effects and skill.effects[1]
        if first and first.type == "heal" and first.power and first.power.hp then
            add("这次额外触发回复自身最大生命的" .. pct(first.power.hp * fallback.effectRate) .. "。")
        elseif first and first.power and first.power.atk then
            add("这次额外触发的基础伤害为自身攻击力的" .. n(first.power.atk * fallback.effectRate) .. "倍。")
        end
        add("这次额外触发的伤害与治疗为正常的" .. pct(fallback.effectRate) .. "，其他附加效果不变；同一个首领每类技能只能额外触发1次。")
    end
    local buff = skill.buff2Id and M.cfg.buffs[skill.buff2Id]
    if buff and skill.buff2Value and M.skillConditionEvent(skill.buff2Id, buff) == "player_skill_hit" then
        local investments = {}
        for _, attr in ipairs({buff.investAttr1, buff.investAttr2}) do
            for _, def in ipairs(M.attrList) do if def.id == attr then investments[#investments + 1] = def.name; break end end
        end
        add("自身生命不高于" .. n(buff.selfHpMaxRate / 100) .. "%，且" .. table.concat(investments, "与")
            .. "的加点合计占全部加点至少" .. n(buff.investMinRate / 100) .. "%时，任意已装备技能直接命中敌人后，吸血值增加"
            .. n(skill.buff2Value) .. "点，持续" .. n(buff.param2) .. "回合；每" .. n(buff.internalCooldownRounds) .. "回合最多触发1次。")
    end
    return #lines > 0 and table.concat(lines, "；") or (skill.desc or "暂无技能说明")
end

function M.gemRequirementText(gem)
    local requirements = {
        zhuixing = "伤害技能随自身暴击追击；适配的被动随普攻暴击，治疗或护盾按自身暴击率触发追击",
        lianzhan = "适配的技能命中、反伤、普攻或成功治疗可积攒追击次数，具体以技能详情为准",
        pojia = "适配的伤害、反伤或护盾可降低敌人防御；被动随普攻命中，噬魂成功治疗后强化下次普攻",
        shouhu = "适配技能累计生效3次，或装备对应被动后累计受击3次，可获得护盾",
        shisheng = "伤害、反伤技能击杀后回血；适配的被动随自身击杀回血，回春咒与噬魂成功治疗后额外回血",
        lieshou = "伤害技能提高对强敌的伤害；适配的被动强化普攻，回春咒和玄冰盾提高面对强敌时的治疗或护盾量",
    }
    return requirements[gem and gem.kind] or "当前技能无法触发这类宝石"
end

function M.skillGemAdvice(skill)
    local uses = {zhuixing = "技能暴击后追击", lianzhan = "累计命中后追击", pojia = "命中后降低敌人防御",
        shouhu = "受击时积攒护盾", shisheng = "用技能击杀敌人后回血", lieshou = "提高打强敌和首领的伤害"}
    local role = M.skillGemRole(skill)
    if role == "passive" then
        uses = {zhuixing = "普攻暴击后追击", lianzhan = "累计普攻命中3次后追击", pojia = "普攻命中后降低敌人防御",
            shouhu = "累计受击3次获得护盾", shisheng = "自身击杀敌人后回血", lieshou = "提高普攻对强敌的伤害"}
    elseif role == "heal" then
        uses = {zhuixing = "治疗成功后按暴击率追击", lianzhan = "累计成功治疗3次后追击", pojia = "治疗成功后下次普攻降低防御",
            shouhu = "累计成功治疗3次获得护盾", shisheng = "治疗成功后额外回血", lieshou = "面对强敌时提高本技能治疗量"}
    elseif role == "shield" then
        uses = {zhuixing = "护盾受击后按暴击率追击", pojia = "护盾受击后降低攻击者防御",
            shouhu = "累计获得3次技能护盾后额外补盾", lieshou = "面对强敌时提高本技能护盾量"}
    elseif role == "reactive" then
        uses.lianzhan, uses.pojia = "累计成功反伤3次后追击", "反伤后降低攻击者防御"
    elseif role == "damage" then
        uses.shouhu = "累计成功释放3次获得护盾"
    end
    local parts, seen = {}, {}
    for _, gem in ipairs(M.cfg.gems.list) do
        if not seen[gem.kind] and M.gemAppliesToSkill(gem, skill) then
            seen[gem.kind] = true
            parts[#parts + 1] = gem.name .. "（" .. uses[gem.kind] .. "）"
        end
    end
    if #parts == 0 then return "暂无宝石搭配说明。" end
    return "推荐镶嵌：" .. table.concat(parts, "；")
end

function M.gemEffectSections(gem)
    local pct = string.format("%g%%", gem.power / 100)
    local effects = {
        zhuixing = {
            damage = "本技能暴击后，若目标仍存活，追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
            passive = "普通攻击暴击后，若目标仍存活，追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
            heal = "本技能成功治疗后，按自身暴击率判定，对当前敌人追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
            shield = "本技能的护盾抵挡伤害后，按自身暴击率判定，对攻击者追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
        },
        lianzhan = {
            damage = "本技能在同一波内累计命中3次后追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
            passive = "同一波内累计普攻命中3次后追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
            heal = "本技能在同一波内累计成功治疗3次后，对当前敌人追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
            reactive = "本技能在同一波内累计成功反伤3次后，对攻击者追加自身攻击力" .. pct .. "的伤害，每回合最多1次。",
        },
        pojia = {
            damage = "本技能命中后降低目标防御" .. pct .. "，持续2回合，每回合最多触发1次。",
            passive = "普攻命中后降低目标防御" .. pct .. "，持续2回合，每回合最多触发1次。",
            heal = "本技能成功治疗后，下次普攻命中降低目标防御" .. pct .. "，持续2回合，每回合最多触发1次。",
            shield = "本技能的护盾抵挡伤害后，降低攻击者防御" .. pct .. "，持续2回合，每回合最多触发1次。",
            reactive = "本技能成功反伤后降低攻击者防御" .. pct .. "，持续2回合，每回合最多触发1次。",
        },
        shouhu = {
            damage = "本技能累计成功释放3次后，获得自身最大生命" .. pct .. "的额外护盾，持续2回合。",
            passive = "累计受到3次攻击后，获得自身最大生命" .. pct .. "的护盾，持续2回合。",
            heal = "本技能累计成功治疗3次后，获得自身最大生命" .. pct .. "的额外护盾，持续2回合。",
            shield = "本技能累计获得3次护盾后，额外获得自身最大生命" .. pct .. "的护盾，持续2回合。",
            reactive = "本技能累计受击触发3次后，获得自身最大生命" .. pct .. "的护盾，持续2回合。",
        },
        shisheng = {
            damage = "本技能击杀敌人后，回复自身最大生命的" .. pct .. "，冷却2回合。",
            passive = "自身击杀敌人后，回复自身最大生命的" .. pct .. "，冷却2回合。",
            heal = "本技能成功治疗后，额外回复自身最大生命的" .. pct .. "，冷却2回合。",
            reactive = "本技能反伤击杀敌人后，回复自身最大生命的" .. pct .. "，冷却2回合。",
        },
        lieshou = {
            damage = "本技能对强敌、精英和首领造成的直接伤害提高" .. pct .. "。",
            passive = "普通攻击对强敌、精英和首领造成的伤害提高" .. pct .. "。",
            heal = "场上有强敌、精英或首领时，本技能的治疗量提高" .. pct .. "。",
            shield = "场上有强敌、精英或首领时，本技能获得的护盾量提高" .. pct .. "。",
        },
    }
    local text = effects[gem.kind] or {}
    local sections = {}
    for _, key in ipairs({"damage", "passive", "heal", "shield", "reactive"}) do
        if text[key] then sections[#sections + 1] = {role = key, label = M.skillRoleText(key), text = text[key]} end
    end
    return sections
end

function M.gemEffectText(gem, skill)
    local role = M.skillGemRole(skill)
    local parts = {}
    for _, section in ipairs(M.gemEffectSections(gem)) do
        if skill and section.role == role then return section.text end
        parts[#parts + 1] = section.label .. "：" .. section.text
    end
    if skill then return "此宝石不适用于当前技能。" end
    return table.concat(parts, "；")
end

function M.gemCompatibleSkillGroups(gem)
    local families, order = {}, {}
    for _, skill in ipairs(M.cfg.skills.list) do
        local role = M.skillGemRole(skill)
        local key = tostring(skill.familyId or skill.id) .. ":" .. role
        if not families[key] then families[key] = {name = skill.name, role = role, all = 0, valid = {}}; order[#order + 1] = key end
        local family = families[key]
        family.all = family.all + 1
        if M.gemAppliesToSkill(gem, skill) then family.valid[#family.valid + 1] = skill.quality end
    end
    local byRole = {}
    for _, key in ipairs(order) do
        local family = families[key]
        if #family.valid > 0 then
            local label = family.name
            if #family.valid < family.all then
                table.sort(family.valid, function(a, b) return M.qOrder[a] < M.qOrder[b] end)
                local qualities = {}
                for _, qid in ipairs(family.valid) do qualities[#qualities + 1] = M.qById[qid].name end
                label = label .. "（" .. table.concat(qualities, "/") .. "）"
            end
            local group = byRole[family.role]
            if not group then
                group = {role = family.role, label = M.skillRoleText(family.role), names = {}}
                byRole[family.role] = group
            end
            group.names[#group.names + 1] = label
        end
    end
    local groups = {}
    for _, role in ipairs({"damage", "passive", "heal", "shield", "reactive", "unknown"}) do
        if byRole[role] then groups[#groups + 1] = byRole[role] end
    end
    return groups
end

function M.gemCompatibleSkillText(gem)
    local names = {}
    for _, group in ipairs(M.gemCompatibleSkillGroups(gem)) do
        for _, name in ipairs(group.names) do names[#names + 1] = name end
    end
    return "适用技能：" .. (#names > 0 and table.concat(names, "、") or "暂无") .. "。"
end

local function lateDropQuality(rule, rng, qualities)
    qualities = qualities or rule.qualities
    local total = 0
    for _, entry in ipairs(qualities) do total = total + entry.weight end
    local roll = rng:range(1, total)
    for _, entry in ipairs(qualities) do
        roll = roll - entry.weight
        if roll <= 0 then return entry.id end
    end
end

function M.rollLateSkillDrop(run, tier, layer, rng)
    local rule = M.cfg.skillRules.monsterDrop
    if not rule or layer < rule.fromLayer then return nil end
    local chance = (rule.skillChances or rule.chances)[tier] or 0
    if rng:range(1, 10000) > chance then return {} end
    local pool = M.skillPoolByQuality[lateDropQuality(rule, rng, rule.skillQualities)]
    if not pool or #pool == 0 then return {} end
    local skillId = pool[rng:range(1, #pool)]
    for itemId, item in pairs(M.cfg.items) do
        if item.type == M.cfg.types.item.skill_book and M.cfg.skills.byId[item.parameter] == skillId then
            local granted = {}
            M.grantItem(run, itemId, 1, rng, 0, granted)
            return granted
        end
    end
    return {}
end

function M.SkillGemUnlocked(run)
    return run ~= nil and (run.bestLayer or 0) >= assert(M.cfg.gems.settings.unlockLayer, '技能宝石缺少开放层配置')
end

function M.rollGemDrop(run, tier, layer, rng)
    if layer < assert(M.cfg.gems.settings.unlockLayer, '技能宝石缺少开放层配置') then return false end
    local late = M.cfg.skillRules.monsterDrop
    if late and layer >= late.fromLayer then
        if rng:range(1, 10000) > (late.chances[tier] or 0) then return false end
        local quality = lateDropQuality(late, rng)
        local pool = {}
        for _, gem in ipairs(M.cfg.gems.list) do
            if gem.quality == quality then pool[#pool + 1] = gem end
        end
        if #pool == 0 then return false end
        local gem = pool[rng:range(1, #pool)]
        local ok, result = M.addGemToBag(run, gem.id)
        if ok then
            run.gemBagUnread = true
            if M.main and run.gemBag == M.main.gemBag then M.main.gemBagUnread = true end
        end
        return ok, ok and gem.id or result
    end
    local rule = M.cfg.gems.drops[tier]
    if not rule then return false end
    local boost = late and late.earlyGemBoost
    local chance = rule.chance
    if boost and layer >= boost.fromLayer and layer <= boost.throughLayer then
        chance = math.min(10000, math.floor(rule.chance * boost.multiplier))
    end
    local guaranteed = rule.guaranteedThroughLayer > 0 and layer <= rule.guaranteedThroughLayer
    if not guaranteed and rng:range(1, 10000) > chance then return false end
    local total = 0
    for _, gem in ipairs(M.cfg.gems.list) do total = total + gem.dropWeight end
    if total <= 0 then return false end
    local roll = rng:range(1, total)
    for _, gem in ipairs(M.cfg.gems.list) do
        roll = roll - gem.dropWeight
        if roll <= 0 then
            local ok, result = M.addGemToBag(run, gem.id)
            if ok then
                run.gemBagUnread = true
                if M.main and run.gemBag == M.main.gemBag then M.main.gemBagUnread = true end
            end
            return ok, ok and gem.id or result
        end
    end
    return false
end

function M.synthesizeGems(run, quality, rng, once)
    local ok, rule = M.canSynthFrom(quality, run.bestLayer or 1)
    if not rule then return false, "已是最高品质" end
    if not ok then return false, "达到 "..require("hero_campaign").label(rule.unlockLayer,run.mode).." 后解锁合成" end
    local pool = M.gemPoolByQuality[rule.to]
    if not pool or #pool == 0 then return false, "目标品质没有宝石" end
    local indices = {}
    for i, entry in ipairs(run.gemBag or {}) do
        local gem = M.gemsById[entry.gemId]
        if gem and gem.quality == quality and not entry.locked then indices[#indices + 1] = i end
    end
    local groups = math.floor(#indices / rule.count)
    if once then groups = math.min(groups, 1) end
    if groups == 0 then return false, "同品质宝石数量不足" end
    local results = {}
    for _ = 1, groups do results[#results + 1] = pool[rng:range(1, #pool)] end
    for i = groups * rule.count, 1, -1 do table.remove(run.gemBag, indices[i]) end
    for _, id in ipairs(results) do assert(M.addGemToBag(run, id, true)) end
    return true, results
end

-- ---------------------------------------------------------------------------
-- 技能槽解锁条件来自 Config.skillSlotUnlockLayers；数组下标即槽位号
-- ---------------------------------------------------------------------------
function M.slotUnlockLayer(slot)
    local layers = assert(M.cfg.global.skillSlotUnlockLayers, "Config 缺少 skillSlotUnlockLayers")
    return assert(layers[slot], "技能槽不存在: " .. tostring(slot))
end

function M.isSlotUnlocked(run, slot)
    if slot==1 and not M.IsSkillTreeUnlocked(run) then return false end
    return (run.bestLayer or 0) >= M.slotUnlockLayer(slot)
end

function M.IsSkillTreeUnlocked(run)
    if not run then return false end
    if run.mode=='main' then
        if run.skillTreeUnlocked~=nil then return run.skillTreeUnlocked==true end
        return (run.bestLayer or 0)>1
    end
    return M.main and M.main.skillTreeUnlocked==true or false
end

function M.hasEquipableSkill(run)
    if not run then return false end
    local equipped, hasEmpty = {}, false
    for slot = 1, M.skillSlotCount() do
        local sid = (run.equip or {})[slot]
        if sid and sid ~= "" then equipped[sid] = true end
        if M.isSlotUnlocked(run, slot) and (not sid or sid == "") then hasEmpty = true end
    end
    if not hasEmpty then return false end
    for _, item in ipairs(run.bag or {}) do
        if item.skillId and M.skillsById[item.skillId] and not equipped[item.skillId] then
            return true
        end
    end
    return false
end

function M.equipSkill(run, skillId, slot, uid)
    if slot and not M.isSlotUnlocked(run, slot) then return false end
    for equippedSlot = 1, M.skillSlotCount() do
        if equippedSlot ~= slot and run.equip[equippedSlot] == skillId then
            return false, "该技能已装备，不能重复装备"
        end
    end
    local removed
    for i, e in ipairs(run.bag) do
        if e.skillId == skillId and (not uid or e.uid == uid) then
            table.remove(run.bag, i)
            removed = e
            break
        end
    end
    if not removed then return false end
    if not slot or slot == 0 then
        for i = 1, M.skillSlotCount() do
            if M.isSlotUnlocked(run, i) and (run.equip[i] or "") == "" then slot = i break end
        end
    end
    if not slot then
        -- 无空槽则替换最后一个已解锁槽
        for i = M.skillSlotCount(), 1, -1 do
            if M.isSlotUnlocked(run, i) then slot = i break end
        end
    end
    if not slot then return false end
    if run.equip[slot] and run.equip[slot] ~= "" then
        if not (run.treeEquipSlots and run.treeEquipSlots[tostring(slot)]) then
            local ok, entry = M.addSkillToBag(run, run.equip[slot])
            if ok then entry.locked = run.equipLocks and run.equipLocks[tostring(slot)] or nil end
        end
    end
    if run.treeEquipSlots then run.treeEquipSlots[tostring(slot)] = nil end
    run.equip[slot] = skillId
    run.equipLocks = run.equipLocks or {}
    run.equipLocks[tostring(slot)] = removed.locked == true or nil
    if M.main and run.equip == M.main.equip then M.main.equipLocks = run.equipLocks end
    if run.autoBuildHoldEmpty then run.autoBuildHoldEmpty[tostring(slot)] = nil end
    return true, slot
end

function M.unequipSkill(run, slot)
    local sid = run.equip[slot]
    if not sid or sid == "" then return false end
    local fromTree=run.treeEquipSlots and run.treeEquipSlots[tostring(slot)]
    if not fromTree and #run.bag >= M.cfg.global.bagCapacity then return false end
    run.equip[slot] = ""
    run.autoBuildHoldEmpty = run.autoBuildHoldEmpty or {}
    run.autoBuildHoldEmpty[tostring(slot)] = true
    if M.main and run.bag == M.main.bag then M.main.autoBuildHoldEmpty = run.autoBuildHoldEmpty end
    if fromTree then run.treeEquipSlots[tostring(slot)]=nil
    else
        local ok, entry = M.addSkillToBag(run, sid)
        if ok then entry.locked = run.equipLocks and run.equipLocks[tostring(slot)] or nil end
    end
    if run.equipLocks then run.equipLocks[tostring(slot)] = nil end
    return true
end

function M.equipTreeSkill(run,skillId,slot)
    if not M.main or M.session.mode~='main' or M.session.run~=run
        or SkillTree.Level(M.main.skillTree,skillId)<1 or not M.skillsById[skillId] then
        return false,'技能尚未学习'
    end
    if not M.isSlotUnlocked(run,slot) then return false,'技能槽尚未开启' end
    for i=1,M.skillSlotCount() do
        if i~=slot and run.equip[i]==skillId then return false,'该技能已装备，不能重复装备' end
    end
    local previous=run.equip[slot]
    local key=tostring(slot)
    if previous==skillId then return true end
    if previous and previous~='' and not (run.treeEquipSlots and run.treeEquipSlots[key]) then
        local ok,entry=M.addSkillToBag(run,previous)
        if not ok then return false,'技能背包已满' end
        entry.locked=run.equipLocks and run.equipLocks[key] or nil
    end
    run.equip[slot]=skillId
    run.treeEquipSlots=run.treeEquipSlots or {}
    run.treeEquipSlots[key]=true
    M.main.treeEquipSlots=run.treeEquipSlots
    run.equipLocks=run.equipLocks or {}
    run.equipLocks[key]=nil
    if run.autoBuildHoldEmpty then run.autoBuildHoldEmpty[key]=nil end
    return true
end

---@return table<string, number>
function M.AutoBuildWeights(run, buildId)
    local build = Builds.byId[buildId]
    if not build then return {} end
    local rules = require("system_config_data").buildRules
    local opening = build.openingWeights and (run.layer or 1) <= (build.openingLayerLimit or rules.openingDefaultLayerLimit)
    local weights = {}
    for attr, weight in pairs(opening and build.openingWeights or build.weights or {}) do
        weights[attr] = weight
        if not opening and (run.layer or 1) <= rules.openingAttackUntilLayer and attr == "atk" then weights[attr] = weight * rules.openingAttackMultiplier end
    end
    return weights
end

function M.AutoBuildAllocationText(run, buildId)
    local weights = M.AutoBuildWeights(run, buildId)
    local total, parts = 0, {}
    for _, weight in pairs(weights) do total = total + math.max(0, weight) end
    if total == 0 then return "关闭自动加点" end
    for _, attr in ipairs(M.attrList) do
        if (weights[attr.id] or 0) > 0 then parts[#parts + 1] = attr.name .. string.format("%.0f%%", weights[attr.id] / total * 100) end
    end
    return table.concat(parts, "、") .. "（目标比例，切换流派时重新分配）"
end

--- Allocate available points and fill empty skill slots; explicit switching may reset/re-equip.
--- Returns whether attributes or equipment changed.
function M.ApplyAutoBuild(run, buildId, options)
    local build = Builds.byId[buildId]
    if not run or not build then return false, false end
    options = options or {}

    local changedAlloc = false
    if options.resetAttributes and not options.skipAttributes then
        local used = M.allocUsed(run)
        for _, attr in ipairs(M.attrList) do run.alloc[attr.id] = 0 end
        run.free = (run.free or 0) + used
        changedAlloc = used > 0
    end
    local weights = M.AutoBuildWeights(run, buildId)
    while not options.skipAttributes and (run.free or 0) > 0 do
        local bestAttr, bestRatio
        for _, definition in ipairs(M.attrList) do
            local attr, weight = definition.id, weights[definition.id] or 0
            if weight > 0 then
                local ratio = (run.alloc[attr] or 0) / weight
                if not bestRatio or ratio < bestRatio or (ratio == bestRatio and weight > weights[bestAttr]) then
                    bestAttr, bestRatio = attr, ratio
                end
            end
        end
        if not bestAttr then break end
        run.alloc[bestAttr] = (run.alloc[bestAttr] or 0) + 1
        run.free = run.free - 1
        changedAlloc = true
    end

    local changedEquip = false
    local targetFamilies, planSlots = {}, {}
    for slot = 1, M.skillSlotCount() do
        local desired = build.skills[slot]
        local source = desired and M.skillsById[desired]
        local family = source and (source.familyId or source.id)
        planSlots[slot] = family
        if family then targetFamilies[family] = true end
    end
    for slot = 1, M.skillSlotCount() do
        local currentId = run.equip[slot]
        -- 只有切换弹窗明确选择替换时才调整已上阵技能；日常自动构筑只补空槽。
        if (options.replaceSkills or not currentId or currentId == "") and M.isSlotUnlocked(run, slot)
            and (options.replaceSkills or not (run.autoBuildHoldEmpty and run.autoBuildHoldEmpty[tostring(slot)])) then
            local desiredFamily = planSlots[slot]
            local current = currentId and currentId ~= "" and M.skillsById[currentId] or nil
            local choice, choiceOrder, choiceSlot
            if desiredFamily then
                for _, entry in ipairs(run.bag or {}) do
                    local candidate = M.skillsById[entry.skillId]
                    local order = candidate and M.qOrder[candidate.quality] or 0
                    if candidate and (candidate.familyId or candidate.id) == desiredFamily
                        and order > (choiceOrder or -1) then
                        choice, choiceOrder = candidate.id, order
                    end
                end
                if options.replaceSkills then
                    for otherSlot = 1, M.skillSlotCount() do
                        local candidate = M.skillsById[run.equip[otherSlot]]
                        local order = candidate and M.qOrder[candidate.quality] or 0
                        if otherSlot ~= slot and M.isSlotUnlocked(run, otherSlot) and candidate
                            and (candidate.familyId or candidate.id) == desiredFamily
                            and order >= (choiceOrder or -1) then
                            choice, choiceOrder, choiceSlot = candidate.id, order, otherSlot
                        end
                    end
                end
                if current and (current.familyId or current.id) == desiredFamily
                    and (not choice or (M.qOrder[current.quality] or 0) >= choiceOrder) then
                    choice, choiceSlot = nil, nil
                end
            end
            if not current and not choice then
                for _, entry in ipairs(run.bag or {}) do
                    local candidate = M.skillsById[entry.skillId]
                    local order = candidate and M.qOrder[candidate.quality] or 0
                    local family = candidate and (candidate.familyId or candidate.id)
                    if candidate and not targetFamilies[family] and order > (choiceOrder or -1) then
                        choice, choiceOrder = candidate.id, order
                    end
                end
            end
            if choiceSlot then
                run.equip[slot], run.equip[choiceSlot] = run.equip[choiceSlot], run.equip[slot]
                if run.treeEquipSlots then
                    local a,b=tostring(slot),tostring(choiceSlot)
                    run.treeEquipSlots[a],run.treeEquipSlots[b]=run.treeEquipSlots[b],run.treeEquipSlots[a]
                end
                run.equipLocks = run.equipLocks or {}
                local locks = run.equipLocks
                locks[tostring(slot)], locks[tostring(choiceSlot)] = locks[tostring(choiceSlot)], locks[tostring(slot)]
                if run.autoBuildHoldEmpty then run.autoBuildHoldEmpty[tostring(slot)] = nil end
                changedEquip = true
            elseif choice and M.equipSkill(run, choice, slot) then
                changedEquip = true
            end
        end
    end
    return changedAlloc, changedEquip
end

-- ---------------------------------------------------------------------------
-- 合成
-- ---------------------------------------------------------------------------
function M.batchSynthesize(run, fromQid, rng, once)
    -- 失败原因区分：rule=nil 已是最高品质；rule 存在但 ok=false 是层数未解锁目标品质
    local okRule, rule = M.canSynthFrom(fromQid, run.bestLayer)
    if not rule then return false, 0, {}, M.TXT("synth_fail_top") end
    if not okRule then return false, 0, {}, M.TXT("synth_fail_locked", M.qById[rule.to].name) end
    local targetPool = M.skillPoolByQuality[rule.to]
    if not targetPool or #targetPool == 0 then
        return false, 0, {}, M.TXT("synth_fail_empty_pool", M.qById[rule.to].name)
    end
    local need = rule.count
    local groups = M.groupBag(run)
    local candidates = {}
    for sid, g in pairs(groups) do
        if M.skillsById[sid] and M.skillsById[sid].quality == fromQid and not g.locked then
            candidates[#candidates + 1] = { sid = sid, g = g }
        end
    end
    local totalAvail = 0
    for _, c in ipairs(candidates) do totalAvail = totalAvail + c.g.count end
    local groups_ = math.floor(totalAvail / need)
    if once then groups_ = math.min(groups_, 1) end   -- 未勾选一键：拖一次只合成一组
    local remain = groups_ * need
    local consume = {}
    for _, c in ipairs(candidates) do
        local take = math.min(c.g.count, remain)
        for i = 1, take do consume[#consume + 1] = c.g.uids[i] end
        remain = remain - take
        if remain <= 0 then break end
    end
    if groups_ < 1 or #consume < need then return false, 0, {}, M.TXT("synth_fail_few", totalAvail, need) end
    local consumed = #consume
    for _, uid in ipairs(consume) do M.removeBagEntry(run, uid) end
    local produced = {}
    for _ = 1, groups_ do
        local unseen = {}
        for _, candidateId in ipairs(targetPool) do
            if not run.dex[candidateId] then unseen[#unseen + 1] = candidateId end
        end
        local pool = #unseen > 0 and unseen or targetPool
        local sid = pool[rng:range(1, #pool)]
        M.gainSkillBook(run, sid, true)
        produced[#produced + 1] = sid
    end
    return true, consumed, produced
end

function M.autoSynthesize(run, rng)
    local producedAll = {}
    local consumedAll = 0
    for _, q in ipairs(M.qList) do
        if M.synthByFrom[q.id] then
            local changed = true
            local guard = 0
            while changed and guard < 50 do
                changed = false
                local ok, n, prod = M.batchSynthesize(run, q.id, rng)
                if ok and n > 0 then
                    changed = true
                    consumedAll = consumedAll + n
                    for _, sid in ipairs(prod) do producedAll[#producedAll + 1] = sid end
                end
                guard = guard + 1
            end
        end
    end
    return consumedAll, producedAll
end

-- 两个背包的勾选独立保存；30层前仅控制拖拽批量合成，之后同时启用获得时合成。
function M.AutoSynthUnlocked(run)
    local best = M.main and M.main.bestLayer or 0
    if run and run.mode == "main" then best = math.max(best, run.bestLayer or 0) end
    return best >= assert(M.cfg.global.autoSynthUnlockLayer, "缺少自动合成解锁层数")
end

function M.SynthesisEnabled(kind)
    return M.main ~= nil and M.main.synthesisSettings ~= nil and M.main.synthesisSettings[kind] == true
end

function M.SetSynthesisEnabled(kind, enabled)
    if not M.main or (kind ~= "skill" and kind ~= "gem") then return false end
    M.main.synthesisSettings = M.main.synthesisSettings or {}
    local previous = M.main.synthesisSettings[kind]
    M.main.synthesisSettings[kind] = enabled == true
    if not M.SaveSettingsNow() then
        M.main.synthesisSettings[kind] = previous
        return false
    end
    M.SaveNow()
    return true
end

local autoSynthRng = { range = function(_, low, high) return math.random(low, high) end }

function M.TryAutoSynthesize(run, kind, rng)
    if not run or not M.SynthesisEnabled(kind) or not M.AutoSynthUnlocked(run) then return 0 end
    -- 只处理真实主线、前台试炼或已登记的后台试炼；模拟器快照不自动消耗。
    local bagKey = kind == "skill" and "bag" or "gemBag"
    if run[bagKey] == M.main[bagKey] then
        run = M.session.mode == "main" and M.session.run or M.BuildMainRun()
    elseif run.mode ~= "trial" or (run ~= M.session.run and run ~= M.session.backgroundTrialRun) then
        return 0
    end
    if run.autoSynthBusy then return 0 end
    run.autoSynthBusy = true
    local ok, consumed = pcall(function()
        if kind == "skill" then return M.autoSynthesize(run, rng or autoSynthRng) end
        local total = 0
        -- 品质按低到高排列，产物会在后续品质继续参与合成。
        for _, quality in ipairs(M.qList) do
            local rule = M.synthByFrom[quality.id]
            if rule then
                local changed, products = M.synthesizeGems(run, quality.id, rng or autoSynthRng)
                if changed then total = total + #products * rule.count end
            end
        end
        return total
    end)
    run.autoSynthBusy = nil
    if not ok then error(consumed, 0) end
    if consumed > 0 then run.autoSynthDirty = true end
    return consumed
end

-- ---------------------------------------------------------------------------
-- 数值格式化 / 境界
-- ---------------------------------------------------------------------------
function M.fmtNum(n)
    n = n or 0
    if n >= 1e8 then return M.TXT("number_yi_fmt", n / 1e8) end
    if n >= 1e4 then return M.TXT("number_wan_fmt", n / 1e4) end
    return string.format("%d", math.floor(n + 0.5))
end

function M.fmtPct(x)
    return M.TXT("number_pct_fmt", (x or 0) * 100)
end

function M.totalAttrs(run)
    local t = 0
    for _, a in ipairs(M.attrList) do t = t + (run.alloc[a.id] or 0) end
    return t + run.free
end

-- ---------------------------------------------------------------------------
-- 榜单（真实云排行榜：主线/极限各一张榜，统计标准一致）
--   均比最高层数；同层比战力 = 已投入属性点总和 × 10，每投入1点计10战力。
--   云端排序分保留旧编码；完整战力另存，读取同层候选后重新排序。
--   主线可复活 → 战力 = 当前主线构筑；极限死亡重置 → 战力 = 刷新纪录时保存的 bestPower
-- ---------------------------------------------------------------------------
--- 养成战力：只统计已投入的属性点，不含初始属性、未分配点、技能与宝石加成。
function M.combatPower(alloc)
    local points = 0
    for _, attr in ipairs(M.attrList) do
        points = points + ((alloc or {})[attr.id] or 0)
    end
    return math.floor(points * 10)
end

--- 极限通关/死亡共用的纪录结算：先落本地存档，再上传刷新后的成绩。
function M.RecordTrialProgress(run, layer, wave)
    if not run or run.mode ~= "trial" then return false end
    local record = M.trial
    local improved = layer > record.bestLayer or (layer == record.bestLayer and wave > record.bestWave)
    if improved then
        record.bestLayer, record.bestWave = layer, wave
        record.bestPower = M.combatPower(run.alloc)
    end
    record.bestKills = math.max(record.bestKills or 0, run.kills or 0)
    M.SaveTrial()
    if improved then M.UploadRank("trial") end
    return improved
end

--- 我的上榜成绩（按模式）。主线 = 最高层 + 当前主线构筑战力；
--- 极限 = 最高层 + 刷新纪录时保存的战力
local function rankRule(mode)
    if mode=="rift" then
        local season=require("hero_rift_config").season[1]
        return {cloudKey=season.cloudKey,powerKey=season.powerKey,scoreBase=1,powerCap=0,
            fetchLimit=M.cfg.rankRules.main.fetchLimit}
    end
    return assert(M.cfg.rankRules[mode], "未配置排行榜规则: " .. tostring(mode))
end
function M.myRankScore(mode)
    rankRule(mode)
    if mode=="rift" then
        local gear=M.main and M.main.heroResources and M.main.heroResources.gear
        return tonumber(gear and gear.rift and gear.rift.cleared) or 0,0
    end
    local layer, power
    if mode == "trial" then
        layer = (M.trial and M.trial.bestLayer) or 0
        power = (M.trial and M.trial.bestPower) or 0
    else
        layer = (M.main and M.main.bestLayer) or 0
        power = M.combatPower(M.main and M.main.alloc)
    end
    return layer, power
end

M.rankCounters = RankCounters

function M.RecordMainRankEvent(metric)
    local rule = RankCounters.metrics[metric]
    if not rule or not M.main or not M.session or M.session.mode ~= "main" then return false end
    M.main[rule.field] = math.max(0, math.floor(tonumber(M.main[rule.field]) or 0)) + 1
    return true
end

local counterUploads = {}
function M.UploadCounterRank(metric)
    if M.previewProfile then return end
    local rule = RankCounters.metrics[metric]
    if not rule or not clientCloud or not M.main then return end
    local target = math.max(0, math.floor(tonumber(M.main[rule.field]) or 0))
    local state = counterUploads[metric] or { sent = -1 }
    counterUploads[metric] = state
    if state.inflight then return end
    local pendingReset = M.main.rankCounterResetPending and M.main.rankCounterResetPending[metric] == true
    if pendingReset then
        state.inflight = true
        local called = pcall(function()
            clientCloud:SetInt(rule.cloudKey, 0, {
                ok = function()
                    state.inflight, state.sent = false, 0
                    if M.main and M.main.rankCounterResetPending then
                        M.main.rankCounterResetPending[metric] = false
                        M.SaveNow()
                        if (tonumber(M.main[rule.field]) or 0) > 0 then M.UploadCounterRank(metric) end
                    end
                end,
                error = function() state.inflight = false end,
                timeout = function() state.inflight = false end,
            })
        end)
        if not called then state.inflight = false end
        return
    end
    if not RankCounters.Unlocked(M.main.bestLayer) or target <= state.sent then return end
    state.inflight = true
    local function finish(success, score)
        state.inflight = false
        if M.main and M.main.rankCounterResetPending and M.main.rankCounterResetPending[metric] then
            M.UploadCounterRank(metric)
            return
        end
        if success then
            state.sent = math.max(state.sent, score or target)
            if M.main and (tonumber(M.main[rule.field]) or 0) > state.sent then M.UploadCounterRank(metric) end
        end
    end
    local ok = pcall(function()
        clientCloud:Get(rule.cloudKey, {
            ok = function(_, scores)
                if M.main and M.main.rankCounterResetPending and M.main.rankCounterResetPending[metric] then
                    finish(false); return
                end
                local remote = math.max(0, tonumber(scores and scores[rule.cloudKey]) or 0)
                if remote >= target then finish(true, remote); return end
                local called = pcall(function()
                    clientCloud:SetInt(rule.cloudKey, target, {
                        ok = function() finish(true, target) end,
                        error = function() finish(false) end,
                        timeout = function() finish(false) end,
                    })
                end)
                if not called then finish(false) end
            end,
            error = function() finish(false) end,
            timeout = function() finish(false) end,
        })
    end)
    if not ok then finish(false) end
end

function M.SyncPendingCounterResets()
    if not M.main or not M.main.rankCounterResetPending then return end
    for metric in pairs(RankCounters.metrics) do
        if M.main.rankCounterResetPending[metric] then M.UploadCounterRank(metric) end
    end
end

function M.FetchCounterRank(metric, cb)
    local rule = RankCounters.metrics[metric]
    if not rule or not clientCloud or not clientCloud.GetRankList then cb(nil); return end
    local ok = pcall(function()
        clientCloud:GetRankList(rule.cloudKey, 0, RankCounters.fetchLimit, {
            ok = function(rankList)
                local rows, ids, myRank = {}, {}, nil
                local myId = clientCloud.userId
                for i, item in ipairs(rankList or {}) do
                    local uid = item.userId or item.player
                    if uid == myId then myRank = i end
                    rows[#rows + 1] = { userId = uid, value = math.max(0, tonumber(item.iscore and item.iscore[rule.cloudKey]) or 0), self = uid == myId }
                    if uid then ids[#ids + 1] = uid end
                end
                if #ids == 0 or not GetUserNickname then cb(rows, myRank); return end
                local finished = false
                local function complete()
                    if finished then return end
                    finished = true; cb(rows, myRank)
                end
                local called = pcall(function()
                    GetUserNickname({ userIds = ids, onSuccess = function(names)
                        local byId = {}
                        for _, item in ipairs(names or {}) do byId[item.userId] = item.nickname end
                        for _, row in ipairs(rows) do row.name = byId[row.userId] end
                        complete()
                    end, onError = complete })
                end)
                if not called then complete() end
            end,
            error = function() cb(nil) end,
            timeout = function() cb(nil) end,
        })
    end)
    if not ok then cb(nil) end
end

local uploadedScore = {}
local rankPowerUploads = {}
-- 完整战力与层数一起保存，避免旧版本推进层数后误用上一层的战力。
local function uploadRankPower(mode, layer, power, rule)
    if not clientCloud.Set then return end
    local state = rankPowerUploads[mode] or {}
    rankPowerUploads[mode] = state
    state.pending = { layer = layer, power = power }
    local function send()
        if state.inFlight or not state.pending then return end
        local value = state.pending
        if state.sentLayer == value.layer and state.sentPower == value.power then
            state.pending = nil
            return
        end
        state.pending, state.inFlight = nil, true
        local ok = pcall(function()
            clientCloud:Set(rule.powerKey, value, {
                ok = function()
                    state.inFlight = false
                    state.sentLayer, state.sentPower = value.layer, value.power
                    send()
                end,
                error = function() state.inFlight = false end,
                timeout = function() state.inFlight = false end,
            })
        end)
        if not ok then state.inFlight = false end
    end
    send()
end
--- 上传/刷新我的云端分数（仅在超过已上传值时写入，避免重复请求）
function M.UploadRank(mode)
    if M.previewProfile then return end
    if not clientCloud then return end
    mode = mode or "main"
    local ok = pcall(function()
        local layer, power = M.myRankScore(mode)
        local rule = rankRule(mode)
        if mode~="rift" then uploadRankPower(mode, layer, power, rule)
        elseif layer==0 then return end
        local score = layer * rule.scoreBase + math.min(power, rule.powerCap)
        if uploadedScore[mode] ~= nil and score <= uploadedScore[mode] then return end
        clientCloud:SetInt(rule.cloudKey, score, {
            ok = function() uploadedScore[mode] = score end,
        })
    end)
    if not ok then print("[rank] 上传失败（云变量不可用）") end
end

--- 拉取真实榜单前 N 名。cb(rows, myRank)；rows: {name, layer, power, self}
--- 云不可用/未登录时回调 nil，由 UI 回退本地榜
function M.FetchRank(mode, n, cb)
    if mode=="rift" and M.previewProfile then cb(nil);return end
    if not clientCloud or not clientCloud.GetRankList then cb(nil) return end
    local rule = rankRule(mode)
    local key, limit = rule.cloudKey, math.max(1, math.floor(n or rule.fetchLimit))
    local rows, myId, boundaryLayer, finished = {}, clientCloud.userId, nil, false
    local function finish(result, rank)
        if finished then return end
        finished = true
        cb(result, rank)
    end
    local function complete()
        table.sort(rows, function(a, b)
            if a.layer ~= b.layer then return a.layer > b.layer end
            if a.power ~= b.power then return a.power > b.power end
            return a.oldRank < b.oldRank
        end)
        while #rows > limit do table.remove(rows) end
        local ids, myRank = {}, nil
        for i, row in ipairs(rows) do
            if row.self then myRank = i end
            if row.userId then ids[#ids + 1] = row.userId end
        end
        if #ids == 0 or not GetUserNickname then finish(rows, myRank); return end
        local ok = pcall(function()
            GetUserNickname({ userIds = ids, onSuccess = function(nicknames)
                local byId = {}
                for _, info in ipairs(nicknames or {}) do byId[info.userId] = info.nickname end
                for _, row in ipairs(rows) do
                    row.name = byId[row.userId] or M.TXT("player_fallback", tostring(row.userId))
                end
                finish(rows, myRank)
            end, onError = function() finish(rows, myRank) end })
        end)
        if not ok then finish(rows, myRank) end
    end
    local fetchPage
    fetchPage = function(offset)
        local ok = pcall(function()
            clientCloud:GetRankList(key, offset, rule.fetchLimit, {
                ok = function(rankList)
                    if finished then return end
                    if type(rankList) ~= "table" then finish(nil); return end
                    local reachedLower = false
                    for i, item in ipairs(rankList) do
                        local score = tonumber(item.iscore and item.iscore[key]) or 0
                        local layer = math.floor(score / rule.scoreBase)
                        if boundaryLayer and layer < boundaryLayer then reachedLower = true; break end
                        local uid = item.userId or item.player
                        local power = score % rule.scoreBase
                        local saved = item.score and item.score[rule.powerKey]
                        if type(saved) == "table" and tonumber(saved.layer) == layer
                            and tonumber(saved.power) and tonumber(saved.power) >= 0 then
                            power = math.floor(tonumber(saved.power))
                        end
                        local isSelf = myId ~= nil and uid == myId
                        if isSelf then
                            local ownLayer, ownPower = M.myRankScore(mode)
                            if ownLayer == layer then power = ownPower end
                        end
                        rows[#rows + 1] = { userId = uid, score = score, layer = layer,
                            power = power, self = isSelf, oldRank = offset + i }
                        if #rows == limit then boundaryLayer = layer end
                    end
                    if reachedLower or #rankList < rule.fetchLimit then complete()
                    else fetchPage(offset + #rankList) end
                end,
                error = function() finish(nil) end,
                timeout = function() finish(nil) end,
            }, rule.powerKey)
        end)
        if not ok then finish(nil) end
    end
    fetchPage(0)
end

-- ---------------------------------------------------------------------------
-- 本地榜（无云环境/预览回退：机器人 + 我的真实成绩，同规则排序）
-- ---------------------------------------------------------------------------
-- 真实榜不可用时的本地回退：机器人 + 我的成绩（按模式各一张榜）
-- 与榜单最终展示一致：层数降序 → 完整战力降序
function M.buildRank(mode)
    local rows = {}
    for _, b in ipairs(M.cfg.bots[mode] or {}) do
        rows[#rows + 1] = { name = b.name, avatar = b.avatar, layer = b.layer, power = b.power, self = false }
    end
    local myLayer, myPower = M.myRankScore(mode)
    rows[#rows + 1] = { name = M.TXT("me"), avatar = M.cfg.assets.rank_self_avatar, layer = myLayer, power = myPower, self = true }
    table.sort(rows, function(a, b)
        if a.layer ~= b.layer then return a.layer > b.layer end
        return (a.power or 0) > (b.power or 0)
    end)
    local myRank = 1
    for i, r in ipairs(rows) do if r.self then myRank = i break end end
    local top = {}
    local limit = assert(M.cfg.rankRules[mode], "未配置排行榜规则: " .. tostring(mode)).fetchLimit
    for i = 1, math.min(limit, #rows) do top[i] = rows[i] end
    return top, myRank, myLayer, myPower
end

return M
