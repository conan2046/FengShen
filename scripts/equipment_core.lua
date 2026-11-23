-- 即时制装备实例与纯规则。存档/战斗/UI 由调用方接入。
local function create(C, R)
assert(type(C) == 'table' and type(R) == 'table', '装备模块需要配置与规则')
local M = { config = C, rules = R }

local slotById, qualityById, affixById, runeById, gemById = {}, {}, {}, {}, {}
local socketMax = {}
local meta, enhance = {}, {}
for _, row in ipairs(C.meta) do meta[row.key] = row.value end
for _, row in ipairs(C.enhance) do enhance[row.key] = row.value end
for _, row in ipairs(C.slots) do slotById[row.id] = row end
for _, row in ipairs(C.quality) do qualityById[row.id] = row end
for _, row in ipairs(C.affixes) do affixById[row.id] = row end
for _, row in ipairs(C.runes) do runeById[row.id] = row end
for _, row in ipairs(C.gems) do gemById[row.id] = row end
for _, row in ipairs(C.socketRules) do
    socketMax[row.equipmentKind] = math.max(socketMax[row.equipmentKind] or 0,row.socketCount)
end

local function copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = copy(item) end
    return out
end
M.Copy = copy

local function whole(n, fallback)
    if type(n) ~= 'number' or n ~= n or n < 0 or n == math.huge or n ~= math.floor(n) then return fallback end
    return n
end
local function denseArray(value)
    if type(value) ~= 'table' then return false end
    local count = 0
    for key in pairs(value) do
        if type(key) ~= 'number' or key < 1 or key ~= math.floor(key) then return false end
        count = count + 1
    end
    return count == #value
end

