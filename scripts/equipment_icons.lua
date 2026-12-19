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

function icons.Gem(id)
    if type(id) ~= 'string' then return nil end
    return gems[id:match('^(.-)_[ql]%d+$') or id]
end

return icons
