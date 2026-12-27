-- 只接收源属性，不接收旧境界、装备预算或 rating。面板可丢弃并从来源重算。
local config = require("hero_stats_config")
local mathx = require("hero_math")
local M = {}
local byKey, byType, stageOf = {}, {}, {}
for _, row in ipairs(config.attributes) do
    byKey[row.key] = row
    if row.atrType > 0 then byType[row.atrType] = row end
end
for stage, group in ipairs(config.groups) do
    for _, source in ipairs(group) do stageOf[source] = stage end
end

function M.definition(key)
    local def = byKey[key] or byType[key]
    if not def then error("warConfigNote 未知或不唯一 " .. tostring(key)) end
    return def
end

local function resolve(key, arg)
    local def = M.definition(key)
    if def.atrType == 0 then error(def.key .. " 仅为辅助定义") end
    if def.skillAtrType == 0 then return def, 0 end
    if type(arg) ~= "number" or not math.tointeger(arg) or arg <= 0 then
        error(def.key .. " 缺有效作用域参数")
    end
    return def, arg
end

-- 每个 type 的作用域由字典唯一确定。同一技能、组、定位和被动编号互不覆盖。
local function bucket(panel, def, arg)
    if arg == 0 then return panel.values end
    local scoped = panel.scopes[def.skillAtrType]
    scoped[arg] = scoped[arg] or {}
    return scoped[arg]
end

---@return number
function M.get(panel, key, arg)
    local def, id = resolve(key, arg)
    local values = id == 0 and panel.values or panel.scopes[def.skillAtrType][id]
    return values and values[def.atrType] or 0
end

-- 仅供 gSkillBuff / 符文中 mode=Throw 的概率过滤器使用，幸运修正另判。
function M.throwChance(panel,base)
    return (base+M.get(panel,88))*(1+M.get(panel,123)/mathx.W)
end

function M.mergeValue(current, item, def)
    local rule = def.rule
    local factor = mathx.round(1 + item.scale / mathx.W, rule[5])
    local value = mathx.round((current + item.up) * factor + item.res)
    if rule[1] == 1 then value = math.max(rule[2], value) end
    if rule[3] == 1 then value = math.min(rule[4], value) end
    return mathx.number(value, def.key)
end

local fields = {"up", "scale", "res"}
local function collect(groups, source, items, trace)
    local stage = assert(stageOf[source], "atrGroup 未配置 " .. tostring(source))
    local group = groups[stage]
    for index, item in ipairs(items) do
        local def, arg = resolve(item.type, item.arg or item.id)
        local key = def.atrType .. "/" .. arg
        local total = group[key]
        if not total then
            total = {def=def, arg=arg, up=0, scale=0, res=0}
            group[key] = total
            group[#group + 1] = total
        end
        for _, field in ipairs(fields) do
            local value = item[field]
            if value ~= nil then
                value = mathx.number(value, source .. "." .. field)
            end
            total[field] = mathx.round(total[field] + (value or 0.0), 4)
        end
        if trace then
            total.sources = total.sources or {}
            table.insert(total.sources, {source=source, index=index, uid=item.uid,
                up=item.up, scale=item.scale, res=item.res})
        end
    end
end

-- initial 为 gRoleProp.atrs 的 {type, up, arg} 列表。直接赋值，不预加字典 def。
-- sources 按 atrGroup 的源名分桶。调用者传入本次生效的完整列表，卸装后重算即可。
function M.calculate(initial, sources, trace)
    local panel = {values={}, scopes={{},{},{},{}}, base={}, trace=trace and {} or nil}
    for _, item in ipairs(initial) do
        local def, arg = resolve(item[1], item[3])
        bucket(panel, def, arg)[def.atrType] = mathx.number(item[2], def.key)
    end
    local groups = {}
    for stage, names in ipairs(config.groups) do
        groups[stage] = {}
        for _, source in ipairs(names) do
            if sources[source] then collect(groups, source, sources[source], trace) end
        end
    end
    for source in pairs(sources) do
        assert(stageOf[source], "atrGroup 未配置 " .. tostring(source))
    end
    for stage, group in ipairs(groups) do
        for _, item in ipairs(group) do
            local target = bucket(panel, item.def, item.arg)
            local id = item.def.atrType
            local before = target[id] or 0
            target[id] = M.mergeValue(before, item, item.def)
            if trace then
                table.insert(panel.trace, {stage=stage, type=id, arg=item.arg, before=before,
                    after=target[id], sources=item.sources})
            end
        end
    end
    local v = panel.values
    local function factor(key) return 1 + M.get(panel, key) / mathx.W end
    for _, key in ipairs({"atk", "def", "hpMax"}) do
        local id = M.definition(key).atrType
        local value = v[id] or 0
        panel.base[key] = mathx.round(value)
        if key == "hpMax" then
            v[id] = mathx.round(value * factor("finalScale_hp") * factor("totalHpAdd"))
        else
            v[id] = mathx.round(value * factor("finalScale_" .. key))
        end
    end
    return panel
end

function M.role(id, sources, trace)
    local prop = assert(config.roles[id], "role 未配置 " .. tostring(id))
    local panel = M.calculate(config.templates[prop].atrs, sources or {}, trace)
    panel.roleId, panel.propId = id, prop
    return panel
end

function M.profession(id, sources, trace)
    local role = assert(config.professions[id], "professionInfo 未配置 " .. tostring(id))
    local panel = M.role(role, sources, trace)
    panel.professionId = id
    return panel
end

-- 仅在 CallRole 初始化路径使用。持续同步的属性由具体召唤配置指定。
function M.ownerDefaults(owner)
    local result = {}
    for _, def in ipairs(config.attributes) do
        if def.useOwner == 1 then
            result[#result + 1] = {def.atrType, M.get(owner, def.atrType), 0}
        end
    end
    return result
end

function M.syncValue(owner, key, coeffs)
    local value = M.get(owner, key)
    if not coeffs or #coeffs == 0 then return value end
    return value * mathx.pow(coeffs, 1) / mathx.W
end

return M