-- 无旧字段是合法旧档；未知版本或损坏字段必须由调用者拒绝写入，不能静默重置。
function M.NewState(saved)
    if saved == nil then
        return {version=1, nextId=1, realm=1, exp=0, quality=1, meditationSec=0,
            items={}, equipped={}, materials={quality=0, enhance=0}, gems={}, runes={}}
    end
    if type(saved) ~= 'table' or saved.version ~= 1 or not denseArray(saved.items)
        or type(saved.equipped) ~= 'table' or type(saved.materials) ~= 'table'
        or type(saved.gems) ~= 'table' or type(saved.runes) ~= 'table' then
        return nil, '装备存档格式不受支持'
    end
    local s = copy(saved)
    s.realm = whole(s.realm, 0); s.quality = whole(s.quality, 0)
    s.nextId = whole(s.nextId, 0); s.exp = whole(s.exp, -1)
    s.meditationSec = whole(s.meditationSec, -1)
    if s.realm < 1 or s.realm > #C.growth or s.quality < 1 or not qualityById[s.quality] or s.nextId < 1
        or s.exp < 0 or s.meditationSec < 0 then
        return nil, '装备存档成长数据无效'
    end
    local ids = {}
    local maxId = 0
    for _, item in ipairs(s.items) do
        if type(item) ~= 'table' or type(item.id) ~= 'string' or ids[item.id]
            or not slotById[item.slot] or not qualityById[item.quality]
            or not C.growth[item.realm] or type(item.base) ~= 'table'
            or type(item.budget) ~= 'table' or not denseArray(item.affixes) or not denseArray(item.sockets)
            or #item.sockets > R.maxSockets or (item.kind ~= R.runeBaseKind and item.kind ~= R.affixKind)
            or whole(item.enhancement, -1) < 0 or whole(item.enhancement, -1) > R.enhanceMaxLevel then
            return nil, '装备实例数据无效'
        end
        local numericId = tonumber(string.match(item.id, '^eq(%d+)$'))
        if not numericId then return nil, '装备 ID 无效' end
        maxId = math.max(maxId, numericId)
        for _, attr in ipairs({'hp','atk','def'}) do
            if whole(item.base[attr], -1) < 0 or whole(item.budget[attr], -1) < 0 then
                return nil, '装备属性数据无效'
            end
        end
        local seenAffix, ordinaryCount, specialCount = {}, 0, 0
        for _, instance in ipairs(item.affixes) do
            local def = type(instance) == 'table' and affixById[instance.id]
            if not def or seenAffix[instance.id] or (def.slot ~= '*' and def.slot ~= item.slot)
                or whole(instance.value, -1) < 0 then
                return nil, '装备词条数据无效'
            end
            seenAffix[instance.id]=true
            if def.kind=='ordinary' then ordinaryCount=ordinaryCount+1
            elseif def.kind=='special' then specialCount=specialCount+1
            else return nil, '装备词条类型无效' end
        end
        if ordinaryCount>qualityById[item.quality].affixCount or specialCount>1
            or (item.kind==R.runeBaseKind and #item.affixes>0) then return nil, '装备词条数量无效' end
        local lockedSeen = false
        for _, socket in ipairs(item.sockets) do
            if type(socket) ~= 'table' or (socket.state ~= 'empty' and socket.state ~= 'locked'
                and not (socket.state == 'gem' and gemById[socket.id])
                and not (socket.state == 'rune' and runeById[socket.id])) then
                return nil, '装备孔位数据无效'
            end
            if socket.state == 'locked' then lockedSeen = true
            elseif lockedSeen then return nil, '装备孔位顺序无效' end
            if (socket.state == 'locked' or socket.state == 'empty') and socket.id ~= nil then
                return nil, '装备空孔数据无效'
            end
        end
        local eligible = item.kind == R.runeBaseKind or item.quality >= R.socketsMinQuality
        local max = eligible and (socketMax[item.kind] or 0) or 0
        if #item.sockets > max then return nil, '装备孔位数量无效' end
        if item.socketLayoutVersion == nil then
            -- V1 早期实例只保存已开启孔；补齐锁孔不改变已镶嵌物的顺序。
            while #item.sockets < max do item.sockets[#item.sockets+1] = {state='locked'} end
            item.socketLayoutVersion = 1
        elseif item.socketLayoutVersion ~= 1 then return nil, '装备孔位版本不受支持'
        elseif #item.sockets ~= max then return nil, '装备孔位数量无效' end
        ids[item.id] = item
    end
    if s.nextId <= maxId then return nil, '装备 ID 序列无效' end
    for slot, id in pairs(s.equipped) do
        if not slotById[slot] or not ids[id] or ids[id].slot ~= slot then
            return nil, '装备穿戴数据无效'
        end
    end
    for _, key in ipairs({'quality','enhance'}) do
        if whole(s.materials[key], -1) < 0 then return nil, '装备材料数据无效' end
    end
    for _, inventory in ipairs({s.gems, s.runes}) do
        for id, count in pairs(inventory) do
            if whole(count, -1) < 0 or not (inventory == s.gems and gemById[id] or inventory == s.runes and runeById[id]) then
                return nil, '镶嵌材料数据无效: '..tostring(id)
            end
        end
    end
    return s
end

function M.Find(state, id)
    for index, item in ipairs(state.items) do if item.id == id then return item, index end end
end

function M.LevelForLayer(layer)
    local anchors=C.anchors
    local floor=math.max(1,math.floor(tonumber(layer) or 1))
    if floor<=anchors[1].layer then return anchors[1].level end
    for index=2,#anchors do
        local previous,next_=anchors[index-1],anchors[index]
        if floor<=next_.layer then
            local progress=(floor-previous.layer)/(next_.layer-previous.layer)
            return math.floor(previous.level+(next_.level-previous.level)*progress+0.5)
        end
    end
    return anchors[#anchors].level
end

local function choose(rows, rng, weight)
    local total = 0
    for _, row in ipairs(rows) do total = total + weight(row) end
    if total <= 0 then return nil end
    local roll = math.min(total - 1, math.floor(rng:float() * total))
    for _, row in ipairs(rows) do
        roll = roll - weight(row)
        if roll < 0 then return row end
    end
end
local function chance(rng, bp)
    local roll = rng:float()
    return bp >= 10000 or (bp > 0 and roll * 10000 < bp)
end
local function index(rng, count) return math.min(count, math.floor(rng:float() * count) + 1) end
local function round(v) return math.floor(v + 0.5) end

function M.Generate(state, rng, source)
    if #state.items >= R.bagCapacity then return nil, '装备背包已满' end
    local qualityRow = C.dropQuality[state.quality]
    local qualityRoll = math.min(9999, math.floor(rng:float() * 10000))
    local quality = 1
    for q = 1, state.quality do
        qualityRoll = qualityRoll - qualityRow['q'..q]
        if qualityRoll < 0 then quality = q; break end
    end
    local slot = C.slots[index(rng, #C.slots)]
    local q = qualityById[quality]
    local runeBase = quality == R.runeBaseQuality and chance(rng, enhance.runeBaseChanceBp)
    local growth = C.growth[state.realm]
    local roll = R.rollMinBp + math.floor(rng:float() * (R.rollMaxBp - R.rollMinBp + 1))
    local budgets = {
        hp = (growth.hpTarget - C.growth[1].hpTarget + C.growth[1].hpTarget * R.minimumGrowthBp / 10000) * R.growthEquipmentShareBp / 10000 * slot.hpWeightBp / 10000,
        atk = (growth.atkTarget - C.growth[1].atkTarget + C.growth[1].atkTarget * R.minimumGrowthBp / 10000) * R.growthEquipmentShareBp / 10000 * slot.atkWeightBp / 10000,
        def = (growth.defTarget - C.growth[1].defTarget + C.growth[1].defTarget * R.minimumGrowthBp / 10000) * R.growthEquipmentShareBp / 10000 * slot.hpWeightBp / 10000,
    }
    local factor = q.baseBp / 10000 * roll / 10000 * (runeBase and enhance.runeBaseFactorBp / 10000 or 1)
    local item = {id='eq'..state.nextId, slot=slot.id, realm=state.realm, quality=quality,
        kind=runeBase and R.runeBaseKind or R.affixKind, rollBp=roll,
        base={}, budget={}, affixes={}, sockets={}, socketLayoutVersion=1,
        enhancement=0, locked=false, source=source or 'monster'}
    for key, value in pairs(budgets) do
        item.budget[key] = round(value)
        item.base[key] = round(value * meta.baseShareBp / 10000 * factor)
    end
    if not runeBase then
        local pool = {}
        for _, affix in ipairs(C.affixes) do
            local budgetAttr = ({hpBudget='hp', atkBudget='atk', defBudget='def'})[affix.effect]
            if affix.kind == 'ordinary' and (affix.slot == '*' or affix.slot == slot.id)
                and R.enabledAffixEffects[affix.effect] and (not budgetAttr or budgets[budgetAttr] > 0) then
                pool[#pool+1] = affix
            end
        end
        for _ = 1, math.min(q.affixCount, #pool) do
            local affix = choose(pool,rng,function(row) return R.affixWeights[row.id] or R.defaultAffixWeight end)
            if not affix then break end
            for i, row in ipairs(pool) do if row == affix then table.remove(pool,i); break end end
            item.affixes[#item.affixes+1] = {id=affix.id, value=affix.value}
        end
        if chance(rng, q.specialChanceBp) then
            local specials = {}
            for _, affix in ipairs(C.affixes) do
                if affix.kind == 'special' and affix.slot == slot.id
                    and R.enabledAffixEffects[affix.effect] then specials[#specials+1] = affix end
            end
            if #specials > 0 then
                local affix = choose(specials,rng,function(row) return R.affixWeights[row.id] or R.defaultAffixWeight end)
                if affix then item.affixes[#item.affixes+1] = {id=affix.id, value=affix.value} end
            end
        end
    end
    if quality >= R.socketsMinQuality or runeBase then
        local rows = {}
        for _, rule in ipairs(C.socketRules) do if rule.equipmentKind == item.kind then rows[#rows+1] = rule end end
        local rule = choose(rows, rng, function(row) return row.weightBp end)
        for _ = 1, rule and rule.socketCount or 0 do item.sockets[#item.sockets+1] = {state='empty'} end
        while #item.sockets < (socketMax[item.kind] or 0) do item.sockets[#item.sockets+1] = {state='locked'} end
    end
    state.nextId = state.nextId + 1
    state.items[#state.items+1] = item
    return item
end

function M.Runeword(item)
    for _, word in ipairs(C.runewords) do
        local seq = {}; for id in string.gmatch(word.sequence, '[^,]+') do seq[#seq+1] = id end
        if item.kind == R.runeBaseKind and word.slot == item.slot and #item.sockets == #seq then
            local match = true
            for i, id in ipairs(seq) do
                local socket = item.sockets[i]
                if socket.state ~= 'rune' or socket.id ~= id then match = false; break end
            end
            if match then return word end
        end
    end
end

function M.Equip(state, id)
    local item = M.Find(state, id)
    if not item then return false, '装备不存在' end
    if item.realm > state.realm then return false, '境界不足' end
    state.equipped[item.slot] = id
    return true
end
function M.Unequip(state, slot)
    if not state.equipped[slot] then return false, '该部位没有装备' end
    state.equipped[slot] = nil; return true
end
function M.ToggleLock(state, id)
    local item = M.Find(state, id)
    if not item then return false, '装备不存在' end
    item.locked = not item.locked
    return true, item.locked and '已锁定' or '已解锁'
end
function M.Dismantle(state, id)
    local item, position = M.Find(state, id)
    if not item then return false, '装备不存在' end
    if item.locked then return false, '锁定装备不能分解' end
    if state.equipped[item.slot] == id then return false, '请先卸下装备' end
    for _, socket in ipairs(item.sockets) do
        if socket.state == 'gem' or socket.state == 'rune' then return false, '请先拆下镶嵌物' end
    end
    table.remove(state.items, position)
    state.materials.enhance = state.materials.enhance + R.dismantleEnhanceStones
    return true, '分解完成'
end
function M.Enhance(state, id, rng)
    local item = M.Find(state, id)
    if not item then return false, '装备不存在' end
    local level = whole(item.enhancement, 0)
    if level >= R.enhanceMaxLevel then return false, '已达到强化上限' end
    local cost = R.enhanceCostBase + level * R.enhanceCostStep
    if state.materials.enhance < cost then return false, '强化石不足，需要 '..cost end
    state.materials.enhance = state.materials.enhance - cost
    if chance(rng, R.enhanceSuccessBp) then item.enhancement = level + 1; return true, '强化成功' end
    return true, '强化失败'
end
function M.InheritCost(item)
    return (item.enhancement or 0)*R.inheritCostPerLevel
end
function M.InheritAndEquip(state, sourceId, targetId)
    if R.inheritEnabled ~= 1 then return false, '强化继承未开放' end
    local source, target = M.Find(state,sourceId), M.Find(state,targetId)
    if not source or not target or sourceId==targetId or source.slot~=target.slot
        or state.equipped[source.slot]~=sourceId then return false, '需选择同部位已穿戴装备' end
    if source.locked then return false, '请先解锁原装备' end
    if target.realm>state.realm then return false, '境界不足' end
    if (source.enhancement or 0)<=0 then return false, '原装备没有强化等级' end
    if (target.enhancement or 0)>0 then return false, '目标装备已有强化等级' end
    local cost=M.InheritCost(source)
    if state.materials.enhance<cost then return false, '强化石不足，需要 '..cost end
    state.materials.enhance=state.materials.enhance-cost
    target.enhancement,source.enhancement=source.enhancement,0
    state.equipped[target.slot]=target.id
    return true,'强化已继承并穿戴'
end
function M.Insert(state, id, position, kind, material)
    local item = M.Find(state, id)
    local socket = item and item.sockets[position]
    local definitions = kind == 'gem' and gemById or kind == 'rune' and runeById
    local bag = kind == 'gem' and state.gems or kind == 'rune' and state.runes
    if not socket or not definitions or not definitions[material] then return false, '孔位或材料无效' end
    if socket.state == 'locked' then return false, '请先解锁孔位' end
    if socket.state ~= 'empty' then return false, '请先拆下镶嵌物' end
    if (bag[material] or 0) < 1 then return false, '材料不足' end
    bag[material] = bag[material] - 1
    socket.state, socket.id = kind, material
    return true
end
function M.SocketUnlockCost(position)
    return R.socketUnlockCostBase + math.max(0,position-1) * R.socketUnlockCostStep
end
function M.UnlockSocket(state, id, position)
    local item = M.Find(state,id)
    local socket = item and item.sockets[position]
    if not socket or socket.state ~= 'locked' then return false, '孔位无需解锁' end
    if position > 1 and item.sockets[position-1].state == 'locked' then return false, '请按顺序解锁孔位' end
    local cost = M.SocketUnlockCost(position)
    if state.materials.enhance < cost then return false, '强化石不足，需要 '..cost end
    state.materials.enhance = state.materials.enhance - cost
    socket.state = 'empty'
    return true, '孔位解锁成功'
end
function M.Remove(state, id, position)
    local item = M.Find(state, id); local socket = item and item.sockets[position]
    if not socket or (socket.state ~= 'gem' and socket.state ~= 'rune') then return false, '孔位为空' end
    local bag = socket.state == 'gem' and state.gems or state.runes
    bag[socket.id] = (bag[socket.id] or 0) + 1
    socket.state, socket.id = 'empty', nil
    return true
end

function M.ExpRequired(state) return R.realmExpBase + (state.realm - 1) * R.realmExpPerLevel end
function M.Breakthrough(state, rng)
    if state.realm >= #C.growth then return false, '已达最高境界' end
    local cost = M.ExpRequired(state)
    if state.exp < cost then return false, '修为不足' end
    if state.realm % 10 == 0 and not chance(rng, R.majorBreakChanceBp) then
        state.exp = math.floor(state.exp * R.majorBreakFailKeepBp / 10000)
        return true, '渡劫失败，保留部分修为'
    end
    state.exp = state.exp - cost; state.realm = state.realm + 1
    return true, '突破成功'
end
function M.UpgradeQuality(state)
    local cost = R.qualityUpgradeCost[state.quality]
    if not cost or not qualityById[state.quality+1] then return false, '品质已全部解锁' end
    if state.materials.quality < cost then return false, '品质石不足，需要 '..cost end
    state.materials.quality = state.materials.quality - cost
    state.quality = state.quality + 1; return true, '品质解锁成功'
end
function M.ToggleMeditation(state)
    state.meditating = not state.meditating
    return true, state.meditating and '开始打坐' or '停止打坐'
end
function M.MeditationReward(state)
    if not state.meditating then return false, '当前未打坐' end
    state.exp = state.exp + R.meditationExp
    return true
end

-- 回传平坦属性与特殊效果；强化只作用于实例的基础属性。
function M.Stats(state)
    local result = {hp=0, atk=0, def=0, crit=0, spd=0, acc=0, lifesteal=0}
    local effectAttr = R.effectAttributes
    local growth = C.growth[state.realm]
    for attr, target in pairs({hp='hpTarget', atk='atkTarget', def='defTarget'}) do
        result[attr] = round((growth[target] - C.growth[1][target]) * R.growthRealmShareBp / 10000)
    end
    local function apply(item, effect, value, unit)
        local attr = effectAttr[effect]
        if not attr then return end
        local amount = value
        if unit == 'bp' and (attr == 'hp' or attr == 'atk' or attr == 'def') then
            amount = (item.budget[attr] or 0) * value / 10000
        end
        result[attr] = (result[attr] or 0) + amount
    end
    for _, id in pairs(state.equipped) do
        local item = M.Find(state, id)
        if item then
            for _, attr in ipairs({'hp','atk','def'}) do
                local base = item.base[attr] or 0
                local bonus = round(base * enhance.baseBonusAtReferenceBp / 10000 * (item.enhancement or 0) / enhance.referenceLevel)
                result[attr] = result[attr] + base + bonus
            end
            for _, instance in ipairs(item.affixes) do
                local def = affixById[instance.id]
                if def and R.enabledAffixEffects[def.effect] then apply(item, def.effect, instance.value, def.unit) end
            end
            for _, socket in ipairs(item.sockets) do
                if socket.state == 'rune' then
                    local def = runeById[socket.id]
                    if def then apply(item, def.effect, def.value, def.unit) end
                elseif socket.state == 'gem' then
                    local def = gemById[socket.id]
                    if def then apply(item, def.effect, meta.socketShareBp * def.socketBudgetBp / 10000, 'bp') end
                end
            end
            local word = M.Runeword(item)
            if word and R.enabledAffixEffects[word.effect] then apply(item, word.effect, word.value, word.unit) end
        end
    end
    for key, value in pairs(result) do result[key] = round(value) end
    return result
end

-- 特殊效果独立于面板属性，万分比相加；技能等级按技能族累计。
function M.Effects(state)
    local effects = {skillLevels={}}
    local function apply(effect, value, slot)
        if effect == 'slotSkillLevel' then
            local skill = slotById[slot].skillLevel
            effects.skillLevels[skill] = (effects.skillLevels[skill] or 0) + value
        elseif effect == 'healSkillLevel' then
            effects.skillLevels.heal = (effects.skillLevels.heal or 0) + value
        elseif R.combatEffects[effect] then
            effects[effect] = (effects[effect] or 0) + value
        end
    end
    for _, id in pairs(state.equipped) do
        local item = M.Find(state,id)
        if item then
            for _, affix in ipairs(item.affixes) do
                local def = affixById[affix.id]
                if def and R.enabledAffixEffects[def.effect] then apply(def.effect,affix.value,item.slot) end
            end
            local word = M.Runeword(item)
            if word then
                apply(word.effect,word.value,item.slot)
                if word.skill ~= 'none' and word.skillLevel > 0 then
                    effects.skillLevels[word.skill] = (effects.skillLevels[word.skill] or 0) + word.skillLevel
                end
            end
        end
    end
    return effects
end

function M.Kill(state, tier, rng)
    local kind = tier == 'boss' and 'boss' or (tier == 'elite' or tier == 'strong') and 'elite' or 'normal'
    local drop
    for _, row in ipairs(C.drops) do if row.enemy == kind then drop = row; break end end
    local result = {exp=R.realmKillExp[kind]}
    state.exp = state.exp + result.exp
    if chance(rng, R.qualityStoneDropBp[kind]) then state.materials.quality = state.materials.quality + 1 end
    if chance(rng, R.enhanceStoneDropBp[kind]) then state.materials.enhance = state.materials.enhance + 1 end
    if chance(rng, R.gemDropBp[kind]) then
        local gem = choose(C.gems,rng,function(row) return R.gemWeights[row.id] or R.defaultGemWeight end)
        if gem then state.gems[gem.id] = (state.gems[gem.id] or 0) + 1 end
    end
    if drop and chance(rng, drop.runeChanceBp) then
        for _ = 1, drop.runeCount do
            local rune = choose(C.runes,rng,function(row) return R.runeWeights[row.id] or R.defaultRuneWeight end)
            if rune then state.runes[rune.id] = (state.runes[rune.id] or 0) + 1 end
        end
    end
    if drop and chance(rng, drop.equipmentChanceBp) then
        result.items = {}
        for _ = 1, drop.equipmentCount do
            local item, err = M.Generate(state, rng, kind)
            if item then result.items[#result.items+1] = item else result.error = err end
        end
    end
    return result
end

return M
end

-- 核心不依赖项目配置、存档、UI 或引擎，由宿主注入配置与随机数。
return {Create=create}
