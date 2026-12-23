-- 首页、掉落、详情和行囊共享装备实例的外观选择。
local art=require("hero_art")
---@type table<string, any>
local icons={}
for _,slot in ipairs({"weapon","helmet","shoulder","chest","gloves","legs","boots","bracer","belt","amulet","charm","ring"}) do
    icons[slot]=art.icon(slot)
end

function icons.Item(item)
    return art.itemIcon(item)
end

local gems = {
    attack='image/equipment_runes_v1/attack.png',
    life='image/equipment_runes_v1/life.png',
    guard='image/equipment_runes_v1/guard.png',
    speed='image/equipment_runes_v1/speed.png',
    crit='image/equipment_runes_v1/crit.png',
    accuracy='image/equipment_runes_v1/accuracy.png',
    evasion='image/equipment_runes_v1/evasion.png',
    lifesteal='image/equipment_runes_v1/lifesteal.png',
}

-- 物品系列按部位独立。source 仅用于读取 S1 同级数值和品质，不能用作库存键。
local series=require("hero_gem_config").series
local gemBases={}
for i,v in ipairs(series) do gemBases[v.slot]=300000+i*1000 end

function icons.GemId(slot,level)
    local base=gemBases[slot]
    if not base or type(level)~='number' or not math.tointeger(level) or level<1 or level>20 then return end
    return base+math.tointeger(level)
end

function icons.GemInfo(id)
    if type(id)~='number' or not math.tointeger(id) then return end
    local spec,level=series[id//1000-300],id%1000
    if not spec or level<1 or level>20 then return end
    return spec,level,300000+1000*spec.source+level
end

-- 13～20 级沿用各自部位的 12 级图形。
function icons.GemFrame(id)
    local spec,level=icons.GemInfo(id)
    if not spec then return end
    return 'hero_gems',string.format('item_%d',id-level+math.min(level,12))
end

function icons.Gem(id)
    if type(id) ~= 'string' then return nil end
    return gems[id:match('^(.-)_[ql]%d+$') or id]
end

return icons
