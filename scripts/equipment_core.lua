-- 即时制装备实例与纯规则。存档/战斗/UI 由调用方接入。
local function create(C, R)
assert(type(C) == 'table' and type(R) == 'table', '装备模块需要配置与规则')
local M = { config = C, rules = R }
local Enhancement = require('equipment_enhancement')
local balance = R.attributeBalance

local slotById, qualityById, affixById, runeById, gemById = {}, {}, {}, {}, {}
local realmById = {}
M.realms = {}
for _, row in ipairs(C.growth) do
    if not realmById[row.realm] then
        local realm = {id=row.realm, name=(row.realmName:gsub('一阶$', ''))}
        realmById[row.realm] = realm
        M.realms[#M.realms+1] = realm
    end
end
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
local primaryKeys={'hp','atk','def'}
local growthKey={hp='hpTarget',atk='atkTarget',def='defTarget'}
local maxQuality=C.quality[#C.quality]
local primaryAffixRates={}
for _,row in ipairs(C.affixes) do
    local attr=R.effectAttributes[row.effect]
    if growthKey[attr] and row.kind=='ordinary' and row.unit=='bp' then primaryAffixRates[attr]=row.value end
end

local function round(v) return math.floor(v+0.5) end
local function gemInfo(id)
    if balance then return balance.Gem(id) end
    return gemById[id]
end
M.GemInfo=gemInfo

local function progression(attr, level)
    local key=growthKey[attr]
    local first,last=C.growth[1][key],C.growth[#C.growth][key]
    return (C.growth[level][key]-first)/math.max(1,last-first)
end

local function updateBalanceBase(item)
    if not balance then return end
    local slot,quality=slotById[item.slot],qualityById[item.quality]
    local rollRatio=(item.rollBp or 10000)/R.rollMaxBp
    local qualityRatio=quality.baseBp/maxQuality.baseBp
    local ratings=balance.SpecialBase(item.slot,item.realm,#C.growth,qualityRatio,rollRatio)
    for attr,value in pairs(ratings) do item.base[attr]=value end
    for _,attr in ipairs(primaryKeys) do
        local spec=balance.primary[attr]
        local weight=(slot[attr..'WeightBp'] or 0)/10000
        local early=C.growth[1][growthKey[attr]]*R.minimumGrowthBp/10000*R.growthEquipmentShareBp/10000*weight
        local roll=(item.rollBp or 10000)/10000
        local white=weight>0 and math.max(1,round(early*meta.baseShareBp*meta.whiteBaseBp/100000000*roll)) or 0
        local minimum=round(white*meta.baseScale*quality.baseBp/10000)
        local p=progression(attr,item.realm)
        local terminal=spec.base*weight*qualityRatio*rollRatio
        item.base[attr]=round(minimum+(terminal-minimum)*p)
        local affixProgress=p+(1-p)*C.growth[1][growthKey[attr]]/C.growth[#C.growth][growthKey[attr]]
        local affixRate=primaryAffixRates[attr] or 0
        item.budget[attr]=affixRate>0 and round(spec.affix*weight*affixProgress*10000/affixRate) or 0
    end
    item.baseVersion=3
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
-- 镶嵌时 ID 编码当前等级。空孔单独记录等级，以便换入其他种类时继承。
local function validEmptyGemLevel(socket)
    return socket.level==nil or (balance and socket.state=='empty'
        and whole(socket.level,0)>=1 and socket.level<=balance.maxGemLevel)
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

local function defaultAutoDelegate()
    return {enabled=false, qualities={}, minimumRealm=0}
end

local function validAutoDelegate(rule)
    if type(rule) ~= 'table' or type(rule.enabled) ~= 'boolean' or not denseArray(rule.qualities)
        or (rule.minimumRealm ~= 0 and not realmById[rule.minimumRealm]) then return false end
    local seen = {}
    for _, id in ipairs(rule.qualities) do
        if not qualityById[id] or seen[id] then return false end
        seen[id] = true
    end
    return not rule.enabled or rule.minimumRealm ~= 0 or #rule.qualities > 0
end

-- 无旧字段是合法旧档；未知版本或损坏字段必须由调用者拒绝写入，不能静默重置。
function M.NewState(saved)
    if saved == nil then
        return {version=1, enhancementCostVersion=2, nextId=1, realm=1, exp=0, quality=1, meditationSec=0,
            items={}, equipped={}, slotGrowth={}, materials={quality=0, enhance=0, gemEssence=0}, gems={}, runes={},
            autoDelegate=defaultAutoDelegate()}
    end
    if type(saved) ~= 'table' or saved.version ~= 1 or not denseArray(saved.items)
        or type(saved.equipped) ~= 'table' or type(saved.materials) ~= 'table'
        or type(saved.gems) ~= 'table' or type(saved.runes) ~= 'table' then
        return nil, '装备存档格式不受支持'
    end
    local s = copy(saved)
    if s.autoDelegate == nil then s.autoDelegate = defaultAutoDelegate() end
    if not validAutoDelegate(s.autoDelegate) then return nil, '装备自动委托存档无效' end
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
        if balance and item.rollBp~=nil
            and (whole(item.rollBp,-1)<R.rollMinBp or item.rollBp>R.rollMaxBp) then
            return nil,'装备基础卷值无效'
        end
        for _, attr in ipairs({'hp','atk','def'}) do
            if whole(item.base[attr], -1) < 0 or whole(item.budget[attr], -1) < 0 then
                return nil, '装备属性数据无效'
            end
        end
        if balance and item.baseVersion==3 then
            for attr in pairs(balance.ratings) do
                if whole(item.base[attr],-1)<0 then return nil,'装备专项属性数据无效' end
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
            if type(socket) ~= 'table' or not validEmptyGemLevel(socket) or (socket.state ~= 'empty' and socket.state ~= 'locked'
                and not (socket.state == 'gem' and gemInfo(socket.id))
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
        if item.socketLayoutVersion ~= 2 and #item.sockets > max then return nil, '装备孔位数量无效' end
        if item.socketLayoutVersion == nil then
            -- V1 早期实例只保存已开启孔；补齐锁孔不改变已镶嵌物的顺序。
            local legacyMax = item.kind == R.runeBaseKind and math.min(max,3) or (max>3 and 2 or max)
            while #item.sockets < legacyMax do item.sockets[#item.sockets+1] = {state='locked'} end
            item.socketLayoutVersion = 1
        elseif item.socketLayoutVersion == 1 then
            -- 已有实例保留原孔数，避免第四孔影响三孔符文之语。
            local legacyMax = item.kind == R.runeBaseKind and math.min(max,3) or (max>3 and 2 or max)
            if #item.sockets ~= legacyMax and eligible then return nil, '装备孔位数量无效' end
        elseif item.socketLayoutVersion ~= 2 then return nil, '装备孔位版本不受支持' end
        ids[item.id] = item
    end
    if s.nextId <= maxId then return nil, '装备 ID 序列无效' end
    for slot, id in pairs(s.equipped) do
        if not slotById[slot] or not ids[id] or ids[id].slot ~= slot then
            return nil, '装备穿戴数据无效'
        end
    end
    if s.materials.gemEssence==nil then s.materials.gemEssence=0 end
    for _, key in ipairs({'quality','enhance','gemEssence'}) do
        if whole(s.materials[key], -1) < 0 then return nil, '装备材料数据无效' end
    end
    for _, inventory in ipairs({s.gems, s.runes}) do
        for id, count in pairs(inventory) do
            if whole(count, -1) < 0 or not (inventory == s.gems and gemInfo(id) or inventory == s.runes and runeById[id]) then
                return nil, '镶嵌材料数据无效: '..tostring(id)
            end
        end
    end
    -- V1 旧档：每部位保留最高强化，其余按原强化消耗退石；未穿戴装备的镶嵌物退回背包。
    if s.slotGrowth == nil then
        s.slotGrowth={}
        local best,layouts,refund={},{},0
        for _,item in ipairs(s.items) do
            local layout=layouts[item.slot] or {count=0,unlocked=0}
            layout.count=math.max(layout.count,#item.sockets)
            for pos,socket in ipairs(item.sockets) do
                if socket.state~='locked' then layout.unlocked=math.max(layout.unlocked,pos) end
            end
            layouts[item.slot]=layout
            local level=item.enhancement or 0
            local prior=best[item.slot] or 0
            local returned=math.min(prior,level)
            refund=refund+returned*R.enhanceCostBase+R.enhanceCostStep*returned*(returned-1)/2
            best[item.slot]=math.max(prior,level)
            if s.equipped[item.slot]~=item.id then
                for _,socket in ipairs(item.sockets) do
                    if socket.state=='gem' or socket.state=='rune' then
                        local bag=socket.state=='gem' and s.gems or s.runes
                        bag[socket.id]=(bag[socket.id] or 0)+1
                        socket.state='empty';socket.id=nil
                    end
                end
                item.enhancement=0
            end
        end
        s.materials.enhance=s.materials.enhance+refund
        for slot,level in pairs(best) do
            local equippedId=s.equipped[slot]
            local item=equippedId and ids[equippedId]
            if not item then
                for _,candidate in ipairs(s.items) do if candidate.slot==slot then item=candidate;break end end
            end
            if item then
                local sockets=copy(item.sockets)
                local layout=layouts[slot]
                while #sockets<layout.count do sockets[#sockets+1]={state='locked'} end
                for pos=1,layout.unlocked do
                    if sockets[pos].state=='locked' then sockets[pos].state='empty' end
                end
                s.slotGrowth[slot]={enhancement=level,sockets=sockets}
            end
        end
    end
    if type(s.slotGrowth) ~= 'table' then return nil, '装备栏养成数据无效' end
    for slot, growth in pairs(s.slotGrowth) do
        if not slotById[slot] or type(growth) ~= 'table' or whole(growth.enhancement,-1)<0
            or growth.enhancement>R.enhanceMaxLevel or not denseArray(growth.sockets)
            or #growth.sockets>R.maxSockets then return nil, '装备栏养成数据无效' end
        local locked=false
        for _,socket in ipairs(growth.sockets) do
            if type(socket)~='table' or not validEmptyGemLevel(socket) or (socket.state~='empty' and socket.state~='locked'
                and not (socket.state=='gem' and gemInfo(socket.id))
                and not (socket.state=='rune' and runeById[socket.id])) then return nil,'装备栏孔位数据无效' end
            if socket.state=='locked' then locked=true elseif locked then return nil,'装备栏孔位顺序无效' end
            if (socket.state=='empty' or socket.state=='locked') and socket.id~=nil then return nil,'装备栏空孔数据无效' end
        end
    end
    -- 兼容过渡版本暂存的旧养成，按相同规则合并，不重复发放镶嵌物。
    for _,item in ipairs(s.items) do
        local legacy=item.legacyGrowth
        if legacy then
            if type(legacy)~='table' or whole(legacy.enhancement,-1)<0
                or legacy.enhancement>R.enhanceMaxLevel or not denseArray(legacy.sockets)
                or #legacy.sockets>R.maxSockets then return nil,'旧装备养成数据无效' end
            for _,socket in ipairs(legacy.sockets) do
                if type(socket)~='table' or not validEmptyGemLevel(socket) or (socket.state~='empty' and socket.state~='locked'
                    and not (socket.state=='gem' and gemInfo(socket.id))
                    and not (socket.state=='rune' and runeById[socket.id])) then return nil,'旧装备镶嵌数据无效' end
            end
            local growth=s.slotGrowth[item.slot]
            if not growth then growth={enhancement=0,sockets={}};s.slotGrowth[item.slot]=growth end
            local returned=math.min(growth.enhancement,legacy.enhancement)
            s.materials.enhance=s.materials.enhance+returned*R.enhanceCostBase
                +R.enhanceCostStep*returned*(returned-1)/2
            growth.enhancement=math.max(growth.enhancement,legacy.enhancement)
            for _,socket in ipairs(legacy.sockets) do
                if socket.state=='gem' or socket.state=='rune' then
                    local bag=socket.state=='gem' and s.gems or s.runes
                    bag[socket.id]=(bag[socket.id] or 0)+1
                end
            end
            item.legacyGrowth=nil
        end
    end
    if balance then
        local function normalizeSockets(sockets)
            local best={}
            for _,socket in ipairs(sockets) do
                if socket.state=='rune' then
                    s.runes[socket.id]=(s.runes[socket.id] or 0)+1
                    socket.state='empty';socket.id=nil
                elseif socket.state=='gem' then
                    local gem=assert(gemInfo(socket.id))
                    socket.id=gem.id
                    local prior=best[gem.kind]
                    if prior and prior.level>=gem.level then
                        s.gems[gem.id]=(s.gems[gem.id] or 0)+1
                        socket.state='empty';socket.id=nil
                    else
                        if prior then
                            local priorSocket=prior.socket
                            s.gems[priorSocket.id]=(s.gems[priorSocket.id] or 0)+1
                            priorSocket.state='empty';priorSocket.id=nil
                        end
                        best[gem.kind]={socket=socket,level=gem.level}
                    end
                end
            end
        end
        for _,growth in pairs(s.slotGrowth) do normalizeSockets(growth.sockets) end
        for _,item in ipairs(s.items) do
            if item.baseVersion~=3 then updateBalanceBase(item) end
            if s.equipped[item.slot]~=item.id or not s.slotGrowth[item.slot] then normalizeSockets(item.sockets) end
        end
        -- 旧背包里的高等级宝石合并为同种材料，退回已用于升级的精华。
        local merged={}
        local legacyUpgradeCost=balance.legacyBagGemUpgradeEssence or balance.gemUpgradeEssence
        for id,count in pairs(s.gems) do
            local gem=assert(gemInfo(id))
            merged[gem.kind]=(merged[gem.kind] or 0)+count
            s.materials.gemEssence=s.materials.gemEssence+(gem.level-1)*count*legacyUpgradeCost
        end
        s.gems=merged
    end
    for slot,id in pairs(s.equipped) do
        local item=ids[id]
        local growth=s.slotGrowth[slot]
        if not growth then
            growth={enhancement=item.enhancement,sockets=copy(item.sockets)}
            s.slotGrowth[slot]=growth
        end
        item.enhancement=growth.enhancement;item.sockets=growth.sockets;item.socketLayoutVersion=2
    end
    if s.enhancementCostVersion == nil or s.enhancementCostVersion == 1 then
        local refund=0
        for _,growth in pairs(s.slotGrowth) do
            local level=growth.enhancement
            local oldCost=level*R.enhanceCostBase+R.enhanceCostStep*level*(level-1)/2
            refund=refund+math.max(0,oldCost-Enhancement.TotalCost(level))
        end
        s.materials.enhance=s.materials.enhance+refund
        s.enhancementCostVersion=2
    elseif s.enhancementCostVersion~=2 then
        return nil,'装备强化版本不受支持'
    end
    return s
end

function M.EnhancementBonus(slot,level)
    local def=slotById[slot]
    return def and Enhancement.Bonus(def,level,balance,C.slots) or {hp=0,atk=0,def=0}
end
function M.EnhancementCost(level) return Enhancement.Cost(level) end

function M.Find(state, id)
    for index, item in ipairs(state.items) do if item.id == id then return item, index end end
end

-- items 保存所有实例；实际背包只计入当前未穿戴的装备。
function M.BagCount(state)
    local count=0
    for _,item in ipairs(state.items) do
        if state.equipped[item.slot]~=item.id then count=count+1 end
    end
    return count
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
local function shouldDismantle(rule, realm, quality)
    -- 品质必须勾选；达到保留境界的装备不分解。
    if rule.minimumRealm ~= 0 and realm >= rule.minimumRealm then return false end
    for _, id in ipairs(rule.qualities) do
        if quality == id then return true end
    end
    return false
end
M.ShouldDismantle=shouldDismantle

local function generate(state, rng, source, delegate)
    local full = M.BagCount(state) >= R.bagCapacity
    if full and not delegate then return nil, '装备背包已满' end
    local qualityRow = C.dropQuality[state.quality]
    local qualityRoll = math.min(9999, math.floor(rng:float() * 10000))
    local quality = 1
    for q = 1, state.quality do
        qualityRoll = qualityRoll - qualityRow['q'..q]
        if qualityRoll < 0 then quality = q; break end
    end
    local growth = C.growth[state.realm]
    local dismantle = delegate and shouldDismantle(delegate, growth.realm, quality)
    if full and not dismantle then return nil, '装备背包已满' end
    local slot = C.slots[index(rng, #C.slots)]
    local q = qualityById[quality]
    local runeBase = not balance and quality == R.runeBaseQuality and chance(rng, enhance.runeBaseChanceBp)
    local roll = math.min(R.rollMaxBp, R.rollMinBp + math.floor(rng:float() * (R.rollMaxBp - R.rollMinBp + 1)))
    local budgets = {
        hp = (growth.hpTarget - C.growth[1].hpTarget + C.growth[1].hpTarget * R.minimumGrowthBp / 10000) * R.growthEquipmentShareBp / 10000 * slot.hpWeightBp / 10000,
        atk = (growth.atkTarget - C.growth[1].atkTarget + C.growth[1].atkTarget * R.minimumGrowthBp / 10000) * R.growthEquipmentShareBp / 10000 * slot.atkWeightBp / 10000,
        def = (growth.defTarget - C.growth[1].defTarget + C.growth[1].defTarget * R.minimumGrowthBp / 10000) * R.growthEquipmentShareBp / 10000 * slot.defWeightBp / 10000,
    }
    local item = {id='eq'..state.nextId, slot=slot.id, realm=state.realm, quality=quality,
        kind=runeBase and R.runeBaseKind or R.affixKind, rollBp=roll,
        base={}, baseVersion=2, budget={}, affixes={}, sockets={}, socketLayoutVersion=2,
        enhancement=0, locked=false, source=source or 'monster'}
    for key, value in pairs(budgets) do
        item.budget[key] = round(value)
        if value > 0 then
            -- 白色先按原方案取整并放大，再计算品质；相同随机值下圣品恰为白色的 5 倍。
            local white=math.max(1,round(value * meta.baseShareBp / 10000 * meta.whiteBaseBp / 10000 * roll / 10000))
            local runeFactor=runeBase and enhance.runeBaseFactorBp / 10000 or 1
            item.base[key]=round(white * meta.baseScale * q.baseBp / 10000 * runeFactor)
        else
            item.base[key]=0
        end
    end
    updateBalanceBase(item)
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
        local count=rule and rule.socketCount or 0
        if runeBase then
            for _ = 1, count do item.sockets[#item.sockets+1] = {state='empty'} end
            while #item.sockets < (socketMax[item.kind] or 0) do item.sockets[#item.sockets+1] = {state='locked'} end
        else
            -- 候选规则：按配置抽取实际孔数，最后一孔需解锁，零孔不生成占位。
            for pos=1,count do item.sockets[#item.sockets+1] = {state=pos==count and count>1 and 'locked' or 'empty'} end
        end
    end
    if dismantle then return nil, nil, true end
    state.nextId = state.nextId + 1
    state.items[#state.items+1] = item
    return item
end

function M.Generate(state, rng, source)
    return generate(state, rng, source)
end

function M.Runeword(item)
    if balance then return nil end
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

local function updateSlot(state,item)
    if state.equipped[item.slot]~=item.id then return end
    state.slotGrowth=state.slotGrowth or {}
    state.slotGrowth[item.slot]={enhancement=item.enhancement,sockets=copy(item.sockets)}
end
local function containsLegacyGrowth(item)
    if (item.enhancement or 0)>0 then return true end
    for _,socket in ipairs(item.sockets) do
        if socket.state=='gem' or socket.state=='rune' then return true end
    end
    return false
end
function M.Equip(state, id)
    local item = M.Find(state, id)
    if not item then return false, '装备不存在' end
    if item.realm > state.realm then return false, '境界不足' end
    state.slotGrowth=state.slotGrowth or {}
    local oldId=state.equipped[item.slot]
    if oldId==id then return true,'已穿戴' end
    local old=oldId and M.Find(state,oldId)
    if old then updateSlot(state,old) end
    local growth=state.slotGrowth[item.slot]
    if not growth then
        growth={enhancement=item.enhancement or 0,sockets=copy(item.sockets)}
        state.slotGrowth[item.slot]=growth
    elseif containsLegacyGrowth(item) then
        -- 旧背包中的独立养成不覆盖装备栏，保留原始数据待安全处理。
        if item.legacyGrowth then return false,'该装备存在待处理的旧养成数据' end
        item.legacyGrowth={enhancement=item.enhancement,sockets=copy(item.sockets)}
    end
    local hasRune=false
    for _,socket in ipairs(growth.sockets) do if socket.state=='rune' then hasRune=true;break end end
    -- 新装备提供更多实际孔时追加锁孔；有符文时保留孔数，避免改变既有配方。
    if not hasRune then
        while #growth.sockets < #item.sockets do growth.sockets[#growth.sockets+1]={state='locked'} end
    end
    if old then old.enhancement=0;old.sockets={};old.socketLayoutVersion=2 end
    item.enhancement=growth.enhancement;item.sockets=copy(growth.sockets);item.socketLayoutVersion=2
    state.equipped[item.slot] = id
    return true,'装备成功，沿用装备栏养成'
end

function M.Unequip(state, slot)
    if not state.equipped[slot] then return false, '该部位没有装备' end
    if M.BagCount(state)>=R.bagCapacity then return false,'装备背包已满，请先整理背包' end
    local item=M.Find(state,state.equipped[slot])
    if item then updateSlot(state,item);item.enhancement=0;item.sockets={};item.socketLayoutVersion=2 end
    state.equipped[slot] = nil; return true
end
function M.ToggleLock(state, id)
    local item = M.Find(state, id)
    if not item then return false, '装备不存在' end
    item.locked = not item.locked
    return true, item.locked and '已锁定' or '已解锁'
end
local function grantDismantleReward(state)
    state.materials.enhance = state.materials.enhance + R.dismantleEnhanceStones
end

local function dismantleAt(state, item, position)
    if item.locked then return false, '锁定装备不能分解' end
    if state.equipped[item.slot] == item.id then return false, '请先卸下装备' end
    if item.legacyGrowth then return false,'该装备有待处理的旧养成数据，暂不能分解' end
    for _, socket in ipairs(item.sockets) do
        if socket.state == 'gem' or socket.state == 'rune' then return false, '请先拆下镶嵌物' end
    end
    table.remove(state.items, position)
    grantDismantleReward(state)
    return true, '分解完成'
end

function M.Dismantle(state, id)
    local item, position = M.Find(state, id)
    if not item then return false, '装备不存在' end
    return dismantleAt(state,item,position)
end

-- 替换和分解原装备共享一次写盘。先在副本上执行，失败时连装备栏养成也不变。
function M.ReplaceDrop(state,id,expectedId)
    local item=M.Find(state,id)
    if not item or not expectedId or id==expectedId or state.equipped[item.slot]~=expectedId then
        return false,'装备状态已变化'
    end
    local draft=copy(state)
    local ok,reason=M.Equip(draft,id)
    if not ok then return false,reason end
    ok,reason=M.Dismantle(draft,expectedId)
    if not ok then return false,reason end
    state.items,state.equipped,state.slotGrowth=draft.items,draft.equipped,draft.slotGrowth
    state.materials=draft.materials
    return true,'已替换，分解原装备获得强化石 ×'..R.dismantleEnhanceStones
end

function M.SetAutoDelegate(state, enabled, qualities, minimumRealm)
    local rule = {enabled=enabled, qualities=qualities, minimumRealm=minimumRealm}
    if not validAutoDelegate(rule) then return false, '请选择有效的自动分解条件' end
    state.autoDelegate = copy(rule)
    local count = 0
    for position=#state.items,1,-1 do
        local item = state.items[position]
        if enabled and shouldDismantle(rule,C.growth[item.realm].realm,item.quality) and dismantleAt(state,item,position) then
            count = count+1
        end
    end
    if count>0 then return true, '设置已保存，已分解 '..count..' 件装备' end
    return true, '自动委托设置已保存'
end

function M.DismantleGem(state, id)
    if not balance or not gemInfo(id) then return false,'请选择背包中的装备符文' end
    local count=state.gems[id] or 0
    local quantity=balance.gemDismantleQuantity
    if count<quantity then return false,'分解需要 '..quantity..' 个同类符文' end
    local essence=balance.gemDismantleYield
    state.gems[id]=count>quantity and count-quantity or nil
    state.materials.gemEssence=state.materials.gemEssence+essence
    return true,'分解获得 '..essence..' 个符文精华'
end
function M.Enhance(state, id, rng)
    local item = M.Find(state, id)
    if not item then return false, '装备不存在' end
    if state.equipped[item.slot]~=id then return false,'请先穿戴装备' end
    local level = whole(item.enhancement, 0)
    if level >= R.enhanceMaxLevel then return false, '已达到强化上限' end
    local cost = M.EnhancementCost(level)
    if state.materials.enhance < cost then return false, '强化石不足，需要 '..cost end
    state.materials.enhance = state.materials.enhance - cost
    if chance(rng, R.enhanceSuccessBp) then item.enhancement = level + 1;updateSlot(state,item); return true, '强化成功' end
    return true, '强化失败'
end
function M.InheritCost(item)
    return (item.enhancement or 0)*R.inheritCostPerLevel
end
function M.InheritAndEquip(state, sourceId, targetId)
    local source,target=M.Find(state,sourceId),M.Find(state,targetId)
    if not source or not target or source.slot~=target.slot or state.equipped[source.slot]~=sourceId then
        return false,'需选择同部位已穿戴装备'
    end
    return M.Equip(state,targetId)
end
local function canInsert(state, item, position, kind, material)
    if item and state.equipped[item.slot]~=item.id then return false,'请先穿戴装备' end
    local socket = item and item.sockets[position]
    local bag = kind == 'gem' and state.gems or kind == 'rune' and state.runes
    local gem=kind=='gem' and gemInfo(material)
    if not socket or not (gem or kind=='rune' and not balance and runeById[material]) then return false, '孔位或材料无效' end
    if socket.state == 'locked' then return false, '请先解锁孔位' end
    if socket.state ~= 'empty' then return false, '请先拆下镶嵌物' end
    if balance then
        if not M.GemsUnlocked(state) then return false,balance.GemUnlockHint() end
        for _,other in ipairs(item.sockets) do
            local mounted=other.state=='gem' and gemInfo(other.id)
            if mounted and mounted.kind==gem.kind then return false,'同一装备栏只能镶一个同类符文' end
        end
    end
    if (bag[material] or 0) < 1 then return false, '材料不足' end
    return true, nil, bag, socket
end
function M.CanInsert(state, item, position, kind, material)
    local ok, reason=canInsert(state,item,position,kind,material)
    return ok, reason
end
function M.Insert(state, id, position, kind, material)
    local item=M.Find(state,id)
    local ok,reason,bag,socket=canInsert(state,item,position,kind,material)
    if not ok then return false,reason end
    bag[material] = bag[material] - 1
    socket.state, socket.id = kind, material
    if balance and kind=='gem' then
        socket.id=balance.GemId(assert(gemInfo(material)).kind,socket.level or 1)
        socket.level=nil
    end
    updateSlot(state,item)
    return true
end
function M.GemsUnlocked(state)
    if not balance then return true end
    for _,growth in pairs(state.slotGrowth or {}) do
        if growth.enhancement>=balance.gemUnlockEnhancementLevel then return true end
    end
    return false
end

function M.UpgradeGem(state, _, itemId, position)
    if not balance then return false,'装备符文升级不可用' end
    if not M.GemsUnlocked(state) then return false,balance.GemUnlockHint() end
    local item=itemId and M.Find(state,itemId)
    local socket=item and state.equipped[item.slot]==itemId and item.sockets[position]
    if not socket or socket.state~='gem' then return false,'请先选择已镶嵌的符文' end
    local gem=gemInfo(socket.id)
    if not gem then return false,'请选择要升级的符文' end
    if gem.level>=balance.maxGemLevel then return false,'该符文已满级' end
    local nextLevel,cost=balance.GemUpgrade(gem.level)
    if state.materials.gemEssence<cost then return false,'符文精华不足，需要 '..cost..' 个' end
    state.materials.gemEssence=state.materials.gemEssence-cost
    socket.id=balance.GemId(gem.kind,nextLevel)
    updateSlot(state,item)
    return true,'已升级至 Lv.'..nextLevel
end
function M.SocketUnlockCost(position)
    return R.socketUnlockCostBase + math.max(0,position-1) * R.socketUnlockCostStep
end
function M.UnlockSocket(state, id, position)
    local item = M.Find(state,id)
    if item and state.equipped[item.slot]~=id then return false,'请先穿戴装备' end
    local socket = item and item.sockets[position]
    if not socket or socket.state ~= 'locked' then return false, '孔位无需解锁' end
    if position > 1 and item.sockets[position-1].state == 'locked' then return false, '请按顺序解锁孔位' end
    local cost = M.SocketUnlockCost(position)
    if state.materials.enhance < cost then return false, '强化石不足，需要 '..cost end
    state.materials.enhance = state.materials.enhance - cost
    socket.state = 'empty'
    updateSlot(state,item)
    return true, '孔位解锁成功'
end
function M.Remove(state, id, position)
    local item = M.Find(state, id); local socket = item and item.sockets[position]
    if item and state.equipped[item.slot]~=id then return false,'请先穿戴装备' end
    if not socket or (socket.state ~= 'gem' and socket.state ~= 'rune') then return false, '孔位为空' end
    local bag = socket.state == 'gem' and state.gems or state.runes
    local returned=socket.id
    if balance and socket.state=='gem' then
        local gem=assert(gemInfo(socket.id))
        returned=gem.kind
        socket.level=gem.level
    end
    bag[returned] = (bag[returned] or 0) + 1
    socket.state, socket.id = 'empty', nil
    updateSlot(state,item)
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
local function qualityUpgradeCost(tier)
    return qualityById[tier+1] and R.qualityUpgradeCost[tier]
end

function M.DropUpgradeInfo(state)
    local tier = state.quality
    local cost = qualityUpgradeCost(tier)
    return {
        current=qualityById[tier], currentOdds=C.dropQuality[tier],
        next=cost and qualityById[tier+1], nextOdds=cost and C.dropQuality[tier+1], cost=cost,
    }
end

function M.UpgradeQuality(state)
    local cost = qualityUpgradeCost(state.quality)
    if not cost then return false, '品质已全部解锁' end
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
function M.AffixAmount(item, definition, value)
    local attr=R.effectAttributes[definition.effect]
    local spec=balance and balance.ratings[attr]
    if spec then
        local quality=qualityById[item.quality]
        local p=0.01+0.99*(item.realm-1)/math.max(1,#C.growth-1)
        return round(spec.affix/#C.slots*p*quality.baseBp/maxQuality.baseBp*value/definition.value)
    end
    if definition.unit=='bp' and growthKey[attr] then
        return (item.budget[attr] or 0)*value/10000
    end
    return value
end

function M.Stats(state)
    local result = {hp=0, atk=0, def=0, crit=0, spd=0, acc=0, evasion=0, lifesteal=0}
    local effectAttr = R.effectAttributes
    local growth = C.growth[state.realm]
    for attr, target in pairs({hp='hpTarget', atk='atkTarget', def='defTarget'}) do
        result[attr] = balance and round((balance.primary[attr].realm-C.growth[1][target])*progression(attr,state.realm))
            or round((growth[target] - C.growth[1][target]) * R.growthRealmShareBp / 10000)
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
            local slotBonus=M.EnhancementBonus(item.slot,item.enhancement)
            for _, attr in ipairs(balance and balance.attributes or primaryKeys) do
                local base = item.base[attr] or 0
                local bonus = slotBonus[attr] or 0
                result[attr] = result[attr] + base + bonus
            end
            local ratingAffixes={}
            for _, instance in ipairs(item.affixes) do
                local def = affixById[instance.id]
                if def and R.enabledAffixEffects[def.effect] then
                    local attr=effectAttr[def.effect]
                    if balance and balance.ratings[attr] then
                        ratingAffixes[attr]=math.max(ratingAffixes[attr] or 0,M.AffixAmount(item,def,instance.value))
                    else
                        apply(item, def.effect, instance.value, def.unit)
                    end
                end
            end
            for attr,value in pairs(ratingAffixes) do result[attr]=result[attr]+value end
            for _, socket in ipairs(item.sockets) do
                if socket.state == 'rune' and not balance then
                    local def = runeById[socket.id]
                    if def then apply(item, def.effect, def.value, def.unit) end
                elseif socket.state == 'gem' then
                    local def = gemInfo(socket.id)
                    if def and balance then
                        result[def.attr]=result[def.attr]+def.value
                    elseif def then
                        apply(item, def.effect, meta.socketShareBp * def.socketBudgetBp / 10000, 'bp')
                        for i=1,3 do
                            local effect=def['extraEffect'..i]
                            if effect and effect~='none' then apply(item,effect,def['extraValue'..i] or 0,'bp') end
                        end
                    end
                end
            end
            local word = M.Runeword(item)
            if word and R.enabledAffixEffects[word.effect] then apply(item, word.effect, word.value, word.unit) end
        end
    end
    for key, value in pairs(result) do result[key] = round(value) end
    return result
end

-- 单件装备自身的实际面板属性；不计角色境界和其他装备。
function M.ItemStats(item)
    if not item then return nil end
    return M.Stats({realm=1,items={item},equipped={[item.slot]=item.id}})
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

function M.Kill(state, tier, rng, options)
    local kind = tier == 'boss' and 'boss' or (tier == 'elite' or tier == 'strong') and 'elite' or 'normal'
    local drop
    for _, row in ipairs(C.drops) do if row.enemy == kind then drop = row; break end end
    local result = {exp=R.realmKillExp[kind]}
    state.exp = state.exp + result.exp
    if chance(rng, R.qualityStoneDropBp[kind]) then state.materials.quality = state.materials.quality + 1 end
    if chance(rng, R.enhanceStoneDropBp[kind]) then state.materials.enhance = state.materials.enhance + 1 end
    local gemDropBp=R.gemDropBp[kind]
    local rollsGem=balance and gemDropBp>0 or not balance and kind~='boss'
    if rollsGem and M.GemsUnlocked(state) and chance(rng,gemDropBp) then
        local gemId
        if balance then
            gemId=balance.GemId(balance.gems[index(rng,#balance.gems)].id,1)
        else
            local gem=choose(C.gems,rng,function(row) return R.gemWeights[row.id] or R.defaultGemWeight end)
            gemId=gem and gem.id
        end
        if gemId then state.gems[gemId]=(state.gems[gemId] or 0)+(balance and balance.gemDropQuantity or 1) end
    end
    if not balance and drop and chance(rng, drop.runeChanceBp) then
        for _ = 1, drop.runeCount do
            local rune = choose(C.runes,rng,function(row) return R.runeWeights[row.id] or R.defaultRuneWeight end)
            if rune then state.runes[rune.id] = (state.runes[rune.id] or 0) + 1 end
        end
    end
    if drop and not (options and options.suppressEquipment)
        and ((options and options.forceEquipment) or chance(rng, drop.equipmentChanceBp)) then
        result.items = {}
        local delegate = state.autoDelegate and state.autoDelegate.enabled and state.autoDelegate or nil
        for _ = 1, drop.equipmentCount do
            local item, err, dismantled = generate(state, rng, kind, delegate)
            if item then
                result.items[#result.items+1] = item
                if not (options and options.manualWear) and not state.equipped[item.slot] then
                    local equipped = M.Equip(state, item.id)
                    if equipped then result.autoEquipped = true end
                end
            elseif dismantled then
                grantDismantleReward(state)
                result.autoDismantled = (result.autoDismantled or 0) + 1
            else result.error = err end
        end
    end
    if balance and M.GemsUnlocked(state) and chance(rng,balance.gemEssenceDropBp[kind]) then
        state.materials.gemEssence=state.materials.gemEssence+balance.gemEssenceDropQuantity
    end
    return result
end

return M
end

-- 核心不依赖项目配置、存档、UI 或引擎，由宿主注入配置与随机数。
return {Create=create}
