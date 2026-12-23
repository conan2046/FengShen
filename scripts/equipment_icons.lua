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

-- 历史装备孔仍使用字符串键。没有对应新版宝石的旧属性只显示其属性符号。
local legacy = {
    attack=301001, guard=302001, life=303001,
    speed='image__Icons_Attr_Speed_Boot', crit='image__Icons_Attr_Crit_Sun',
    accuracy='image__Icons_Attr_Hit_Target', evasion='image__Icons_Attr_Dodge_Wing',
    lifesteal='image__buff_health_native_20261107',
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
    if type(id)=='string' then
        id=legacy[id]
        if type(id)=='string' then return 'common',id end
    end
    local spec,level=icons.GemInfo(id)
    if not spec then return end
    return 'hero_gems',string.format('item_%d',id-level+math.min(level,12))
end

function icons.Gem(id)
    if type(id)=='number' and icons.GemFrame(id) then
        return string.format('image/hero_rewards/item_%d.png',id)
    end
    if type(id) ~= 'string' then return nil end
    local key=id:match('^(.-)_[ql]%d+$') or id
    if legacy[key] then return 'image/equipment_runes_v1/'..key..'.png' end
end

return icons
