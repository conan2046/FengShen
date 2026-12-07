-- 未配置专属图标的装备按部位使用默认图；已有图标继续沿用。
local base = 'image/equipment_defaults/'
local defaults = {
    helmet=base..'07_Icon_Equip_Helmet_Default_002.png',
    belt=base..'07_Icon_Equip_Belt_Default_005.png',
}
local existing = {
    weapon='image/equit/petequip_2101.png', boots='image/equit/petequip_2102.png',
    chest='image/equit/petequip_2103.png', bracer='image/equit/petequip_2104.png',
    amulet='image/equit/equip363.png', ring='image/equit/equip301.png',
}
---@type table<string, any>
local icons = {}
for slot, fallback in pairs(defaults) do icons[slot] = existing[slot] or fallback end
for slot, path in pairs(existing) do icons[slot] = path end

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
